import Foundation

/// Feet and perches use source pixels. The deck starts at the waterline.
extension LakePose {
  typealias Plot = (Int, Int, Int, Double) -> Void

  func between(_ start: Double, _ end: Double, _ from: Int, _ to: Int) -> Int {
    Int(travel(start, end, Double(from), Double(to)).rounded())
  }

  func travel(_ start: Double, _ end: Double, _ from: Double, _ to: Double) -> Double {
    mix(from, to, sat((routeAge - start) / (end - start)))
  }

  func cat(at home: Double) -> CatStep {
    let age = relocation?.age ?? routeAge
    let step: CatPose
    switch Int(age * 9) % 4 {
    case 0: step = .walk
    case 1: step = .stride
    case 2: step = .reach
    default: step = .tuck
    }
    if let move = relocation, move.walking {
      return (home, 0, (move.to.catX ?? 208) > (move.from.catX ?? 208), step)
    }
    if let route = cabinCat(home, step: step) { return route }
    if let winter = winterCat(home, step: step) { return winter }
    if action == .feeder && (6.7..<13).contains(age) { return (home, 0, true, .sit) }
    if (action == .fox || action == .deer) && (4.6..<9).contains(age) {
      return (home, 0, action == .fox, .sit)
    }
    if action == .perch {
      let trip = heronTrip
      let t = age - trip.warning
      func walk(_ start: Double, _ end: Double, _ from: Double, _ to: Double) -> CatStep {
        (travel(trip.warning + start, trip.warning + end, from, to), 0, to > from, step)
      }
      switch t {
      case -2.6..<0: return walk(-2.6, 0, home, 169)
      case 0..<1: return (169, 0, false, .crouch)
      case 1..<3.2 where trip.catYields: return walk(1, 3.2, 169, home)
      case 3.2..<6.5 where trip.catYields: return (home, 0, false, .sit)
      case 1..<2.6: return walk(1, 2.6, 169, 158)
      case 2.6..<3.5: return (158, 0, false, .sit)
      case 3.5..<6.5: return walk(3.5, 6.5, 158, home)
      default: break
      }
    }
    if meetsBrood {
      if age < 33 { return (travel(30.6, 33, home, 170), 0, false, step) }
      if age < 33.7 { return (170, 0, false, .crouch) }
      if age < 34.3 { return recoil(33.7, from: 170, to: 176) }
      return (travel(34.3, 36.8, 176, home), 0, true, step)
    }
    if pounce && age >= 3.45 {
      switch age {
      case ..<stalk: return (home, 0, false, .sit)
      case ..<6.5: return (travel(stalk, 6.5, home, 172), 0, false, step)
      case ..<7.2: return (172, 0, false, .crouch)
      case ..<7.75:
        let t = (age - 7.2) / 0.55
        return (travel(7.2, 7.75, 172, 165), 12 * t * (1 - t), false, .leap)
      case ..<8.1: return (165, 0, false, .crouch)
      case ..<9.3: return (165, 0, false, wetPaw && sin(age * 15) > 0 ? .wash : .sit)
      case ..<12.6: return (travel(9.3, 12.6, 165, home), 0, true, step)
      default: break
      }
    }
    if action == .greeting && age >= 0.85 && age < greetingEnd + 2.4 {
      if !follows { return (home, 0, true, .sit) }
      switch age {
      case ..<greetingStart: return (home, 0, true, .sit)
      case ..<4: return (travel(greetingStart, 4, home, 196), 0, true, step)
      case ..<greetingEnd: return (196, 0, true, .sit)
      default: return (travel(greetingEnd, greetingEnd + 2.4, 196, home), 0, false, step)
      }
    }
    if action == .rowing && !skipWelcome && (26..<34).contains(age) {
      if age < 29 { return (travel(26, 29, home, 173), 0, false, step) }
      if earlyReturn {
        if age < 29.8 { return (173, 0, false, .crouch) }
        if age < 32 { return (travel(29.8, 32, 173, home), 0, true, step) }
      } else {
        if age < 31.35 { return (173, 0, false, .sit) }
        if age < 32.45 {
          return (travel(31.35, 31.8, 173, 177), 0, true, offering ? .crouch : step)
        }
        return (travel(32.45, 34, 177, home), 0, true, step)
      }
    }
    if bucket && (15..<27.5).contains(age) {
      if age < 18 { return (172, 0, true, .sit) }
      if age < 22 { return (travel(18, 22, 172, 158), 0, false, step) }
      if age < 23 { return (158, 0, false, age > 22.56 ? .swat : .crouch) }
      if age < 23.6 && tipped {
        let t = (age - 23) / 0.6
        return (travel(23, 23.6, 158, 163), 10 * t * (1 - t), true, .leap)
      }
      let start = tipped ? 163.0 : 158.0
      if age < 24.4 { return (start, 0, false, .sit) }
      return (travel(24.4, 27.5, start, home), 0, true, step)
    }
    if action == .pierFishing && (4..<18).contains(age) {
      if age < 7 { return (travel(4, 7, home, 172), 0, false, step) }
      if age < 15 {
        let bite = FishingTrip(seed: seed).bite(at: self.age - 6.7)
        return (172, 0, false, bite != nil ? .crouch : .sit)
      }
      return (travel(15, 18, 172, home), 0, true, step)
    }
    if action == .cat {
      if age < 0.9 { return (home, 0, false, age < 0.4 ? .rest : .sit) }
      if age < 1.9 && (washing.count == 0 || hashCell(seed, 186) < 0.7) {
        return (home, 0, false, .stretch)
      }
      if age < 3.45 && washing.count > 0 {
        return (home, 0, true, washing.active(at: age, for: 0.18) ? .wash : .sit)
      }
    }
    if fisherOutside && (1..<2.6).contains(doorTime) { return (home, 0, true, .headUp) }
    return (home, 0, false, .rest)
  }

