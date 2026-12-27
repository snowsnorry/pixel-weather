// Solar and lunar coordinates adapted from SunCalc 2.1.4,
// © 2026 Volodymyr Agafonkin. See Notices.txt for terms.
import Foundation

private let rad = Double.pi / 180
private let epoch = 946728000.0
private func siderealAngle(_ days: Double, longitude: Double) -> Double {
  rad * (280.46061837 + 360.98564736629 * days + longitude)
}

private struct Orbit {
  let phi, longitude: Double
  func sun(_ t: Double) -> (Double, Double, Double) {
    let L0: Double = rad * (280.46646 + t * (36000.76983 + t * 3032e-7))
    let M: Double = rad * (357.52911 + t * (35999.05029 - t * 1537e-7))
    let sinM: Double = sin(M)
    let cosM: Double = cos(M)
    let C: Double =
      rad
      * ((1.914602 - t * (0.004817 + t * 14e-6)) * sinM + (0.019993 - 101e-6 * t) * 2 * sinM * cosM
        + 289e-6 * sinM * (3 - 4 * sinM * sinM))
    let Om: Double = rad * (125.04 - 1934.136 * t)
    let L: Double = L0 + C - rad * (0.00569 + 0.00478 * sin(Om))
    let e: Double =
      rad * (23.439291 - t * (0.0130042 + t * (16e-8 - t * 504e-9))) + rad * 0.00256 * cos(Om)

    return (atan2(cos(e) * sin(L), cos(L)), asin(sin(e) * sin(L)), 0)
  }
  func moon(_ t: Double) -> (Double, Double, Double) {
    let Lp: Double =
      218.3164477 + t * (481267.88123421 + t * (-0.0015786 + t * (1 / 538841 - t / 65194e3)))
    let D: Double =
      297.8501921 + t * (445267.1114034 + t * (-0.0018819 + t * (1 / 545868 - t / 113065e3)))
    let M: Double = 357.5291092 + t * (35999.0502909 + t * (-1536e-7 + t / 2449e4))
    let Mp: Double =
      134.9633964 + t * (477198.8675055 + t * (0.0087414 + t * (1 / 69699 - t / 14712e3)))
    let F: Double =
      93.272095 + t * (483202.0175233 + t * (-0.0036539 + t * (-1 / 3526e3 + t / 86331e4)))
    let A1: Double = 119.75 + 131.849 * t
    let A2: Double = 53.09 + 479264.29 * t
    let A3: Double = 313.45 + 481266.484 * t
    let E: Double = 1 - t * (0.002516 + t * 74e-7)
    let Dr: Double = rad * D
    let Mr = rad * M
    let Mpr = rad * Mp
    let Fr = rad * F

    var sl = 0.0
    var sr = 0.0
    var sb = 0.0
    for (k, terms) in Artwork.shared.tables.enumerated() {
      let step = k == 0 ? 6 : 5
      for i in stride(from: 0, to: terms.count, by: step) {
        let m = terms[i + 1]
        let a = terms[i] * Dr + m * Mr + terms[i + 2] * Mpr + terms[i + 3] * Fr
        let f = abs(m) == 1 ? E : abs(m) == 2 ? E * E : 1
        let v = terms[i + 4] * f * sin(a)
        if k == 0 {
          sl += v
          sr += terms[i + 5] * f * cos(a)
        } else {
          sb += v
        }
      }
    }
    let A1r: Double = rad * A1
    let Lpr = rad * Lp
    sl += 3958 * sin(A1r) + 1962 * sin(Lpr - Fr) + 318 * sin(rad * A2)
    sb +=
      -2235 * sin(Lpr) + 382 * sin(rad * A3) + 175 * sin(A1r - Fr) + 175 * sin(A1r + Fr) + 127
      * sin(Lpr - Mpr) - 115 * sin(Lpr + Mpr)

    let om: Double = rad * (125.04452 - 1934.136261 * t)
    let ls: Double = rad * (280.4665 + 36000.7698 * t)
    let lm: Double = rad * (218.3165 + 481267.8813 * t)
    let dpsi: Double =
      (-17.2 * sin(om) - 1.32 * sin(2 * ls) - 0.23 * sin(2 * lm) + 0.21 * sin(2 * om)) / 3600
    let deps: Double =
      (9.2 * cos(om) + 0.57 * cos(2 * ls) + 0.1 * cos(2 * lm) - 0.09 * cos(2 * om)) / 3600
    let eps0: Double = 23.439291 - t * (0.0130042 + t * (16e-8 - t * 504e-9))

    let eps = rad * (eps0 + deps)
    let l = rad * (Lp + sl / 1e6 + dpsi)
    let b = rad * sb / 1e6
    return (
      atan2(sin(l) * cos(eps) - tan(b) * sin(eps), cos(l)),
      asin(sin(b) * cos(eps) + cos(b) * sin(eps) * sin(l)), 385000.56 + sr / 1000
    )
  }
  // Project the Sun and the local zenith onto the Moon's tangent plane.
  // The angle is measured clockwise from screen right. It only rotates the
  // terminator, leaving the artwork's lunar track and crater map in place.
  func brightLimb(days: Double) -> Double {
    let t = days / 36525
    let (ra, dec, _) = moon(t)
    let (sunRA, sunDec, _) = sun(t)
    func angle(_ delta: Double, _ latitude: Double) -> Double {
      let east = cos(latitude) * sin(delta)
      let north = cos(dec) * sin(latitude) - sin(dec) * cos(latitude) * cos(delta)
      return atan2(east, north)
    }
    let zenith = angle(siderealAngle(days, longitude: longitude) - ra, phi)
    return zenith - angle(sunRA - ra, sunDec) - .pi / 2
  }

