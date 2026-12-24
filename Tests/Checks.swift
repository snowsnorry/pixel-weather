import Foundation
import ImageIO

func save(_ bytes: [UInt32], _ name: String) {
  let url = URL(fileURLWithPath: "build/reference/" + name + ".png")
  let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(out, Pixels(rgba: bytes, sky: []).image, nil)
  precondition(CGImageDestinationFinalize(out))
}
struct Example: Decodable {
  let name: String, kind: Kind, frozen: Bool, moment: Moment, phase: Int, start: Double, index: Int,
    events: [Event]
  struct Event: Decodable { let label: String, time: Double }
}
@main struct Checks {
  static func main() throws {
    try checkHours()
    if let data = try? Data(contentsOf: URL(fileURLWithPath: "build/live.json")) {
      let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
      let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
      let now = (raw["current"] as! [String: Any])["time"] as! Double
      let forecast = try WeatherAPI.decode(data, place: place, now: now)
      precondition(forecast.window(at: now).count == 24)
      precondition(forecast.window(at: now + 5 * 86400).isEmpty)
      try JSONEncoder().encode(forecast).write(to: URL(fileURLWithPath: "build/cached.json"))
    }
    guard CommandLine.arguments.contains("--compare-design") else {
      print("Skipping prototype comparisons because design/ is not present.")
      return
    }
    let root = URL(fileURLWithPath: "build/reference")
    let samples = try JSONDecoder().decode(
      [Example].self, from: Data(contentsOf: root.appendingPathComponent("cases.json")))
    struct CalendarDay: Decodable { let start: Double, phase: Int, events: [Example.Event] }
    let year = try JSONDecoder().decode(
      [CalendarDay].self, from: Data(contentsOf: root.appendingPathComponent("year.json")))
    var maxError = 0.0
    var total = 0
    var phases = Set<Int>()
    for day in year {
      let sky = Astronomy(
        start: day.start, end: day.start + 23 * 3600, latitude: 57.5, longitude: -4.76667)
      phases.insert(sky.phase)
      precondition(sky.phase == day.phase)
      precondition(
        sky.events.count == day.events.count,
        "Event count at \(day.start): \(sky.events) vs \(day.events)")
      for (a, b) in zip(sky.events, day.events) {
        total += 1
        maxError = max(maxError, abs(a.time - b.time))
        precondition(a.kind.rawValue == b.label && maxError < 1, "Event mismatch at \(a) vs \(b)")
      }
    }
    precondition(phases.count == 8)
    print(
      "Checked \(year.count) days, \(total) events, \(phases.count) moon phases. Largest error: \(maxError) s"
    )
    for c in samples {
      var w = Blend()
      w.add(c.kind, weight: 1, wet: c.kind == .snow ? 0.46 : c.kind == .rain ? 0.58 : 1)
      let frame = Frame(moment: c.moment, phase: c.phase, weather: w, frozen: c.frozen, wind: 7)
      let pixels = Landscape.shared.render(frame)
      let ref = try Data(contentsOf: root.appendingPathComponent(c.name + ".rgb"))
      let rgb = stride(from: 0, to: ref.count, by: 3).map { i -> UInt32 in
        let a = UInt32(ref[i])
        let b = UInt32(ref[i + 1])
        let d = UInt32(ref[i + 2])
        return a | (b << 8) | (d << 16) | 0xff00_0000
      }
      let count = zip(rgb, pixels.rgba).filter(!=).count
      let sky = Astronomy(
        start: c.start, end: c.start + 23 * 3600, latitude: 57.5, longitude: -4.76667)
      precondition(count == 0 && sky.phase == c.phase)
      let delta = c.events.map { event in
        sky.events.filter { $0.kind.rawValue == event.label }.map { abs($0.time - event.time) }
          .min() ?? 1e5
      }.max()!
      precondition(delta < 1 && sky.events.count == c.events.count)
      let instant = c.start + Double(c.index) * 3600
      precondition(abs(sky.at(instant).scene - c.moment.scene) < 0.001)
      print(c.name, count, delta)
      var moving = frame
      moving.wave = 0.8
      let other = Landscape.shared.render(moving)
      precondition((other.rgba.suffix(276 * 74) == pixels.rgba.suffix(276 * 74)) == c.frozen)
      save(rgb, c.name + "-design")
      save(pixels.rgba, c.name + "-swift")
      if c.name == "day" && CommandLine.arguments.contains("--icon") {
        let ctx = CGContext(
          data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.interpolationQuality = .none
        ctx.draw(
          pixels.image.cropping(to: CGRect(x: 37, y: 20, width: 180, height: 180))!,
          in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        for path in ["AppIcon.appiconset/AppIcon.png", "Emblem.imageset/Emblem.png"] {
          let out = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: "PixelWeather/Assets.xcassets/" + path) as CFURL,
            "public.png" as CFString, 1, nil)!
          CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
          precondition(CGImageDestinationFinalize(out))
        }
      }
    }
  }
}

