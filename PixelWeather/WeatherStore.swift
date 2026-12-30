import Network
import OSLog
import SwiftUI
import WidgetKit

enum Panel: String, Identifiable {
  case places, events
  var id: String { rawValue }
}

@MainActor @Observable final class WeatherStore {
  private(set) var day: Day?
  private(set) var scene = DebugScene()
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
    if !isolated, let bytes = UserDefaults.standard.data(forKey: "DebugScene"),
      let restored = try? JSONDecoder().decode(DebugScene.self, from: bytes)
    {
      scene = restored
    }
    if !isolated, let data = UserDefaults.standard.data(forKey: "SavedCities"),
      let places = try? JSONDecoder().decode([Place].self, from: data)
    {
      saved = places.map { CityCard($0) }
    }
    if !isolated { publishCities() }
    var previous: Forecast?
    if chosen == .debug {
      day = scene.makeDay()
    } else if !isolated, let bytes = try? Data(contentsOf: file),
      let saved = try? JSONDecoder().decode(Forecast.self, from: bytes),
      matches(saved.place)
    {
      previous = saved
      day = Day(saved, at: Date.now.timeIntervalSince1970)
      cached = true
      nextHour = day?.samples.dropFirst().first?.time ?? (saved.hours.last?.time ?? 0) + 3600
    }
    if let previous { publish(previous) }
    monitor.pathUpdateHandler = { [weak self] path in
      let online = path.status == .satisfied
      Task { @MainActor in
        guard let self else { return }
        let restored = online && !self.connected
        self.connected = online
        if !online && self.chosen != .debug { self.cached = true }
        if restored && self.active { self.refresh(checkMissingMETAR: true) }
      }
    }
    monitor.start(queue: DispatchQueue(label: "Weather.network"))
  }
  deinit { monitor.cancel() }
  private func matches(_ p: Place) -> Bool {
    chosen.map { !p.automatic && $0.id == p.id } ?? p.automatic
  }
  // Share weather data, never the selection. Opening a different city without
  // a forecast must not evict the last usable forecast or reload every widget.
  private func publish(_ data: Forecast) {
    if let old = WidgetForecast.shared?.forecast, old.place == data.place {
      if old.revision >= data.revision { return }
      // An unchanged check between releases need not wake every widget.
      if old.fetched == data.fetched, old.observations == data.observations,
        let prior = old.metarSchedule, let current = data.metarSchedule,
        current.checked < prior.next, prior.next <= current.next
      { return }
    }
    do {
      try WidgetForecast(place: data.place, forecast: data).publish()
      WidgetCenter.shared.reloadTimelines(ofKind: WidgetForecast.kind)
    } catch { notice = String(localized: "Couldn’t save forecast") }
  }
  private func publishCities() {
    let cities = saved.compactMap(\.place).filter { $0 != .debug }
    guard WidgetForecast.savedCities != cities else { return }
    do {
      try WidgetForecast.publishCities(cities)
    } catch { notice = String(localized: "Couldn’t save forecast") }
  }
  func saveCities() {
    publishCities()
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
  func updateScene(_ value: DebugScene) {
    guard chosen == .debug, scene != value else { return }
    // Scrubbing changes only the cursor. Keep the existing samples and sky.
    if value.date != scene.date || value.conditions != scene.conditions
      || value.terrain != scene.terrain
    {
      day = value.makeDay()
    }
    scene = value
    UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: "DebugScene")
  }
  func select(_ place: Place?, preview: Forecast? = nil) {
    panel = nil
    chosen = place
    UserDefaults.standard.set(try? place.map { try JSONEncoder().encode($0) }, forKey: "Town")
    if place == .debug {
      task?.cancel()
      loading = false
      cached = false
      notice = nil
      day = scene.makeDay()
      return
    }
    if let old = day?.data.place, !matches(old) { day = nil }
    let candidate = preview ?? saved.first(where: { $0.id == place?.id })?.forecast
    if let candidate, matches(candidate.place), candidate.revision > (day?.data.revision ?? 0),
      let restored = Day(candidate, at: Date.now.timeIntervalSince1970)
    {
      day = restored
      cached = true
      nextHour = restored.samples.dropFirst().first?.time ?? candidate.fetched + 3600
      persist(candidate)
    }
    if let day { publish(day.data) }
    refresh(checkMissingMETAR: true)
  }
  func setActive(_ value: Bool) {
    active = value
    if value {
      if cached && !loading { nextUpdate = 0 }
      tick(checkMissingMETAR: true)
    }
  }
  func tick(checkMissingMETAR: Bool = false) {
    guard active, chosen != .debug else { return }
    let now = Date.now.timeIntervalSince1970
    if now >= nextHour, let data = day?.data {
      day = Day(data, at: now)
      cached = true
      nextHour = day?.samples.dropFirst().first?.time ?? (data.hours.last?.time ?? now) + 3600
    } else if let day, let expiry = day.nextObservationExpiry, now >= expiry {
      self.day = Day(day.data, at: now)
    }
    guard !loading, connected || day == nil else { return }
    if now >= nextUpdate {
      refresh(checkMissingMETAR: checkMissingMETAR)
    } else if let data = day?.data, data.metarDue(at: now, onOpen: checkMissingMETAR) {
      // A scheduled report must not restart the model clock or request a new GPS fix.
      loading = true
      task = Task {
        let revised = await WeatherAPI.refreshMETAR(data)
        guard !Task.isCancelled else { return }
        loading = false
        day = Day(revised, at: Date.now.timeIntervalSince1970)
        publish(revised)
        persist(revised)
      }
    }
  }
  func refresh(forceMETAR: Bool = false, checkMissingMETAR: Bool = false) {
    guard chosen != .debug else { return }
    task?.cancel()
    loading = true
    notice = nil
    task = Task {
      guard !Task.isCancelled else { return }
      defer { if !Task.isCancelled { loading = false } }
      var locating = false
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
        let data = try await WeatherAPI.load(
          place, previous: day?.data, forceMETAR: forceMETAR, onOpen: checkMissingMETAR)
        try Task.checkCancellation()
        day = Day(data, at: data.fetched)
        cached = false
        publish(data)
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
          notice =
            day == nil
            ? String(localized: "Forecast unavailable") : String(localized: "Couldn’t update")
        }
        nextUpdate = Date.now.timeIntervalSince1970 + 120
      }
    }
  }
  private func persist(_ data: Forecast) {
    if let current = day?.samples.first {
      if current.usesMETAR {
        METAR.log.info("Observations changed current conditions")
      } else if data.hasUsableMETAR(at: current.time) {
        METAR.log.info("Observations available but no correction applied")
      } else {
        METAR.log.info("No usable observation for current conditions")
      }
    }
    do {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
    } catch { notice = String(localized: "Couldn’t save forecast") }
  }

  // The dashboard and the current-location row can need the same one-shot fix.
  func currentPlace() async throws -> Place {
    if let locationRequest { return try await locationRequest.value }
    let request = Task { [locator] in try await locator.place() }
    locationRequest = request
    defer { locationRequest = nil }
    return try await request.value
  }
}
