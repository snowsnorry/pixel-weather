import Foundation
import OSLog

/// A nearby airport's observation. All numeric values use the model's metric units.
struct METAR: Codable, Equatable {
  static let log = Logger(subsystem: "com.olegphilippov.PixelWeather", category: "METAR")
  private static let lifetime = 3600.0
  private static let radius = 30_000.0
  let time: Double
  var cover: Double?
  let proximity: Double
  var temperature, speed, direction, visibility: Double?
  var visibilityMinimum: Bool?
  var weather: Weather?
  var expires: Double { time + Self.lifetime }
  func isUsable(at now: Double) -> Bool {
    time <= now && now < expires && proximity > 0
      && (cover != nil || temperature != nil || speed != nil || direction != nil
        || visibility != nil || weather != nil)
  }

  // Send a coarse region to the Aviation Weather Center. Filter by actual distance locally.
  static func bounds(for place: Place) -> String {
    let lat = (place.latitude * 4).rounded() / 4
    let lon = (place.longitude * 4).rounded() / 4
    // Include the rounding margin and allow for shorter degrees of longitude near the poles.
    let metersPerDegree = 111_000 * cos(lat * .pi / 180)
    let width = ceil(4 * radius / max(1, metersPerDegree)) / 4 + 0.25
    return [max(-90, lat - 0.5), max(-180, lon - width), min(90, lat + 0.5), min(180, lon + width)]
      .map { String($0) }.joined(separator: ",")
  }

  // Decode each field separately. In particular, "VRB" and "6+" are valid values.
  static func decode(_ data: Data, near place: Place, now: Double) throws -> Batch {
    guard let reports = try JSONSerialization.jsonObject(with: data) as? [Any] else {
      throw URLError(.cannotParseResponse)
    }
    let amounts = ["SKC": 0.0, "FEW": 18.75, "SCT": 43.75, "BKN": 75, "OVC": 100]
    var history = History()
    var latest = [String: Self]()
    for case let report as [String: Any] in reports {
      func number(_ key: String, _ range: ClosedRange<Double>) -> Double? {
        guard let value = report[key], let n = Double(String(describing: value)),
          range.contains(n) else { return nil }
        return n
      }
      guard let id = report["icaoId"] as? String, !id.isEmpty,
        let lat = number("lat", -90...90), let lon = number("lon", -180...180),
        let time = number("obsTime", (now - 4 * 3600)...now)
      else { continue }
      let distance = place.distance(to: Place(name: id, latitude: lat, longitude: lon))
      guard distance < radius else { continue }
      if report["metarType"] as? String == "METAR" {
        history.record(station: id, time: time, receipt: report["receiptTime"] as? String)
      }
      guard time > now - lifetime, time > (latest[id]?.time ?? -.infinity) else { continue }
      var observation = Self(time: time, proximity: ease(radius, 0, distance))
      // Amounts are cumulative eighths. CAVOK and CLR do not rule out high clouds.
      let layers = report["clouds"] as? [[String: Any]] ?? []
      let covers = layers.compactMap { $0["cover"] as? String }
      let cover = report["cover"] as? String
      observation.cover = covers.compactMap { amounts[$0] }.max() ?? cover.flatMap { amounts[$0] }
      observation.temperature = number("temp", -90...65)
      observation.speed = number("wspd", 0...250).map { $0 * 1852 / 3600 }
      if observation.speed != 0 { observation.direction = number("wdir", 0...360) }
      if let value = report["visib"] {
        let text = String(describing: value)
        let minimum = text.hasSuffix("+")
        if let miles = Double(minimum ? String(text.dropLast()) : text), (0...200).contains(miles) {
          observation.visibility = miles * 1609.344
          observation.visibilityMinimum = minimum
        }
      }
      observation.weather = Weather.parse(
        report["wxString"] as? String, raw: report["rawOb"] as? String,
        clear: cover == "CAVOK" || covers.contains("CAVOK"))
      latest[id] = observation
    }
    let observations = latest.values.filter { $0.isUsable(at: now) }
      .sorted { $0.proximity > $1.proximity }
    if reports.isEmpty {
      log.notice("Empty regional response")
    } else if observations.isEmpty {
      log.info("No usable measurements within 30 km and one hour")
    }
    return Batch(
      observations: observations,
      schedule: history.schedule(at: now, hasObservations: !observations.isEmpty),
      emptyResponse: reports.isEmpty)
  }

