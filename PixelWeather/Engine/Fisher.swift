import Foundation

struct Woodcutting {
  let seed: Int
  static let arrival = 3.9
  var count: Int { 3 + Int(4 * hashCell(seed, 130)) }
  private var pace: Double { 7.2 + 1.05 * hashCell(seed, 131) }
  var leave: Double { Self.arrival + Double(count) * pace }
  var home: Double { leave + Self.arrival }
  var cooldown: Double { 60 + 60 * hashCell(seed, 320) }

  // Leave room to set a fresh round upright and gather the pieces after the split.
  struct Log {
    let start, first, split: Double
    let blows: Int

    func hit(_ i: Int) -> Double {
      mix(first, split, Double(i) / Double(blows - 1))
    }

    func swing(at time: Double) -> Double? {
      for i in 0..<blows {
        let phase = time - hit(i)
        if (-1.25..<0.35).contains(phase) { return phase }
      }
      return nil
    }
  }

  subscript(index: Int) -> Log {
    let start = Self.arrival + Double(index) * pace
    let blows = hashCell(seed, 321 + index) < 0.4 ? 3 : 2
    let first = start + 2.15 + 0.30 * hashCell(seed, 327 + index)
    return Log(start: start, first: first, split: start + pace - 1.5, blows: blows)
  }

  func log(at age: Double) -> Log {
    self[min(count - 1, max(0, Int((age - Self.arrival) / pace)))]
  }

  var startlesBirds: Bool { hashCell(seed, 63) < 0.7 }
  var alarm: Double { self[0].hit(hashCell(seed, 137) < 0.5 ? 0 : 1) + 0.2 }
}

/// Seconds from the first cast. The seed fixes the schedule without a per-frame random roll.
struct FishingTrip {
  let count: Int
  let extra: Double
  private let seed: Int
  private let first, short, long: Double
  private let shortFirst: Bool

  init(seed: Int) {
    self.seed = seed
    switch hashCell(seed, 118) {
    case ..<0.08: count = 0
    case ..<0.23: count = 1
    case ..<0.47: count = 2
    case ..<0.74: count = 3
    case ..<0.92: count = 4
    default: count = 5
    }
    first = 15 + floor(14 * hashCell(seed, 110))
    short = 12 + floor(11 * hashCell(seed, 111))
    let minimum = count == 5 ? 40.0 : 28.0
    long = minimum + floor((49 - minimum) * hashCell(seed, 112))
    shortFirst = hashCell(seed, 113) < 0.5
    // Keep the entire wait even when no fish bite.
    extra = first + short + long + 3 + floor(7 * hashCell(seed, 114))
  }

  // On busy days split the long gap into two or three irregular waits.
  // Reserve at least twelve seconds per wait before distributing the slack.
  private func time(_ index: Int) -> Double {
    if index == 0 { return first }
    let parts = max(1, count - 2)
    let part = shortFirst ? index - 1 : index
    if part == 0 { return first + short }
    if part > parts { return first + long + short }
    let start = shortFirst ? first + short : first
    if part == parts { return start + long }
    let slack = long - 12 * Double(parts)
    let fraction = (Double(part - 1) + hashCell(seed, 118 + part)) / Double(parts - 1)
    return start + 12 * Double(part) + floor(slack * fraction)
  }

  subscript(index: Int) -> (time: Double, landed: Bool) {
    precondition((0..<count).contains(index))
    return (time(index), hashCell(seed, 62 + index) < 0.65)
  }

  var caught: Bool { hasFish(at: extra) }

  func bite(at time: Double) -> (age: Double, landed: Bool)? {
    for index in 0..<count {
      let bite = self[index]
      if time < bite.time { break }
      if time - bite.time < 4 { return (time - bite.time, bite.landed) }
    }
    return nil
  }

  func hasFish(at time: Double) -> Bool {
    for index in 0..<count {
      let bite = self[index]
      if time < bite.time + 2 { break }
      if bite.landed { return true }
    }
    return false
  }
}

extension LakePose {
  typealias Stamp = ([String], Int, Int, Bool) -> Void

  static func leavesBucket(_ seed: Int) -> Bool {
    FishingTrip(seed: seed).caught && hashCell(seed, 69) < 0.3
  }

  var bucket: Bool { action == .pierFishing && Self.leavesBucket(seed) }
  var tipped: Bool { bucket && plan.catX != nil && hashCell(seed, 70) < 0.7 && routeAge >= 23 }
  var caught: Bool { FishingTrip(seed: seed).caught }