  var flicksTail: Bool {
    let time = idleTime ?? age
    let cycle = Int(time / 5)
    let t = wrap(time, 5) - 0.2 - 3 * hashCell(cycle, 201)
    return (0..<0.36).contains(t) || (hashCell(cycle, 202) < 0.36 && (0.66..<0.94).contains(t))
  }

  // During a rehearsal the first flash starts at 0.78 seconds. Live
  // reactions already begin on the frame following an observed strike.
  var alarm: Double? {
    guard action == .thunder else { return nil }
    let t = age - (stagedFlash ? Lightning.firstStrike : 0) - 0.64 - 0.5 * hashCell(seed, 71)
    return (0..<2.4).contains(t) ? t : nil
  }

  func drawShore(
    grid: SceneGrid, frame: Frame, boat: BoatPose? = nil,
    hidesDuck: (Int, Int) -> Bool = { _, _ in false }, fine: Plot, plot: Plot
  ) {
    let shore = grid.shore
    let dark = frame.lamp > 0.5
    let ducks = duckPose
    var drawingDucks = false
    func pixel(_ x: Int, _ y: Int, _ color: Int, _ opacity: Double = 1) {
      guard (0..<276).contains(x), (grid.header..<grid.height).contains(y) else { return }
      if drawingDucks && hidesDuck(x, y) { return }
      plot(x, y, color, opacity)
    }

    func drawStamp(_ rows: [String], _ x: Int, _ feet: Int, right: Bool, opacity: Double) {
      let width = rows[0].utf8.count
      for (j, row) in rows.enumerated() {
        for (i, mark) in row.utf8.enumerated() where mark != UInt8(ascii: ".") {
          let color: Int
          switch mark {
          case UInt8(ascii: "S"): color = 0xffc583
          case UInt8(ascii: "O"): color = dark ? 0xb45f37 : 0xe17a34
          case UInt8(ascii: "T"): color = dark ? 0x967256 : 0xba8960
          case UInt8(ascii: "D"): color = 0x126052
          case UInt8(ascii: "B"): color = 0x754533
          case UInt8(ascii: "Y"): color = 0xf2bd50
          case UInt8(ascii: "F"): color = dark ? 0x46694a : 0x77994c
          case UInt8(ascii: "P"): color = 0xe6e1ca
          case UInt8(ascii: "G"): color = 0x778995
          case UInt8(ascii: "L"): color = dark ? 0x82a8b7 : 0x6a98a2
          // The owl keeps its warm face and the same feather tones on the roof.
          case UInt8(ascii: "h"): color = 0x422f32
          case UInt8(ascii: "d"): color = 0x765040
          case UInt8(ascii: "b"): color = 0x996c50
          case UInt8(ascii: "t"): color = 0xc49163
          case UInt8(ascii: "f"): color = 0xe6b77c
          case UInt8(ascii: "m"): color = 0x615565
          case UInt8(ascii: "s"): color = 0x817381
          case UInt8(ascii: "n"): color = 0x253243
          case UInt8(ascii: "p"): color = 0xfff3d9
          default: color = 0x101523
          }
          let dx = (right ? i : width - 1 - i) - width / 2
          pixel(x + dx, feet - rows.count + 1 + j, color, opacity)
        }
      }
    }

    func stamp(_ rows: [String], _ x: Int, _ feet: Int, right: Bool = true) {
      drawStamp(rows, x, feet, right: right, opacity: 1)
    }

    if wetSeconds > 0 && frame.weather.drops <= 0.12 {
      let strength = wetSeconds / 6
      for x in [178, 220] {
        let t = wrap(6 - wetSeconds + hashCell(x, 6), 1.4)
        if t < 0.36 {
          pixel(x, shore - 14 + Int(11 * sq(t / 0.36)), 0xe1f3eb, strength)
        }
        for dx in -2...2 { pixel(x + dx, shore - 3, 0x275873, strength * 0.55) }
      }
    }

    if frame.frozen {
      tracks?.draw(grid: grid, pixel: pixel)
      if drilledHole || holeSeconds > 0 {
        drawStamp(
          [".LLL.", "#####", ".PPP."], Self.holeX, shore + Self.fishingSpot.depth + 2,
          right: true, opacity: drilledHole ? 1 : ease(0, 10, holeSeconds))
      }
      drawWinter(grid: grid, stamp: stamp, pixel: pixel)
    }
    seasonalDetails(grid: grid, stamp: stamp, fine: fine, pixel: pixel)
    drawVisitor(grid: grid, frame: frame, stamp: stamp, pixel: pixel)
    if let ducks, !frame.frozen {
      drawingDucks = true
      if ducks.action == .mallards {
        mallardRoute.draw(age: ducks.age, shore: shore, stamp: stamp, pixel: pixel)
      } else {
        ducks.swim(grid: grid, stamp: stamp, pixel: pixel)
      }
      drawingDucks = false
    }
    // The local pair reacts to the boat even during an independent fish jump.
    if !plan.frozen { shelteringDucks(shore: shore, stamp: stamp, pixel: pixel) }
    let water = waterPose
    water.drawWaterEdge(grid: grid, stamp: stamp, pixel: pixel)
    drawFisher(
      grid: grid, dark: dark, boat: boat, fine: fine,
      figure: { sprite, x, feet, right in
        sprite.draw(x: x, feet: feet, right: right, dark: dark, winter: plan.season == .winter, plot: fine)
      }, pixel: pixel)
    if let alarm {
      for bird in 0..<startledBirds {
        let t = alarm - Double(bird) * (0.12 + 0.09 * hashCell(seed, 165))
        guard t > 0 else { continue }
        let x = 58 + 7 * bird - Int(40 * t)
        let y = shore - 21 - Int((35 + Double(bird) * 5) * t)
        let wing = Int(sin(t * 20).rounded())
        for dx in -2...2 { pixel(x + dx, y + abs(dx) * wing, 0x142332) }
      }
    }
    cabinEncounter(shore: shore, stamp: stamp, pixel: pixel)
    if catLocation == .sill && action == .window && plan.warm && !plan.sheltered && dark {
      let x = 214 + Int(6 * sin(age * 2))
      let y = shore - 11 + Int(3 * cos(age * 3))
      pixel(x, y, 0xffdb94, ease(0, 0.4, age) * ease(LakeAction.window.duration(seed: seed), 4, age))
    }
    if wetPaw && (7.7..<8.9).contains(age) {
      let t = age - 7.7
      if t < 0.4 { pixel(162, shore, 0x101523) }
      ring(x: 162, y: shore + 1, time: t, size: 4, pixel: pixel)
      scatter(x: 163, y: shore + 2, time: t - 0.1, spread: 12, pixel: pixel)
    }
    if action == .jetty {
      if beetle && age < (pecks.count == 0 ? 6.7 : pecks[pecks.count - 1] + 0.22) {
        let x = between(0, 5, 170, 166)
        pixel(x, shore - 1, 0x71442b)
        pixel(x, shore - 2, 0xf3b24d)
      }
      let takeoff = pounce ? 7.05 : 8.3
      let approach = ease(3, 0, age)
      let exit = sat((age - takeoff) / 4.5)
      let hop = sat((age - 4.7) / 0.32)
      let x = 162 + Int((2 * hop - 166 * approach + 116 * exit).rounded())
      // Gain height before reaching the eaves on the way out.
      let lift = 51 * approach + 61 * (1 - sq(sq(1 - exit))) + 8 * hop * (1 - hop)
      let y = shore - 1 - Int(lift.rounded())
      for dx in -1...1 { pixel(x + dx, y, dx == 0 ? 0xb4926d : 0x141d2a) }
      if age < 3 || exit > 0 {
        pixel(x, y + (sin(age * 29) > 0 ? 1 : -1), 0x1c2531)
      } else if pecking {
        pixel(x + 2, y, 0x1c2531)
      } else {
        pixel(x + (age < 4 ? -1 : 1), y - 1, 0x141d2a)
      }
    }

    water.drawFeeding(grid: grid, pixel: pixel)
  }