  struct Weather: Codable, Equatable {
    let code: Int
    // METAR intensity is qualitative. These are particle strengths, never millimeters.
    let intensity: Double
    let fog: Bool

    // Two reports can agree about rain while differing in intensity.
    var phenomenon: Int {
      switch code {
      case 51...55: return 51
      case 56...57: return 56
      case 61...65, 80...82: return 61
      case 66...67: return 66
      case 71...77, 85...86: return 71
      case 95...99: return 95
      default: return code
      }
    }

    static func parse(_ text: String?, raw: String?, clear: Bool) -> Self? {
      let groups = (text ?? "").split(separator: " ").filter { !$0.hasPrefix("VC") }
      let fog = groups.contains { $0.hasSuffix("FG") }
      // A compound report can include rain, drizzle and fog. Prefer the main precipitation.
      for type in ["TS", "SN", "SG", "RA", "DZ"] {
        guard let group = groups.first(where: {
          $0.contains(type) && !$0.hasPrefix("BL") && !$0.hasPrefix("DR")
        })
        else { continue }
        let level = group.first == "-" ? 0 : group.first == "+" ? 2 : 1
        let freezing = group.contains("FZ")
        let shower = group.contains("SH")
        let code: Int
        switch type {
        case "TS": code = groups.contains { $0.contains("GR") || $0.contains("GS") } ? 96 : 95
        case "SN": code = shower ? (level == 2 ? 86 : 85) : 71 + 2 * level
        case "SG": code = 77
        case "RA":
          if freezing { code = level == 0 ? 66 : 67 }
          else { code = shower ? 80 + level : 61 + 2 * level }
        case "DZ": code = freezing ? (level == 0 ? 56 : 57) : 51 + 2 * level
        default: return nil
        }
        let intensity = type == "DZ" ? [0.12, 0.22, 0.35] : [0.32, 0.64, 1.0]
        return Self(code: code, intensity: intensity[level], fog: fog)
      }
      if fog { return Self(code: groups.contains("FZFG") ? 48 : 45, intensity: 0, fog: true) }
      // No wxString alone is not evidence that precipitation has stopped. Use only a
      // complete observation with no present weather or an explicit CAVOK report.
      let tokens = (raw ?? "").split(separator: " ").prefix {
        !["TEMPO", "BECMG", "RMK", "NOSIG"].contains($0)
      }
      guard text?.isEmpty != false else { return nil }
      if !clear && !tokens.contains("CAVOK") {
        guard let visibility = tokens.firstIndex(where: { $0 == "9999" || $0.hasSuffix("SM") }),
          let next = tokens.dropFirst(visibility + 1).first,
          ["FEW", "SCT", "BKN", "OVC", "CLR", "NSC", "NCD", "SKC"].contains(String(next.prefix(3)))
        else { return nil }
      }
      return Self(code: 0, intensity: 0, fog: false)
    }
  }

  private struct Weighted {
    let report: METAR, weight: Double
  }

