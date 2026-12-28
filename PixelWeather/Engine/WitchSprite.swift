import Foundation

/// A distant rider sitting sidesaddle on the same half-pixel grid as the fisher.
enum WitchSprite {
  static let duration = 15.0

  // Coverage in thirds preserves the narrow profile and windblown strands
  // on the fine grid. The broom handle occupies one complete row.
  private static let rows = [
    "..................121............",
    "................133332...........",
    "..........11..23333333...........",
    ".......223333333333333...........",
    ".......133333333312332...........",
    ".....123333333.21.33.............",
    "...121.2331.12...333.............",
    "........1211....23332............",
    "................23333............",
    "................333321...........",
    "...............2333..31..........",
    ".............2333331..32.........",
    "2321.......13333333333332........",
    ".333332....333333333333323.......",
    "333333333333333333333333333333333",
    ".33331...23333333...233..........",
    "331...2333333331..2332...........",
    ".....12333332...1332.............",
    "......221......233...............",
    "..............231................",
    "..............31.................",
    "..............13.................",
    "................2................",
  ].map { row in row.map { $0.wholeNumberValue ?? 0 } }

  private static func filled(_ x: Int, _ y: Int) -> Bool {
    rows.indices.contains(y) && rows[y].indices.contains(x) && rows[y][x] >= 2
  }

  private static let silver = [
    0x23314a, 0x34445b, 0x45566d, 0x56687e, 0x677b90, 0x788da1, 0x899fb3, 0x9ab2c4, 0xabc4d6,
  ]

  // Only the edge facing the light catches silver. Fine strands and
  // gaps between strands get less light than the outer contour.
  private static func rim(_ i: Int, _ j: Int, dx: Double, dy: Double) -> Double {
    let distance = max(0.01, hypot(dx, dy))
    func edge(_ x: Int, _ y: Int, _ facing: Double) -> Double {
      guard !filled(i + x, j + y) else { return 0 }
      let light = filled(i - x, j - y) ? facing : 0.3 + 0.2 * facing
      return filled(i + 2 * x, j + 2 * y) ? light * 0.5 : light
    }
    let horizontal = edge(dx > 0 ? 1 : -1, 0, abs(dx) / distance)
    let vertical = edge(0, dy > 0 ? 1 : -1, abs(dy) / distance)
    return max(horizontal, vertical)
  }

  static func fly(age: Double, seed: Int, frame: Frame, landscape: Landscape, plot: LakePose.Plot) {
    guard (0..<duration).contains(age) else { return }
    let moon = landscape.moonDisk(for: frame)
    guard moon.alpha > 0 else { return }
    let right = hashCell(seed, 233) < 0.5
    let margin = rows[0].count / 2 + 1
    let travel = Int((Double(552 + 2 * margin) * age / duration).rounded())
    let x = right ? travel - margin : 551 + margin - travel
    // SkyDisk uses half-resolution coordinates. Stay level with the center
    // of the painted moon and pass behind any intervening mountain or trees.
    let y = Int(4 * moon.y) + 2
    draw(x: x, y: y, right: right, moon: moon, phase: MoonPhase(frame)) { px, py, ink, alpha in
      guard (0..<552).contains(px), py >= 2 * landscape.grid.header,
        py < 2 * landscape.skyline(at: px / 2) else { return }
      plot(px, py, ink, alpha)
    }
  }

  static func draw(x: Int, y: Int, right: Bool, moon: SkyDisk, phase: MoonPhase, plot: LakePose.Plot) {
    let center = rows[0].count / 2
    let top = y - rows.count / 2
    for (j, row) in rows.enumerated() {
      let py = top + j
      let dy = moon.y - unit(py / 2)
      for i in row.indices where row[i] > 0 {
        let px = x + (right ? i - center : center - i)
        let dx = moon.x - unit(px / 2)
        let color: Int
        if dx * dx + dy * dy <= moon.r * moon.r
          && phase.light(dx: -dx, dy: -dy, radius: moon.r) >= 0.5
        {
          color = 0x080e21
        } else {
          let light = moon.alpha * rim(i, j, dx: right ? dx : -dx, dy: dy)
          color = silver[Int((sat(light) * Double(silver.count - 1)).rounded())]
        }
        plot(px, py, color, Double(row[i]) / 3)
      }
    }
  }
}

extension Landscape {
  func summitFire(frame: Frame, motion: SceneMotion, plot: LakePose.Plot) {
    let w = frame.weather
    guard frame.lakeTime?.walpurgis == true, frame.moment.night,
      w.rain == 0, w.storm == 0, w.drops == 0 else { return }

    // One source pixel on the eastern shoulder, just below the peak.
    let x = 99
    let y = skyline(at: x) - 1
    let time = motion.elapsed
    let flicker = hashCell(Int(time * 6), x)
    plot(x, y, flicker < 0.4 ? 0xff853c : 0xffc15b, 0.82 + 0.18 * flicker)
    // Scale the chimney's wind and gusts to a few pixels at the tip of the wisp.
    let lean = motion.smokeLean / 22
    let sway = max(0.55, 1.2 - 0.5 * abs(lean))
    for rise in 1...8 {
      let height = Double(rise)
      let bend = lean + sway * sin(time * 1.6 - height * 0.7)
      let drift = Int((bend * height / 8).rounded())
      let opacity = (1 - height / 9) * (0.20 + 0.06 * sin(time * 3 - height))
      plot(x + drift, y - rise, 0xc3cfdb, opacity)
    }
  }
}
