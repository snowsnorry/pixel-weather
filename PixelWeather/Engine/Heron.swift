import Foundation

/// Source pixels relative to the feet. The left reeds stay anchored to the bottom
/// of the artwork, even when a taller layout adds water between the two banks.
enum Heron {
  static let x = 56
  static let target = x + 19
  static func water(_ grid: SceneGrid) -> Int { grid.height - 39 }

  static func sprite(_ rows: [String], anchor: Int = 6) -> [(dx: Int, depth: Int, ink: Int)] {
    let colors = Dictionary(uniqueKeysWithValues: zip(
      "#msLCW*+".utf8, [0x142137, 0x293853, 0x526684, 0x91a3b6, 0xcacdd0, 0xffedcd, 0xffbf5b, 0x96472c]))
    return rows.enumerated().flatMap { j, row in
      row.utf8.enumerated().compactMap { i, key in
        colors[key].map { (i - anchor, rows.count - j, $0) }
      }
    }
  }

  static let waiting = sprite([
    "..........WWW",
    "........###W#C",
    "......##.sCWWW*****",
    ".........#CW..++",
    "........#CW",
    ".......#CW",
    ".......#CW",
    "........sCW",
    ".....sLLmCW",
    "....sLCLs#CW",
    "...sLLLssmCW",
    "..sLsssms#CW",
    ".smm##msLCW",
    "##..#mmssC",
    ".....#..m",
    ".....#..#",
    ".....#..#",
    "....m...#",
    "....#...#",
  ])

  private static let stalking = sprite([
    "...........####",
    "........#####W#W",
    ".........##LCWWW**",
    ".........#sC....++**",
    ".........#sW.......**",
    ".....ssLLmsW.........+",
    "....sLsssmLCW",
    "...sssssmm#CW",
    "..ssmmmmms#CW",
    ".smmm####sCW",
    "###..#mmssC",
    ".....#..m",
    ".....#...#",
    "....#....#",
    "....#.....#",
    "...#......#",
  ])

  private static let reaching = sprite([
    ".....ssLLm..####",
    "....sLsssmLCWW#W",
    "...sssssmm#CWWWW*",
    "..ssmmmmms#CW...+*",
    ".smmm####sCW.....+*",
    "###..#mmssC.......*",
    ".....#..m..........*",
    ".....#...#",
    "....#....#",
    "....#.....#",
    "...#......#",
  ])

  private static let striking = sprite([
    ".....ssLLm",
    "....sLsssmLC",
    "...sssssmm#CW",
    "..ssmmmmms#CWW",
    ".smmm####sCWWWW###",
    "###..#mmssC..CWWW#W",
    ".....#..m......CWWW*",
    ".....#...#.........+*",
    "....#....#..........*",
    "....#.....#..........*",
    "...#......#..........*",
  ])

  static func draw(
    grid: SceneGrid, age: Double, step: Int, hunting: Bool, strike: Double?,
    alert: Bool, pixel: LakePose.Plot
  ) {
    let foot = water(grid)
    let cx = x + step
    let shape: [(dx: Int, depth: Int, ink: Int)]
    switch strike ?? -1 {
    case -0.12 ..< 0, 0.18 ..< 0.32: shape = reaching
    case 0 ..< 0.18: shape = striking
    default: shape = hunting ? stalking : waiting
    }
    let cycle = Int(age / 9)
    let look = wrap(age, 9) - 2 - 3 * hashCell(cycle, 155)
    let glance = !hunting && !alert && (0..<1.6).contains(look)
    let phase = Int(age * 3) % 8
    let ripple = [0, 0, 1, -1, 0, 1, 0, -2]
    for (dx, depth, ink) in shape {
      let head = depth >= 16
      let col = cx + dx + (head && (glance || alert) ? 1 : 0)
      let lifting = step == 1 || step == 2
      let leg = lifting && depth <= 4 && (dx < 0) == (step == 1)
      let row = foot - depth + (head && glance ? 1 : 0) - (leg ? 1 : 0)
      pixel(col, row, ink, 1)
      if depth % 4 != 0 && (dx + 6 + depth * 3) % 9 != 0 {
        let offset = ripple[(depth + phase) % 8]
        pixel(col + offset, foot + (foot - row) * 3 / 4, ink, depth < 7 ? 0.39 : 0.25)
      }
    }
    ripples(x: cx, water: foot, pixel: pixel)
  }

  static func ripples(x cx: Int, water foot: Int, pixel: LakePose.Plot) {
    for i in -5...5 { pixel(cx + i, foot, 0x15243a, 0.70) }
    for i in [-8, -7, 6, 7, 8] { pixel(cx + i, foot, 0xffe6bf, 0.68) }
    for i in [-4, -3, -2, -1, 3, 4, 5] { pixel(cx + i, foot + 1, 0xffe6bf, 0.55) }
    for i in [-10, -9, 8, 9, 10, 11] { pixel(cx + i, foot + 2, 0xa4b4c5, 0.65) }
  }
}

extension LakePose {
  func drawHeron(grid: SceneGrid, pixel: Plot) {
    if let move = relocation, move.from.heron != move.to.heron {
      drawHeronFlight(
        out: move.from.heron ? move.age - 1.3 : .infinity,
        back: move.to.heron ? 4.5 - move.age : .infinity, grid: grid, pixel: pixel)
      return
    }
    guard plan.heron else { return }
    let foot = Heron.water(grid)
    if action == .perch {
      drawCrossing(grid: grid, pixel: pixel)
      return
    }
    if flushedHeron {
      let logs = Woodcutting(seed: seed)
      if age >= logs.alarm && age < logs.heronLanding + 1 {
        drawStartledHeron(logs, grid: grid, pixel: pixel)
        return
      }
    }

    let frog = frogNearHeron && leaps && (4.75..<8.25).contains(frogTime)
    let reach = jumpAge ?? 0
    let hunting = frog || heronWatching
    let advance = frog
      ? ease(4.75, 6.45, frogTime) * ease(8.25, 7.2, frogTime)
      : hunting ? ease(0.9, 1.53, reach) * ease(2.9, 2.2, reach) : 0
    let strike = heronStrikes ? reach - 1.8 : nil
    let passing = duckPose.map { ducks in
      let x = ducks.action == .mallards ? mallardRoute.x(0, age: ducks.age) : ducks.duckX
      return abs(x - Heron.x) < 21
    } ?? false
    Heron.draw(
      grid: grid, age: idleTime ?? age, step: Int((3 * advance).rounded()), hunting: hunting,
      strike: strike, alert: passing, pixel: pixel)
    if let t = strike, t >= 0 {
      if t < 0.18 { pixel(Heron.target, foot, 0xffbf5b, 1) }
      ring(x: Heron.target, y: foot, time: t, size: 8, pixel: pixel)
      scatter(x: Heron.target, y: foot + 1, time: t, spread: 13, pixel: pixel)
    }
  }
}
