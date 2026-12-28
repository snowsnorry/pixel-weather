import Foundation

/// A route and its furthest completed step suffice for the entire trail.
struct SnowTrace: Equatable {
  let action: LakeAction?
  let time: Double
  var fade = 1.0

  static func step(_ t: Double) -> (x: Int, depth: Int) {
    let path = sat((t - 1) / 3)
    let ice = sat((t - 4) / 3.6)
    return (208 - Int((29 * path + 23 * ice).rounded()), -3 + Int((2 * path + 24 * ice).rounded()))
  }

  func draw(grid: SceneGrid, pixel: LakePose.Plot) {
    if action == .snowSlide && time >= 1.8 {
      for dx in -4...4 {
        pixel(192 + dx, grid.shore - 2, 0xf3ffff, fade * 0.88)
        if abs(dx) <= 2 { pixel(192 + dx, grid.shore - 3, 0xf3ffff, fade) }
      }
    }
    if action == .fox {
      for i in 1...14 {
        let t = Double(i) / 3
        if t > time { break }
        let x = LakePose.foxX(time: t)
        let y = grid.shore + LakePose.foxDepth(x) + i % 2
        pixel(x, y, 0x284161, 0.64 * fade)
      }
    }
    guard action == .iceFishing else { return }
    for i in 1...17 {
      let t = 1 + Double(i) * 0.38
      if t > time { break }
      let step = Self.step(t)
      let y = grid.shore + step.depth + (i.isMultiple(of: 2) ? 1 : 0)
      pixel(step.x, y, 0x254062, fade * 0.53)
      pixel(step.x, y + 1, 0xebf9ff, fade * 0.45)
    }
  }
}

extension LakePose {
  static let drillingTime = 8.6
  static let fishingSpot = SnowTrace.step(7.6)
  static let holeX = fishingSpot.x - 6
  var drilledHole: Bool { action == .iceFishing && age > Self.drillingTime }

  var slip: Bool {
    action == .iceFishing && caught && plan.catX != nil && hashCell(seed, 90) < 0.65
  }

  func winterCat(_ home: Double, step: CatPose) -> CatStep? {
    if action == .snowSlide && age < 4.7 {
      let direction = home < 190 ? -1.0 : 1.0
      let retreat = home + 5 * direction
      if age < 1.8 { return (home, 0, direction < 0, .sit) }
      if age < 2.4 { return recoil(1.8, from: home, to: retreat) }
      if age < 3.6 { return (retreat, 0, direction < 0, .crouch) }
      return (travel(3.6, 4.7, retreat, home), 0, direction < 0, step)
    }
    let age = routeAge
    guard action == .iceFishing && (3..<22.7).contains(age) else { return nil }
    if age < 6 { return (travel(3, 6, home, 181), 0, false, step) }
    if age < 18 { return (181, 0, false, .sit) }
    if !slip { return (travel(18, 22.7, 181, home), 0, true, step) }
    if age < 19.4 { return (travel(18, 19.4, 181, 177), 0, false, .crouch) }
    if age < 19.8 { return (travel(19.4, 19.8, 177, 174), 0, false, .stretch) }
    if age < 20.4 { return recoil(19.8, from: 174, to: 181) }
    return (travel(20.4, 22.7, 181, home), 0, true, step)
  }

  func drawWinter(grid: SceneGrid, stamp: Stamp, pixel: Plot) {
    if slip && (19.4..<20.3).contains(routeAge) {
      for dx in [-1, 1] { pixel(173 + dx, grid.shore, 0xf5ffff, 1) }
    }
    if action == .snowSlide {
      let t = sat((age - 1.42) / 3.3)
      sparrow(
        191 - Int(196 * t), grid.shore - 28 - Int(41 * t), flight: t > 0, right: false, stamp: stamp
      )
    }
    guard action == .snowSlide && age < 1.8 else { return }
    if hashCell(seed, 216) < 0.45 {
      for i in 0..<3 {
        let t = (age - 0.55 - Double(i) * 0.16) / 0.75
        if (0..<1).contains(t) {
          pixel(188 + 3 * i, grid.shore - 16 + Int(13 * t * t), 0xf2fbff, 0.9)
        }
      }
    }
    let y = grid.shore - 25 + Int(10 * ease(0, 1.35, age) + 13 * sq(sat((age - 1.35) / 0.45)))
    for i in -3...3 {
      pixel(192 + i, y + abs(i % 2), 0xf2fbff, 1)
      if age > 1.35 { pixel(192 + i, y - abs(i), 0xf2fbff, 0.7) }
    }
  }

  func winterFisher(shore: Int, figure: Figure, stamp: Stamp, pixel: Plot) {
    let step = SnowTrace.step(doorTime)
    let x = step.x
    let feet = shore + step.depth
    if doorTime < 7.6 {
      let returning = routeAge > 11.5
      stamp(["BBB", "BSS"], x + (returning ? 2 : -3), feet - 1, true)
      figure(.walk(age, carrying: true), x, feet, returning)
      if routeAge > 15.4 && caught { stamp(["PG#"], x - 3, feet - 2, true) }
      return
    }

    stamp(["BBBB", "SBB#"], x, feet, true)
    let hole = Self.holeX
    if age < Self.drillingTime {
      let down = sin(age * 17) > 0
      let hand = feet - (down ? 2 : 4)
      stroke(x - 2, hand, hole, hand, 0x553532, 1, pixel)
      stroke(hole, hand, hole, hand + 2, 0x778995, 1, pixel)
      figure(down ? .drill : .icePull, x, feet - 1, false)
      return
    }

    let bite = FishingTrip(seed: seed).bite(at: age - Self.drillingTime)
    let t = bite?.age ?? -1
    let tug = (0.1..<1.9).contains(t)
    let pull = ease(0.1, 0.75, t) * ease(2.85, 1.8, t)
    let lift = Int(4 * pull)
    let jig = t < 0 && sin(age * 1.3) + sin(age * 0.7) > 1.65 ? -1 : 0
    if doorTime > Self.drillingTime {
      stroke(hole, feet - 3 - lift + jig, hole, feet - lift, 0xfff0d7, 0.9, pixel)
      if bite?.landed == true && pull > 0.55 {
        stamp(["G#", "P.", ".G"], hole, feet + 1 - lift, true)
      }
    }
    stroke(x - 2, feet - (tug ? 4 : 3), hole, feet - 3 - lift + jig, 0x553532, 1, pixel)
    figure(tug ? .icePull : .iceWait, x, feet - 1, false)
  }
}
