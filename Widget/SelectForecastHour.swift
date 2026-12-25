import AppIntents
import Foundation

// Only the widget extension runs this intent. The system requests a new
// timeline after perform() completes, so a tap needs no network round trip.
struct SelectForecastHour: AppIntent {
  static let title: LocalizedStringResource = "Forecast time"
  static let isDiscoverable = false

  @Parameter(title: "Forecast time") var time: Double
  @Parameter(title: "Previous time") var previousTime: Double?

  init() {}

  init(time: Double, previousTime: Double?) {
    self.time = time
    self.previousTime = previousTime
  }

  private static let key = "largeWidgetHour"

  static var selection: WidgetHour? {
    guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(WidgetHour.self, from: data)
  }

  func perform() async throws -> some IntentResult {
    let choice = WidgetHour(
      time: time, tapped: Date.now.timeIntervalSince1970, previousTime: previousTime)
    UserDefaults.standard.set(try JSONEncoder().encode(choice), forKey: Self.key)
    return .result()
  }
}
