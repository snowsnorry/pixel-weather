import Foundation

/// Brief details drawn at particle speed on the landscape's 276-column grid.
struct SceneEvent {
  enum Ink { case light, dark }
  typealias Plot = (_ x: Int, _ y: Int, _ ink: Ink, _ opacity: Double) -> Void

  private let age: Double
  private let id: Int
  private let meteor: Bool
  private let strength: Double

  init?(time: Double, frame: Frame, seed: Int) {
    // Jitter a 65-second interval by up to 25 seconds. Keep the two
    // windows separate so scrubbing cannot turn a jump into a meteor.
    meteor = frame.moment.night
    let clock = time - (meteor ? 7 : 14)
    guard clock >= 0 else { return nil }
    let cycle = Int(clock / 65)
    id = seed + cycle
    age = clock - Double(cycle) * 65 - hashCell(id, 17) * (cycle == 0 ? 5 : 25)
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
      jump(grid: grid, direction: direction, plot: plot)
    }
  }

  private func jump(grid: SceneGrid, direction: Int, plot: Plot) {
    // Clear of the boat, pier and reeds, even in the shortest landscape.
    let left = hashCell(id, 25) < 0.3
    let center = left ? 78 + Int(hashCell(id, 23) * 7) : 150 + Int(hashCell(id, 23) * 58)
    let depth = left ? 0.44 : 0.44 + 0.1 * hashCell(id, 24)
    let surface = grid.shore + Int(Double(grid.lake) * depth)
    let distance = 24
    let launch = center - direction * distance / 2
    let landing = center + direction * distance / 2
    let flight = 0.68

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
    for (row, line) in body.enumerated() {
      for (column, pixel) in line.enumerated() where pixel != " " {
        let dx = column - 5
        let px = x + direction * dx
        let py = y + row - 2 - Int((Double(dx) * pitch).rounded())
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

/// A sparrow visits the ridge of the cabin roof between pond events.
enum RoofBird {
  static func draw(
    time: Double, frame: Frame, seed: Int, grid: SceneGrid, plot: SceneEvent.Plot
  ) {
    guard time >= 26, frame.moment.solar != nil else { return }
    // Pond events finish by second 41 of each 65-second cycle (21 on the first).
    let cycle = Int(time / 130)
    let id = seed + cycle
    let start = cycle == 0 ? 26 + 25 * hashCell(id, 91) : 43 + 17 * hashCell(id, 91)
    let t = time - Double(cycle) * 130 - start
    guard t >= 0 else { return }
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
        : Double(278 - perch) * p * (0.34 + 0.66 * p)
      let height = approach ? 59 * ease(0, 0.64, p) : 55 * p * (2 - p)
      x += Int(distance.rounded()) + (approach ? 0 : 2)
      y -= Int(height.rounded())
      let beat = wrap((approach ? rest : flight) * 4.5, 1)
      if p < 0.045 {
        accent = (0, -1)
      } else if approach && (0.31...0.59).contains(p) {
        accent = nil
      } else {
        accent = beat < 0.3 ? (0, -1) : (0.5...0.8).contains(beat) ? (0, 1) : nil
      }
    } else {
      let hop = sat((rest - 2.25) / 0.28)
      x += Int((2 * hop).rounded())
      y -= Int((8 * hop * (1 - hop)).rounded())
      if rest < 0.16 || flight > -0.15 || (2.12...2.25).contains(rest) {
        accent = nil
      } else {
        accent = ((0.85...1.62).contains(rest) ? -1 : 1, -1)
      }
    }

    for px in (x - 1)...(x + 1) where (0..<276).contains(px) {
      plot(px, y, .dark, light)
    }
    if let accent, (0..<276).contains(x + accent.x) {
      plot(x + accent.x, y + accent.y, .dark, light)
    }
  }
}
