import Foundation

/// Source pixels relative to the feet. The left reeds stay anchored to the bottom
/// of the artwork, even when a taller layout adds water between the two banks.
enum Heron {
  static let x = 56
  static let target = x + 19
  static func water(_ grid: SceneGrid) -> Int { grid.height - 39 }

  private static func sprite(_ rows: [String]) -> [(dx: Int, depth: Int, ink: Int)] {
    let colors = Dictionary(uniqueKeysWithValues: zip(
      "#msLCW*+".utf8, [0x142137, 0x293853, 0x526684, 0x91a3b6, 0xcacdd0, 0xffedcd, 0xffbf5b, 0x96472c]))
    return rows.enumerated().flatMap { j, row in
      row.utf8.enumerated().compactMap { i, key in
        colors[key].map { (i - 6, rows.count - j, $0) }
      }
    }
  }

  private static let waiting = sprite([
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
    for i in -5...5 { pixel(cx + i, foot, 0x15243a, 0.70) }
    for i in [-8, -7, 6, 7, 8] { pixel(cx + i, foot, 0xffe6bf, 0.68) }
    for i in [-4, -3, -2, -1, 3, 4, 5] { pixel(cx + i, foot + 1, 0xffe6bf, 0.55) }
    for i in [-10, -9, 8, 9, 10, 11] { pixel(cx + i, foot + 2, 0xa4b4c5, 0.65) }
  }
}

extension LakePose {
  func drawHeron(grid: SceneGrid, stamp: Stamp, pixel: Plot) {
    guard plan.heron else { return }
    let foot = Heron.water(grid)
    let p = perchProgress
    if p == 1 {
      let flare = (5.9..<6.95).contains(age)
      stamp(
        flare
          ? ["G....G...", ".G..G..PS", "..PPG.P..", "...GGP...", "...#.#...", "...#.#..."]
          : ["...PS", "..P..", "GGP..", ".GG..", ".#.#.", ".#.#."], 157, grid.shore - 1, true)
      return
    }
    if p > 0 {
      // Cross the variable depth of the lake before descending onto the boards.
      let x = Heron.x + Int((101 * p).rounded())
      let lift = 29 * sin(.pi * p)
      let depth = 30 * (1 - p) + Double(foot - grid.shore - 35) * ease(0.18, 0, p)
      let y = grid.shore - 1 + Int((depth - lift).rounded())
      flyingHeron(x, y, right: age < 6, near: p < 0.32, stamp: stamp)
      ring(x: Heron.x, y: foot, time: age - 0.35, size: 9, pixel: pixel)
      return
    }
    let logs = Woodcutting(seed: seed)
    if flushedHeron && age >= logs.alarm + 0.9 {
      let t = sat((age - logs.alarm - 0.9) / 3) * ease(logs.home + 2, logs.home - 1, age)
      let y = foot - 6 - Int(21 * t)
      flyingHeron(Heron.x - Int(76 * t), y, right: age >= logs.home - 1, near: true, stamp: stamp)
      ring(x: Heron.x, y: foot, time: age - logs.alarm - 0.9, size: 8, pixel: pixel)
      return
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
      strike: strike, alert: passing || (flushedHeron && age > logs.alarm), pixel: pixel)
    if let t = strike, t >= 0 {
      if t < 0.18 { pixel(Heron.target, foot, 0xffbf5b, 1) }
      ring(x: Heron.target, y: foot, time: t, size: 8, pixel: pixel)
      scatter(x: Heron.target, y: foot + 1, time: t, spread: 13, pixel: pixel)
    }
  }

  private func flyingHeron(_ x: Int, _ y: Int, right: Bool, near: Bool, stamp: Stamp) {
    let beat = sin(age * 10)
    if near {
      let wing = [".....G............", ".....PG...........", "......PGG.........",
                  ".......PPGG.......", "........PPGG......"]
      let body = ["......GGGG.PPP#...", "###GGGGGGGPPPPYYYY", ".....GGGGP........"]
      let up = beat > 0.32, down = beat < -0.32
      stamp((up ? wing : []) + body + (down ? wing.reversed() : []), x, y + (down ? 5 : 0), right)
    } else if abs(beat) < 0.32 {
      stamp(["..PPGGGG..", "SYPPGGL###"], x, y - 1, !right)
    } else {
      let up = beat > 0
      stamp(
        up
          ? ["......G...", "....GG....", "..PPG.....", "SYPPGGG###"]
          : ["SYPPGGG###", "...PPG....", "....GG....", "......G..."], x, y + (up ? -1 : 2), !right)
    }
  }
}