  // Hold the travel choreography at the fishing spot while the line runs on real visit time.
  func routeTime(_ seconds: Double) -> Double {
    let hold: Double
    switch action {
    case .rowing: hold = 15
    case .pierFishing: hold = 9
    case .iceFishing: hold = 10
    default: return seconds
    }
    return min(seconds, max(hold, seconds - FishingTrip(seed: seed).extra))
  }

  var routeAge: Double { routeTime(age) }

  var canChange: Double { 5.05 + hashCell(seed, 139) * 0.55 }
  var wateringReach: Int? {
    guard hashCell(seed, 138) < 0.65 else { return 1 }
    if age < canChange { return 1 }
    return age < canChange + 0.45 ? nil : 2
  }

  // Keep the walk out and the walk home on exactly the same path.
  var doorTime: Double {
    if action == .deer { return min(0.9, age - 6.6, 9.3 - age) }
    if action == .fox { return min(age - 11, 18 - age) }
    if relocates { return min(age - 2.7, 13 - age) }
    if action == .chores { return min(age - catOut + 0.5, 12 - age) }
    if action == .feeder { return min(age, 10 - age) }
    if bucket {
      let t = routeAge
      return t < 22 ? min(t, 21 - t) : min(t - 24, 39 - t)
    }
    return min(age, (action == .wood ? Woodcutting(seed: seed).home : action?.duration(seed: seed) ?? 0) - age)
  }

  func lineStatus(since start: Double) -> String {
    if earlyReturn { return "Reel in" }
    guard let bite = FishingTrip(seed: seed).bite(at: age - start) else {
      return action == .iceFishing ? "Watch the line" : "Watch the float"
    }
    if bite.age < 0.5 { return "Bite" }
    return bite.landed ? "Reel in a fish" : "Fish slips away"
  }

  var fishingStatus: String {
    if bucket && routeAge > 14 {
      if routeAge > 24.4 { return "Retrieve bucket" }
      return tipped ? "Bucket tips → fish escapes" : "Catch on the jetty"
    }
    if doorTime < 6.7 { return age < 7 ? "Walk to jetty" : "Return home" }
    return lineStatus(since: 6.7)
  }

  func stroke(
    _ x: Int, _ y: Int, _ endX: Int, _ endY: Int, _ color: Int, _ alpha: Double,
    _ pixel: Plot
  ) {
    let count = max(1, abs(endX - x), abs(endY - y))
    for i in 0...count {
      let t = Double(i) / Double(count)
      pixel(
        x + Int((Double(endX - x) * t).rounded()),
        y + Int((Double(endY - y) * t).rounded()), color, alpha)
    }
  }

  func ring(x: Int, y: Int, time: Double, size: Int, pixel: Plot) {
    guard (0..<1).contains(time) else { return }
    let radius = 1 + Int((1 - sq(1 - time)) * Double(size))
    for dx in -radius...radius {
      let dy = Int((0.23 * sqrt(Double(radius * radius - dx * dx))).rounded())
      pixel(x + dx, y - dy, 0xf2f9e3, 0.83 * (1 - time))
      if dy > 0 { pixel(x + dx, y + dy, 0x254967, 0.65 * (1 - time)) }
    }
  }

  typealias Figure = (FisherSprite, Int, Int, Bool) -> Void

