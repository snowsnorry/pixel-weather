import AppIntents
import Foundation

// Only the widget extension runs this intent. The system requests a new
// timeline after perform() completes, so a tap needs no network round trip.
struct SelectForecastHour: AppIntent {
  static let title: LocalizedStringResource = "Forecast time"
  static let isDiscoverable = false

  @Parameter(title: "Forecast time") var time: Double
  @Parameter(title: "Previous time") var previousTime: Double?
  @Parameter(title: "Widget size") var widgetSize: String?
  // Buttons archived before portrait support only carry the medium flag.
  @Parameter(title: "Medium widget") var medium: Bool?
  @Parameter(title: "Location") var locationKey: String

  init() {}

  init(time: Double, previousTime: Double?, size: WeatherWidget.Size, locationKey: String) {
    self.time = time
    self.previousTime = previousTime
    self.widgetSize = size.rawValue
    self.locationKey = locationKey
  }

  static func selection(for size: WeatherWidget.Size, location: WidgetLocation) -> WidgetHour? {
    guard size != .small,
      let data = UserDefaults.standard.data(
        forKey: size.selectionKey(location: location.key))
    else { return nil }
    return try? JSONDecoder().decode(WidgetHour.self, from: data)
  }

  func perform() async throws -> some IntentResult {
    let size = widgetSize.flatMap(WeatherWidget.Size.init(rawValue:))
      ?? (medium == true ? .medium : .large)
    let choice = WidgetHour(
      time: time, tapped: Date.now.timeIntervalSince1970, previousTime: previousTime)
    UserDefaults.standard.set(
      try JSONEncoder().encode(choice),
      forKey: size.selectionKey(location: locationKey))
    return .result()
  }
}
