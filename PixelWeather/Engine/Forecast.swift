import CoreLocation
import Foundation
import OSLog

struct Place: Codable, Equatable, Identifiable {
  let name: String, latitude: Double, longitude: Double
  var language: String?
  var geonameID: Int?
  var automatic = false
  var region = ""
  static let debug = Place(name: "Debug", latitude: 50, longitude: 0, region: "Weather Playground")
  var id: String { self == .debug ? "debug" : "\(latitude),\(longitude)" }
}
struct Sample: Codable, Identifiable, Equatable {
  struct Layers: Codable, Equatable { let low, mid, high: Double }
  enum Sky { case clear, mostlyClear, partlyCloudy, mostlyCloudy, overcast }
  var time: Double, temperature: Double, code: Int, speed: Double, direction: Double,
    precipitation: Double, cloud: Double, interval: Double
  var layers: Layers?
  var visibility: Double?
  // Computed for the current slot only. The cache keeps model values and reports separately.
  var usesMETAR = false
  var metarCloud, observedIntensity: Double?
  var cloudCover: Double { metarCloud ?? cloud }
  var fogWithPrecipitation = false
  private enum CodingKeys: String, CodingKey {
    case time, temperature, code, speed, direction, precipitation, cloud, interval, layers, visibility
  }

  var sky: Sky? {
    guard (0...3).contains(code) else { return nil }
    switch cloudCover {
    case ..<5: return .clear
    case ..<30: return .mostlyClear
    case ..<60: return .partlyCloudy
    case ..<98: return .mostlyCloudy
    default: return .overcast
    }
  }
  var id: Double { time }
  var wind: Double { -speed * sin(direction * .pi / 180) }
  var towardViewer: Double { speed * cos(direction * .pi / 180) }
  func windLabel(locale: Locale) -> String {
    if speed < 0.1 { return String(localized: "Calm") }
    let arrow = Array("↓↙←↖↑↗→↘")[Int((wrap(direction, 360) / 45).rounded()) % 8]
    let velocity = Measurement(value: speed, unit: UnitSpeed.metersPerSecond)
    return "\(arrow) "
      + velocity.formatted(
        .measurement(
          width: .abbreviated, usage: .wind,
          numberFormatStyle: .number.precision(.fractionLength(0...1))
        ).locale(locale))
  }
  var kind: Kind {
    switch code {
    case 95...: return .storm
    case 71...77, 85, 86: return .snow
    case 51...: return .rain
    case 45, 48: return .fog
    default: return sky == .clear || sky == .mostlyClear ? .clear : .cloud
    }
  }
  var wet: Bool {
    if let observedIntensity { return observedIntensity > 0 }
    return precipitation > 0 || [.rain, .snow, .storm].contains(kind)
  }
  var intensity: Double {
    if let observedIntensity { return observedIntensity }
    return wet ? 0.06 + 0.94 * sqrt(sat(precipitation * 1200 / max(1, interval))) : 0
  }
  func blend(_ weight: Double, into w: inout Blend) {
    if let visibility { w.haze += weight * ease(8000, 500, visibility) }
    if fogWithPrecipitation { w.haze += weight * 0.8 }
    if sky != nil {
      w.add(kind, weight: weight, cover: sat(cloudCover / 100))
    } else if kind == .fog {
      let density = visibility.map { 0.5 + 0.5 * ease(1500, 100, $0) } ?? 1
      w.fog += weight * density
      w.add(.cloud, weight: weight * (1 - density), cover: sat(cloudCover / 100))
    } else {
      // Breaks in a shower affect the light independently of the particle density.
      let clear = metarCloud.map { 0.5 * (1 - sat($0 / 100)) } ?? 0
      w.clear += clear * weight
      w.add(kind, weight: weight * (1 - clear), wet: intensity / (1 - clear))
    }
  }
  func label(_ m: Moment) -> String {
    switch sky {
    case .clear:
      if m.solar != nil {
        return m.scene < 7.3
          ? String(localized: "Dawn")
          : m.scene > 19 ? String(localized: "Sunset") : String(localized: "Sunny")
      }
      return m.night
        ? String(localized: "Clear night")
        : m.scene > 12 ? String(localized: "Twilight") : String(localized: "Dawn")
    case .mostlyClear: return String(localized: "Mostly clear")
    case .partlyCloudy: return String(localized: "Partly cloudy")
    case .mostlyCloudy: return String(localized: "Mostly cloudy")
    case .overcast: return String(localized: "Overcast")
    case nil: break
    }
    switch code {
    case 45: return String(localized: "Fog")
    case 48: return String(localized: "Freezing fog")
    case 55: return String(localized: "Heavy drizzle")
    case 51...54: return String(localized: "Drizzle")
    case 56, 57: return String(localized: "Freezing drizzle")
    case 61: return String(localized: "Light rain")
    case 65: return String(localized: "Heavy rain")
    case 66, 67: return String(localized: "Freezing rain")
    case 71: return String(localized: "Light snow")
    case 73: return String(localized: "Snow")
    case 75: return String(localized: "Heavy snow")
    case 77: return String(localized: "Snow grains")
    case 80...82: return String(localized: "Rain showers")
    case 85, 86: return String(localized: "Snow showers")
    case 95: return String(localized: "Thunderstorm")
    case 96...: return String(localized: "Thunderstorm with hail")
    default: return String(localized: "Rain")
    }
  }
}

