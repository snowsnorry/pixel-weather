import Foundation

/// One deterministic storm event. The clock drives the light, while the
/// event number alone sets the path so a return stroke retraces the channel.
struct Lightning: Equatable {
  enum Kind { case fork, cloud, distant }
  static let firstStrike = 0.78
  static let highlight: UInt32 = 0xffff_f7eb
  let kind: Kind
  private let event: Int
  private let light, current: Double

  init?(time: Double, storm: Double) {
    guard storm > 0.55, time > 0 else { return nil }
    // Jitter within non-overlapping slots. The first strike also fits in
    // the widget transition, with time to fade before the resting frame.
    event = Int(time / 4.25)
    let delay = event == 0 ? Self.firstStrike : 0.35 + 2.45 * hashCell(event, 1)
    let age = time - Double(event) * 4.25 - delay
    guard age >= 0, age < 0.55 else { return nil }
    let roll = hashCell(event, 3)
    kind = roll < 0.22 ? .distant : roll < 0.48 ? .cloud : .fork
    let power = ease(0.55, 0.95, storm) * (0.7 + 0.3 * hashCell(event, 8))
    let peak = kind == .fork ? 0.065 : 0.13
    let first = ease(0, peak, age) * ease(kind == .fork ? 0.26 : 0.45, peak, age)
    let echo = kind == .fork && hashCell(event, 4) < 0.55
      ? 0.74 * ease(0.17, 0.24, age) * ease(0.41, 0.24, age) : 0
    light = power * (max(first, echo) + 0.15 * ease(0, 0.1, age) * ease(0.55, 0.1, age))
    current = power * max(first * ease(0.23, 0.1, age), echo)
  }

  /// Light the terrain before the lake samples it. A distant flash is
  /// behind the summit, and a sheet flash stays inside the cloud deck.
  func illuminate(_ tone: inout [Double], materials: [UInt8], grid: SceneGrid) {
    let position = hashCell(event, 7)
    let target = kind == .distant ? 72 + 52 * position : 28 + position * 220
    let origin = min(250, max(26, target + (hashCell(event, 5) - 0.5) * 118))
    let top = Double(grid.header)
    let span = Double(grid.shore - grid.header)
    let start = top + span * (0.12 + 0.15 * hashCell(event, 6))
    let center = kind == .distant ? Double(grid.shore - 72) : start + 0.14 * span
    let focus = kind == .fork ? mix(origin, target, 0.35) : target
    let radius = kind == .distant ? 47.0 : 68.0
    let spread = (0..<276).map { exp(-sq((Double($0) - focus) / radius)) }
    let height = kind == .distant ? 35 : span * (kind == .cloud ? 0.21 : 0.47)
    let brightness = light * (kind == .fork ? 1 : 1.28)
    for y in max(1, grid.header)..<grid.shore {
      let row = Double(y)
      let glow = brightness * exp(-sq((row - center) / height)) * ease(top, top + 16, row)
      for x in 0..<276 {
        let i = y * 276 + x
        let strength = spread[x] * glow
        let m = materials[i]
        if m == 0 {
          // Keep the cloud texture visible through the flash.
          tone[i] += strength * (1.45 - 0.24 * tone[i])
        } else if (1...4).contains(m) {
          let side = x < Int(focus) ? 1 : -1
          let edge = materials[i - 276] != m || (x > 0 && x < 275 && materials[i + side] != m)
          let rim = edge ? 0.8 : 0.12
          tone[i] += rim * (strength + (kind == .fork ? 0.42 * light : 0))
        }
      }
    }
    guard kind == .fork, current > 0 else { return }
    strike(&tone, materials: materials, grid: grid, from: (origin, start), to: target)
  }

  private typealias Point = (x: Double, y: Double)

  // Subdivide the channel with decreasing displacement, then split off
  // thinner, fading branches at vertices of the same polyline.
  private func strike(
    _ tone: inout [Double], materials: [UInt8], grid: SceneGrid, from origin: Point, to target: Double
  ) {
    var seed = 12
    func random() -> Double {
      seed += 1
      return hashCell(event, seed)
    }
    func trace(_ a: Point, _ b: Point, depth: Int, power: ClosedRange<Double> = 1...1) {
      let branch = power.upperBound < 1
      let dx = b.x - a.x, dy = b.y - a.y
      if depth > 0 {
        let bend = (random() - 0.5) * (depth == 5 || depth == 6 ? 0.72 : 0.46)
        let mid = (x: a.x + dx / 2 + dy * bend, y: a.y + dy / 2 - dx * bend)
        let half = (power.upperBound + power.lowerBound) / 2
        trace(a, mid, depth: depth - 1, power: half...power.upperBound)
        if !branch && (depth == 5 || (depth == 4 && random() < 0.65)) {
          let reach = (random() < 0.5 ? -1.0 : 1.0) * (15 + 26 * random())
          let end = (mid.x + reach, mid.y + 10 + 32 * random())
          trace(mid, end, depth: 4, power: 0.38...0.81)
        }
        trace(mid, b, depth: depth - 1, power: power.lowerBound...half)
        return
      }
      let steps = max(1, Int(ceil(max(abs(dx), abs(dy)))))
      for j in 0...steps {
        let u = Double(j) / Double(steps)
        let x = Int((a.x + dx * u).rounded()), y = Int((a.y + dy * u).rounded())
        guard (0..<276).contains(x), (grid.header..<grid.shore).contains(y) else { continue }
        let i = y * 276 + x
        guard materials[i] == 0 else { continue }
        let energy = current * ease(origin.y, origin.y + 12, Double(y)) * power.upperBound
        tone[i] = max(tone[i], 5.4 * energy)
        if !branch {
          for k in max(0, x - 3)...min(275, x + 3) where materials[y * 276 + k] == 0 {
            let neighbor = y * 276 + k
            tone[neighbor] = max(tone[neighbor], (3.3 - 0.48 * Double(abs(k - x))) * energy)
          }
        }
      }
    }
    trace(origin, (target, Double(grid.shore)), depth: 7)
  }
}