  struct Position { let angle, altitude, height: Double }
  func position(_ time: Double, _ lunar: Bool) -> Position {
    let d = (time - epoch) / 86400
    let y = d / 365.2425
    let tt = (d + (62.92 + y * (0.32217 + y * 0.005589)) / 86400) / 36525
    let (ra, dec, distance) = lunar ? moon(tt) : sun(tt)
    let a = siderealAngle(d, longitude: longitude) - ra
    let h = asin(max(-1, min(1, sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(a))))
    let ratio = lunar ? 6378.14 / distance : 0
    let local = h - asin(ratio * cos(h))
    let v = max(0, local)
    let alt = (local + 2967e-7 / tan(v + 0.00312536 / (v + 0.08901179))) / rad
    return Position(
      angle: atan2(sin(a), cos(a)), altitude: alt,
      height: lunar ? alt + 0.2725 * asin(ratio) / rad + 0.09 : h / rad)
  }
}
struct SkyEvent: Identifiable {
  enum EventKind: String {
    case dawn, rise, noon, set, dusk, moonrise, moonset, transit
    var title: String {
      switch self {
      case .dawn: return String(localized: "Dawn")
      case .rise: return String(localized: "Sunrise")
      case .noon: return String(localized: "Solar noon")
      case .set: return String(localized: "Sunset")
      case .dusk: return String(localized: "End of twilight")
      case .moonrise: return String(localized: "Moonrise")
      case .moonset: return String(localized: "Moonset")
      case .transit: return ""  // Internal lunar peak, omitted from the event list.
      }
    }
  }
  var kind: EventKind, time: Double, altitude: Double
  var id: Double { time }
}
struct Astronomy {
  private let orbit: Orbit
  private let all: [SkyEvent]
  let events: [SkyEvent], phase: Int
  init(start: Double, end: Double, latitude: Double, longitude: Double) {
    let orbit = Orbit(phi: latitude * rad, longitude: longitude)
    self.orbit = orbit
    var result = [SkyEvent]()
    // Scan absolute time, so clock changes never skip or duplicate an event.
    for lunar in [false, true] {
      var last = orbit.position(start - 172800, lunar)
      for time in stride(from: start - 172800 + 600, through: end + 172800, by: 600.0) {
        let next = orbit.position(time, lunar)
        func crossing(
          _ key: KeyPath<Orbit.Position, Double>, _ threshold: Double, _ up: SkyEvent.EventKind,
          _ down: SkyEvent.EventKind
        ) {
          let rising = last[keyPath: key] < threshold
          guard rising != (next[keyPath: key] < threshold) else { return }
          var lo = time - 600
          var hi = time
          for _ in 0..<18 {
            let mid = (lo + hi) / 2
            if (orbit.position(mid, lunar)[keyPath: key] < threshold) == rising {
              lo = mid
            } else {
              hi = mid
            }
          }
          result.append(
            SkyEvent(
              kind: rising ? up : down, time: hi, altitude: orbit.position(hi, lunar).altitude))
        }
        if last.angle < 0 && next.angle >= 0 {
          crossing(\.angle, 0, lunar ? .transit : .noon, .noon)
        }
        if lunar {
          crossing(\.height, 0, .moonrise, .moonset)
        } else {
          crossing(\.height, -0.833, .rise, .set)
          crossing(\.height, -6, .dawn, .dusk)
        }
        last = next
      }
    }
    all = result.sorted { $0.time < $1.time }
    events = all.filter { $0.time >= start && $0.time <= end && $0.kind != .transit }
    let days = (start - epoch) / 86400
    let d = 297.85019 + 12.19074912 * days
    let m = 357.52911 + 0.98560028 * days
    let l = 134.9634 + 13.06499295 * days
    let angle =
      d + 6.289 * sin(l * rad) - 2.1 * sin(m * rad) + 1.274 * sin((2 * d - l) * rad) + 0.658
      * sin(2 * d * rad) + 0.214 * sin(2 * l * rad) + 0.11 * sin(d * rad)
    phase = Int(wrap((angle / 45).rounded(), 8))
  }
  func next(_ kind: SkyEvent.EventKind, from time: Double) -> SkyEvent? {
    all.first { $0.time >= time && $0.kind == kind }
  }
  func at(_ t: Double) -> Moment {
    func before(_ kind: SkyEvent.EventKind) -> Double? {
      all.last { $0.kind == kind && $0.time <= t }?.time
    }
    func after(_ kind: SkyEvent.EventKind) -> Double? {
      next(kind, from: t)?.time
    }
    func fraction(_ a: Double, _ b: Double) -> Double { sat((t - a) / max(0.001, b - a)) }
    func arc(_ rise: SkyEvent.EventKind, _ peak: SkyEvent.EventKind, _ set: SkyEvent.EventKind)
      -> Arc?
    {
      guard let a = before(rise), let b = after(set), b - a < 100000 else { return nil }
      let top = all.first { $0.kind == peak && $0.time > a && $0.time < b }
      let mid = top?.time ?? (a + b) / 2
      return Arc(
        p: t < mid ? 0.5 * fraction(a, mid) : 0.5 + 0.5 * fraction(mid, b), alt: top?.altitude ?? 55
      )
    }
    var solar = arc(.rise, .noon, .set)
    var moon = arc(.moonrise, .transit, .moonset)
    var h = 0.0
    var night = false
    var minutesFromSunrise, minutesFromSunset: Double?
    if let sun = solar {
      if let rise = before(.rise) { minutesFromSunrise = (t - rise) / 60 }
      if let set = after(.set) { minutesFromSunset = (t - set) / 60 }
      h = sun.p < 0.5 ? 6 + 13 * sun.p : 12.5 + 16 * (sun.p - 0.5)
    } else if let a = before(.set), let b = after(.rise), b - a < 86400 {
      minutesFromSunrise = (t - b) / 60
      minutesFromSunset = (t - a) / 60
      let dusk = all.first { $0.kind == .dusk && $0.time > a && $0.time < b }
      let dawn = all.first { $0.kind == .dawn && $0.time > a && $0.time < b }
      if let d = dusk?.time, let r = dawn?.time {
        let mid = (d + r) / 2
        if t < d {
          h = 20.5 + 1.5 * fraction(a, d)
        } else if t < mid {
          h = 22 + 2 * fraction(d, mid)
        } else if t < r {
          h = 4 * fraction(mid, r)
        } else {
          h = 4 + 2 * fraction(r, b)
        }
        night = t >= d && t < r
      } else {
        let p = fraction(a, b)
        h = p < 0.5 ? 20.5 + 3 * p : 4 + 4 * (p - 0.5)
      }
    } else {
      let noon = all.filter { $0.kind == .noon }.min { abs($0.time - t) < abs($1.time - t) }
      night = (noon?.altitude ?? -1) < 0
      if !night {
        h = 12
        solar = Arc(p: 0.5, alt: noon?.altitude ?? 10)
      }
    }
    moon?.opacity = 1 - 0.78 * min(sat((h - 5) / 2.5), 1 - sat((h - 19) / 2.5))
    let days = (t - epoch) / 86400
    let season = cos((days - 172) * 2 * .pi / 365.2425)
    let observer = Observer(
      days: days, latitude: orbit.phi, sidereal: siderealAngle(days, longitude: orbit.longitude),
      sunAltitude: orbit.position(t, false).height,
      summer: sat(season * (orbit.phi < 0 ? -1 : 1)))
    let limb = moon != nil && phase != 0 && phase != 4 ? orbit.brightLimb(days: days) : nil
    return Moment(
      scene: h, solar: solar, moon: moon, night: night,
      minutesFromSunrise: minutesFromSunrise, minutesFromSunset: minutesFromSunset, observer: observer,
      brightLimb: limb)
  }
}