struct Forecast: Codable {
  let place: Place, timezone: String, updated: Double, fetched: Double
  let current: Sample, hours: [Sample]
  var observations: [METAR]?
  var metarSchedule: METAR.Schedule?
  // Sharing a newer observation must not postpone the model's own refresh.
  var revision: Double { max(fetched, metarSchedule?.checked ?? 0) }
  func hasUsableMETAR(at now: Double) -> Bool {
    observations?.contains { $0.isUsable(at: now) } == true
  }
  func metarDue(at now: Double, for client: METAR.Client = .app, onOpen: Bool = false) -> Bool {
    if onOpen && client == .app && !hasUsableMETAR(at: now) { return true }
    guard let schedule = metarSchedule else { return true }
    return now >= schedule.deadline(for: client, at: now) || now < schedule.checked
  }
  func nextRefresh(modelDue: Double, at now: Double, for client: METAR.Client = .app) -> Double {
    min(modelDue, metarSchedule?.deadline(for: client, at: now) ?? modelDue)
  }
  mutating func recordMETAR(_ batch: METAR.Batch?, at now: Double) {
    let previous = metarSchedule
    let incoming = batch?.observations.filter { $0.isUsable(at: now) } ?? []
    if !incoming.isEmpty {
      observations = incoming
    } else {
      observations = observations?.filter { $0.isUsable(at: now) }
      if observations?.isEmpty == false {
        METAR.log.info("Keeping unexpired cached observations")
      }
    }
    metarSchedule = METAR.Schedule.after(batch, previous: previous, at: now)
    if metarSchedule?.quickRetryAt != nil {
      METAR.log.info("Scheduling a foreground retry in five seconds")
    }
  }
  var zone: TimeZone { TimeZone(identifier: timezone) ?? .gmt }
  var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zone
    return c
  }
  func clock(_ t: Double, day: Bool = false, locale: Locale = .autoupdatingCurrent) -> String {
    let date = Date(timeIntervalSince1970: t)
    let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: zone)
    guard day else { return date.formatted(style) }
    let localDay = Date.FormatStyle(locale: locale, timeZone: zone).month(.twoDigits).day(
      .twoDigits)
    return date.formatted(localDay) + " · " + date.formatted(style)
  }
  func window(at now: Double) -> [Sample] {
    guard let start = hours.last(where: { $0.time <= now }), now - start.time < 3600 else {
      return []
    }
    let useCurrent = updated >= start.time && updated <= now + 60 && now - updated < 3600
    // At rollover the hourly model may temporarily stand in for current
    // conditions. Observation validity depends on age, not the clock hour.
    var first = METAR.corrected(useCurrent ? current : start, using: observations ?? [], at: now)
    first.time = now
    return [first] + hours.filter { $0.time > now }.prefix(23)
  }
  func temperatureRange(at now: Double) -> ClosedRange<Double>? {
    guard let day = calendar.dateInterval(of: .day, for: Date(timeIntervalSince1970: now))
    else { return nil }
    let start = day.start.timeIntervalSince1970
    let end = day.end.timeIntervalSince1970
    let today = hours.filter { $0.time >= start && $0.time < end }
    guard let first = today.first, first.time - start < 3600,
      let last = today.last, end - last.time <= 3600,
      zip(today, today.dropFirst()).allSatisfy({ $1.time - $0.time == 3600 })
    else { return nil }
    let values = today.map(\.temperature)
    return values.min()!...values.max()!
  }
  func frozen(_ now: Double) -> Bool {
    let date = Date(timeIntervalSince1970: now)
    let cal = calendar
    let today = hours.filter { cal.isDate(Date(timeIntervalSince1970: $0.time), inSameDayAs: date) }
    return today.filter { $0.temperature < 0 }.count * 2 > today.count
  }
}
struct Day {
  let data: Forecast, samples: [Sample], sky: Astronomy, frozen: Bool
  let daylight: [SkyEvent]
  var last: Double { Double(samples.count - 1) }
  func showsMETAR(at position: Double) -> Bool {
    position == 0 && data.hasUsableMETAR(at: samples[0].time)
  }
  var nextObservationExpiry: Double? {
    data.observations?.map(\.expires).filter { $0 > samples[0].time }.min()
  }
  init?(_ data: Forecast, at time: Double) {
    let slots = data.window(at: time)
    guard !slots.isEmpty else { return nil }
    self.init(data, samples: slots)
  }
  init(_ data: Forecast, samples slots: [Sample], frozen: Bool? = nil) {
    let time = slots[0].time
    let end = slots[slots.count - 1]
    self.data = data
    samples = slots
    self.frozen = frozen ?? data.frozen(time)
    let sky = Astronomy(
      start: time, end: end.time, latitude: data.place.latitude, longitude: data.place.longitude)
    self.sky = sky
    // The summary can show tomorrow's sun times beyond the last selectable forecast hour.
    let calendar = data.calendar
    let today = calendar.startOfDay(for: Date(timeIntervalSince1970: time))
    let limit = calendar.date(byAdding: .day, value: 2, to: today)?.timeIntervalSince1970 ?? end.time
    daylight = [SkyEvent.EventKind.rise, .set]
      .compactMap { sky.next($0, from: time) }
      .filter { $0.time < limit }
      .sorted { $0.time < $1.time }
  }
  func position(_ t: Double) -> Double {
    guard samples.count > 1 else { return 0 }
    let x =
      t <= samples[1].time
      ? (t - samples[0].time) / (samples[1].time - samples[0].time)
      : 1 + (t - samples[1].time) / 3600
    return max(0, min(last, x))
  }
  var eventDays: [(date: Date, events: [SkyEvent])] {
    let calendar = data.calendar
    let groups = Dictionary(grouping: sky.events) {
      calendar.startOfDay(for: Date(timeIntervalSince1970: $0.time))
    }
    return groups.map { (date: $0.key, events: $0.value) }.sorted { $0.date < $1.date }
  }
  func frame(at x: Double) -> Frame {
    let value = min(last, max(0, x))
    let i = Int(value)
    let p = value - Double(i)
    let a = samples[i]
    let b = samples[min(i + 1, samples.count - 1)]
    var weather = Blend()
    let u = ease(0, 1, p)
    a.blend(1 - u, into: &weather)
    b.blend(u, into: &weather)
    let time = mix(a.time, b.time, p)
    let date = Date(timeIntervalSince1970: time)
    let offset = data.zone.secondsFromGMT(for: date)
    let calendar = data.calendar
    let month = calendar.component(.month, from: date)
    let hour = wrap((time + Double(offset)) / 3600, 24)
    // The local night spans midnight. The scene's night flag supplies dusk and dawn.
    let walpurgis = hour >= 12
      ? month == 4 && calendar.component(.day, from: date) == 30
      : month == 5 && calendar.component(.day, from: date) == 1
    return Frame(
      moment: sky.at(time), phase: sky.phase, weather: weather, frozen: frozen,
      temperature: mix(a.temperature, b.temperature, p),
      localHour: hour,
      wind: mix(a.wind, b.wind, p), towardViewer: mix(a.towardViewer, b.towardViewer, p),
      lakeTime: LakeTime(
        place: data.place, instant: time, offset: offset,
        liveUntil: value == 0 && data.place != .debug ? samples.last?.time : nil,
        month: month, walpurgis: walpurgis),
      incomingWeather: b.time > time && (b.wet || b.speed >= 7),
      recentRain: (a.wet && a.kind != .snow) ||
        (i > 0 && p < 0.5 && samples[i-1].wet && samples[i-1].kind != .snow))
  }
}

