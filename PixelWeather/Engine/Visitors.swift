import Foundation

extension LakePose {
  var sniffs: Gestures { Gestures(seed, 203, 0...2, 4.8..<7.1) }
  var deerAlert: Double { 6.05 + 0.5 * hashCell(seed, 206) }
  var drinks: Gestures { Gestures(seed, 207, 1...3, 4.6..<(deerAlert - 0.15)) }
  var blinks: Gestures { Gestures(seed, 211, 0...3, 3.1..<6.8) }
  var owlTurn: Double { 4 + 1.9 * hashCell(seed, 215) }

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
      let sniff = watching && sniffs.active(at: age, for: 0.54)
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
      let drinking = !frame.frozen && (4.6..<deerAlert).contains(age)
      let lowered = drinking && drinks.active(at: age, for: drinks.count == 3 ? 0.21 : 0.34)
      if !frame.frozen && age >= 4.6 && age < deerAlert + 1 {
        for i in 0..<drinks.count {
          ring(x: 89, y: shore, time: age - drinks[i] - 0.06, size: 3, pixel: pixel)
        }
      }
      let step = (age < 4.6 || leave > 0) && Int(age * 6).isMultiple(of: 2)
      let feet = shore - 2 - leap
      let splay = leave > 0 && leap > 0
      let hooves = splay ? "#.#...#.#" : step ? "..#..#..." : ".#.#.##.."
      for dx in -3...3 { pixel(x + dx, shore - 1, 0x1d3039, 0.38) }
      if drinking {
        // Keep the neck down between sips. Only the muzzle reaches the water.
        let muzzle = lowered ? [".B..B..T#", ".#..#..P."] : [".B..B..P.", ".#..#...."]
        stamp(["PBTBB....", ".BTTTT...", ".B..B.TT."] + muzzle, x, shore - 1, true)
      } else {
        let listen = (deerAlert..<7.95).contains(age)
        let ears = listen ? "....B.BT." : ".....B.B."
        stamp(
          [
            "....B.B..", ears, ".....BT#.", ".....TP..", "PBBBBT...", ".BTTTP...",
            step ? "..B..B..." : ".B.B.BB..", hooves,
          ], x, feet, leave == 0)
      }
    case .owl:
      drawOwl(roof: shore - 26, stamp: stamp)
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
      let surface = shore + Int(Double(grid.lake) * 0.47)
      drawOsprey(shore: shore, surface: surface, stamp: stamp)
      guard dives else { return }
      if (4.5..<6.5).contains(age) {
        let start = ease(4.5, 5.8, age) * ease(6.5, 5.96, age)
        for dx in -5...5 { pixel(91 + dx, surface + 2, 0x102e45, start * 0.4) }
      }
      // Keep the splash on the contact point as the bird climbs away.
      let impact = age - 5.8
      if (0..<0.56).contains(impact) {
        for i in 0..<12 {
          let t = impact / (0.25 + 0.075 * Double(i % 5))
          guard t < 1 else { continue }
          let dx = 2 + Int(t * Double(4 + i * 7 % 11))
          let dy = Int(4 * Double(2 + i * 3 % 7) * t * (1 - t))
          pixel(91 + (i.isMultiple(of: 2) ? dx : -dx), surface - dy, 0xf2f9e3, 1 - t * t)
        }
      }
      scatter(x: 91, y: surface + 4, time: age - 5.8, spread: 23, pixel: pixel)
      ring(x: 91, y: surface, time: age - 5.8, size: 14, pixel: pixel)
      ring(x: 91, y: surface, time: age - 6, size: 8, pixel: pixel)
    default: break
    }
  }

  // The return stroke folds at the wrist. The last pose is a sustained glide.
  private static let owlWings: [(bottom: Int, rows: [String])] = [
    (-1, [".tb.", "tbd.", "bdh.", "dh.."]),
    (-1, [".tb.", "tbd.", "dh.."]),
    (0, [".tbb", "bdhh"]),
    (2, ["bbd.", ".td.", "..h."]),
    (3, ["bdh.", "tbd.", "th..", "h..."]),
    (2, ["bbh.", ".td.", ".h.."]),
    (0, ["bbh.", ".dh."]),
    (0, [".tb.", "bbd.", ".hh."]),
    (-1, [".bt.", "tbd.", "bdh."]),
    (-1, [".tbb", "bdhh"]),
  ]
  private static let wingbeat = [0, 0, 1, 2, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8]

  func drawOwl(roof: Int, stamp: Stamp) {
    // Animate the feathers at 20 fps while the flight path follows observation time.
    let tick = Int(age * 20 + 0.00001)
    if (58...143).contains(tick) {
      // Keep the toes on the ridge as the wings fold and the body settles.
      if tick == 58 || tick == 143 {
        stamp(["b.d.t", "Ybdbd", "tfddh", ".#.#."], 193, roof, true)
      } else if tick == 59 || tick >= 141 {
        stamp(["b..d", "Ytbd", ".#.#"], 193, roof, true)
      } else {
        let front = age < owlTurn
        let eyes = blinks.active(at: age, for: 0.17) ? "hhhh" : (front ? "YhhY" : "Yhbd")
        stamp([front ? "b..d" : "b.d.", "tbbd", eyes, front ? "dftd" : "ftdh", ".#.#"], 193, roof, true)
      }
      return
    }

    let approach = sat((2.9 - age) / 2.9)
    let exit = sat((age - 7.15) / 3.85)
    let travel = 91 * pow(approach, 1.25) - 102 * exit * (1 + ease(0, 0.9, exit))
    let lift = 47 * pow(approach, 1.24) + 3 * sin(.pi * approach) + 49 * exit * (2 - exit)
    let x = 193 + Int(travel.rounded())
    var y = roof - 2 - Int(lift.rounded())
    let phase: Int
    switch tick {
    case ..<18: phase = Self.wingbeat[(tick + 2) % 14]
    case 41..<55: phase = Self.wingbeat[(tick - 38) % 14]
    case 55..<58: phase = [0, 1, 7][tick - 55]
    case 144..<175: phase = Self.wingbeat[(tick - 144) % 14]
    case 198...: phase = Self.wingbeat[(tick - 195) % 14]
    default: phase = 9
    }
    if phase == 4 || phase == 5 { y -= 1 }
    if phase == 0 || phase == 8 {
      stamp(["s.", "mm", ".h"], x, y - 2, true)
    }
    stamp([".b.d..", "Yhbbd.", "ftddhh", ".thh.."], x, y + 1, true)
    let wing = Self.owlWings[phase]
    stamp(wing.rows, x + 1, y + wing.bottom, true)
    if (54...57).contains(tick) || tick == 144 || tick == 145 {
      stamp(["t.h"], x, y + 2, true)
    }
  }

  static let plungeStart = 4.0
  var dives: Bool { action == .osprey && hashCell(seed, 91) < 0.78 }

  // The osprey has a long tapered hand, a narrow body and a dark eye stripe.
  private static let ospreyWings: [(bottom: Int, rows: [String])] = [
    (-1, ["#......", ".#.....", ".n#....", "..n#...", "..#nh..", "...#hh.", "....#h#"]),
    (-1, ["##.....", ".#nn...", "..#nhh.", "....#h#"]),
    (0, ["###nnn#", "..#nhh#"]),
    (3, ["....#h#", "...#nh.", ".#nn#..", "##....."]),
    (6, ["....#h#", "...#hh.", "..#nh..", "..nn...", ".n#....", ".#.....", "#......"]),
    (4, ["....#h#", "...#hh.", "..#nh..", "..n#...", "..#...."]),
    (2, ["...#hh#", "..nn#..", "..#...."]),
    (0, ["..#nn..", ".#nhhh#", "....#h#"]),
    (-1, ["..#....", "..n#...", "..#n#..", "...nhh.", "....#h#"]),
    (-1, ["##.....", ".#nn...", "...nhh.", "....#h#"]),
  ]

  func drawOsprey(shore: Int, surface: Int, stamp: Stamp) {
    // The turns coincide with the scattering flock. A high pass keeps moving
    // above the mountain and never enters the fishing choreography.
    let dive = dives
    let rise = sat((age - 5.96) / 5.04)
    let x: Int
    if age < 2.38 {
      let t = age / 2.38
      x = -13 + Int((117 * t * (1.55 - 0.55 * t)).rounded())
    } else if age < 3.55 {
      x = 104 - Int((42 * ease(2.38, 3.55, age)).rounded())
    } else if !dive {
      x = 62 + Int((31 * (age - 3.55)).rounded())
    } else if age < 5.8 {
      x = 62 + Int((28 * (age - 3.55) / 2.25).rounded())
    } else {
      x = 90 + Int((201 * rise * (0.27 + 0.73 * rise)).rounded())
    }

    let y: Int
    if age < Self.plungeStart {
      let arc = 16 * sin(.pi * age / 4) + 8 * ease(1.65, 2.45, age) - 4 * ease(3, 4, age)
      y = shore - 81 - Int(arc.rounded())
    } else if !dive {
      y = shore - 85 - Int(12 * sin(.pi * (age - 4) / 7))
    } else if age < 5.8 {
      let t = (age - Self.plungeStart) / (5.8 - Self.plungeStart)
      y = Int(mix(Double(shore - 85), Double(surface - 4), t * (0.16 + 0.84 * t)).rounded())
    } else {
      let depth = 4 * ease(5.8, 5.94, age)
      y = Int(mix(Double(surface - 4) + depth, Double(shore - 88), rise * (2 - rise)).rounded())
    }

    let turn = min(abs(age - 2.38), abs(age - 3.55))
    if turn < 0.15 {
      stamp([
        ".............##", "...........#nn.", "..........#nn..", ".........#Gn...",
        ".......G#n#....", ".....#pp#......", "...#nG##p#.....", "..#n#.pp.......",
        ".##...#n.......", "##...##n#......",
      ], x, y + 4, age < 3)
    } else if dive && (4.2..<6.12).contains(age) {
      strike(x: x, y: y, surface: surface, stamp: stamp)
    } else {
      let phase: Int
      if turn < 0.27 {
        phase = 0
      } else if age < 1.4 {
        phase = Self.wingbeat[Int(age * 19 + 3) % 14]
      } else if (6.12..<7.75).contains(age) || age >= 8.72 {
        let beat = age < 8 ? (age - 6.12) * 25 : (age - 8.72) * 17
        phase = Self.wingbeat[Int(beat) % 14]
      } else {
        phase = 9
      }
      let right = !(2.38..<3.55).contains(age)
      let sign = right ? 1 : -1
      switch phase {
      case 0, 8: stamp(["...GG", "..Gn.", ".Gnn.", "nnn..", "n#..."], x + 2 * sign, y - 2, right)
      case 1, 9: stamp(["..GGnn", ".Gnn..", "nnn..."], x + 3 * sign, y - 1, right)
      case 3, 4: stamp(["nn..", ".Gn.", ".Gnn", "..Gn"], x + 2 * sign, y + 3, right)
      default: break
      }
      stamp(["........ppp.", "....#hh###p#", "#nn#hnGpppp#", ".G#..#Gp...."], x, y + 1, right)
      let wing = Self.ospreyWings[phase]
      stamp(wing.rows, x - 2 * sign, y + wing.bottom, right)
      if dive && (6.12..<6.55).contains(age) { stamp(["d.d", "#.#"], x, y + 3, true) }
    }
  }

  private func strike(x: Int, y: Int, surface: Int, stamp: Stamp) {
    // Fold into the dive, then open the wrists and lead with the talons.
    if age < 4.65 {
      stamp([
        "....##......", "##...##.....", ".#n#..nn....", "..###.nn....",
        "...#hh##....", "....#hhn#pp.", ".....#hG##p#", "......Gppp.#",
      ], x, y + 2, true)
    } else if age < 5.42 {
      stamp([
        "#...#....", "##..#n...", ".n#..n...", ".#h#.n#..", "..hh#nn..", "..#hh##..",
        "...#Gpp..", "...###pp.", "....Gpp#.", ".....p##.", ".....#...",
      ], x, y + 4, true)
    } else if age < 5.67 {
      stamp([
        "#.....#....", "##....nn...", ".#n#..#n#..", "..#hh##n#..", "...#hhh#pp.",
        "....#Gp##p#", "....#ppp..#", ".....#G....", ".....d.d...", ".....#.#...",
      ], x, y + 3, true)
    } else {
      stamp([
        "#......#...", "##.....n#..", ".n#....nn..", ".#h#..#n#..", "..#h#.##pp.",
        "..#hhh###p#", "###nGGpppp#", "..###pGG...",
      ], x, min(surface, y + 1), true)
      if y + 2 <= surface { stamp(["dd.d"], x + 2, y + 2, true) }
      if y + 3 <= surface { stamp(["d..d"], x + 2, y + 3, true) }
      if y + 4 <= surface { stamp(["##.#"], x + 2, y + 4, true) }
    }
  }
}
