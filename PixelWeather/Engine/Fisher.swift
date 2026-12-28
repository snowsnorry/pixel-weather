import Foundation

struct Woodcutting {
  let seed: Int
  var count: Int { 2 + Int(4 * hashCell(seed, 130)) }
  func hit(_ i: Int) -> Double {
    let pause = i < 2 ? 0 : 0.6 + hashCell(seed, 131)
    return 4.6 + 1.35 * Double(i) + pause + 0.38 * hashCell(seed, 132 + i)
  }
  var alarm: Double { hit(hashCell(seed, 137) < 0.5 ? 0 : 1) + 0.2 }
  var home: Double { hit(count - 1) + 0.45 + 3.9 }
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

  private func drawBucket(_ x: Int, _ feet: Int, stamp: Stamp, pixel: Plot) {
    let age = routeAge
    if tipped && (23..<31.5).contains(age) {
      stamp(["PTT", "P.B", "PTT"], x - 1, feet, true)
      let t = (age - 23) / 0.85
      if t < 1 {
        let fx = x - 2 - Int(9 * t)
        let fy = feet - 1 + Int(10 * t * t - 3 * t)
        stamp(["..#", "#P.", ".P."], fx, fy, true)
      }
      ring(x: x - 11, y: feet + 6, time: age - 23.85, size: 6, pixel: pixel)
    } else {
      stamp(["PPP", "TTT", "BBB"], x, feet, true)
      pixel(x, feet - 3, 0x433833, 1)
      if !tipped && age < 31.5 && FishingTrip(seed: seed).hasFish(at: self.age - 6.7) {
        pixel(x + (sin(self.age * 8) > 0 ? 1 : 0), feet - 3, 0xb9f9e9, 1)
      }
    }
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

  // The float stays in the water between bites. Only the opening and closing strokes
  // follow the route clock, so a weather-driven return can reel in at any time.
  func cast(x: Int, hand: Int, water: Int, start: Double, pixel: Plot) {
    let time = age - start
    let bite = earlyReturn ? nil : FishingTrip(seed: seed).bite(at: time)
    let t = bite?.age ?? -1
    let landed = bite?.landed == true
    let cast = ease(0, 0.8, doorTime - start)
    let tug = ease(0.25, 0.8, t) * ease(2.95, 1.85, t)
    let tipX = x - 2 - Int(7 * cast - 4 * tug)
    let tipY = hand - 8 + Int(5 * cast - 4 * tug)
    let bobX = tipX - Int(6 * cast * (1 - tug))
    let pull = landed ? tug : 0
    let dip = (0..<0.4).contains(t)
    let drift = sin(time * 1.7) + 0.6 * sin(time * 2.3)
    let surface = water + (dip ? 2 : Int(drift))
    let bobY = tipY + 4 + Int((Double(surface - tipY - 4) * cast * (1 - pull)).rounded())
    stroke(x - 1, hand, tipX, tipY, 0x402e31, 1, pixel)
    stroke(tipX, tipY, bobX, bobY, 0xe7edde, 0.45, pixel)
    ring(x: x - 15, y: water, time: time - 0.8, size: 4, pixel: pixel)
    ring(x: x - 15, y: water, time: t, size: 6, pixel: pixel)
    if landed { ring(x: x - 15, y: water, time: t - 2.85, size: 4, pixel: pixel) }
    if !dip {
      pixel(bobX, bobY - 1, 0xff5530, 1)
      pixel(bobX, bobY, 0xffedc3, 1)
    }
    if landed && (0.45..<1.9).contains(t) {
      pixel(bobX, bobY + 1, 0x193449, 1)
      pixel(bobX, bobY + 2, 0x8be4dd, 1)
      pixel(bobX + (sin(t * 21) > 0 ? 1 : -1), bobY + 3, 0x233349, 1)
    }
  }

  // Hold the cap steady. Alternate the leading boot and opposite sleeve
  // on the same beat so the feet stay on the path through a turn.
  func walkFisher(_ x: Int, feet: Int, right: Bool, walking: Bool, stamp: Stamp) {
    let pose = walking ? Int(age * 7.5) % 4 : 0
    let arms: String
    let boots: String
    switch pose {
    case 1:
      arms = "SVJ."
      boots = "..#."
    case 2:
      arms = ".VJS"
      boots = "#..#"
    case 3:
      arms = ".VS."
      boots = ".##."
    default:
      arms = ".VJS"
      boots = ".#.#"
    }
    stamp([".CR.", ".RRR", ".#S.", ".VJ.", arms, ".##.", boots], x, feet, right)
  }

  func drawFisher(grid: SceneGrid, dark: Bool, boat: BoatPose?, stamp: Stamp, pixel: Plot) {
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
    case .wood: returning = age >= Woodcutting(seed: seed).home / 2
    default: returning = age > (action?.duration(seed: seed) ?? 0) / 2
    }
    if bucket && (6.7..<31.5).contains(age) {
      drawBucket(155, shore - 1, stamp: stamp, pixel: pixel)
    }
    if action == .wood && hashCell(seed, 63) < 0.7 {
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
      stamp(["CR.", "#SR", "VJ.", "JS.", "##.", "#.#"], 208, shore - 5, returning)
      return
    }

    if relocates {
      let x = 208 - between(6, 8.5, 0, 20) + between(10, 12, 0, 20)
      let walking = (6..<8.5).contains(age) || age >= 10
      walkFisher(x, feet: shore - 3, right: age < 6 || age >= 10, walking: walking, stamp: stamp)
      let cast = ease(3.8, 4.2, age) * ease(6, 5.5, age)
      let tip = x + Int(8 * cast)
      stroke(x, shore - 5, tip, shore - 12 + Int(4 * cast), 0x563732, 1, pixel)
      if cast > 0.8 {
        stroke(tip, shore - 8, tip + 2, shore + 6, 0xffefd7, 0.65, pixel)
        pixel(tip + 2, shore + 6, 0xff5d34, 1)
      }
      return
    }
    if action == .fox {
      let p = sat((door - 1) / 2)
      let x = 208 + Int(3 * p)
      let feet = shore - 3 + Int((plan.frozen ? 18 : 1) * p)
      if p == 1 {
        stamp(["..RR..", ".RSS#.", "..JJJ.", ".J.JJ.", "S..##.", "..#.#."], x, feet, true)
      } else {
        walkFisher(x, feet: feet, right: !returning, walking: true, stamp: stamp)
      }
      pixel(x - 3, feet - 1, 0xffcb71, 1)
      pixel(x - 3, feet, 0xffb547, 0.55)
      return
    }
    if action == .iceFishing {
      winterFisher(shore: shore, stamp: stamp, pixel: pixel)
      return
    }
    if action == .rowing && door >= 5.4 {
      guard let boat else { return }
      row(boat, shore: shore, stamp: stamp, pixel: pixel)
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
    let arrival = action == .pierFishing ? 6.7 : action == .rowing ? 5.4 : 3.9
    let x: Int
    if action == .rowing && !earlyReturn && age >= 30.6 {
      x = between(30.6, 31.7, 164, 182) + between(32.45, 35, 0, 26)
    } else {
      x = 208 + Int((Double(target - 208) * sat((door - 1) / (arrival - 1))).rounded())
    }
    let feet = shore - (x < 180 ? 1 : 3)
    let right = (target > 208) != returning
    if bucket && (age < arrival || age >= 31.5) {
      drawBucket(x + 2, feet - 1, stamp: stamp, pixel: pixel)
    }
    if action == .pierFishing && door >= arrival && age < 21 {
      let lean = (FishingTrip(seed: seed).bite(at: self.age - arrival)?.age ?? 3) < 0.8
      stamp(lean ? ["CR..", "RR#.", "SJ..", "SJV.", "###.", "#..#"]
                 : [".CR.", "RR#.", ".SJ.", "SJV.", "###.", "#..#"], x, feet, true)
      cast(x: x, hand: feet - 2, water: shore + 11, start: arrival, pixel: pixel)
      return
    }
    let tying = action == .rowing && (30.6..<31.15).contains(age)
    if tying {
      stroke(x - 2, feet - 2, 169, shore + 4, 0xba8d55, 1, pixel)
      stroke(169, shore + 4, 170, shore, 0x684433, 1, pixel)
    }
    if offering {
      let hand = x - 3
      stamp(["PG#", "#.."], hand, feet, true)
    }
    if (follows && (4.35..<(greetingEnd - 0.25)).contains(age)) || offering || tying {
      stamp(["..RR..", ".RSS#.", "..JJJ.", ".J.JJ.", "S..##.", "..#.#."], x, feet, true)
    } else {
      walkFisher(
        x, feet: feet, right: right,
        walking: door < arrival && !(action == .rowing && (31.7..<32.45).contains(age)),
        stamp: stamp)
    }
    if plan.season == .winter { pixel(x - 1, feet - 3, 0x952438, 1) }
    if action == .feeder && door >= arrival {
      for dx in 1...3 { pixel(x + dx, feet - 3, 0xffc583, 1) }
      pixel(x + 4, feet - 3, 0xf2bd50, 1)
    } else if action == .watering {
      let can = x + (door < arrival && returning ? -2 : 2)
      stamp([".G.", "LLL", "GGG"], can, feet - 1, true)
      if door >= arrival, let reach = wateringReach {
        pixel(x + 4, feet - 3, 0xb5c9ca, 1)
        let drop = Int(age * 10) % 3
        pixel(x + 5 + drop * reach, feet - 3 + drop, 0x93e2ee, 1)
      }
    } else if action == .wood && door >= arrival {
      let logs = Woodcutting(seed: seed)
      var hit = 0.0
      for i in 0..<logs.count {
        let phase = age - logs.hit(i)
        if (-0.7..<0.3).contains(phase) { hit = phase + 0.7 }
      }
      let y = feet - 2 - Int(6 * ease(0.7, 0.4, hit) * ease(0, 0.32, hit))
      stroke(x + 1, feet - 2, x + 4, y, 0x773e2e, 1, pixel)
      pixel(x + 4, y - 1, 0xb7d2cb, 1)
      stamp(["SS#", "###"], x + 4, feet, true)
      if (0.7..<1).contains(hit) { pixel(x + 6, feet - 3, 0xf5c384, 1) }
    } else if action == .wood && returning {
      stamp(["SS#", "S##"], x - 2, feet - 2, true)
    } else if action == .lantern {
      let hand = x - 3
      let light = ease(2.8, 3.3, age)
      for dx in -2...2 {
        pixel(hand + dx, feet - 2, 0xffad48, light * 0.5)
      }
      stamp([".B.", "#B#", ".B."], hand, feet - 1, true)
      pixel(hand, feet - 2, 0xfffbc3, light)
    } else if dark {
      let hand = x + (right ? 2 : -2)
      pixel(hand, feet - 2, 0xffdf84, 1)
      pixel(hand, feet, 0xffce68, 0.6)
    }
  }
}
