import Foundation

/// Brief details drawn at particle speed on the landscape's 276-column grid.
struct SceneEvent {
  enum Ink { case light, dark, feather }
  typealias Plot = (_ x: Int, _ y: Int, _ ink: Ink, _ opacity: Double) -> Void

  private let age: Double
  private let id: Int
  private let meteor: Bool
  private let strength: Double

  init?(age: Double, frame: Frame, seed: Int, meteor: Bool = false) {
    guard meteor == frame.moment.night else { return nil }
    self.meteor = meteor
    id = seed
    self.age = age
    guard age >= 0, age < (meteor ? 1 : 2) else { return nil }

    let w = frame.weather
    if meteor {
      strength = ease(0.55, 0.95, w.clear)
    } else {
      guard !frame.frozen, frame.moment.solar != nil else { return nil }
      strength = ease(5, 3, hypot(frame.wind, frame.towardViewer)) * ease(0.85, 1, w.clear + w.cloud)
    }
    guard strength > 0 else { return nil }
  }

  func draw(grid: SceneGrid, sky: [Bool], plot: Plot) {
    let direction = hashCell(id, 18) < 0.5 ? -1 : 1
    if meteor {
      // The tail follows the exact path of the head, including during fade-out.
      let length = 65 + Int(32 * hashCell(id, 19))
      let left = 10 + Int(Double(256 - length) * hashCell(id, 20))
      let start = direction > 0 ? left : left + length
      let room = grid.shore - 78 - grid.header
      let top = grid.header + 4 + Int(Double(room - 36) * hashCell(id, 21))
      let fall = 19 + 12 * hashCell(id, 22)
      let head = Int((Double(length) * age / 0.72).rounded())
      let light = strength * ease(0, 0.12, age) * ease(1, 0.52, age)
      func star(_ x: Int, _ y: Int, _ alpha: Double) {
        if sky[y * 276 + x] { plot(x, y, .light, alpha * light) }
      }
      for step in max(0, head - 38)...head where step <= length {
        let x = start + direction * step
        let y = top + Int((fall * Double(step) / Double(length)).rounded())
        let tail = Double(head - step)
        star(x, y, sq(1 - tail / 39))
        if tail == 0 {
          star(x, y - 1, 0.84)
          star(x, y + 1, 0.84)
          star(x + direction, y, 0.84)
        }
      }
    } else {
      jump(grid: grid, direction: Self.direction(id), plot: plot)
    }
  }

  // At the left reeds a fish jumps towards the bird, from open water.
  static func byReeds(_ id: Int) -> Bool { hashCell(id, 25) >= 0.65 }

  private static func direction(_ id: Int) -> Int {
    byReeds(id) || hashCell(id, 18) < 0.5 ? -1 : 1
  }

  static func center(_ id: Int) -> Int {
    if byReeds(id) { return Heron.target + 12 }
    return hashCell(id, 25) < 0.3 ? 78 + Int(hashCell(id, 23) * 43) : 150 + Int(hashCell(id, 23) * 58)
  }

  static func surface(_ id: Int, grid: SceneGrid) -> Int {
    if byReeds(id) { return Heron.water(grid) }
    if landing(id) >= 195 { return grid.shore + 24 }
    let depth = hashCell(id, 25) < 0.3 ? 0.44 : 0.44 + 0.1 * hashCell(id, 24)
    return grid.shore + Int(Double(grid.lake) * depth)
  }

  static let jumpRadius = 12
  static let flightTime = 0.68

  static func landing(_ id: Int) -> Int {
    center(id) + jumpRadius * direction(id)
  }