  static func corrected(_ sample: Sample, using reports: [Self], at now: Double) -> Sample {
    let nearby = reports.compactMap { report -> Weighted? in
      guard report.isUsable(at: now) else { return nil }
      let weight = report.proximity * ease(lifetime, 0, now - report.time)
      return weight > 0 ? Weighted(report: report, weight: weight) : nil
    }
    guard !nearby.isEmpty else { return sample }
    // Normalize each field over just the stations that measured it. Never let many
    // distant reports outweigh the model solely because there are more of them.
    func estimate(_ read: (Self) -> Double?) -> (mean: Double, spread: Double, confidence: Double)? {
      var total = 0.0, sum = 0.0, squared = 0.0, strongest = 0.0
      for station in nearby {
        guard let value = read(station.report) else { continue }
        total += station.weight
        sum += station.weight * value
        squared += station.weight * sq(value)
        strongest = max(strongest, station.weight)
      }
      guard total > 0 else { return nil }
      let mean = sum / total
      return (mean, sqrt(max(0, squared / total - sq(mean))), strongest)
    }
    func adjusted(_ model: Double, _ value: Double, _ weight: Double) -> Double {
      let result = mix(model, value, weight)
      return abs(result - model) > 1e-9 ? result : model
    }

    var result = sample
    if let cover = estimate({ $0.cover }) {
      var confidence = cover.confidence * ease(40, 10, cover.spread)
      if cover.mean < sample.cloud, let layers = sample.layers {
        // A low-cloud report is weaker evidence against a deck of higher clouds.
        confidence *= 1 - 0.6 * sat((max(layers.mid, layers.high) - layers.low) / 100)
      }
      let value = adjusted(sample.cloud, cover.mean, confidence)
      if value != sample.cloud { result.metarCloud = value }
    }
    if let temp = estimate({ $0.temperature }) {
      result.temperature = adjusted(sample.temperature, temp.mean, temp.confidence)
    }
    if let speed = estimate({ $0.speed }) {
      result.speed = adjusted(sample.speed, speed.mean, speed.confidence)
    }
    // Average bearings on the circle. Opposing directions cancel; VRB supplies speed only.
    if let x = estimate({ $0.direction.map { cos($0 * .pi / 180) } }),
      let y = estimate({ $0.direction.map { sin($0 * .pi / 180) } })
    {
      let delta = wrap(atan2(y.mean, x.mean) * 180 / .pi - sample.direction + 180, 360) - 180
      let correction = delta * x.confidence * hypot(x.mean, y.mean)
      if abs(correction) > 1e-9 { result.direction = wrap(sample.direction + correction, 360) }
    }
    if let visibility = estimate({ report in
      guard let meters = report.visibility else { return nil }
      if report.visibilityMinimum == true, (sample.visibility ?? .infinity) >= meters { return nil }
      return meters
    }) {
      if let model = sample.visibility {
        result.visibility = adjusted(model, visibility.mean, visibility.confidence)
      } else if visibility.confidence >= 0.5 {
        result.visibility = visibility.mean
      }
    }

    // Do not average weather codes. Require a nearby, recent and unambiguous report
    // to change conditions, with a higher bar for clearing modeled rain or fog.
    let weather = nearby.compactMap { station -> (weather: Weather, weight: Double)? in
      station.report.weather.map { ($0, station.weight) }
    }
    if let best = weather.max(by: { $0.weight < $1.weight }) {
      let observed = best.weather
      let matching = weather.filter { $0.weather.phenomenon == observed.phenomenon }
      let agreement = matching.reduce(0) { $0 + $1.weight }
      let total = weather.reduce(0) { $0 + $1.weight }
      if best.weight >= (observed.code == 0 ? 0.75 : 0.5), agreement > total * 0.6,
        observed.code != 0 || sample.wet || sample.kind == .fog
      {
        result.code = observed.code
        let intensity = matching.reduce(0) { $0 + $1.weather.intensity * $1.weight } / agreement
        let strength = intensity == 0 ? 0
          : mix(sample.kind == result.kind ? sample.intensity : 0, intensity, best.weight)
        if abs(strength - sample.intensity) > 1e-9 { result.observedIntensity = strength }
        result.fogWithPrecipitation = observed.fog && result.kind != .fog
      }
    }
    result.usesMETAR = result != sample
    return result
  }
}
