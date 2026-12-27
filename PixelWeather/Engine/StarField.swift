import Foundation

struct Observer: Decodable, Equatable {
  let days: Double  // Days from J2000
  let latitude, sidereal: Double  // Radians
  let sunAltitude, summer: Double  // Degrees, local summer weight
}

/// Stereographic view toward the equator. Both stars and the galactic plane
/// rotate with the selected forecast instant, independently of animation time.
struct StarField {
  private static let rad = Double.pi / 180
  enum Tint: Int, CaseIterable { case cool, white, warm, red }

  private static func direction(ra: Double, dec: Double) -> SIMD3<Double> {
    SIMD3(cos(dec * rad) * cos(ra * rad), cos(dec * rad) * sin(ra * rad), sin(dec * rad))
  }

  // BSC5 in order of visual magnitude. Little-endian RA (unsigned), declination
  // and magnitude (signed) in hundredths, then one byte in hundreds of kelvin.
  private static let catalog: [(SIMD3<Double>, Double, Tint)] = {
    let data = Artwork.data("Stars", "bin")
    precondition(data.count % 7 == 0)
    func word(_ i: Int) -> UInt16 { UInt16(data[i]) | UInt16(data[i + 1]) << 8 }
    func signed(_ i: Int) -> Double { Double(Int16(bitPattern: word(i))) / 100 }
    return stride(from: 0, to: data.count, by: 7).map { i in
      let direction = direction(ra: Double(word(i)) / 100, dec: signed(i + 2))
      let heat = data[i + 6]
      let tint: Tint = heat < 51 ? .warm : heat >= 85 ? .cool : .white
      return (direction, signed(i + 4), tint)
    }
  }()

  struct Star {
    let x, y: Int
    let light, magnitude, phase: Double
    let tint: Tint
  }
  struct PlanetLight {
    let planet: Planet
    let x, y: Int
    let light: Double
  }
  let stars: [Star]
  let planets: [PlanetLight]
  private let header, rows: Int
  let band: [Float]

  init?(grid: SceneGrid, frame: Frame, moon: SkyDisk, skyOnly: Bool) {
    guard let site = frame.moment.observer else { return nil }
    let header = skyOnly ? 0 : grid.header
    let rows = skyOnly ? Landscape.cardRows : grid.shore
    self.header = header
    self.rows = rows
    let clear = frame.weather.clear
    guard clear > 0, site.sunAltitude < -1 else {
      stars = []
      planets = []
      band = []
      return
    }

    let sign = site.latitude < 0 ? -1.0 : 1.0
    // Widen the horizontal field without stretching constellations. City
    // cards crop the same panorama around mid-sky instead of the horizon.
    let half = Double(rows - header - 14) / 2
    let scale = min(184, max(157, 2 * half))
    let pitch = skyOnly ? 42 * Self.rad : min(45 * Self.rad, 2 * atan(half / scale))
    let center = skyOnly ? Double(rows) / 2 : Double(rows - 14) - scale * tan(pitch / 2)
    let dec = site.latitude - sign * (.pi / 2 - pitch)
    let c = cos(site.sidereal), s = sin(site.sidereal)
    let cd = cos(dec), sd = sin(dec)
    let up = sin(pitch), forward = cos(pitch)
    func rotate(_ p: SIMD3<Double>) -> (x: Double, y: Double, z: Double) {
      let meridian = c * p.x + s * p.y
      return (sign * (s * p.x - c * p.y), sign * (cd * p.z - sd * meridian),
              cd * meridian + sd * p.z)
    }

    let arc = frame.moment.moon.map { min($0.p, 1 - $0.p) } ?? 0
    let moonlight = moon.alpha * ease(0, 0.08, arc) * (1 - cos(Double(frame.phase) * .pi / 4)) / 2
    let darkness = ease(-1, -13, site.sunAltitude)
    let limit = 0.2 + 5.7 * darkness - 1.75 * moonlight
    func project(_ position: SIMD3<Double>) -> (x: Int, y: Int, altitude: Double, glare: Double)? {
      let v = rotate(position)
      let altitude = v.y * forward + v.z * up
      guard v.z > 0, altitude > 0 else { return nil }
      let k = scale / (1 + v.z)
      let x = Int((137.5 + v.x * k).rounded())
      let y = Int((center - v.y * k).rounded())
      guard (0..<276).contains(x), (header..<rows).contains(y) else { return nil }
      let distance = hypot(unit(x) - moon.x, unit(y) - moon.y) - moon.r
      return (x, y, altitude, moonlight * ease(34, 0, distance))
    }

    var points = [Star]()
    for (id, entry) in Self.catalog.enumerated() {
      let (position, mag, tint) = entry
      if mag >= limit { break }
      guard let (x, y, altitude, glare) = project(position) else { continue }
      let exposure = ease(0, 0.95, limit - mag - 3.2 * glare)
        * ease(-1, -3.8, site.sunAltitude) * ease(0, 0.29, altitude)
      let light = clear * exposure * (1 - glare * 0.92) * (1 - 0.2 * moonlight)
        * Self.brightness(mag)
      if light > 0.025 {
        points.append(Star(x: x, y: y, light: light, magnitude: mag, phase: hashCell(id, 28), tint: tint))
      }
    }
    stars = points

    planets = Planet.positions(days: site.days).compactMap { planet, direction, distance in
      guard let (x, y, altitude, glare) = project(direction) else { return nil }
      let visibility = clear * ease(0, 0.16, altitude) * (1 - 0.78 * glare)
      let light: Double
      switch planet {
      case .venus: light = ease(-1, -3, site.sunAltitude)
      case .jupiter: light = 0.96 * ease(-2, -5, site.sunAltitude)
      case .mars: light = (0.61 + 0.36 * ease(2.4, 0.5, distance)) * ease(-3, -8, site.sunAltitude)
      }
      guard light * visibility > 0.04 else { return nil }
      return PlanetLight(planet: planet, x: x, y: y, light: light * visibility)
    }

    // Inverse stereographic projection dotted with the ICRS north galactic
    // pole gives sin(galactic latitude). Fade under the header.
    let calm = ease(6, 1, hypot(frame.wind, frame.towardViewer))
    let intensity = sq(clear) * ease(-6, -15, site.sunAltitude) * sq(1 - moonlight)
      * (0.68 + 1.85 * calm * site.summer)
    guard intensity > 0.01 else {
      band = []
      return
    }
    let pole = rotate(Self.direction(ra: 192.85948, dec: 27.12825))
    var haze = [Float](repeating: 0, count: rows * 276)
    for y in 0..<rows {
      let fade = 0.32 + 0.68 * ease(Double(header - 52), Double(header + 6), Double(y))
      let v = (center - Double(y)) / scale
      for x in 0..<276 {
        let u = (Double(x) - 137.5) / scale
        let r = u * u + v * v
        let altitude = (2 * v * forward + (1 - r) * up) / (1 + r)
        let latitude = (2 * (u * pole.x + v * pole.y) + (1 - r) * pole.z) / (1 + r)
        if abs(latitude) < 0.34 {
          let width = ease(0.34, 0, abs(latitude))
          let rift = 1 - 0.42 * ease(0.055, 0, abs(latitude - 0.018))
          haze[y * 276 + x] = Float(intensity * fade * width * rift * ease(0, 0.4, altitude))
        }
      }
    }
    band = haze
  }

