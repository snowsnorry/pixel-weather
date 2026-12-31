import Foundation

/// Interpolate the weather inputs of one running scene. The motion clocks,
/// particle seeds and actors stay with the renderer throughout a refresh.
struct WeatherTransition {
  static let duration = 1.5
  private var start = 0.0
  private var origin: Frame?
  private var target: Frame?

  func moving(at time: Double) -> Bool {
    origin != nil && time < start + Self.duration
  }

  mutating func update(_ frame: Frame, at time: Double, animated: Bool) {
    guard animated else {
      self = Self()
      return
    }
    guard frame != target else { return }
    // An updated forecast can also arrive while a future hour is selected.
    // Changing the selected hour itself must track the user's gesture directly.
    if let old = target?.lakeTime, let new = frame.lakeTime, old.sameView(as: new) {
      origin = displayed(at: time)
    } else {
      origin = nil
    }
    target = frame
    start = time
  }

  func displayed(at time: Double) -> Frame? {
    guard let origin, var result = target, moving(at: time) else { return target }
    if time <= start { return origin }
    let t = ease(0, Self.duration, time - start)
    func blend(_ a: Double, _ b: Double) -> Double { mix(a, b, t) }
    func angle(_ a: Double, _ b: Double, period: Double) -> Double {
      let delta = wrap(b - a + period / 2, period) - period / 2
      return wrap(a + delta * t, period)
    }
    func disk(_ a: Arc?, _ b: Arc?) -> Arc? {
      switch (a, b) {
      case (let a?, let b?):
        return Arc(p: blend(a.p, b.p), alt: blend(a.alt, b.alt),
          opacity: blend(a.opacity ?? 1, b.opacity ?? 1))
      case (var a?, nil):
        a.opacity = (a.opacity ?? 1) * (1 - t)
        return a
      case (nil, var b?):
        b.opacity = (b.opacity ?? 1) * t
        return b
      case (nil, nil): return nil
      }
    }
    let a = origin.weather, b = result.weather
    result.weather = Blend(
      clear: blend(a.clear, b.clear), cloud: blend(a.cloud, b.cloud),
      fog: blend(a.fog, b.fog), rain: blend(a.rain, b.rain), storm: blend(a.storm, b.storm),
      snow: blend(a.snow, b.snow), drops: blend(a.drops, b.drops),
      flakes: blend(a.flakes, b.flakes), haze: blend(a.haze, b.haze))
    result.temperature = blend(origin.temperature, result.temperature)
    result.wind = blend(origin.wind, result.wind)
    result.towardViewer = blend(origin.towardViewer, result.towardViewer)
    let from = origin.moment, to = result.moment
    result.moment.scene = angle(from.scene, to.scene, period: 24)
    result.moment.solar = disk(from.solar, to.solar)
    result.moment.moon = disk(from.moon, to.moon)
    if let a = from.observer, let b = to.observer {
      result.moment.observer = Observer(
        days: blend(a.days, b.days), latitude: blend(a.latitude, b.latitude),
        sidereal: angle(a.sidereal, b.sidereal, period: 2 * .pi),
        sunAltitude: blend(a.sunAltitude, b.sunAltitude), summer: blend(a.summer, b.summer))
    }
    if let a = from.minutesFromSunrise, let b = to.minutesFromSunrise {
      result.moment.minutesFromSunrise = blend(a, b)
    }
    if let a = from.minutesFromSunset, let b = to.minutesFromSunset {
      result.moment.minutesFromSunset = blend(a, b)
    }
    return result
  }
}
