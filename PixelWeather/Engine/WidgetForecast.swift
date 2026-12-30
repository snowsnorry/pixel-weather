import Foundation
import Security

// The app's latest forecast can seed a matching widget, but never selects its location.
struct WidgetForecast: Codable {
  static let kind = "PixelWeather.Forecast"
  static let refreshInterval: TimeInterval = 1800
  let place: Place?
  let forecast: Forecast?

  init(place: Place?, forecast: Forecast?) {
    self.place = place
    self.forecast = forecast?.place == place ? forecast : nil
  }

  // Both targets have the same first (default) keychain access group.
  // Keep the handoff compact and local to this device. Background refresh
  // can read it after the first unlock, even when the phone locks again.
  private static func item(_ account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: kind,
      kSecAttrAccount as String: account,
      kSecAttrSynchronizable as String: false,
    ]
  }

  static var shared: Self? { read("selectedForecast") }
  static var savedCities: [Place] { read("savedCities") ?? [] }

  func publish() throws { try Self.write(self, account: "selectedForecast") }
  static func publishCities(_ cities: [Place]) throws {
    try write(cities, account: "savedCities")
  }

  private static func read<T: Decodable>(_ account: String) -> T? {
    var query = item(account)
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
      let bytes = value as? NSData,
      let decoded = try? bytes.decompressed(using: .lzfse)
    else { return nil }
    return try? JSONDecoder().decode(T.self, from: decoded as Data)
  }

  private static func write<T: Encodable>(_ value: T, account: String) throws {
    let item = item(account)
    let encoded = try JSONEncoder().encode(value) as NSData
    let values: [String: Any] = [
      kSecValueData as String: try encoded.compressed(using: .lzfse),
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    var status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
    if status == errSecItemNotFound {
      let attributes = item.merging(values) { _, new in new }
      status = SecItemAdd(attributes as CFDictionary, nil)
    }
    guard status == errSecSuccess else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
    }
  }

  static func read(from file: URL) throws -> Self {
    try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
  }

  func write(to file: URL) throws {
    #if CHECKS && os(macOS)
      // The command-line test host can't set iOS file protection on its temporary files.
      let options: Data.WritingOptions = .atomic
    #else
      let options: Data.WritingOptions = [.atomic, .completeFileProtection]
    #endif
    try JSONEncoder().encode(self).write(to: file, options: options)
  }

  // Only reuse data for this configuration. A device fix may drift slightly
  // between refreshes, but a move to a new city invalidates the old forecast.
  static func matching(
    _ location: WidgetLocation, fix: Place? = nil, shared: Forecast?, cached: Forecast?
  ) -> Forecast? {
    let candidates = [shared, cached].compactMap { $0 }.filter { data in
      if let city = location.city {
        return !data.place.automatic && data.place.id == city.id
      }
      return data.place.automatic && (fix.map { data.place.distance(to: $0) <= 5000 } ?? true)
    }
    return newest(candidates)
  }

  // The app may have the newer model while the widget has the newer airport reports.
  private static func newest(_ candidates: [Forecast]) -> Forecast? {
    guard var model = candidates.max(by: { $0.fetched < $1.fetched }) else { return nil }
    for other in candidates where other.place.id == model.place.id {
      if (other.metarSchedule?.checked ?? 0) > (model.metarSchedule?.checked ?? 0) {
        model.metarSchedule = other.metarSchedule
        model.observations = other.observations
      }
    }
    return model
  }

  func latest(in cache: URL) -> Forecast? {
    guard let cached = try? Self.read(from: cache).forecast, cached.place == place
    else { return forecast }
    return Self.newest([forecast, cached].compactMap { $0 })
  }

  func refreshed(
    at now: Double, cache: URL,
    updateMETAR: (Forecast) async -> Forecast = WeatherAPI.refreshMETAR,
    load: (Place) async throws -> Forecast
  ) async
    -> Forecast?
  {
    guard let place else { return nil }
    let previous = latest(in: cache)
    if let previous, now >= previous.fetched, now - previous.fetched < Self.refreshInterval,
      !previous.window(at: now).isEmpty
    {
      guard previous.metarSchedule != nil, previous.metarDue(at: now, for: .widget) else { return previous }
      let updated = await updateMETAR(previous)
      try? Self(place: place, forecast: updated).write(to: cache)
      return updated
    }
    guard let data = try? await load(place), data.place == place else { return previous }
    try? Self(place: place, forecast: data).write(to: cache)
    return data
  }

  static func nextReload(for data: Forecast?, at now: Double) -> Double {
    guard let data else { return now + refreshInterval }
    let deadline = data.fetched + refreshInterval
    let modelDue = deadline > now ? deadline : now + 900
    let next = data.nextRefresh(modelDue: modelDue, at: now, for: .widget)
    // WidgetKit can defer a reload. Avoid spinning if a fetch failed or a tap reused the cache.
    return next > now ? next : now + 120
  }

  // Precompute hourly changes so a delayed system reload can still advance the forecast.
  static func entries(for data: Forecast?, at now: Double) -> [(time: Double, day: Day?)] {
    guard let data, let day = Day(data, at: now), let last = data.hours.last else {
      return [(now, nil)]
    }
    var entries: [(time: Double, day: Day?)] = [(now, day)]
    // Observations can outlast the first hour boundary. Include their expiry
    // even if WidgetKit defers the next reload, merging coincident entries.
    var times = Set(day.samples.dropFirst().prefix(6).map(\.time))
    for report in data.observations ?? [] where report.time <= now && now < report.expires {
      if report.expires < last.time + 3600 { times.insert(report.expires) }
    }
    for time in times.sorted() {
      entries.append((time, Day(data, at: time)))
    }
    if times.contains(last.time) || last.time <= now {
      entries.append((last.time + 3600, nil))
    }
    return entries
  }
}

// Use the actual instant rather than a column number. Local clock labels can
// repeat during a daylight-saving change. A refresh after a tap resets it.
// A refresh before the tap can still be waiting for its Home Screen redraw.
struct WidgetHour: Codable {
  let time: Double, tapped: Double
  var previousTime: Double?

  func isRecent(for data: Forecast?, at now: Double) -> Bool {
    guard let data else { return false }
    return tapped >= data.fetched && (0..<60).contains(now - tapped)
  }

  func index(in day: Day, limit: Int = 6) -> Int {
    let now = day.samples[0].time
    guard day.data.fetched <= tapped, now >= tapped,
      now - tapped < WidgetForecast.refreshInterval,
      !day.data.hours.contains(where: { $0.time > tapped && $0.time <= now })
    else { return 0 }
    return day.samples.dropFirst().prefix(limit).firstIndex { $0.time == time } ?? 0
  }
}
