import Foundation

/// Windblown powder on the frozen lake and on the summit.
struct DriftingSnow {
  private let motion: SceneMotion
  private let amount, steady, gale, across, depth: Double

  init?(frame: Frame, motion: SceneMotion) {
    guard frame.frozen, frame.temperature < 0, motion.elapsed > 0 else { return nil }
    let speed = hypot(motion.horizontal, motion.towardViewer)
    let target = hypot(frame.wind, frame.towardViewer)
    guard target > 4 else { return nil }
    // Let airborne snow settle during a sudden reversal instead of
    // rotating the entire texture across the ice.
    let alignment = (frame.wind * motion.horizontal + frame.towardViewer * motion.towardViewer)
      / (target * max(1, speed))
    let dry = 1 - sat(frame.weather.rain + frame.weather.storm)
    amount = ease(0, -3, frame.temperature) * dry * ease(4, 9, min(speed, target))
      * ease(0.7, 0.98, alignment)
    guard amount > 0 else { return nil }
    steady = ease(6, 18, speed) * 0.75
    gale = ease(11, 23, speed)
    across = motion.horizontal / speed
    depth = motion.towardViewer / speed
    self.motion = motion
  }

  // Peel snow off the crest and the downwind shoulder. Lower on the
  // slope the grains settle sooner, leaving a broken, tapered fan.
  func drawSummit(
    landscape: Landscape, frame: Frame, plot: (_ x: Int, _ y: Int, _ opacity: Double) -> Void
  ) {
    let wind = abs(motion.horizontal)
    guard wind > 6 else { return }
    let h = frame.moment.scene
    let daylight = ease(4.5, 6.5, h) * ease(21.75, 19.75, h)
    let strength = amount * ease(6, 11, wind) * (0.25 + 0.75 * daylight)
      * (1 - 0.6 * frame.weather.flakes)
    guard strength > 0.04 else { return }

    let direction = across > 0 ? 1 : -1
    let crest = across > 0 ? 96 : 95
    let reach = (21 + 7 * gale) * abs(across)
    for i in 0..<18 {
      let offset = i % 9
      let origin = crest + direction * offset
      let slope = Double(offset) / 8
      let p = wrap(hashCell(i, 81) + motion.snowTravel / (56 + 23 * hashCell(i, 82)), 1)
      let gust = motion.gust.at(x: Double(origin) / 276, row: 0, lag: p * 0.32)
      let opacity = strength * gust * ease(0, 0.09, p) * ease(1, 0.24, p)
      guard opacity > 0.04 else { continue }
      let distance = Int((reach * (1 - 0.48 * slope) * p).rounded())
      let x = origin + direction * distance
      let lift = (2 + 4 * hashCell(i, 83)) * p * (2 - p) - (3 + 3 * slope) * p * p
      let y = landscape.skyline(at: origin) - Int(lift.rounded())
      plot(x, y, 0.68 * opacity)
      if distance > 0 && i % 3 == 0 { plot(x - direction, y, 0.35 * opacity) }
    }
  }

  private struct Row {
    let y: Int
    let z, fade, scale, v, rows: Double

    init(_ y: Int, grid: SceneGrid) {
      self.y = y
      rows = Double(grid.lake)
      z = Double(y - grid.shore) / rows
      fade = ease(0, 0.13, z) * ease(0.84, 0.65, z)
      // Project onto the ice before advecting the texture. A gust covers
      // fewer pixels in the distance than it does near the viewer.
      scale = 0.55 + 0.65 * z
      v = 6 * rows * log(1 + z * 1.15) - 2.4 * rows
    }
  }

  private func sample(x: Int, row: Row) -> (density: Double, visible: Bool) {
    let z = row.z, fade = amount * row.fade, rows = row.rows
    let scale = row.scale, v = row.v, travel = motion.snowTravel
    let pressure = motion.gust.at(x: Double(x) / 276, row: z)
    let lift = fade * (steady + (1 - steady) * pressure)
    guard lift > 0.04 else { return (0, false) }
    let u = (Double(x) - 138) / scale
    let along = u * across + v * depth
    let cross = v * across - u * depth
    let slow = along - travel * 0.58
    let fast = along - travel

    // Two fixed lips of snow on the near banks feed downwind ribbons.
    // Curl increases just past each lip, then disperses over the ice.
    let bank = across > 0 ? 34.0 : 242.0
    let reach = (Double(x) - bank) * across
    let source = across > 0 ? 0.53 : 0.57
    let wake = sq(across) * ease(-12, 8, reach) * ease(172, 20, reach)
    let bend = noise(slow / 64, cross / 39) - 0.5
    let stream = cross + bend * (12 + 15 * wake)
    let crest = z - source - (reach * depth * 0.23 + bend * 6) / rows
    let plume = wake * sat(1 - sq(crest * rows / (3 + 0.035 * max(0, reach))))
    let sheet = noise(slow / 82, stream / 23)
    let strand = noise(fast / 45, stream / 4.5)
    let edge = noise((fast - travel * 0.24) / 10, stream / 2.5)
    let veil = (0.08 + 0.27 * gale) * ease(0.39, 0.88, sheet)
    let thread = ease(0.56, 0.86, strand * 0.7 + edge * 0.3)
    let density = lift * (veil + thread * (0.34 + sheet + plume) + plume * 0.16)
    // The dust uses the landscape's fixed dither. Denser strands
    // break into short runs of adjacent pixels moving with the wind.
    let grain = noise(fast / 5, cross / 3)
    let threshold = mix(Artwork.shared.screen(x, row.y), grain, thread)
    return (density, density > 0.04 + threshold)
  }

  // Sample the continuous layer before dithering so a glint dims smoothly
  // as the edge of a plume passes over its crystal.
  func density(x: Int, y: Int, grid: SceneGrid) -> Double {
    guard y > grid.shore, y < grid.height else { return 0 }
    return sample(x: x, row: Row(y, grid: grid)).density
  }

  /// Lift selected pixels by one winter palette step, or two for a grain.
  func draw(grid: SceneGrid, plot: (Int, Int, Int) -> Void) {
    let rows = Double(grid.lake)
    let travel = motion.snowTravel
    for y in (grid.shore + 1)..<grid.height {
      let row = Row(y, grid: grid)
      guard row.fade * amount > 0.01 else { continue }
      for x in 0..<276 where sample(x: x, row: row).visible {
        plot(x, y, 1)
      }
    }

    // Isolated grains skip a few pixels above the sheet, then settle.
    for i in 0..<Int(rows * 0.75) {
      let p = wrap(hashCell(i, 61) + travel / (53 + hashCell(i, 62) * 37), 1)
      let z = 0.13 + 0.54 * hashCell(i, 63)
      let x = hashCell(i, 64) * 276 + across * (p - 0.5) * 72 * (0.55 + 0.65 * z)
      let pressure = motion.gust.at(x: x / 276, row: z)
      let lift = amount * (steady + (1 - steady) * pressure)
      let arc = 4 * p * (1 - p)
      guard lift * arc > 0.16 + 0.55 * hashCell(i, 65) else { continue }
      let y = rows * z + depth * (p - 0.5) * 15 - (2 + 5 * z) * lift * arc
      let px = Int(x.rounded()), py = Int(y.rounded())
      if (0..<276).contains(px), (1..<grid.lake).contains(py) {
        plot(px, grid.shore + py, 2)
      }
    }
  }
}
