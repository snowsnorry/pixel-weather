import CoreLocation
import Foundation

/// The list owns these previews. Only WeatherStore.select can promote one to the dashboard.
@MainActor @Observable final class CityCard: Identifiable {
  let id: String
  private(set) var place: Place?
  private(set) var forecast: Forecast?
  private(set) var failed = false
  private(set) var needsAccess = false
  private var removed = false
  private var file: URL { URL.cachesDirectory.appending(path: "City-\(id).json") }

  init(_ place: Place?) {
    self.place = place
    id = place?.id ?? "current"
  }

  func remove() {
    removed = true
    try? FileManager.default.removeItem(at: file)
  }

  private func cache(_ data: Forecast) {
    forecast = data
    try? JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
  }

  func refresh(using store: WeatherStore) async {
    guard !removed else { return }
    let automatic = place == nil
    needsAccess = automatic && !store.canLocate
    if needsAccess {
      forecast = nil
      return
    }

    let now = Date.now.timeIntervalSince1970
    if forecast == nil, let bytes = try? Data(contentsOf: file),
      let cached = try? JSONDecoder().decode(Forecast.self, from: bytes),
      cached.place.automatic == automatic, automatic || cached.place.id == id
    {
      forecast = cached
    }
    if let primary = store.day?.data, primary.place.automatic == automatic,
      automatic || primary.place.id == id, primary.fetched > (forecast?.fetched ?? 0)
    {
      cache(primary)
    }
    failed = false
    do {
      let target: Place
      if let place {
        if place.language != DisplayPreferences.appLanguage,
          let translated = try? await WeatherAPI.localizedCity(place)
        {
          try Task.checkCancellation()
          guard !removed else { return }
          self.place = translated
          store.saveCities()
          target = translated
        } else {
          target = place
        }
      } else {
        target = try await store.currentPlace()
        try Task.checkCancellation()
        if let old = forecast?.place, old.distance(to: target) > 5000 { forecast = nil }
      }
      try Task.checkCancellation()
      if let forecast, now - forecast.fetched < 900, !forecast.window(at: now).isEmpty,
        forecast.place.language == DisplayPreferences.appLanguage
      {
        return
      }
      let data = try await WeatherAPI.load(target)
      guard !removed, !Task.isCancelled else { return }
      cache(data)
    } catch {
      guard !Task.isCancelled else { return }
      failed = true
    }
  }
}

extension Place {
  func distance(to other: Place) -> CLLocationDistance {
    CLLocation(latitude: latitude, longitude: longitude).distance(
      from: CLLocation(latitude: other.latitude, longitude: other.longitude))
  }
}
