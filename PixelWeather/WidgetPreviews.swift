#if DEBUG || CHECKS || WIDGET
  import SwiftUI

  enum WidgetExample {
    case day, night, sunset, winter, rain

    var forecast: Day {
      let city: Place
      let zone: String
      let date: String
      let temperatures: [Double]
      let codes: [Int]
      switch self {
      case .day:
        city = Place(name: "Tokyo", latitude: 35.68, longitude: 139.69)
        zone = "Asia/Tokyo"
        date = "2026-06-21T03:00:00Z"
        temperatures = [26, 27, 28, 27, 26, 24, 23]
        codes = [0, 0, 2, 3, 61, 61, 2]
      case .night:
        city = Place(name: "Kyoto", latitude: 35.01, longitude: 135.77)
        zone = "Asia/Tokyo"
        date = "2026-06-29T15:00:00Z"
        temperatures = [18, 17, 16, 16, 15, 16, 17]
        codes = [0, 0, 0, 2, 3, 61, 2]
      case .sunset:
        city = Place(name: "Lisbon", latitude: 38.72, longitude: -9.14)
        zone = "Europe/Lisbon"
        date = "2026-09-02T18:00:00Z"
        temperatures = [23, 22, 21, 19, 18, 17, 17]
        codes = [0, 2, 3, 61, 61, 3, 0]
      case .winter:
        city = Place(name: "Oslo", latitude: 59.91, longitude: 10.75)
        zone = "Europe/Oslo"
        date = "2026-12-24T11:00:00Z"
        temperatures = [-6, -5, -5, -7, -8, -9, -10]
        codes = [73, 73, 73, 3, 0, 0, 0]
      case .rain:
        city = Place(name: "London", latitude: 51.51, longitude: -0.13)
        zone = "Europe/London"
        date = "2026-05-04T08:00:00Z"
        temperatures = [12, 13, 14, 16, 17, 17, 18]
        codes = [61, 61, 3, 2, 0, 0, 0]
      }
      let start = ISO8601DateFormatter().date(from: date)!.timeIntervalSince1970
      let hours = (0..<24).map { hour in
        let i = min(hour, codes.count - 1)
        return Sample(
          time: start + Double(hour) * 3600, temperature: temperatures[i],
          code: codes[i], speed: 3.3, direction: 225, precipitation: codes[i] >= 51 ? 1 : 0,
          cloud: codes[i] == 2 ? 45 : codes[i] == 0 ? 0 : 100, interval: 3600)
      }
      let data = Forecast(
        place: city, timezone: zone, updated: start, fetched: start,
        current: hours[0], hours: hours)
      return Day(data, at: start)!
    }
  }

  #if !WIDGET
    struct WidgetPreview: View {
      let example: WidgetExample, size: WeatherWidget.Size
      var side: CGFloat = 158
      var selectedIndex = 0
      private var height: CGFloat {
        switch size {
        case .small, .medium: side
        case .large: side * 2 + 38
        case .extraLargePortrait: side * 3 + 76
        }
      }

      var body: some View {
        WeatherWidget(day: example.forecast, size: size, selectedIndex: selectedIndex)
          .frame(width: size == .small ? side : side * 2 + 22, height: height)
          .clipShape(.rect(cornerRadius: 23, style: .continuous))
      }
    }

    #if DEBUG
      #Preview("Small", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .day, size: .small)
      }
      #Preview("Medium", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .rain, size: .medium)
      }
      #Preview("Medium · Selected hour", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .sunset, size: .medium, selectedIndex: 3)
      }
      #Preview("Large", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .sunset, size: .large)
      }
      #Preview("Large · Selected hour", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .sunset, size: .large, selectedIndex: 3)
      }
      #Preview("Extra Large Portrait", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .sunset, size: .extraLargePortrait)
      }
      #Preview("Extra Large Portrait · Selected hour", traits: .sizeThatFitsLayout) {
        WidgetPreview(example: .sunset, size: .extraLargePortrait, selectedIndex: 3)
      }
    #endif
  #endif
#endif
