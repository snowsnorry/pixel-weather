import Foundation

// JPL, Approximate Positions of the Planets, Table 1 (1800–2050).
// https://ssd.jpl.nasa.gov/planets/approx_pos.html
enum Planet: CaseIterable {
  case venus, mars, jupiter

  // J2000 heliocentric ecliptic elements and their changes per Julian century.
  private struct Elements {
    typealias Rate = (Double, Double)
    let axis, eccentricity, inclination, longitude, perihelion, node: Rate

    func position(_ t: Double) -> SIMD3<Double> {
      func value(_ pair: Rate) -> Double { pair.0 + pair.1 * t }
      func radians(_ pair: Rate) -> Double { value(pair) * .pi / 180 }
      let a = value(axis), e = value(eccentricity), i = radians(inclination)
      let n = radians(node), w = radians(perihelion) - n
      let m = (radians(longitude) - radians(perihelion)).remainder(dividingBy: 2 * .pi)
      var anomaly = m
      for _ in 0..<3 {
        anomaly -= (anomaly - e * sin(anomaly) - m) / (1 - e * cos(anomaly))
      }
      let x = a * (cos(anomaly) - e)
      let y = a * sqrt(1 - e * e) * sin(anomaly)
      let u = cos(w) * x - sin(w) * y
      let v = sin(w) * x + cos(w) * y
      return SIMD3(cos(n) * u - sin(n) * cos(i) * v, sin(n) * u + cos(n) * cos(i) * v, sin(i) * v)
    }
  }

  private static let earth = Elements(
    axis: (1.00000261, 0.00000562), eccentricity: (0.01671123, -0.00004392),
    inclination: (-0.00001531, -0.01294668), longitude: (100.46457166, 35999.37244981),
    perihelion: (102.93768193, 0.32327364), node: (0, 0))

  private var elements: Elements {
    switch self {
    case .venus:
      return Elements(
        axis: (0.72333566, 0.00000390), eccentricity: (0.00677672, -0.00004107),
        inclination: (3.39467605, -0.00078890), longitude: (181.97909950, 58517.81538729),
        perihelion: (131.60246718, 0.00268329), node: (76.67984255, -0.27769418))
    case .mars:
      return Elements(
        axis: (1.52371034, 0.00001847), eccentricity: (0.09339410, 0.00007882),
        inclination: (1.84969142, -0.00813131), longitude: (-4.55343205, 19140.30268499),
        perihelion: (-23.94362959, 0.44441088), node: (49.55953891, -0.29257343))
    case .jupiter:
      return Elements(
        axis: (5.202887, -0.00011607), eccentricity: (0.04838624, -0.00013253),
        inclination: (1.30439695, -0.00183714), longitude: (34.39644051, 3034.74612775),
        perihelion: (14.72847983, 0.21252668), node: (100.47390909, 0.20469106))
    }
  }

  // Subtract the Earth before rotating into the star catalogue's equatorial frame.
  static func positions(days: Double) -> [(planet: Planet, direction: SIMD3<Double>, distance: Double)] {
    let t = days / 36525
    let origin = earth.position(t)
    let obliquity = 23.43928 * Double.pi / 180
    let c = cos(obliquity), s = sin(obliquity)
    return allCases.map { planet in
      let v = planet.elements.position(t) - origin
      let distance = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
      let direction = SIMD3(v.x, c * v.y - s * v.z, s * v.y + c * v.z) / distance
      return (planet, direction, distance)
    }
  }
}