  private func jump(grid: SceneGrid, direction: Int, plot: Plot) {
    // Clear of the boat, pier and reeds, even in the shortest landscape.
    let center = Self.center(id)
    let surface = Self.surface(id, grid: grid)
    let distance = 2 * Self.jumpRadius
    let launch = center - direction * Self.jumpRadius
    let landing = Self.landing(id)
    let flight = Self.flightTime

    func splash(at x: Int, time: Double, power: Double, droplets: Bool = true) {
      guard time >= 0 else { return }
      // A low ellipse reads as a circle seen across the lake.
      let p = time / 1.06
      if p < 1 {
        let radius = 2 + Int((17 * (1 - sq(1 - p))).rounded())
        let alpha = power * strength * ease(1, 0.18, p)
        for dx in -radius...radius {
          let dy = Int((0.23 * sqrt(Double(radius * radius - dx * dx))).rounded())
          plot(x + dx, surface - dy, .light, alpha * 0.75)
          plot(x + dx, surface + dy + 1, .dark, alpha * 0.55)
          plot(x + dx, surface + dy, .light, alpha)
        }
      }
      if droplets && time < 0.36 {
        for i in [-2, -1, 1, 2] {
          let t = time / 0.36
          let dx = Int((Double(i) * 5 * t).rounded())
          let dy = Int((Double(10 - 3 * abs(i)) * 4 * t * (1 - t) * power).rounded())
          plot(x + dx, surface - dy, .light, strength * (1 - t * t))
        }
      }
    }

    splash(at: launch, time: age, power: 0.6)
    splash(at: landing, time: age - flight, power: 1)
    splash(at: landing, time: age - flight - 0.23, power: 0.65, droplets: false)
    guard age < flight else { return }

    let p = age / flight
    let x = launch + direction * Int((Double(distance) * p).rounded())
    let y = surface + 6 - Int((18 * 4 * p * (1 - p)).rounded())
    // Pitch the silhouette along the arc. Clip it at the waterline on
    // emergence and reentry, with a broken shadow below the fish.
    let pitch = 1 - 2 * p
    let body = ["      ##", "##  ######", " ########.#", "  ###....##", "##  ######", "      #"]
    let flick = Int((1.3*sin(p * .pi*5)).rounded())
    for (row, line) in body.enumerated() {
      for (column, pixel) in line.enumerated() where pixel != " " {
        let dx = column - 5
        let px = x + direction * dx
        let tail = dx < -2 ? flick : 0
        let py = y + row - 2 - Int((Double(dx) * pitch).rounded()) + tail
        if py < surface {
          plot(px, py, pixel == "#" ? .dark : .light, strength)
          if row == 2 && column != 3 {
            plot(px, surface + (surface - py) / 3, .dark, strength * 0.48)
          }
        }
      }
    }
  }
}

/// Distant birds use the original 688-unit overlay, including its wing span.
struct Flock {
  private let id, count: Int
  private let age, distance, spacing, sunset: Double
  let opacity: Double

  private static func size(_ seed: Int, migration: Bool) -> Int {
    (migration ? 7 : 1) + Int(5 * hashCell(seed, 103))
  }

  static func duration(seed: Int, migration: Bool = false) -> Double {
    let count = size(seed, migration: migration)
    let followers = Double(migration ? count / 2 : count - 1)
    let stagger = migration ? followers * 2 : 0
    return (714 + stagger + followers * (29 + 7 * hashCell(seed, 104))) / (29 + 10 * hashCell(seed, 102))
  }

  init?(age: Double, frame: Frame, seed: Int, migration: Bool = false) {
    let h = frame.moment.scene
    guard age >= 0, frame.weather.clear > 0, frame.moment.solar != nil else { return nil }
    opacity = frame.weather.clear * ease(7, 8.5, h) * ease(20.5, 20, h)
    guard opacity > 0 else { return nil }

    id = seed
    self.age = age
    distance = age * (29 + 10 * hashCell(id, 102))
    count = Self.size(id, migration: migration)
    spacing = 29 + 7 * hashCell(id, 104)
    guard distance < 714 + Double(count - 1) * spacing else { return nil }
    sunset = hashCell(id, 105) < 0.38 ? ease(17.6, 18.55, h) * ease(20.3, 19.5, h) : 0
  }

  func draw(grid: SceneGrid, sun: SkyDisk?, plot: (Double, Double, Double) -> Void) {
    let cell = 688.0 / 276
    let top = Double(grid.header) * cell
    let room = Double(grid.shore - grid.header - 80) * cell
    var level = top + room * (0.32 + 0.36 * hashCell(id, 106))
    let right = hashCell(id, 107) < 0.5
    let tilt = hashCell(id, 108) < 0.5 ? -1.0 : 1.0
    let wedge = count > 5 || (count > 2 && hashCell(id, 109) < 0.6)
    if sunset > 0, let sun {
      // Guide the whole formation through the upper half of the setting sun.
      let depth = Double(wedge ? count / 2 : count - 1) * spacing
      let middle = distance - 11 - depth / 2
      let x = right ? middle : 688 - middle
      let center = 2 * sun.x * cell
      let ridge = Double(grid.shore - 92) * cell
      let target = min(2 * sun.y - 6, Double(grid.shore - 36)) * cell
      let dip = ease(180, center, x) * ease(690, center, x)
      level = mix(level, mix(ridge, target, dip), sunset)
    }
    for bird in 0..<count {
      let i = Double(bird)
      let phase = hashCell(id, 110 + bird) * 2 * .pi
      // In a wedge, two birds share each rank on opposite sides of the leader.
      let rank = wedge ? Double((bird + 1) / 2) * (bird.isMultiple(of: 2) ? 1 : -1)
        : i - Double(count - 1) / 2
      let trail = wedge ? abs(rank) * spacing + rank * 2 : i * spacing
      let along = distance - 11 - trail + 4 * sin(age * 0.55 + phase)
      guard along > -11, along < 699 else { continue }
      let x = right ? along : 688 - along
      let offset = tilt * rank * (11 + 2 * sin(age * 0.48 + phase))
      var y = level + 6 * sin(along / 135 + tilt)
      y += (offset + 4 * sin(age * 0.83 + phase)) * min(1, room / 128)

      // Three strokes per bird, then a short glide with slightly raised tips.
      let beat = wrap(age * (0.78 + 0.18 * hashCell(id, 120 + bird)) + phase, 4.4)
      let flap = ease(0, 0.3, beat) * ease(3, 2.7, beat)
      let wing = mix(0.28, sin(beat * 2 * .pi), flap)
      if count > 5 { y = min(top + room - 7, max(top + 5, y)) }
      plot(x.rounded(), y.rounded(), wing)
    }
  }
}

