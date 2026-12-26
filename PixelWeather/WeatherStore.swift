import CoreLocation
import MapKit
import Network
import SwiftUI
import WidgetKit

enum Panel: String, Identifiable {
  case places, events
  var id: String { rawValue }
}

@MainActor @Observable final class WeatherStore {
  private(set) var day: Day?
  var panel: Panel?
  private(set) var loading = false
  private(set) var notice: String?
  private(set) var cached = false
  private var active = false
  private(set) var connected = true
  let current = CityCard(nil)
  private(set) var saved = [CityCard]()
  private var locationRequest: Task<Place, Error>?
  var canLocate: Bool { locator.authorized }
  var mayAskForLocation: Bool { locator.undetermined }
  private let monitor = NWPathMonitor()
  private let locator = Locator()
  private var task: Task<Void, Never>?
  private var chosen: Place?
  private var nextUpdate = 0.0
  private var nextHour = 0.0
  private var autoRequested = false
  private let file = URL.applicationSupportDirectory.appending(path: "Forecast.json")
  init() {
    #if DEBUG && targetEnvironment(simulator)
      let isolated = ProcessInfo.processInfo.environment["UITEST_RESET"] == "1"
    #else
      let isolated = false
    #endif
    if !isolated, let bytes = UserDefaults.standard.data(forKey: "Town") {
      chosen = try? JSONDecoder().decode(Place.self, from: bytes)
    }
    if !isolated, let data = UserDefaults.standard.data(forKey: "SavedCities"),
      let places = try? JSONDecoder().decode([Place].self, from: data)
    {
      saved = places.map { CityCard($0) }
    }
    var previous: Forecast?
    if !isolated, let bytes = try? Data(contentsOf: file),
      let saved = try? JSONDecoder().decode(Forecast.self, from: bytes),
      matches(saved.place)
    {
      previous = saved
      day = Day(saved, at: Date.now.timeIntervalSince1970)
      cached = true
      nextHour = day?.samples.dropFirst().first?.time ?? (saved.hours.last?.time ?? 0) + 3600
    }
    publish(place: chosen ?? previous?.place, data: previous)
    monitor.pathUpdateHandler = { [weak self] path in
      let online = path.status == .satisfied
      Task { @MainActor in
        guard let self else { return }
        let restored = online && !self.connected
        self.connected = online
        if !online { self.cached = true }
        if restored && self.active { self.refresh() }
      }
    }
    monitor.start(queue: DispatchQueue(label: "Weather.network"))
  }
  deinit { monitor.cancel() }
  private func matches(_ p: Place) -> Bool {
    chosen.map { !p.automatic && $0.id == p.id } ?? p.automatic
  }
  private func publish(place: Place?, data: Forecast?) {
    let update = WidgetForecast(place: place, forecast: data)
    if let old = WidgetForecast.shared,
      old.place == place, old.forecast?.fetched == update.forecast?.fetched
    {
      return
    }
    do {
      try update.publish()
      WidgetCenter.shared.reloadTimelines(ofKind: WidgetForecast.kind)
    } catch { notice = String(localized: "Couldn’t save forecast") }
  }
  func saveCities() {
    UserDefaults.standard.set(
      try? JSONEncoder().encode(saved.compactMap(\.place)), forKey: "SavedCities")
  }
  func add(_ place: Place) {
    guard !saved.contains(where: { $0.id == place.id }) else { return }
    saved.append(CityCard(place))
    saveCities()
  }
  func delete(_ card: CityCard) {
    saved.removeAll { $0 === card }
    card.remove()
    saveCities()
  }
  func move(_ indices: IndexSet, to offset: Int) {
    saved.move(fromOffsets: indices, toOffset: offset)
    saveCities()
  }
  func select(_ place: Place?, preview: Forecast? = nil) {
    panel = nil
    chosen = place
    UserDefaults.standard.set(try? place.map { try JSONEncoder().encode($0) }, forKey: "Town")
    if let old = day?.data.place, !matches(old) { day = nil }
    let candidate = preview ?? saved.first(where: { $0.id == place?.id })?.forecast
    if let candidate, matches(candidate.place), candidate.fetched > (day?.data.fetched ?? 0),
      let restored = Day(candidate, at: Date.now.timeIntervalSince1970)
    {
      day = restored
      cached = true
      nextHour = restored.samples.dropFirst().first?.time ?? candidate.fetched + 3600
      persist(candidate)
    }
    publish(place: day?.data.place ?? place, data: day?.data)
    refresh()
  }
  func setActive(_ value: Bool) {
    active = value
    if value {
      if cached && !loading { nextUpdate = 0 }
      tick()
    }
  }
  func tick() {
    guard active else { return }
    let now = Date.now.timeIntervalSince1970
    if now >= nextHour, let data = day?.data {
      day = Day(data, at: now)
      cached = true
      nextHour = day?.samples.dropFirst().first?.time ?? (data.hours.last?.time ?? now) + 3600
    }
    if !loading && now >= nextUpdate && (connected || day == nil) { refresh() }
  }
  func refresh() {
    task?.cancel()
    loading = true
    notice = nil
    task = Task {
      guard !Task.isCancelled else { return }
      defer { if !Task.isCancelled { loading = false } }
      var locating = false
      var requestedPlace: Place?
      do {
        let place: Place
        if var selected = chosen {
          if selected.language != DisplayPreferences.appLanguage {
            let translated = try? await WeatherAPI.localizedCity(selected)
            try Task.checkCancellation()
            if let translated {
              selected = translated
              chosen = translated
              UserDefaults.standard.set(try? JSONEncoder().encode(translated), forKey: "Town")
            }
          }
          place = selected
        } else {
          locating = true
          place = try await currentPlace()
          try Task.checkCancellation()
          locating = false
        }
        if let saved = day?.data.place, saved.automatic && place.automatic,
          saved.distance(to: place) > 5000
        {
          day = nil
        }
        requestedPlace = place
        let data = try await WeatherAPI.load(place)
        try Task.checkCancellation()
        day = Day(data, at: data.fetched)
        cached = false
        publish(place: place, data: data)
        nextHour = day?.samples.dropFirst().first?.time ?? data.fetched + 3600
        nextUpdate = min(data.fetched + 900, nextHour)
        persist(data)
      } catch {
        guard !Task.isCancelled else { return }
        cached = true
        if locating {
          notice = String(localized: "Location unavailable")
          if day == nil && !autoRequested { panel = .places }
          autoRequested = true
        } else {
          // Keep the new coordinates available for an independent widget retry.
          if day == nil, let requestedPlace { publish(place: requestedPlace, data: nil) }
          notice =
            day == nil
            ? String(localized: "Forecast unavailable") : String(localized: "Couldn’t update")
        }
        nextUpdate = Date.now.timeIntervalSince1970 + 120
      }
    }
  }
  private func persist(_ data: Forecast) {
    do {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
    } catch { notice = String(localized: "Couldn’t save forecast") }
  }