  // Work in the fisher's 552-column grid from the grip through the cutting edge.
  private func splitWood(
    _ log: Woodcutting.Log, center: Int, bottom: Int, fine: Plot
  ) -> FisherSprite {
    let setup = age - log.start
    let split = age - log.split
    let block = center + 8
    FisherSprite.choppingBlock.drawFine(center: block, bottom: bottom, plot: fine)
    if setup >= 0.55 && split < 0 {
      FisherSprite.log.drawFine(center: block, bottom: bottom - 4, plot: fine)
    } else if (0..<1.15).contains(split) {
      let fall = ease(0, 0.45, split)
      let offset = Int((4 * fall).rounded())
      let y = bottom - 4 + offset
      FisherSprite.splitLog.drawFine(center: block - 1 - offset, bottom: y, right: true, plot: fine)
      FisherSprite.splitLog.drawFine(center: block + 1 + offset, bottom: y, plot: fine)
    }

    // Set the log, straighten, then lift slowly and let the blade accelerate down.
    if setup < 0.8 || split >= 0.65 {
      stroke(block + 3, bottom - 6, block + 5, bottom - 1, 0xad673c, 1, fine)
      stroke(block + 5, bottom - 1, block + 7, bottom - 1, 0x72919c, 1, fine)
      fine(block + 6, bottom, 0xb7d2cb, 1)
      fine(block + 7, bottom, 0xb7d2cb, 1)
      return .low
    }
    let phase = log.swing(at: age) ?? -1.25
    let raise = mix(0.25, 1, ease(-1.25, -0.55, phase))
    let lift = raise * (1 - sq(sat((phase + 0.35) / 0.35))) + 0.25 * ease(0.15, 0.35, phase)
    let arm = Int((3 * ease(0.28, 0.9, lift)).rounded())
    let gripX = center + 3, gripY = bottom - 6 - arm
    let angle = 0.32 + lift * 1.02
    let tipX = gripX + Int((5 * cos(angle)).rounded())
    let tipY = gripY - Int((5 * sin(angle)).rounded())
    stroke(gripX, gripY, tipX, tipY, 0xad673c, 1, fine)
    fine(tipX, tipY, 0x72919c, 1)
    fine(tipX + 1, tipY, 0x72919c, 1)
    if angle > 0.85 {
      stroke(tipX + 2, tipY - 1, tipX + 2, tipY + 1, 0xb7d2cb, 1, fine)
    } else {
      stroke(tipX, tipY + 1, tipX + 2, tipY + 1, 0xb7d2cb, 1, fine)
    }
    if phase >= 0 {
      let t = phase / 0.35
      let dx = Int((6 * t).rounded())
      let dy = Int((16 * t * (1 - t)).rounded())
      fine(block + 2 + dx, bottom - 7 - dy, 0xf5c384, 1)
    }
    return arm == 0 ? .reach : arm == 3 ? .chop : .axeLift
  }

