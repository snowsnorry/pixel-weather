import Foundation

extension LakePose {
  // Two cat cells along each edge of a landscape pixel. The walking cycle
  // keeps the head still while the near and far paws exchange places.
  enum CatPose: CaseIterable {
    case walk, stride, reach, tuck, sit, crouch, leap, rest, stretch, swat, wash
    case tailUp, headUp, sill, sillTail, sillDuck

    var rows: [String] {
      switch self {
      case .walk:     ["L#...#.L", "#....###", ".#LL##W.", "..##.#..", ".#..#.#."]
      case .stride:   [".L...#.L", "#....###", ".#LL##W.", "..#..##.", "..#..#.."]
      case .reach:    [".....#.L", "L#...###", ".#LL##W.", ".##..##.", "#..#...#"]
      case .tuck:     [".....#.L", "L....###", ".#LL##W.", "...###..", "...##..."]
      case .sit:      [".....#.L", ".....###", "L#..L#W.", "#..L###.", ".######."]
      case .tailUp:   [".....#.L", ".L...###", "#...L#W.", "#..L###.", ".######."]
      case .crouch:   [".....#.L", ".#LL####", "L#.###W.", "..#..##."]
      case .leap:     [".....#.L", "...LL###", "L#####W#", "#....#.."]
      case .rest:     [".....#.#", ".b######", ".####W#.", "########"]
      case .headUp:   [".....#.#", ".....###", ".b####W.", ".######.", "########"]
      case .stretch:  ["L#......", ".LL#.#.#", ".#######", ".#..##W.", ".#...###"]
      case .swat:     ["....#.L.", "....###.", "L#.L#W.#", "#..####.", ".#####.."]
      case .wash:     ["....#.L.", "....###.", ".LL##W#.", "#.####.#", ".#####.."]
      case .sill:     [".....#.#", ".....###", "#....#W#", "##...###"]
      case .sillTail: [".....#.#", "##...###", "#....#W#", ".##..###"]
      case .sillDuck: ["........", ".....#.#", "#....###", "##...#W#"]
      }
    }
  }

  // The caller paints these integer coordinates with half-sized squares.
  // Keep the landscape, other characters and weather at their native scale.
  func drawCat(grid: SceneGrid, dark: Bool, plot: Plot) {
    let pose: CatPose
    let x, bottom: Int
    let right, glass: Bool
    switch catLocation {
    case .inside: return
    case .sill:
      // The middle two cells sit behind the mullion at x = 215.
      glass = true
      x = 431
      bottom = 2 * (grid.shore - 7)
      right = (atGlass && windowGesture == 0)
        || (action == .fox && (4..<8).contains(age))
        || (action == .feeder && (7..<12.5).contains(age))
      if atGlass && windowGesture == 2 {
        pose = .sillDuck
      } else {
        pose = (atGlass && windowGesture == 1) || (!atGlass && flicksTail) ? .sillTail : .sill
      }
    case .path(let home):
      glass = false
      let stretch = detail?.action == .cat ? detail?.pose(plan) : nil
      let clock = duckPose.flatMap { $0.meetsBrood ? $0 : nil } ?? stretch ?? self
      let c = clock.cat(at: Double(home))
      x = Int((2 * c.x).rounded())
      right = c.right
      // The boards end at 181. Hop over the last step on the way to
      // the jetty, keeping the jump on the same clock as the walk.
      let rise = sat((c.x - 178) / 3)
      let walking = c.pose == .walk || c.pose == .stride || c.pose == .reach || c.pose == .tuck
      let hop = walking ? 8 * rise * (1 - rise) : 0
      bottom = 2 * grid.shore - Int((2 * (4 * rise + c.lift + hop)).rounded())
      if c.lift + hop == 0 {
        for dx in -3..<3 { plot(x + dx, bottom, 0x1d1927, 0.38) }
      }
      switch c.pose {
      case _ where hop > 0: pose = .leap
      case .sit where flicksTail: pose = .tailUp
      case .rest where flicksTail: pose = .headUp
      default: pose = c.pose
      }
    }

    let rim = dark || x < 2 * 181 || x > 2 * 199
    let rows = pose.rows
    for (j, row) in rows.enumerated() {
      for (i, mark) in row.utf8.enumerated() where mark != UInt8(ascii: ".") {
        let color: Int
        switch mark {
        case UInt8(ascii: "W"): color = glass ? 0xc9d2cd : dark ? 0xd4dbdd : 0xfff5dc
        case UInt8(ascii: "L") where rim: color = dark ? 0x7594ac : 0x6292a1
        case UInt8(ascii: "b"): color = dark ? 0x7594ac : 0x283248
        default: color = 0x101523
        }
        plot(x + (right ? i - 4 : 3 - i), bottom - rows.count + j, color, 1)
      }
    }
  }
}