  // One monotonic curve preserves the ranking of stars within each pattern.
  static func brightness(_ magnitude: Double) -> Double {
    0.26 + 0.61 * ease(5.5, 2.5, magnitude) + 0.13 * ease(4.5, -1.5, magnitude)
  }

  func draw(time: Double, sky: [Bool], plot: (Int, Int, Double, Tint) -> Void) {
    func rays(_ x: Int, _ y: Int, _ ray: Double, _ tint: Tint) {
      guard ray >= 0.03 else { return }
      if x > 0 && sky[y * 276 + x - 1] { plot(x - 1, y, ray, tint) }
      if x < 275 && sky[y * 276 + x + 1] { plot(x + 1, y, ray, tint) }
      if y > header && sky[(y - 1) * 276 + x] { plot(x, y - 1, ray, tint) }
      if y + 1 < rows && sky[(y + 1) * 276 + x] { plot(x, y + 1, ray, tint) }
    }
    for star in stars {
      let x = star.x, y = star.y
      guard sky[y * 276 + x] else { continue }
      if star.magnitude > 4.2 {
        plot(x, y, star.light, star.tint)
        continue
      }
      let p = star.phase
      let pulse = 0.5 + 0.32 * sin(time * (1.2 + p) + 35 * p)
        + 0.18 * sin(time * (3.4 - p) + 57 * p)
      let bright = star.magnitude <= 2.8
      let shimmer = bright ? 0.94 + 0.06 * pulse : 0.63 + 0.37 * pulse
      plot(x, y, star.light * shimmer, star.tint)
      if bright {
        let steady = 0.51 * ease(3.2, 0.3, star.magnitude)
        rays(x, y, star.light * mix(steady, 0.9, ease(0.48, 0.95, pulse)), star.tint)
      }
    }
    for body in planets where sky[body.y * 276 + body.x] {
      let tint: Tint = body.planet == .mars ? .red : body.planet == .venus ? .warm : .white
      let strength = body.planet == .venus ? 0.92 : body.planet == .jupiter ? 0.67 : 0.32
      plot(body.x, body.y, body.light, tint)
      rays(body.x, body.y, body.light * strength, tint)
    }
  }
}
