import Foundation

extension LakePose {
  static func foxX(time: Double) -> Int {
    284 - Int(82 * sat(min(time / 4.8, (12 - time) / 4.4)))
  }

  static func foxDepth(_ x: Int) -> Int { 4 + max(0, 275 - x) / 5 }

  func drawVisitor(grid: SceneGrid, frame: Frame, stamp: Stamp, pixel: Plot) {
    let shore = grid.shore
    switch action {
    case .fox:
      guard age < 12 else { return }
      let x = Self.foxX(time: age)
      let y = shore + (frame.frozen ? Self.foxDepth(x) : -2)
      let watching = (4.8...7.6).contains(age)
      let phase = watching ? 0 : Int(age * 9) % 4
      let legs = [".#..#..#", "..#...#.", "...#.#..", "..#..#.."][phase]
      let sniff = watching && (5.4..<6.3).contains(age)
      let head =
        sniff ? [".....", ".O.O.", ".OO#O", "#POT."] : ["..O.O", ".OO#O", "#POT.", ".POO."]
      let facingLeft = age < 7.6
      for dx in -4...4 { pixel(x + dx, y + 1, 0x10213c, 0.28) }
      stamp(["..OOOOO.", ".OTOOOOT", "..P..OO.", legs], x - 1, y, facingLeft)
      stamp(head, x + (facingLeft ? -5 : 4), y - 2, facingLeft)
      let flick = sin(age * (watching ? 3 : 8))
      let tail =
        flick > 0.45
        ? ["....PP", "..OOO.", "OOO..."]
        : flick < -0.5 ? ["OO....", ".OOO..", "...OPP"] : ["......", "OOOO..", "..OOPP"]
      stamp(tail, x + (facingLeft ? 4 : -5), y - 1, facingLeft)
      if watching {
        pixel(209, shore - 8, 0xffc067, ease(4.9, 6, age) * ease(7.7, 7, age))
      }
    case .deer:
      let leave = sat((age - 8) / 4)
      let x = between(0, 4.6, -8, 85) - Int((93 * leave).rounded())
      let leap = leave == 0 ? 0 : Int(3 * abs(sin(leave * 4 * .pi)))
      let lowered = (4.6..<6.2).contains(age)
      let step = (age < 4.6 || leave > 0) && Int(age * 6).isMultiple(of: 2)
      let feet = shore - 2 - leap
      let splay = leave > 0 && leap > 0
      let hooves = splay ? "#.#...#.#" : step ? "..#..#..." : ".#.#.##.."
      for dx in -3...3 { pixel(x + dx, shore - 1, 0x1d3039, 0.38) }
      if lowered {
        stamp(
          ["PBTBB....", ".BTTTT...", ".B..B.TT.", ".B..B..T#", ".#..#..P."], x, shore - 1, true)
        ring(x: x + 4, y: shore + 1, time: age - 4.9, size: 3, pixel: pixel)
      } else {
        let listen = (6.2..<7.95).contains(age)
        let ears = listen ? "....B.BT." : ".....B.B."
        stamp(
          [
            "....B.B..", ears, ".....BT#.", ".....TP..", "PBBBBT...", ".BTTTP...",
            step ? "..B..B..." : ".B.B.BB..", hooves,
          ], x, feet, leave == 0)
      }
    case .owl:
      let approaching = ease(3, 0, age)
      let leaving = sat((age - 7) / 4)
      let x = 193 + Int((87 * approaching - 200 * leaving).rounded())
      let lift = 51 * approaching * (2 - approaching) + 49 * leaving * (2 - leaving)
      let y = grid.extraSky + 115 - Int(lift.rounded())
      if approaching == 0 && leaving == 0 {
        let blink = (4.22..<4.4).contains(age) || (5.85..<5.98).contains(age)
        let eyes = blink ? "TTTT" : age < 4.8 ? "Y##Y" : "#Y##"
        stamp(["B..B", "#TT#", eyes, ".BB.", "#..#"], x, y, true)
      } else {
        wings(x, y, span: 6, flap: sin(age * 10), pixel: pixel)
        if approaching > 0.15 || leaving > 0.1 { pixel(x - 1, y, 0xe3aa55, 0.9) }
      }
    case .osprey:
      if age < 5.2 {
        // A loose group splits above the left forest as the shadow crosses it.
        for i in 0..<4 {
          let sign = i.isMultiple(of: 2) ? 1 : -1
          let spread = ease(2.3, 5.2, age)
          let x = between(0, 2.4, -32, 61) + i * 7 + sign * Int(225 * spread)
          let y = shore - 72 - i * 3 - Int(22 * spread)
          let wing = Int(sin(age * 17 + Double(i)).rounded())
          for dx in -2...2 { pixel(x + dx, y + abs(dx) * wing, 0x1b374a, 0.95) }
        }
        let hide = ease(2.7, 3.8, age)
        if hide < 1 {
          sparrow(
            194 + Int(27 * hide), shore - 28 + Int(14 * hide), flight: hide > 0, right: true,
            stamp: stamp)
        }
      }
      let entry = sat(age / 4)
      let dive = dives ? sat((age - 4) / 1.85) : 0
      let exit = sat((age - 5.85) / 5.15)
      let surface = shore + Int(Double(grid.lake) * 0.47)
      let circle = sat((age - 1.6) / 2.4)
      let x =
        91 - Int((105 * (1 - entry) - 21 * (entry - dive) - 201 * exit * exit).rounded())
        + Int(22 * sin(2 * .pi * circle))
      let top = shore - 85 - Int(10 * sin(.pi * entry) + 17 * sin(.pi * circle))
      let y = Int(mix(Double(top), Double(surface), dive * dive * sq(1 - exit)).rounded())
      if y < surface - 2 {
        let folded = dive > 0.2 && exit == 0
        if folded {
          stamp(["#.....#", ".##.##.", "..###..", "..#P#..", "...P..."], x, y + 1, true)
        } else {
          let bank = sin(2 * .pi * circle)
          let flap = exit > 0 ? sin(age * 10) : 0.6 * sin(age * 7) * (1 - abs(bank))
          wings(x, y, span: 9, flap: flap, bank: bank, pixel: pixel)
          pixel(x, y + 1, 0xf1edd7, 1)
          pixel(x + 1, y + 1, 0x593a29, 1)
        }
      }
      guard dives else { return }
      if (4.5..<6.5).contains(age) {
        let start = sat((age - 4.5) / 1.35)
        for dx in -5...5 { pixel(91 + dx, surface + 2, 0x102e45, start * 0.4) }
      }
      scatter(x: 91, y: surface + 4, time: age - 5.8, spread: 23, pixel: pixel)
      ring(x: 91, y: surface, time: age - 5.8, size: 14, pixel: pixel)
      ring(x: 91, y: surface, time: age - 6, size: 8, pixel: pixel)
    default: break
    }
  }

  var dives: Bool { action == .osprey && hashCell(seed, 91) < 0.78 }

  // Bend at the wrist, taper the tips and bank into the turn.
  private func wings(_ x: Int, _ y: Int, span: Int, flap: Double, bank: Double = 0, pixel: Plot) {
    for dx in -span...span {
      let d = Double(abs(dx)) / Double(span)
      let wrist = sin(.pi * d)
      let rise = Double(abs(dx)) * flap * 0.52 + Double(dx) * bank * 0.42
      let dy = Int((rise - 1.75 * wrist).rounded())
      pixel(x + dx, y + dy, 0x102233, 1)
      if d < 0.78 { pixel(x + dx, y + dy + 1, 0x213341, 1) }
      if d < 0.22 { pixel(x + dx, y + dy + 2, 0x152939, 1) }
      if d > 0.3 && d < 0.7 && action == .owl {
        pixel(x + dx, y + dy, 0x96704e, 0.75)
      }
    }
  }
}
