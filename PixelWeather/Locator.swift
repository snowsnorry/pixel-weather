import CoreLocation
import MapKit

@MainActor final class Locator: NSObject, @preconcurrency CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var pending: CheckedContinuation<CLLocation, Error>?
  private var timeout: Task<Void, Never>?
  override init() {
    super.init()
    manager.desiredAccuracy = kCLLocationAccuracyKilometer
    manager.delegate = self
  }
  #if WIDGET
    var widgetAuthorized: Bool { authorized && manager.isAuthorizedForWidgetUpdates }
  #endif

  func place() async throws -> Place {
    let fix = try await locate()
    let point = fix.coordinate
    let city = await Self.city(fix)
    return Place(
      name: city ?? String(localized: "My location"),
      latitude: (point.latitude * 1000).rounded() / 1000,
      longitude: (point.longitude * 1000).rounded() / 1000,
      language: DisplayPreferences.appLanguage, automatic: true)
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

  private func locate() async throws -> CLLocation {
    try await withCheckedThrowingContinuation { continuation in
      pending = continuation
      #if !WIDGET
        if undetermined {
          manager.requestWhenInUseAuthorization()
          return
        }
      #endif
      request()
    }
  }
  var authorized: Bool {
    manager.authorizationStatus == .authorizedAlways
      || manager.authorizationStatus == .authorizedWhenInUse
  }
  var undetermined: Bool { manager.authorizationStatus == .notDetermined }
  private func request() {
    guard pending != nil else { return }
    #if WIDGET
      guard widgetAuthorized else {
        finish(.failure(CLError(.denied)))
        return
      }
    #endif
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse:
      timeout?.cancel()
      manager.requestLocation()
      timeout = Task {
        do {
          #if WIDGET
            try await Task.sleep(for: .seconds(4))
          #else
            try await Task.sleep(for: .seconds(12))
          #endif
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
