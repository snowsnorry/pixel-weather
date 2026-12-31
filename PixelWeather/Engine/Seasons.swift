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
  var feederBirds: Int { 1 + Int(3 * hashCell(seed, 136)) }
  var arrivalGap: Double { 0.45 + 0.44 * hashCell(seed, 140) }
  var spillTime: Double { feederBirds > 1 ? 8.25 + arrivalGap : .infinity }

  func seasonalDetails(grid: SceneGrid, stamp: Stamp, fine: Plot, pixel: Plot) {
    if plan.season == .winter {
      let tray = grid.shore - 5
      FisherSprite.feeder.drawFine(center: 461, bottom: 2 * tray + 7, plot: fine)
      if action == .feeder && age >= 4 {
        if age < spillTime {
          for x in [459, 461, 462] { fine(x, 2 * tray - 1, 0xf2bd50, 1) }
        }
        let since = age - spillTime
        if (0..<2.6).contains(since) {
          fine(468, 2 * tray - 1 + Int(8 * sat(since / 0.4)), 0xe59a2c, 1)
        }
        for i in 0..<feederBirds {
          let t = age - Double(i) * arrivalGap
          let approach = ease(7.5, 5, t)
          let exit = ease(11.6, 13.2, t)
          let hop = i == 1 ? sat((since - 0.4) / 0.6) : 0
          let jostle = feederBirds > 1 && i < 2 ? ease(-0.45, 0, since) * ease(0.42, 0, since) : 0
          let perch = i == 2 ? 224 : 228 + i * 4
          let x = perch + Int(4 * hop + 55 * (approach + exit) + 1.7 * jostle)
          let base = i == 2 ? -4.0 : -4 * hop
          let lift = 30 * approach + 38 * exit + 9 * hop * (1 - hop) + base
          let y = tray - 1 - Int(lift.rounded())
          let flying = approach > 0 || exit > 0 || jostle > 0.5
          let start = i == 1 ? 9.3 : 7.6
          let feeding = Gestures(seed, 220 + 5 * i, 1...4, start..<(start + 2.1))
          let peck = !flying && feeding.active(at: t, for: 0.21)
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
      if age < twigTaps[twigTaps.count - 1] + 0.22 {
        let shift = twigTaps.active(at: age, for: 0.22) ? 1 : 0
        pixel(x + 2, y - 1 + shift, 0x9f542a, 1)
        pixel(x + 3, y + shift, 0xb5774a, 1)
      } else {
        for col in 177...180 { pixel(col, grid.shore - 13, 0x80503c, 1) }
      }
    }
    if plan.season == .summer && plan.warm {
      for x in [224, 226, 229] {
        pixel(x, grid.shore - 2, 0x48664c, 1)
        pixel(x, grid.shore - 3, x == 226 ? 0xf3cb73 : 0xd97a6a, 1)
      }
      if action == .watering && age < 7 && hashCell(seed, 141) < 0.72 {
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