func checkHours() throws {
  let place = Place(name: "London", latitude: 51.5, longitude: -0.1)
  for date in ["2026-03-29T00:45:00Z", "2026-10-25T00:45:00Z"] {
    let now = ISO8601DateFormatter().date(from: date)!.timeIntervalSince1970
    let hours = (-12...36).map { i in
      Sample(
        time: now - 2700 + 3600 * Double(i), temperature: i < 0 ? -3 : 5, code: i < 2 ? 0 : 61,
        speed: 5, direction: 90, precipitation: 0.5, cloud: 50, interval: 3600)
    }
    let current = Sample(
      time: now, temperature: -7, code: 0, speed: 0, direction: 0, precipitation: 0, cloud: 0,
      interval: 900)
    let forecast = Forecast(
      place: place, timezone: "Europe/London", updated: now, fetched: now, current: current,
      hours: hours)
    let cached = try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(forecast))
    let day = Day(cached, at: now)!
    precondition(day.position(now + 450) == 0.5 && day.samples.count == 24)
    precondition(day.samples[0].temperature == -7 && day.samples[1].wind == -5)
    precondition(day.frame(at: 1.5).weather.rain == 0.5)
    var snow = current
    snow.code = 73
    precondition(snow.label(day.frame(at: 0).moment) == String(localized: "Snow"))
    let localTime = day.data.clock(day.samples[1].time, locale: Locale(identifier: "en_GB"))
    precondition(localTime.drop(while: { $0 == "0" }) == (date.contains("-03-") ? "2:00" : "1:00"))
    let us = Locale(identifier: "en_US")
    let gb = Locale(identifier: "en_GB")
    let cz = Locale(identifier: "cs_CZ")
    let ru = Locale(identifier: "ru_RU")
    let metricUS = Locale(identifier: "en_US@measure=metric")
    precondition(DisplayPreferences.temperature(0, locale: metricUS).value == 0)
    precondition(day.samples[1].windLabel(locale: metricUS).contains("km/h"))
    precondition(DisplayPreferences.temperature(0, locale: us).value == 32)
    precondition(DisplayPreferences.temperature(-7, locale: gb).value == -7)
    precondition(DisplayPreferences.temperature(40, locale: us).value == 104)
    precondition(day.samples[1].windLabel(locale: us).contains("11.2 mph"))
    precondition(day.samples[1].windLabel(locale: gb).contains("mph"))
    precondition(day.samples[1].windLabel(locale: cz).contains("km/h"))
    let metricWind = Measurement(value: 5, unit: UnitSpeed.metersPerSecond)
      .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(ru))
    precondition(day.samples[1].windLabel(locale: ru).hasSuffix(metricWind))
    precondition(day.data.clock(day.samples[1].time, locale: us).contains("AM"))
    let last = hours.last!.time
    precondition(cached.window(at: last - 3600).count == 2 && cached.window(at: last).count == 1)
    precondition(cached.window(at: last + 3600).isEmpty)
    precondition(cached.window(at: now + 3600)[0].temperature == 5)
  }
  print("Verified locale formats, DST, short first hour, wind, weather mixing, offline expiry")
}
