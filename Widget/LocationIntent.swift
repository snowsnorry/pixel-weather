import AppIntents
import Foundation

struct ForecastLocationIntent: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Forecast location"

  @Parameter(title: "Location") var location: ForecastLocation

  init() { location = ForecastLocation(.current) }
}

struct ForecastLocation: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Location"
  static let defaultQuery = LocationQuery()

  let value: WidgetLocation
  var id: String { value.identifier }

  init(_ value: WidgetLocation) { self.value = value }

  var displayRepresentation: DisplayRepresentation {
    guard let city = value.city else {
      return DisplayRepresentation(title: "Current location")
    }
    return DisplayRepresentation(title: "\(city.name)", subtitle: "\(city.region)")
  }
}

struct LocationQuery: EntityStringQuery {
  func defaultResult() async -> ForecastLocation? { ForecastLocation(.current) }

  func entities(for identifiers: [String]) async throws -> [ForecastLocation] {
    identifiers.compactMap(WidgetLocation.init(identifier:)).map(ForecastLocation.init)
  }

  func suggestedEntities() async throws -> [ForecastLocation] {
    WidgetLocation.matches("", saved: WidgetForecast.savedCities, results: [])
      .map(ForecastLocation.init)
  }

  func entities(matching string: String) async throws -> [ForecastLocation] {
    let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
    let saved = WidgetForecast.savedCities
    var results = [Place]()
    if query.count >= 2 {
      results = (try? await WeatherAPI.search(query)) ?? []
      try Task.checkCancellation()
    }
    return WidgetLocation.matches(query, saved: saved, results: results).map(ForecastLocation.init)
  }
}
