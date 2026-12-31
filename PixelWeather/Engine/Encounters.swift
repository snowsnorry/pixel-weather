import Foundation

/// Short visits split into slots with room for a rest between movements.
/// A frame can sample any slot directly, including after a Debug jump.
struct Gestures {
  let seed, salt, count: Int
  private let start, slot: Double

  init(_ seed: Int, _ salt: Int, _ counts: ClosedRange<Int>, _ span: Range<Double>) {
    self.seed = seed
    self.salt = salt
    count = counts.lowerBound + Int(hashCell(seed, salt) * Double(counts.count))
    start = span.lowerBound
    slot = (span.upperBound - start) / Double(max(1, count))
  }

  subscript(_ i: Int) -> Double {
    start + (Double(i) + 0.27 + 0.46 * hashCell(seed, salt + i + 1)) * slot
  }

  func stops(after delay: Double) -> [Double] {
    (0..<count).map { self[$0] + delay }
  }

  func active(at time: Double, for duration: Double) -> Bool {
    (0..<count).contains { (0..<duration).contains(time - self[$0]) }
  }
}

extension LakePose {
  var washing: Gestures { Gestures(seed, 182, 0...3, 2.05..<3.23) }
  var pecks: Gestures { Gestures(seed, 185, 0...2, 5.02..<6.5) }
  var stalk: Double { 3.65 + 1.15 * hashCell(seed, 188) }
  var greetingStart: Double { 1.1 + 1.35 * hashCell(seed, 189) }
  var greetingEnd: Double { LakeAction.greeting.duration(seed: seed) - 3.45 }
  var catOut: Double { 5.1 + 0.85 * hashCell(seed, 191) }
  var sparrowExit: Double { catOut + 1.45 + hashCell(seed, 192) }
  var dropTime: Double { 4.95 + 0.78 * hashCell(seed, 193) }
  var baths: Gestures { Gestures(seed, 194, 1...3, 1.85..<(dropTime - 0.35)) }
  var twigTaps: Gestures { Gestures(seed, 198, 1...2, 4.9..<6.1) }

  var mothVisits: Gestures { Gestures(seed, 163, 1...3, 4.85..<6.32) }
  var swatTime: Double? {
    guard hashCell(seed, 80) < 0.8 else { return nil }
    let visits = mothVisits
    return visits[Int(hashCell(seed, 167) * Double(visits.count))]
  }

  var chasing: Bool { hashCell(seed, 168) < 0.73 }
  var fireflies: Int { 3 + Int(5 * hashCell(seed, 169)) }
  // Stop on the level bank before the frog jumps into the lake.
  var pursuit: Int { 175 + Int(4 * hashCell(seed, 170)) }
  var startledBirds: Int { Int(5 * hashCell(seed, 164)) }

  var windowStart: Double { 0.85 + 0.95 * hashCell(seed, 171) }
  var windowEnd: Double { windowStart + 1.15 + 1.25 * hashCell(seed, 172) }
  var windowGesture: Int { Int(3 * hashCell(seed, 173)) }
  var atGlass: Bool { action == .window && (windowStart..<windowEnd).contains(age) }

  // A single location controls the path and both lower panes of the window.
  enum CatLocation: Equatable {
    case inside, sill
    case path(Int)
  }

  var catLocation: CatLocation {
    if let relocation { return relocation.cat }
    let home = plan.catX
    switch action {
    case .window where !plan.sill:
      return (0.65..<(LakeAction.window.duration(seed: seed) - 0.65)).contains(age) ? .sill : .inside
    case .rowing where earlyReturn && !skipWelcome && home == nil:
      if (26..<32).contains(routeAge) { return .path(208) }
    case .lantern:
      if age >= 9.5 && (age < 12 || home == nil) { return .sill }
      if (9..<9.5).contains(age) || (12..<12.5).contains(age) { return .inside }
      if (1.3..<9).contains(age) || (home != nil && age >= 12.5) { return .path(home ?? 208) }
    case .glow:
      if (1..<10.6).contains(age) { return .path(home ?? 208) }
    case .chores:
      if (catOut..<11.7).contains(age) { return .path(home ?? 208) }
    default: break
    }
    if let home { return .path(home) }
    return plan.sill && (alarm ?? 3) > 1.6 ? .sill : .inside
  }

  typealias CatStep = (x: Double, lift: Double, right: Bool, pose: CatPose)

