import Foundation

/// A city must remain resolvable offline even after its card is removed.
/// Automatic links and identifiers carry the mode, never the device's coordinates.
struct WidgetLocation: Equatable {
  let city: Place?

  static let current = WidgetLocation(city: nil)

  init(city: Place?) {
    self.city = city?.automatic == true ? nil : city
  }

  var key: String { city?.id ?? "current" }
  var cache: URL { URL.cachesDirectory.appending(path: "Forecast-\(key).json") }

  var identifier: String {
    guard let city else { return "current" }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    // Place has only strings, integers, booleans and finite coordinates.
    return "v1." + (try! encoder.encode(city)).base64EncodedString()
  }

  init?(identifier: String) {
    if identifier == "current" {
      self = .current
      return
    }
    guard identifier.hasPrefix("v1."), identifier.utf8.count <= 4096,
      let data = Data(base64Encoded: String(identifier.dropFirst(3))),
      let place = try? JSONDecoder().decode(Place.self, from: data),
      !place.automatic, place != .debug,
      (-90...90).contains(place.latitude), (-180...180).contains(place.longitude),
      !place.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      place.name.rangeOfCharacter(from: .controlCharacters) == nil
    else { return nil }
    city = place
  }

  var url: URL {
    var parts = URLComponents()
    parts.scheme = "pixelweather"
    parts.host = "forecast"
    parts.queryItems = [URLQueryItem(name: "location", value: identifier)]
    return parts.url!
  }

  init?(url: URL) {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
      parts.scheme == "pixelweather", parts.host == "forecast", parts.path.isEmpty,
      parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
      let items = parts.queryItems, items.count == 1, items[0].name == "location",
      let identifier = items[0].value
    else { return nil }
    self.init(identifier: identifier)
  }

  static func matches(_ text: String, saved: [Place], results: [Place]) -> [WidgetLocation] {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let local = saved.filter {
      query.isEmpty || $0.name.localizedStandardContains(query)
        || $0.region.localizedStandardContains(query)
    }
    var seen = Set<String>()
    var choices = (local + results).filter { seen.insert($0.id).inserted }.map { Self(city: $0) }
    if query.isEmpty || String(localized: "Current location").localizedStandardContains(query) {
      choices.insert(.current, at: 0)
    }
    return choices
  }
}