enum WeatherAPI {
  private struct HTTPFailure: Error {
    let status: Int
  }
  private static func get(_ url: String, _ params: [String: String], timeout: Double = 12)
    async throws -> Data
  {
    #if DEBUG && targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("--test-offline") {
        throw URLError(.notConnectedToInternet)
      }
    #endif
    var parts = URLComponents(string: url)!
    parts.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
    var request = URLRequest(
      url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.setValue("PixelWeather (iOS)", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if http.statusCode == 204 { return Data() }
    guard http.statusCode == 200 else { throw HTTPFailure(status: http.statusCode) }
    return data
  }
  private struct City: Decodable {
    let id: Int, name: String, latitude, longitude: Double, admin1, country: String?
    var place: Place {
      let region = [admin1, country].compactMap { $0 }.filter { $0 != name }.joined(separator: ", ")
      return Place(
        name: name, latitude: latitude, longitude: longitude,
        language: DisplayPreferences.appLanguage, geonameID: id, region: region)
    }
  }
  static func search(_ query: String) async throws -> [Place] {
    struct Results: Decodable { let results: [City]? }
    let data = try await get(
      "https://geocoding-api.open-meteo.com/v1/search",
      ["name": query, "language": DisplayPreferences.cityLanguage, "count": "8"])
    let cities = try JSONDecoder().decode(Results.self, from: data).results ?? []
    var ids = Set<String>()
    return cities.map(\.place).filter { ids.insert($0.id).inserted }
  }
  static func localizedCity(_ saved: Place) async throws -> Place? {
    guard let id = saved.geonameID else {
      // Version 1.0 stored only the localized name and coordinates.
      return try await search(saved.name).first { $0.id == saved.id }
    }
    let data = try await get(
      "https://geocoding-api.open-meteo.com/v1/get",
      ["id": String(id), "language": DisplayPreferences.cityLanguage])
    let city = try JSONDecoder().decode(City.self, from: data)
    guard city.id == id else { return nil }
    return Place(
      name: city.name, latitude: saved.latitude, longitude: saved.longitude,
      language: DisplayPreferences.appLanguage, geonameID: id, region: city.place.region)
  }
  // Keep the same check time when a card and the dashboard share a response.
  private actor ReportRequests {
    struct Response {
      let start, received: Double
      let bytes: Data
    }
    private var running: [String: (start: Double, task: Task<Response?, Never>)] = [:]
    private var recent: [String: Response] = [:]

    func fetch(_ bounds: String, schedule: METAR.Schedule?) async -> Response? {
      let start = Date.now.timeIntervalSince1970
      recent = recent.filter { (0...METAR.Schedule.mergeWindow).contains(start - $0.value.start) }
      if let schedule, let cached = recent[bounds],
        schedule.canReuseRequest(started: cached.start, at: start)
      { return cached }
      if let request = running[bounds],
        schedule?.canReuseRequest(started: request.start, at: start) ?? true
      { return await request.task.value }
      let request = Task<Response?, Never> {
        do {
          let bytes = try await WeatherAPI.get(
            "https://aviationweather.gov/api/data/metar",
            ["format": "json", "bbox": bounds, "hours": "4"], timeout: 8)
          return Response(start: start, received: Date.now.timeIntervalSince1970, bytes: bytes)
        } catch let error as HTTPFailure {
          METAR.log.error("HTTP status \(error.status)")
        } catch let error as URLError where error.code == .timedOut {
          METAR.log.error("Request timed out (8 seconds)")
        } catch {
          METAR.log.error("Transport error code \((error as NSError).code)")
        }
        return nil
      }
      running[bounds] = (start, request)
      let response = await request.value
      // A release may have started a newer request for the same area.
      if running[bounds]?.start == start {
        running[bounds] = nil
        recent[bounds] = response
      }
      return response
    }
  }
  private static let reports = ReportRequests()

  private static func requestMETAR(for place: Place, schedule: METAR.Schedule?) async -> METAR.Batch? {
    guard let response = await reports.fetch(METAR.bounds(for: place), schedule: schedule)
    else { return nil }
    let bytes = response.bytes
    do {
      return try METAR.decode(
        bytes.isEmpty ? Data("[]".utf8) : bytes, near: place, now: response.received)
    } catch {
      METAR.log.error("Could not decode regional response")
      return nil
    }
  }

  static func refreshMETAR(_ forecast: Forecast) async -> Forecast {
    let hasReports = forecast.hasUsableMETAR(at: Date.now.timeIntervalSince1970)
    let batch = await requestMETAR(
      for: forecast.place, schedule: hasReports ? forecast.metarSchedule : nil)
    var result = forecast
    result.recordMETAR(batch, at: Date.now.timeIntervalSince1970)
    return result
  }

  static func load(
    _ place: Place, previous: Forecast? = nil, forceMETAR: Bool = false, client: METAR.Client = .app,
    onOpen: Bool = false
  )
    async throws -> Forecast
  {
    let prior = previous.flatMap { old -> Forecast? in
      guard old.place.automatic == place.automatic,
        old.place.id == place.id || (place.automatic && old.place.distance(to: place) < 500)
      else { return nil }
      return old
    }
    let now = Date.now.timeIntervalSince1970
    let due = forceMETAR || (prior?.metarDue(at: now, for: client, onOpen: onOpen) ?? true)
    if !due { METAR.log.debug("Using stored observations until the next check") }
    let schedule = !forceMETAR && prior?.hasUsableMETAR(at: now) == true ? prior?.metarSchedule : nil
    async let reports = due ? requestMETAR(for: place, schedule: schedule) : nil
    let fields =
      "temperature_2m,weather_code,wind_speed_10m,wind_direction_10m,precipitation,cloud_cover"
    let params = [
      "latitude": String(place.latitude), "longitude": String(place.longitude),
      "current": fields + ",cloud_cover_low,cloud_cover_mid,cloud_cover_high,visibility",
      "hourly": fields, "timezone": "auto", "forecast_days": "3", "timeformat": "unixtime",
      "wind_speed_unit": "ms",
    ]
    let data = try await get("https://api.open-meteo.com/v1/forecast", params)
    let batch = await reports
    var forecast = try decode(data, place: place, now: Date.now.timeIntervalSince1970)
    forecast.observations = prior?.observations
    forecast.metarSchedule = prior?.metarSchedule
    if due { forecast.recordMETAR(batch, at: forecast.fetched) }
    try Task.checkCancellation()
    return forecast
  }
  static func decode(_ data: Data, place: Place, now: Double) throws -> Forecast {
    struct Values<T: Decodable>: Decodable {
      let time, temperature_2m, weather_code, wind_speed_10m, wind_direction_10m, precipitation,
        cloud_cover: T
      let interval: Double?
      let cloud_cover_low, cloud_cover_mid, cloud_cover_high, visibility: Double?
    }
    struct Reply: Decodable {
      let timezone: String, current: Values<Double>, hourly: Values<[Double]>
    }
    let response = try JSONDecoder().decode(Reply.self, from: data)
    let c = response.current
    let h = response.hourly
    let invalid = URLError(.cannotParseResponse)
    guard abs(c.time - now) < 3600, abs(c.temperature_2m) < 150, (0...99).contains(c.weather_code),
      h.temperature_2m.allSatisfy({ abs($0) < 150 }),
      h.weather_code.allSatisfy({ (0...99).contains($0) }),
      TimeZone(identifier: response.timezone) != nil,
      [
        h.temperature_2m, h.weather_code, h.wind_speed_10m, h.wind_direction_10m, h.precipitation,
        h.cloud_cover,
      ].allSatisfy({ $0.count == h.time.count }),
      zip(h.time, h.time.dropFirst()).allSatisfy({ $1 - $0 == 3600 })
    else { throw invalid }
    var current = Sample(
      time: c.time, temperature: c.temperature_2m, code: Int(c.weather_code),
      speed: c.wind_speed_10m, direction: c.wind_direction_10m, precipitation: c.precipitation,
      cloud: c.cloud_cover, interval: c.interval ?? 900)
    if let meters = c.visibility, meters >= 0 { current.visibility = meters }
    if let low = c.cloud_cover_low, let mid = c.cloud_cover_mid, let high = c.cloud_cover_high,
      [low, mid, high].allSatisfy({ (0...100).contains($0) })
    {
      current.layers = .init(low: low, mid: mid, high: high)
    }
    let hours = h.time.indices.map { i in
      Sample(
        time: h.time[i], temperature: h.temperature_2m[i], code: Int(h.weather_code[i]),
        speed: h.wind_speed_10m[i], direction: h.wind_direction_10m[i],
        precipitation: h.precipitation[i], cloud: h.cloud_cover[i], interval: 3600)
    }
    let result = Forecast(
      place: place, timezone: response.timezone, updated: c.time, fetched: now, current: current,
      hours: hours)
    guard result.window(at: now).count == 24 else { throw invalid }
    return result
  }
}

extension Place {
  func distance(to other: Place) -> CLLocationDistance {
    CLLocation(latitude: latitude, longitude: longitude).distance(
      from: CLLocation(latitude: other.latitude, longitude: other.longitude))
  }
}
