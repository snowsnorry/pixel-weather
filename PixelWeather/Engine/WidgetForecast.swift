import Foundation
import Security

// Only the app writes the selection. An in-flight widget request for an old
// city must never change it, even when the app is no longer running.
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
  private static var item: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: kind,
      kSecAttrAccount as String: "selectedForecast",
      kSecAttrSynchronizable as String: false,
    ]
  }

  static var shared: Self? {
    var query = item
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess,
      let bytes = value as? NSData,
      let decoded = try? bytes.decompressed(using: .lzfse)
    else { return nil }
    return try? JSONDecoder().decode(Self.self, from: decoded as Data)
  }

  func publish() throws {
    let encoded = try JSONEncoder().encode(self) as NSData
    let values: [String: Any] = [
      kSecValueData as String: try encoded.compressed(using: .lzfse),
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    var status = SecItemUpdate(Self.item as CFDictionary, values as CFDictionary)
    if status == errSecItemNotFound {
      let attributes = Self.item.merging(values) { _, new in new }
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

  func latest(in cache: URL) -> Forecast? {
    guard let cached = try? Self.read(from: cache).forecast, cached.place == place,
      cached.fetched > (forecast?.fetched ?? 0)
    else { return forecast }
    return cached
  }

  func refreshed(at now: Double, cache: URL, load: (Place) async throws -> Forecast) async
    -> Forecast?
  {
    guard let place else { return nil }
    let previous = latest(in: cache)
    if let previous, now >= previous.fetched, now - previous.fetched < Self.refreshInterval,
      !previous.window(at: now).isEmpty
    {
      return previous
    }
    guard let data = try? await load(place) else { return previous }
    try? Self(place: place, forecast: data).write(to: cache)
    return data
  }

  // Precompute hourly changes so a delayed system reload can still advance the forecast.
  static func entries(for data: Forecast?, at now: Double) -> [(time: Double, day: Day?)] {
    guard let data, let day = Day(data, at: now), let last = data.hours.last else {
      return [(now, nil)]
    }
    var entries: [(time: Double, day: Day?)] = [(now, day)]
    for hour in day.samples.dropFirst().prefix(6) {
      entries.append((hour.time, Day(data, at: hour.time)))
    }
    if entries.last?.time == last.time || last.time <= now {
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
