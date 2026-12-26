import AppIntents
import Foundation

// Only the widget extension runs this intent. The system requests a new
// timeline after perform() completes, so a tap needs no network round trip.
struct SelectForecastHour: AppIntent {
  static let title: LocalizedStringResource = "Forecast time"
  static let isDiscoverable = false

  @Parameter(title: "Forecast time") var time: Double
  @Parameter(title: "Previous time") var previousTime: Double?
  @Parameter(title: "Medium widget") var medium: Bool?
  @Parameter(title: "Location") var locationKey: String

  init() {}

  init(time: Double, previousTime: Double?, medium: Bool, locationKey: String) {
    self.time = time
    self.previousTime = previousTime
    self.medium = medium
    self.locationKey = locationKey
  }

  private static func key(medium: Bool, location: String) -> String {
    (medium ? "mediumWidgetHour." : "largeWidgetHour.") + location
  }

  static func selection(for size: WeatherWidget.Size, location: WidgetLocation) -> WidgetHour? {
    guard size != .small,
      let data = UserDefaults.standard.data(
        forKey: key(medium: size == .medium, location: location.key))
    else { return nil }
    return try? JSONDecoder().decode(WidgetHour.self, from: data)
  }

  func perform() async throws -> some IntentResult {
    let choice = WidgetHour(
      time: time, tapped: Date.now.timeIntervalSince1970, previousTime: previousTime)
    UserDefaults.standard.set(
      try JSONEncoder().encode(choice),
      forKey: Self.key(medium: medium == true, location: locationKey))
    return .result()
  }
}
