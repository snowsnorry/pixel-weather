import Foundation

/// Source pixels, shared by the animated scene and the widget's resting frame.
struct Rain {
  typealias Span = (_ x: Int, _ y: Int, _ width: Int, _ opacity: Double) -> Void

  private let grid: SceneGrid
  private let frozen: Bool
  private let boat: BoatPose
  private let intensity, time, slope, gust: Double

  init(grid: SceneGrid, frame: Frame, motion: SceneMotion, boat: BoatPose? = nil) {
    self.boat = boat ?? BoatPose(frame: motion.applying(to: frame), grid: grid,
      wind: min(1, hypot(frame.wind, frame.towardViewer) / 14))
    self.grid = grid
    intensity = frame.weather.drops
    frozen = frame.frozen
    time = motion.elapsed
    slope = 0.62 * tanh(motion.horizontal / 8)
    gust = 0.62 * tanh(motion.wind / 8) - slope
  }

  func draw(points: [(Double, Double, Double, Double)], span: Span) {
    let count = min(Double(points.count), Double(grid.height) * 0.9 * intensity)
    for i in 0..<Int(ceil(count)) {
      let (a, phase, size, depth) = points[i]
      let visibility = sat((count - Double(i)) / 5)
      let surface = grid.shore + 8 + Int(depth * Double(grid.lake - 26))
      let speed = 118 + 86 * size + 72 * depth
      let flight = Double(surface) / speed
      // Give each descent a new destination. Keep the clock independent of
      // wind and rainfall so a gust or timeline change cannot move a ring.
      let period = flight + 0.38
      let cycle = time / period + phase
      let age = (cycle - floor(cycle)) * period - flight
      let x = Int(wrap(a + hashCell(i, Int(cycle)), 1) * 276)
      let power = visibility * (0.25 + 0.38 * depth + 0.37 * size)
      if age < 0 {
        // Anchor the leading pixel to the impact point and trail uphill.
        let gap = Int((-age * speed).rounded())
        let length = 1 + Int((2 + 5.5 * intensity) * (0.32 + 0.68 * size + 0.5 * depth))
        // Limit gust displacement so the upper sky does not swing as a sheet.
        let tilt = slope * (1.1 - 0.22 * size)
        let push = gust * Double(min(gap, 42))
        for j in 0..<length {
          let y = surface - gap - j
          if y < 0 { break }
          let column = Double(x) - (tilt * Double(gap + j) + push).rounded()
          let alpha = power * (j < (length + 1) / 2 ? 0.83 : 0.5)
          span(Int(wrap(column, 276)), y, 1, alpha)
        }
      } else if !frozen {
        ripple(x: x, y: surface, age: age, depth: depth, power: power, span: span)
      }
    }
    if !frozen && intensity > 0.12 {
      // The eaves overhang the walls by two pixels. Drops stop at the sill.
      for x in [178, 220] {
        let interval = 0.84 + hashCell(x, 5) * 0.7
        let age = wrap(time + hashCell(x, 6) * interval, interval)
        if age < 0.32 {
          let fall = sat((age - 0.12) / 0.2)
          let y = grid.shore - 14 + Int(10 * fall * fall)
          let light = ease(0.12, 0.62, intensity) * ease(0, 0.12, age)
          span(x, y, 1, light * 0.82)
          if fall > 0.5 { span(x, y - 1, 1, light * 0.44) }
        }
      }
    }
  }

  private func ripple(x: Int, y: Int, age: Double, depth: Double, power: Double, span: Span) {
    // Leave room for the moving reeds, the near bank and the boat at peak lift.
    if boat.covers(x, y, margin: 7) { return }
    let water: Range<Int>
    switch grid.height - y {
    case ..<27: water = 99..<188
    case ..<40: water = 70..<235
    case ..<48: water = 52..<235
    case ..<70: water = 52..<268
    default: water = 8..<268
    }
    guard water.contains(x) else { return }
    let downpour = ease(0.65, 1, intensity)
    let p = age / (0.24 + depth * 0.14 - downpour * 0.09)
    guard p < 1 else { return }
    let light = power * (1 - 0.32 * downpour) * ease(1, 0.14, p)
    if p < 0.14 {
      span(x, y, 1, light)
      return
    }
    // A foreshortened ring with a brighter near edge, drawn as short runs.
    let r = 1 + Int(((2 + 5 * depth) * (1 - sq(1 - p))).rounded())
    let h = r >= 6 ? 2 : 1
    let edge = r >= 4 ? 2 : 1
    span(x - r, y, edge, light * 0.8)
    span(x + r - edge + 1, y, edge, light * 0.8)
    let half = r - edge - h + 1
    if h == 2 {
      for dy in [-1, 1] {
        span(x - r + 1, y + dy, 2, light * 0.65)
        span(x + r - 2, y + dy, 2, light * 0.65)
      }
    }
    span(x - half, y - h, 2 * half + 1, light * 0.5)
    span(x - half, y + h, 2 * half + 1, light)
  }
}
