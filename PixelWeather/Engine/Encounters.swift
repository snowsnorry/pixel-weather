import Foundation

extension LakePose {
  // A single location controls the path and both lower panes of the window.
  enum CatLocation: Equatable {
    case inside, sill
    case path(Int)
  }

  var catLocation: CatLocation {
    let home = plan.catX
    switch action {
    case .window where !plan.sill:
      return (0.65..<4.35).contains(age) ? .sill : .inside
    case .rowing where earlyReturn && home == nil:
      if (26..<32).contains(routeAge) { return .path(208) }
    case .lantern:
      if age >= 9.5 && (age < 12 || home == nil) { return .sill }
      if (9..<9.5).contains(age) || (12..<12.5).contains(age) { return .inside }
      if (1.3..<9).contains(age) || (home != nil && age >= 12.5) { return .path(home ?? 208) }
    case .glow:
      if (1..<10.6).contains(age) { return .path(home ?? 208) }
    case .chores:
      if (5.2..<11.7).contains(age) { return .path(home ?? 208) }
    default: break
    }
    if let home { return .path(home) }
    return plan.sill && (alarm ?? 3) > 1.6 ? .sill : .inside
  }

  typealias CatStep = (x: Int, lift: Int, right: Bool, pose: CatPose)

  func cabinCat(_ home: Int, step: CatPose) -> CatStep? {
    switch action {
    case .lantern:
      if age < 1.3 { return nil }
      if age < 4.8 { return (between(1.3, 4.8, home, 193), 0, home < 193, step) }
      if age < 6.7 {
        let swat = (5.6..<6.2).contains(age) && hashCell(seed, 80) < 0.8
        return (193, 0, true, swat ? .swat : .sit)
      }
      if age < 9 { return (between(6.7, 9, 193, 208), 0, true, step) }
      return (between(12.5, 15, 208, home), 0, false, step)
    case .glow:
      if age < 1 || age >= 10.6 { return nil }
      if age < 5 { return (between(1, 5, home, 181), 0, false, step) }
      if age < 6 { return (181, 0, false, .crouch) }
      if age < 6.6 { return recoil(6, from: 181, to: 187) }
      if age < 7.6 { return (187, 0, false, .sit) }
      return (between(7.6, 10.6, 187, home), 0, home > 187, step)
    case .chores:
      if age < 5.2 { return (home, 0, false, age > 4 ? .sit : .rest) }
      if age < 8.6 { return (between(5.2, 8.6, home, 176), 0, false, step) }
      if age < 9.2 { return (176, 0, false, .sit) }
      if age < 11.7 { return (between(9.2, 11.7, 176, home), 0, true, step) }
    case .bath:
      if hashCell(seed, 83) > 0.75 { return (home, 0, true, .sit) }
      if age < 1.2 { return (between(0, 1.2, home, 201), 0, true, step) }
      if age < 4.6 { return (between(1.2, 4.6, 201, 183), 0, false, step) }
      if age < 5.3 { return (183, 0, false, .crouch) }
      if age < 5.9 { return recoil(5.3, from: 183, to: 190) }
      if age < 7 { return (190, 0, false, .sit) }
      if age < 9.6 { return (between(7, 9.6, 190, home), 0, home > 190, step) }
    default: break
    }
    return nil
  }

  func recoil(_ start: Double, from: Int, to: Int) -> CatStep {
    let t = sat((routeAge - start) / 0.6)
    return (
      between(start, start + 0.6, from, to), Int((12 * t * (1 - t)).rounded()), to > from, .leap
    )
  }

  func sparrow(_ x: Int, _ y: Int, flight: Bool, right: Bool, stamp: Stamp) {
    let up = sin(age * 27) > 0
    let rows = flight ? (up ? [".T.", "###"] : ["#T#", ".#."]) : ["..#", "#T#"]
    stamp(rows, x, y, right)
  }

  func cabinEncounter(shore: Int, stamp: Stamp, pixel: Plot) {
    let age = routeAge
    switch action {
    case .rowing where !earlyReturn && (24..<32).contains(age):
      let fly = ease(26.5, 28.6, age)
      let exit = sat((age - 30) / 2)
      let x = 170 + Int(23 * fly + 87 * exit)
      let y = shore - 1 - Int(27 * fly + 8 * sin(fly * .pi) + 36 * exit)
      sparrow(x, y, flight: (fly > 0 && fly < 1) || exit > 0, right: true, stamp: stamp)
    case .lantern:
      let light = ease(3.2, 3.8, age) * ease(11.9, 11.2, age)
      let turn = ease(6, 8.8, age)
      let reach = ease(5.2, 5.9, age) * ease(6.5, 5.9, age)
      let x = Int(mix(197 + 18 * turn + 3 * cos(age * 5), 195, reach).rounded())
      let y = shore - Int(mix(6 + 5 * turn + 2 * sin(age * 7), 4, reach).rounded())
      if light > 0 {
        pixel(x, y, 0xffe6a5, light)
        pixel(x + 1, y + (sin(age * 31) > 0 ? 1 : -1), 0xffedc4, light)
      }
    case .glow:
      let scatter = ease(4.6, 5.6, age) * ease(9.6, 6.6, age)
      for i in 0..<6 {
        let n = Double(i)
        let x = i == 0 ? between(0, 4.8, 202, 178) : 180 + i * 2
        let dx = Int((n - 3) * scatter * 4 + 2 * sin(age * 2 + n))
        let rise = i == 0 ? ease(0, 1.3, age) : ease(2.4, 4.2, age)
        let y = shore - 3 - Int((6 + 2 * cos(age * 3 + n) + 8 * scatter) * rise)
        let power = (0.7 + 0.3 * sin(age * 4 + n)) * rise * ease(12, 10.5, age)
        pixel(x + dx, y, 0xfff895, power)
        pixel(x + dx, y + 1, 0xdafb76, power * 0.42)
      }
      let t = sat((age - 5.45) / 0.5)
      if age > 3 && t < 1 {
        stamp(["F#F", "FFF"], 180 + Int(5 * t), shore - 1 + Int(5 * t - 14 * t * (1 - t)), true)
      }
      ring(x: 185, y: shore + 4, time: age - 5.95, size: 5, pixel: pixel)
    case .chores:
      let t = ease(1.5, 4.5, age)
      let exit = sat((age - 8.2) / 3.8)
      let x = 210 - Int(46 * t + 170 * exit)
      let rise = 32 * (1 - t) + 12 * sin(t * .pi) + 42 * exit
      sparrow(
        x, shore - 1 - Int(rise.rounded()), flight: (t > 0 && t < 1) || exit > 0, right: false,
        stamp: stamp)
    case .bath:
      for dx in -4...4 { pixel(177 + dx, shore - 1, 0x68a1ac, 0.8 * ease(10, 6, age)) }
      let fall = sat((age - 4.9) / 0.4)
      if age >= 4.9 && fall < 1 { pixel(182, shore - 14 + Int(11 * fall * fall), 0xf3ffff, 1) }
      let exit = sat((age - 5.5) / 4)
      let approach = ease(1.8, 0, age)
      let flutter = (1.8..<5.2).contains(age) && sin(age * 14) > 0
      let x = 177 - Int(183 * approach + 183 * exit)
      let y = shore - 2 - Int(45 * approach + 60 * exit)
      sparrow(x, y, flight: approach > 0 || exit > 0 || flutter, right: exit == 0, stamp: stamp)
      if flutter {
        for dx in [-2, 2] { pixel(x + dx, y - 1 - Int(abs(sin(age * 9)) * 3), 0xc7f6fe, 1) }
      }
    default: return
    }
  }
}
