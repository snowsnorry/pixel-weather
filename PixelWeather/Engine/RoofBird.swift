import Foundation

/// One visit, sampled by the scheduler, renderer and Debug controls from the same seed.
struct RoofBird {
  enum Behavior: CaseIterable {
    case curious, rest, hurry, preen, peek, flyby
  }

  let seed: Int

  var behavior: Behavior {
    switch hashCell(seed, 301) {
    case ..<0.30: .curious
    case ..<0.55: .rest
    case ..<0.70: .hurry
    case ..<0.85: .preen
    case ..<0.95: .peek
    default: .flyby
    }
  }

  var cooldown: Double { 20 + 15 * hashCell(seed, 314) }
  var fromRight: Bool { hashCell(seed, 302) >= 0.5 }
  var toRight: Bool { hashCell(seed, 303) < 0.5 }
  var approach: Double { fromRight ? 4.4 : 7.2 }
  var departure: Double { toRight ? 4 : 6.4 }
  var stay: Double {
    let variation = hashCell(seed, 93)
    switch behavior {
    case .curious: return 4 + 1.6 * variation
    case .rest: return 10 + 10 * variation
    case .hurry: return 0.35 + 0.45 * variation
    case .preen: return 5 + 2 * variation
    case .peek: return 4 + 2 * variation
    case .flyby: return 0
    }
  }
  var duration: Double { approach + stay + departure }

  private var perch: Int { behavior == .peek ? 192 : 190 + Int(5 * hashCell(seed, 92)) }
  private var glances: Gestures { Gestures(seed, 306, 2...4, 1..<(stay - 1)) }
  var hops: Int {
    switch behavior {
    case .curious: 1 + Int(2 * hashCell(seed, 134))
    case .peek: 2
    default: 0
    }
  }
  func hop(_ i: Int) -> Double {
    (behavior == .peek ? 0.7 : 1.95) + 0.92 * Double(i) + 0.38 * hashCell(seed, 135 + i)
  }

  var stops: [Double] {
    var poses: [Double]
    switch behavior {
    case .curious:
      poses = [0.4, 1.2] + (0..<hops).map { hop($0) + 0.14 } + [stay - 0.3]
    case .rest: poses = [0.4] + glances.stops(after: 0.25) + [stay - 0.3]
    case .hurry: poses = [stay / 2]
    case .preen: poses = [0.4, 1.5, 2.3, 3.2, 3.85, 4.5]
    case .peek: poses = [0.4, hop(0) + 0.14, hop(1) + 0.14, 2.9, stay - 0.3]
    case .flyby: poses = [0]
    }
    return [approach * 0.55] + poses.map { approach + $0 } + [duration - departure * 0.5]
  }

  private typealias Accent = (x: Int, y: Int)

  // Both legs start at the ridge when sampled outwards. The shorter right
  // leg crosses the chimney, so gain height before covering much distance.
  private func fly(
    _ time: Double, arriving: Bool, gust: Gust, x: inout Int, y: inout Int
  ) -> Accent? {
    let p = time / (arriving ? approach : departure)
    let right = arriving ? fromRight : toRight
    let edge = right ? 280 : -5
    let progress = arriving ? p * (0.12 + p * (1.24 - 0.36 * p)) : p * (0.34 + 0.66 * p)
    x += Int((Double(edge - x) * progress).rounded())

    let altitude = 44 + 26 * hashCell(seed, arriving ? 304 : 305)
    let rise = arriving ? ease(0, 0.54 + 0.22 * hashCell(seed, 311), p) : p * (2 - p)
    let lift = gust.at(x: Double(x) / 276, row: 0) * ease(0, 0.25, p)
    let height = mix(behavior == .flyby ? 6 : 0, altitude, rise) + 3 * lift
    y -= Int(height.rounded())

    // Extend the glide in an updraft. Brake and beat faster near the tiles.
    let glideEnd = 0.45 + 0.28 * hashCell(seed, 312) + 0.1 * lift
    if arriving && (0.31...glideEnd).contains(p) { return nil }
    if height < 0.5 { return (0, -1) }
    let beat = wrap(time * 4.3 + 0.62 * tanh(time * 2.7), 1)
    return beat < 0.3 ? (0, -1) : (0.5...0.8).contains(beat) ? (0, 1) : nil
  }

  private func sit(_ time: Double, gust: Gust, x: inout Int, y: inout Int) -> Accent? {
    var crouch = false
    for i in 0..<hops {
      let phase = time - hop(i)
      let progress = sat(phase / 0.28)
      let direction = behavior == .curious && i == 0 ? 1 : -1
      x += direction * Int((2 * progress).rounded())
      y -= Int((8 * progress * (1 - progress)).rounded())
      if (-0.13...0).contains(phase) { crouch = true }
    }
    if crouch || time < 0.16 || time > stay - 0.15 || gust.at(x: Double(x) / 276, row: 0) > 0.62 {
      return nil
    }
    let facing = fromRight ? -1 : 1
    switch behavior {
    case .curious:
      let look = time - 0.65 - 0.45 * hashCell(seed, 138)
      return ((0...0.77).contains(look) ? -1 : 1, -1)
    case .rest:
      return (glances.active(at: time, for: 0.85) ? -facing : facing, -1)
    case .preen:
      // Turn back, tuck the bill into the wing twice, then shake out the feathers.
      switch time {
      case 1.2..<1.9, 2.8..<3.45: return (-facing, -1)
      case 1.9..<2.45, 3.45..<3.7: return (0, -1)
      case 3.7..<4.25: return Int(time * 12).isMultiple(of: 2) ? (0, -1) : nil
      default: return (facing, -1)
      }
    case .peek:
      // Lean over the last tile, leaving the feet on the ridge.
      if (2.65..<(stay - 0.55)).contains(time) {
        x -= 1
        return nil
      }
      return (-1, -1)
    case .hurry, .flyby: return (toRight ? 1 : -1, -1)
    }
  }

  func draw(age t: Double, frame: Frame, grid: SceneGrid, plot: SceneEvent.Plot) {
    guard t >= 0, t < duration, frame.moment.solar != nil else { return }
    let h = frame.moment.scene
    let dry = frame.weather.clear + frame.weather.cloud
    let light = ease(6, 7, h) * ease(20.5, 19, h) * ease(0.85, 1, dry)
      * ease(7, 4, hypot(frame.wind, frame.towardViewer))
    guard light > 0 else { return }

    var x = perch, y = grid.extraSky + 115
    let rest = t - approach
    let accent: Accent?
    if rest < 0 {
      accent = fly(-rest, arriving: true, gust: frame.gust, x: &x, y: &y)
    } else if rest < stay {
      accent = sit(rest, gust: frame.gust, x: &x, y: &y)
    } else {
      x += behavior == .peek ? -4 : 2 * (hops % 2)
      accent = fly(rest - stay, arriving: false, gust: frame.gust, x: &x, y: &y)
    }

    for px in (x - 1)...(x + 1) where (0..<276).contains(px) {
      plot(px, y, px == x ? .feather : .dark, light)
    }
    if let accent, (0..<276).contains(x + accent.x) {
      plot(x + accent.x, y + accent.y, .dark, light)
    }
  }
}