/// A sparrow visits the ridge of the cabin roof between pond events.
enum RoofBird {
  static func hops(_ seed: Int) -> Int { Int(3 * hashCell(seed, 134)) }
  static func hop(_ seed: Int, _ i: Int) -> Double {
    1.95 + 0.92 * Double(i) + 0.38 * hashCell(seed, 135 + i)
  }

  static func draw(
    age t: Double, frame: Frame, seed id: Int, grid: SceneGrid, plot: SceneEvent.Plot
  ) {
    guard t >= 0, frame.moment.solar != nil else { return }
    let approachDuration = 7.2, departureDuration = 4.0
    let rest = t - approachDuration
    let flight = rest - (4 + 1.6 * hashCell(id, 93))
    guard flight < departureDuration else { return }
    let h = frame.moment.scene
    let dry = frame.weather.clear + frame.weather.cloud
    let light = ease(6, 7, h) * ease(20.5, 19, h) * ease(0.85, 1, dry)
      * ease(7, 4, hypot(frame.wind, frame.towardViewer))
    guard light > 0 else { return }

    let perch = 190 + Int(5 * hashCell(id, 92))
    var x = perch, y = grid.extraSky + 115
    // A three-pixel silhouette with a single movable head or wing pixel.
    let accent: (x: Int, y: Int)?
    if rest < 0 || flight >= 0 {
      // Coast over the ridge, brake just above the tiles and climb steeply
      // enough on takeoff to clear the chimney before passing it.
      let approach = rest < 0
      let p = approach ? -rest / approachDuration : flight / departureDuration
      let distance = approach ? -Double(perch + 5) * p * (0.12 + p * (1.24 - 0.36 * p))
        : Double(280 - perch - 2 * (hops(id) % 2)) * p * (0.34 + 0.66 * p)
      let height = approach ? 59 * ease(0, 0.64, p) : 55 * p * (2 - p)
      x += Int(distance.rounded()) + (approach ? 0 : 2 * (hops(id) % 2))
      y -= Int(height.rounded())
      // Quicker beats when braking or lifting off, a glide during approach.
      let local = approach ? rest : flight
      let beat = wrap(local * 4.3 + 0.62*tanh(local*2.7),1)
      if p < 0.045 {
        accent = (0, -1)
      } else if approach && (0.31...0.59).contains(p) {
        accent = nil
      } else {
        accent = beat < 0.3 ? (0, -1) : (0.5...0.8).contains(beat) ? (0, 1) : nil
      }
    } else {
      var crouch = false
      for i in 0..<hops(id) {
        let phase = rest - hop(id, i)
        let progress = sat(phase / 0.28)
        x += (i == 0 ? 1 : -1) * Int((2 * progress).rounded())
        y -= Int((8 * progress * (1 - progress)).rounded())
        if (-0.13...0).contains(phase) { crouch = true }
      }
      let bracing = frame.gust.at(x: Double(x) / 276, row: 0) > 0.62
      if bracing || rest < 0.16 || flight > -0.15 || crouch {
        accent = nil
      } else {
        let look = rest - 0.65 - 0.45 * hashCell(id, 138)
        accent = ((0...0.77).contains(look) ? -1 : 1, -1)
      }
    }

    for px in (x - 1)...(x + 1) where (0..<276).contains(px) {
      plot(px, y, px == x ? .feather : .dark, light)
    }
    if let accent, (0..<276).contains(x + accent.x) {
      plot(x + accent.x, y + accent.y, .dark, light)
    }
  }
}
