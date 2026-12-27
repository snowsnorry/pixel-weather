import Foundation

enum LakeSeason: Int {
  case winter, spring, summer, autumn

  init(month: Int, latitude: Double) {
    let local = (month + (latitude < 0 ? 6 : 0)) % 12
    self = LakeSeason(rawValue: local / 3) ?? .summer
  }

  var migration: Bool { self == .spring || self == .autumn }
  var brood: Bool { self == .spring || self == .summer }
}

extension LakePose {
  func seasonalDetails(grid: SceneGrid, stamp: Stamp, pixel: Plot) {
    if plan.season == .winter {
      let tray = grid.shore - 5
      stamp(["TTTTT", "..B..", "..B..", "..B.."], 230, tray + 3, true)
      if action == .feeder && age >= 4 {
        if age < 9 { pixel(230, tray - 1, 0xf2bd50, 1) }
        if (9..<11.4).contains(age) {
          pixel(234, tray - 1 + Int(4 * sat((age - 9) / 0.4)), 0xe59a2c, 1)
        }
        for i in 0...1 {
          let t = age - Double(i) * 0.8
          let approach = ease(7.5, 5, t)
          let exit = ease(11.9, 14, t)
          let hop = i == 1 ? sat((t - 8.6) / 0.6) : 0
          let jostle = ease(8.35, 8.75, age) * ease(9.38, 8.85, age)
          let x = 228 + i * 4 + Int(4 * hop + 55 * (approach + exit) + 1.7 * jostle)
          let lift = 30 * approach + 38 * exit + 9 * hop * (1 - hop) - 4 * hop
          let y = tray - 1 - Int(lift.rounded())
          let flying = approach > 0 || exit > 0 || jostle > 0.5
          let peck = !flying && sin(t * 11) < 0
          let rows = flying && sin(t * 29) > 0 ? [".T.", "###"] : peck ? ["#T#"] : ["..#", "#T#"]
          stamp(rows, x, y, exit > 0 || i == 0 && !flying)
        }
      }
    }
    if plan.season == .spring && !plan.sheltered && plan.warm {
      for x in 177...180 { pixel(x, grid.shore - 13, 0x80503c, 1) }
    }
    if action == .nest {
      let approach = ease(4.8, 0, age)
      let exit = sat((age - 6.5) / 3.5)
      let x = 178 - Int((182 * approach + 184 * exit).rounded())
      let y = grid.shore - 14 - Int((53 * approach + 44 * exit * (2 - exit)).rounded())
      let flight = approach > 0 || exit > 0
      stamp(flight && sin(age * 25) > 0 ? [".T.", "###"] : ["..#", "#T#"], x, y, exit == 0)
      if age < 5.4 {
        pixel(x + 2, y - 1, 0x9f542a, 1)
        pixel(x + 3, y, 0xb5774a, 1)
      } else {
        for col in 177...180 { pixel(col, grid.shore - 13, 0x80503c, 1) }
      }
    }
    if plan.season == .summer && plan.warm {
      for x in [224, 226, 229] {
        pixel(x, grid.shore - 2, 0x48664c, 1)
        pixel(x, grid.shore - 3, x == 226 ? 0xf3cb73 : 0xd97a6a, 1)
      }
      if action == .watering && age < 7 {
        let t = sat((age - 3.6) / 3.4)
        let x = 226 + Int(54 * t)
        let y = grid.shore - 5 - Int(26 * t + 2 * sin(age * 8) * t)
        let beat = sin(age * 21)
        let wings =
          abs(beat) < 0.35 ? [".Y.", ".B."] : beat > 0 ? ["Y.Y", "PBP"] : [".B.", "P.P"]
        stamp(wings, x, y, true)
      }
    }
  }
}