  // The dashboard and the current-location row can need the same one-shot fix.
  func currentPlace() async throws -> Place {
    if let locationRequest { return try await locationRequest.value }
    let request = Task { [locator] in
      let fix = try await locator.locate()
      let point = fix.coordinate
      let city = await Self.city(fix)
      return Place(
        name: city ?? String(localized: "My location"),
        latitude: (point.latitude * 1000).rounded() / 1000,
        longitude: (point.longitude * 1000).rounded() / 1000,
        language: DisplayPreferences.appLanguage, automatic: true)
    }
    locationRequest = request
    defer { locationRequest = nil }
    return try await request.value
  }
  private static func city(_ fix: CLLocation) async -> String? {
    if #available(iOS 26, *) {
      let request = MKReverseGeocodingRequest(location: fix)
      request?.preferredLocale = DisplayPreferences.cityLocale
      let results = try? await request?.mapItems
      return results?.first?.addressRepresentations?.cityName
    }
    return try? await CLGeocoder().reverseGeocodeLocation(
      fix, preferredLocale: DisplayPreferences.cityLocale
    ).first?.locality
  }
}

@MainActor private final class Locator: NSObject, @preconcurrency CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var pending: CheckedContinuation<CLLocation, Error>?
  private var timeout: Task<Void, Never>?
  override init() {
    super.init()
    manager.desiredAccuracy = kCLLocationAccuracyKilometer
    manager.delegate = self
  }
  func locate() async throws -> CLLocation {
    try await withCheckedThrowingContinuation { continuation in
      pending = continuation
      if manager.authorizationStatus == .notDetermined {
        manager.requestWhenInUseAuthorization()
      } else {
        request()
      }
    }
  }
  var authorized: Bool {
    manager.authorizationStatus == .authorizedAlways
      || manager.authorizationStatus == .authorizedWhenInUse
  }
  var undetermined: Bool { manager.authorizationStatus == .notDetermined }
  private func request() {
    guard pending != nil else { return }
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse:
      timeout?.cancel()
      manager.requestLocation()
      timeout = Task {
        do {
          try await Task.sleep(for: .seconds(12))
          finish(.failure(CLError(.locationUnknown)))
        } catch {}
      }
    case .notDetermined: break
    default: finish(.failure(CLError(.denied)))
    }
  }
  private func finish(_ result: Result<CLLocation, Error>) {
    timeout?.cancel()
    timeout = nil
    let c = pending
    pending = nil
    c?.resume(with: result)
  }
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { request() }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if let fix = locations.last {
      finish(.success(fix))
    } else {
      finish(.failure(CLError(.locationUnknown)))
    }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    finish(.failure(error))
  }
}