  func cabinCat(_ home: Double, step: CatPose) -> CatStep? {
    switch action {
    case .lantern:
      if age < 1.3 { return nil }
      if age < 4.8 && home != 193 { return (travel(1.3, 4.8, home, 193), 0, home < 193, step) }
      if age < 6.7 {
        let swat = swatTime.map { (-0.08..<0.27).contains(age - $0) } ?? false
        return (193, 0, true, swat ? .swat : .sit)
      }
      if age < 9 { return (travel(6.7, 9, 193, 208), 0, true, step) }
      return (travel(12.5, 15, 208, home), 0, false, step)
    case .glow:
      if age < 1 || age >= 10.6 { return nil }
      let stop = Double(pursuit)
      if !chasing { return (home, 0, false, .sit) }
      if age < 5 { return (travel(1, 5, home, stop), 0, home < stop, step) }
      if age < 6 { return (stop, 0, false, .crouch) }
      if age < 6.6 { return recoil(6, from: stop, to: stop + 6) }
      if age < 7.6 { return (stop + 6, 0, false, .sit) }
      return (travel(7.6, 10.6, stop + 6, home), 0, home > stop + 6, step)
    case .chores:
      if age < catOut { return (home, 0, false, age > 4 ? .sit : .rest) }
      if age < 8.6 { return (travel(catOut, 8.6, home, 176), 0, false, step) }
      if age < 9.2 { return (176, 0, false, .sit) }
      if age < 11.7 { return (travel(9.2, 11.7, 176, home), 0, true, step) }
    case .bath:
      if hashCell(seed, 83) > 0.75 { return (home, 0, true, .sit) }
      if age < 1.2 { return (travel(0, 1.2, home, 201), 0, true, step) }
      if age < 4.6 { return (travel(1.2, 4.6, 201, 183), 0, false, step) }
      if age < dropTime { return (183, 0, false, .crouch) }
      if age < dropTime + 0.6 { return recoil(dropTime, from: 183, to: 190) }
      if age < 7 { return (190, 0, false, .sit) }
      if age < 9.6 { return (travel(7, 9.6, 190, home), 0, home > 190, step) }
    default: break
    }
    return nil
  }

  func recoil(_ start: Double, from: Double, to: Double) -> CatStep {
    let t = sat((routeAge - start) / 0.6)
    return (
      travel(start, start + 0.6, from, to), 12 * t * (1 - t), to > from, .leap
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
      let visits = mothVisits
      var reach = 0.0
      for i in 0..<visits.count {
        reach = max(reach, ease(0.26, 0, abs(age - visits[i])))
      }
      let x = Int(mix(197 + 18 * turn + 3 * cos(age * 5), 195, reach).rounded())
      let y = shore - Int(mix(7 + 4 * turn + 2 * sin(age * 7), 6, reach).rounded())
      if light > 0 {
        pixel(x, y, 0xffe6a5, light)
        pixel(x + 1, y + (sin(age * 31) > 0 ? 1 : -1), 0xffedc4, light)
      }
    case .glow:
      let scatter = chasing ? ease(4.6, 5.6, age) * ease(9.6, 6.6, age) : 0
      for i in 0..<fireflies {
        let n = Double(i)
        let x = i == 0 ? between(0, 4.8, 202, pursuit - 3) : pursuit - 1 + i * 2
        let dx = Int((n - 3) * scatter * 4 + 2 * sin(age * 2 + n))
        let rise = i == 0 ? ease(0, 1.3, age) : ease(2.4, 4.2, age)
        let y = shore - 3 - Int((6 + 2 * cos(age * 3 + n) + 8 * scatter) * rise)
        let power = (0.7 + 0.3 * sin(age * 4 + n)) * rise * ease(12, 10.5, age)
        pixel(x + dx, y, 0xfff895, power)
        pixel(x + dx, y + 1, 0xdafb76, power * 0.42)
      }
      guard chasing else { return }
      let t = sat((age - 5.45) / 0.5)
      if age > 3 && t < 1 {
        stamp(["F#F", "FFF"], pursuit - 1 + Int(5 * t), shore - 1 + Int(5 * t - 14 * t * (1 - t)), true)
      }
      ring(x: pursuit + 4, y: shore + 4, time: age - 5.95, size: 5, pixel: pixel)
    case .chores:
      let t = ease(1.5, 4.5, age)
      let exit = sat((age - sparrowExit) / (12 - sparrowExit))
      let x = 210 - Int(46 * t + 170 * exit)
      let rise = 32 * (1 - t) + 12 * sin(t * .pi) + 42 * exit
      sparrow(
        x, shore - 1 - Int(rise.rounded()), flight: (t > 0 && t < 1) || exit > 0, right: false,
        stamp: stamp)
    case .bath:
      for dx in -4...4 { pixel(177 + dx, shore - 1, 0x68a1ac, 0.8 * ease(10, 6, age)) }
      let fall = sat((age - dropTime + 0.4) / 0.4)
      if fall > 0 && fall < 1 { pixel(182, shore - 14 + Int(9 * fall * fall), 0xf3ffff, 1) }
      let exit = sat((age - dropTime - 0.2) / 4)
      let approach = ease(1.8, 0, age)
      let flutter = baths.active(at: age, for: 0.42) && sin(age * 23) > -0.5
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