  func drawFisher(
    grid: SceneGrid, dark: Bool, boat: BoatPose?, fine: Plot, figure: Figure, pixel: Plot
  ) {
    guard
      action == .fox || action == .deer || relocates || action == .chores || action == .lantern
        || action == .greeting
        || action == .pierFishing
        || action == .wood || action == .rowing
        || action == .iceFishing || action == .watering || action == .feeder
    else { return }
    let shore = grid.shore
    let age = routeAge
    let door = doorTime
    let returning: Bool
    switch action {
    case .pierFishing where bucket: returning = (10.5..<22).contains(age) || age >= 31.5
    case .pierFishing: returning = age > 14.3
    case .rowing: returning = age > 22
    case .fox: returning = age >= 14.5
    case .deer: returning = age >= 8
    case .feeder: returning = age >= 5
    case .wood: returning = age >= Woodcutting(seed: seed).leave
    default: returning = age > (action?.duration(seed: seed) ?? 0) / 2
    }
    if bucket && (6.7..<31.5).contains(age) {
      drawBucket(center: 310, bottom: 2 * shore - 1, fine: fine, pixel: pixel)
    }
    if action == .wood && Woodcutting(seed: seed).startlesBirds {
      for bird in 0...1 {
        let t = age - Woodcutting(seed: seed).alarm - Double(bird) * 0.25
        if t < 0 || t > 3 { continue }
        let x = 227 + bird * 7 + Int(18 * t)
        let y = shore - 21 - Int(21 * t)
        let wing = Int(sin(t * 19).rounded())
        for dx in -2...2 { pixel(x + dx, y + abs(dx) * wing, 0x1e3549, 0.9) }
      }
    }
    if door < 1.3 {
      let light = ease(0, 0.4, door) * ease(1.3, 0.85, door)
      for x in 207...210 {
        for y in 131...137 { pixel(x, y + grid.extraSky, 0xffb961, 0.85 * light) }
        pixel(x, shore - 4, 0xffcd87, 0.5 * light)
      }
    }
    guard fisherOutside else { return }
    if door < 1 {
      figure(.door, 208, shore - 5, returning)
      return
    }

    if relocates {
      let x = 208 - between(6, 8.5, 0, 20) + between(10, 12, 0, 20)
      let walking = (6..<8.5).contains(age) || age >= 10
      let right = age < 6 || age >= 10
      let hand = Grip(x: x, feet: shore - 3, right: right)
      let cast = ease(3.8, 4.2, age) * ease(6, 5.5, age)
      let tip = hand.x + Int((14 * cast).rounded())
      let top = 2 * (shore - 12) + Int((8 * cast).rounded())
      drawRod(from: hand.x, hand.y, to: tip, top, fine: fine)
      if cast > 0.8 {
        let surface = 2 * (shore + 6)
        stroke(tip, top + 1, tip + 4, surface, 0xc5d5cd, 1, fine)
        FisherSprite.float.drawFine(center: tip + 4, bottom: surface + 1, plot: fine)
      }
      figure(walking ? .walk(self.age, carrying: true) : .lantern, x, shore - 3, right)
      return
    }
    if action == .fox {
      let p = sat((door - 1) / 2)
      let x = 208 + Int(3 * p)
      let feet = shore - 3 + Int((plan.frozen ? 18 : 1) * p)
      let right = p < 1 && !returning
      drawLamp(Grip(x: x, feet: feet, right: right), light: 1, fine: fine, pixel: pixel)
      figure(p == 1 ? .low : .walk(self.age, carrying: true), x, feet, right)
      return
    }
    if action == .iceFishing {
      winterFisher(shore: shore, figure: figure, fine: fine)
      return
    }
    if action == .rowing && door >= 5.4 {
      guard let boat else { return }
      row(boat, shore: shore, figure: figure, fine: fine, pixel: pixel)
      return
    }
    let target: Int
    switch action {
    case .wood, .feeder: target = 224
    case .lantern, .greeting: target = 200
    case .rowing: target = 164
    case .watering: target = 219
    default: target = 151
    }
    let arrival: Double = switch action {
    case .pierFishing: 6.7
    case .rowing: 5.4
    case .wood: Woodcutting.arrival
    default: 3.9
    }
    let x: Int
    if action == .rowing && !earlyReturn && age >= 30.6 {
      x = between(30.6, 31.7, 164, 182) + between(32.45, 35, 0, 26)
    } else {
      x = 208 + Int((Double(target - 208) * sat((door - 1) / (arrival - 1))).rounded())
    }
    let feet = shore - (x < 180 ? 1 : 3)
    let walking = action == .wood ? age < arrival || returning
      : door < arrival && !(action == .rowing && (31.7..<32.45).contains(age))
    let right = (target > 208) != (walking && returning)
    let carryingBucket = bucket && (age < arrival || age >= 31.5)
    if action == .pierFishing && door >= arrival && age < 21 {
      let pose = cast(x: x, feet: feet, water: shore + 11, start: arrival, fine: fine, pixel: pixel)
      figure(pose, x, feet, false)
      return
    }
    let tying = action == .rowing && (30.6..<31.15).contains(age)
    if tying {
      stroke(2 * x - 4, 2 * feet - 1, 338, 2 * shore + 8, 0xba8d55, 1, fine)
      stroke(338, 2 * shore + 8, 340, 2 * shore, 0x684433, 1, fine)
    }
    if offering {
      FisherSprite.catchInHand.drawFine(center: 2 * x - 6, bottom: 2 * feet, plot: fine)
    }
    let carrying = carryingBucket || action == .lantern || action == .watering || (action == .wood && returning) || dark
    var sprite: FisherSprite = walking ? .walk(self.age, carrying: carrying) : .standing
    if follows && (4.35..<(greetingEnd - 0.25)).contains(age) {
      // The cat is on the raised porch. Reach across to its head.
      figure(.greeting, x, feet, false)
      return
    }
    if offering || tying {
      figure(.low, x, feet, false)
      return
    }
    let hand = Grip(x: x, feet: feet, right: right)
    if carryingBucket {
      drawBucket(center: hand.x + hand.direction, bottom: hand.y + 5, fine: fine, pixel: pixel)
    } else if action == .feeder && door >= arrival {
      sprite = .reach
      for i in 0..<3 {
        let t = wrap(age * 1.8 + Double(i) / 3, 1)
        let dx = Int((7 * t).rounded())
        let dy = Int((6 * t * (1 - t)).rounded())
        fine(hand.x + 1 + dx, hand.y - 1 - dy, 0xf2bd50, 1)
      }
    } else if action == .watering {
      if !walking { sprite = wateringReach == nil ? .lantern : .reach }
      drawCan(hand, pouring: !walking, fine: fine)
    } else if action == .wood && !walking {
      let log = Woodcutting(seed: seed).log(at: age)
      sprite = splitWood(log, center: 2 * x, bottom: 2 * feet + 1, fine: fine)
    } else if action == .wood && returning {
      FisherSprite.firewood.drawFine(center: 2 * x - 5, bottom: 2 * feet - 3, plot: fine)
    } else if action == .lantern || dark {
      if !walking { sprite = .lantern }
      let light = action == .lantern ? ease(2.8, 3.3, age) : 1
      drawLamp(hand, light: light, fine: fine, pixel: pixel)
    }
    figure(sprite, x, feet, right)
  }
}