  private func drawFeeding(grid: SceneGrid, pixel: Plot) {
    if action == .fish && plan.warm && age < 1.2 {
      for i in 0..<4 {
        let direction = i.isMultiple(of: 2) ? 1 : -1
        let dx = direction * (2 * i + Int(age * 11))
        let dy = 4 + Int(age * 7 + 2 * sin(age * 9 + Double(i)))
        pixel(
          SceneEvent.center(seed) + dx, SceneEvent.surface(seed, grid: grid) - dy,
          0xffdf8d, 0.8 * ease(1.2, 0.2, age))
      }
    }

    if action == .dragonfly {
      let target = SceneEvent.center(seed)
      let pass = Self.flyPass(seed)
      let loop = pass > 4 ? sin(.pi * sat((age - 2.2) / 1.8)) : 0
      let x = between(0, 2.2, target + 84, target) - between(pass, pass + 1.7, 0, 80)
        - Int(19 * loop)
      let y =
        SceneEvent.surface(seed, grid: grid) - 6 - Int((sin(age * 6) * 2).rounded())
        - between(pass, pass + 1.7, 0, 26) - Int(7 * loop)
      let light = ease(0, 0.5, age) * ease(pass + 1.7, pass + 1.3, age)
      for dx in -2...2 { pixel(x + dx, y, 0x164857, light) }
      let wing = Int(sin(age * 31).rounded())
      for dx in [-1, 1] {
        pixel(x + dx, y + wing, 0xd1fff3, light)
        pixel(x + dx, y - wing, 0x87d9d8, 0.72 * light)
      }
    }

    drawHeron(grid: grid, pixel: pixel)
  }
}
