import Foundation

extension LakePose {
  var wetPaw: Bool { pounce && hashCell(seed, 84) < 0.67 }
  static func waitsForYoung(_ seed: Int) -> Bool { hashCell(seed, 157) < 0.72 }
  var straggler: Bool { action == .ducks && plan.season.brood && Self.waitsForYoung(seed) }
  var defendsBrood: Bool {
    straggler && plan.catX != nil && hashCell(seed, 85) < 0.65
  }
  static let broodEncounter = 30.6..<36.8
  var meetsBrood: Bool { defendsBrood && Self.broodEncounter.contains(age) }

  // Check once at selection, so an ongoing scene never has to surrender
  // its cat halfway through a walk. Other actors can work through the visit.
  func canShareLake(with candidate: LakeAction, seed: Int, elapsed: Double = 0) -> Bool {
    switch candidate {
    case .ducks, .mallards, .rowing: return false
    // Only an established adult flock can be surprised by an incoming osprey.
    case .osprey: return action == .mallards && age >= 5
    case .fish, .dragonfly: return clearsJump(candidate, seed: seed, elapsed: elapsed)
    case .roof, .flock, .migration, .nest, .frog, .watering, .wood:
      return true
    default:
      guard defendsBrood else { return true }
      // Compare both reservations on the crossing clock, whichever started first.
      let start = age - elapsed
      let cat = candidate == .pierFishing ? Self.pierCatTime(seed) : 0..<candidate.duration(seed: seed)
      return !Self.broodEncounter.overlaps((start + cat.lowerBound)..<(start + cat.upperBound))
    }
  }

  // Reserve the entire arc across all screen heights. In the direction of
  // travel even a straggler moves forward, so only the two endpoints matter.
  func clearsJump(_ action: LakeAction, seed: Int, elapsed: Double = 0) -> Bool {
    guard let start = action.jumpStart(seed) else { return true }
    let landing = start + SceneEvent.flightTime - elapsed
    guard landing > 0 else { return true }
    let launch = age + max(0, start - elapsed)
    let reach = SceneEvent.jumpRadius + 5 + 4  // Fish body and mallard bill.
    if self.action == .mallards {
      let flock = MallardFlock(seed: self.seed)
      let tail = flock.x(flock.count - 1, age: launch)
      let lead = flock.x(0, age: age + landing)
      let center = SceneEvent.center(seed)
      return center + reach < min(tail, lead) || center - reach > max(tail, lead)
    }
    var family = self
    family.age = launch
    let sign = swimsRight ? 1 : -1
    let tail = sign * family.duckX - (plan.season.brood ? 33 + Int(family.lag.rounded()) : 11)
    family.age = age + landing
    let lead = sign * family.duckX
    let center = sign * SceneEvent.center(seed)
    return center + reach < tail || center - reach > lead
  }

  var flushedHeron: Bool { action == .wood && plan.heron && hashCell(seed, 63) < 0.7 }

  func scatter(x: Int, y: Int, time: Double, spread: Int, pixel: Plot) {
    guard (0..<0.8).contains(time) else { return }
    let p = time / 0.8
    for sign in [-1, 1] {
      let fx = x + sign * Int(Double(spread) * (1 - sq(1 - p)))
      let fy = y + sign * Int(2 * p)
      pixel(fx, fy, 0x102e45, 1 - p)
      pixel(fx - sign, fy, 0xeef8dd, 1 - p)
      pixel(fx - 2 * sign, fy + Int(sin(time * 30)), 0x16465b, 0.7 * (1 - p))
    }
  }

  // Swim four columns per second, then drift to a halt beside the jetty.
  // The straggler keeps paddling while the adults wait.
  var swimsRight: Bool { !defendsBrood && hashCell(seed, 65) < 0.5 }
  var duckTravel: Double {
    let glide = straggler ? min(age, 33) + max(0, age - 39) : age
    return -6 + 4 * glide
  }
  var duckX: Int {
    let distance = Int(duckTravel.rounded())
    return swimsRight ? distance : 275 - distance
  }
  var lag: Double {
    guard straggler else { return 0 }
    return 13 * ease(26, 33, age) * ease(39, 33, age)
  }
  var guarding: Bool { defendsBrood && (33.2..<34.55).contains(age) }

  var meals: Int { 1 + Int(4 * hashCell(seed, 148)) }
  func sipTime(_ i: Int) -> Double {
    let time = 6 + (Double(i) + 0.15 + 0.7 * hashCell(seed, 149 + i)) * 49 / Double(meals)
    return time < 26 ? time : time + (straggler ? 14 : 8)
  }

  static func frogDelay(_ seed: Int) -> Double { 1.65 * hashCell(seed, 153) }
  var frogTime: Double { age - min(max(0, age - 2.4), Self.frogDelay(seed)) }
  static func frogJumps(_ seed: Int) -> Bool { hashCell(seed, 158) < 0.8 }
  var frogNearHeron: Bool { action == .frog && plan.heron && !frogOnRight }
  var leaps: Bool { action == .frog && Self.frogJumps(seed) }
  var startle: Double {
    guard leaps else { return 0 }
    let age = frogTime
    return ease(3.1, 3.55, age) * ease(5.5, 3.7, age)
  }

  // A distant pair surfaces locally, closes ranks and dives. Short reactions
  // must not force a swim in from the edge and back in just a few seconds.
  func shelteringDucks(shore: Int, stamp: Stamp, pixel: Plot) {
    let center, gap, depth: Int
    let time, duration: Double
    let right: Bool
    switch action {
    case .rowing where earlyReturn && (21..<29).contains(routeAge):
      let age = routeAge
      time = age - 21
      duration = 8
      center = between(21, 24, 192, 185) + between(24, 29, 0, 15)
      right = age >= 24
      gap = 9
      depth = 14
    case .thunder where startledBirds > 0:
      time = age
      duration = 4.4
      let t = age - (stagedFlash ? Lightning.firstStrike : 0)
      center = between(0, 4.4, 33, 42)
      right = true
      gap = 11 - Int(5 * ease(0.65, 2.2, t))
      depth = 12
    default: return
    }
    for i in 0...1 {
      let x = center + i * gap
      let y = shore + depth + i * 2
      let t = time - 0.22 * Double(i)
      let left = duration - time - 0.22 * Double(1 - i)
      let visible = min(t, left)
      if visible < 0 { continue }
      if visible < 0.6 {
        let count = 1 + Int(visible * 3)
        stamp(Array((t < left ? ["...D.", ".PBDY"] : ["G....", "GBBB."]).prefix(count)), x, y, right)
      } else {
        stamp(["...D.", ".PBDY", "GBBB."], x, y, right)
      }
      for dx in -2...2 { pixel(x + dx, y + 1, 0xc0ebe8, 0.55) }
      ring(x: x, y: y + 1, time: t, size: 4, pixel: pixel)
      ring(x: x, y: y + 1, time: 0.8 - left, size: 4, pixel: pixel)
    }
  }

  func swim(grid: SceneGrid, stamp: Stamp, pixel: Plot) {
    let right = swimsRight
    let sign = right ? 1 : -1
    let center = duckX
    let wake = straggler ? 1 - ease(32, 34, age) * ease(41, 39, age) : 1
    let brood = plan.season.brood
    let delay = lag
    // Keep the entire brood behind the near bird, including on short grids.
    let depth = min(45, Double(grid.lake) * 0.46)
    let nearReeds = ease(73, 35, abs(Double(center - Heron.x)))
    let channel = mix(depth, min(depth, Double(grid.lake - 64)), nearReeds)
    let close = defendsBrood ? ease(14, 33, age) * ease(58, 39, age) : 0
    let surface = grid.shore + Int(mix(channel, 19, close).rounded())
    for i in 0...(brood ? 3 : 1) {
      let trailing = i == 3 ? delay : 0
      let x = center - sign * (i * 11 + Int(trailing.rounded()))
      guard (-13...289).contains(x) else { continue }
      let young = brood && i > 0
      let paddling = age * (young ? 2.3 : 1.6) + Double(i)
      let y = surface + (i % 2) * 2 + Int((0.6 * sin(paddling)).rounded())
      let strength = i == 3 && delay > 0 ? 1 : wake
      let length = young ? 3 : 5
      for d in 1...length {
        let brightness = (1 - Double(d) / Double(length + 1)) * strength * 0.58
        let column = x - sign * (d + (young ? 2 : 4))
        pixel(column, y + d / 3, 0xe9f9e3, brightness)
        if d >= 3 { pixel(column, y - 1, 0xe9f9e3, brightness) }
      }
      if i == 0 {
        let looking = delay > 5
        let head =
          looking
          ? ["...DD....", "..Y#D....", "....PBB#."]
          : [".....DD..", ".....D#Y.", "#...GPB.."]
        var sip = Double.infinity
        for meal in 0..<meals {
          let t = age - sipTime(meal)
          if t >= 0 { sip = t }
        }
        if sip < 1.5 && !looking {
          stamp(["#...GP...", ".LLGGBDD.", "..BBTTD#Y"], x, y, right)
          ring(x: x + sign * 4, y: y + 1, time: sip - 0.5, size: 3, pixel: pixel)
        } else {
          stamp(head + [".LLGGBB..", "..BBTT..."], x, y, right)
        }
        if guarding {
          let up = sin(age * 16) > 0
          stamp(
            up ? ["G...G", "PG.GP", ".GGG."] : ["GGGGP", "..GBB"], x, y - (up ? 2 : 1), right)
        }
        pixel(x + sign * (looking ? -1 : 2), y + 2, 0x164950, 0.65)
      } else if !brood {
        stamp([".....TT..", ".....BBY.", "P...TTB..", ".TTBTBB..", "..BBBB..."], x, y, right)
      } else {
        let turns = i == 3 && delay > 8 && age < 33
        stamp(["..B.", ".BYT", "BBY."], x, y, right != turns)
        if cos(paddling) > 0.6 { pixel(x - sign * 3, y + 1, 0xebffe7, 0.6 * strength) }
      }
      for dx in -2...1 { pixel(x + dx, y + 1, 0x192f3e, 0.58) }
    }
  }

  var surfacing: Gestures { Gestures(seed, 174, 1...3, 0.1..<3.25) }

  func drawWaterEdge(grid: SceneGrid, stamp: Stamp, pixel: Plot) {
    guard !plan.frozen else { return }

    if action == .ripples {
      let x = SceneEvent.landing(seed)
      let y = SceneEvent.surface(seed, grid: grid)
      // Keep every ring in the same quiet-water patch as its source.
      let direction = x % 40 < 20 ? 1 : -1
      let pulses = surfacing
      var drift = 0.0
      for i in 0..<pulses.count {
        let t = pulses[i]
        if i > 0 { drift += 7 * ease(pulses[i - 1], t, age) }
        ring(x: x + direction * i * 7, y: y, time: (age - t) / 1.45, size: 9 - i, pixel: pixel)
      }
      let last = pulses[pulses.count - 1]
      let light = ease(0, pulses[0], age) * ease(last + 0.85, last, age)
      for dx in -2...2 {
        pixel(x + direction * Int(drift.rounded()) + dx, y + 1, 0x091d32, 0.75 * light)
      }
    }

    if let echo = secondSplash {
      let x = SceneEvent.landing(seed)
      let dx = x % 40 < 20 ? 10 : -10
      ring(x: x + dx, y: SceneEvent.surface(seed, grid: grid) + 2, time: age - echo, size: 6, pixel: pixel)
    }

    if plan.warm {
      let age = frogTime
      // Keep the usual right-hand rock. A second frog can surface on a
      // floating pad within stalking distance of the left reeds.
      let nearby = frogNearHeron
      let base = nearby ? Heron.water(grid) - 4 : grid.height - 27
      let x = nearby ? Heron.target + 31 : 241
      let bend = (nearby ? 0 : startle) * sin((age - 3.1) * 11)
      for j in 0..<13 {
        pixel(245 + Int((bend * Double(j) / 5).rounded()), grid.height - 24 - j, 0x2d594d, 0.8)
      }
      stamp(["..GGG..", ".GLLGG.", "#######"], 241, grid.height - 25, true)
      guard action == .frog else { return }
      if nearby {
        let opacity = ease(0, 0.6, age) * ease(leaps ? 9 : 6, leaps ? 8 : 5, age)
        let offset = Int((startle * sin((age - 3.1) * 11)).rounded())
        for dx in -4...4 { pixel(x + dx, base + 1 + offset, 0x6a9461, opacity) }
      }
      if age < 3 || (!leaps && age < 4.5) {
        let flutter = Int((sin(self.age * 22) * 1.4).rounded())
        let wingX = between(0, 2.4, nearby ? 157 : 192, x + 4) + between(3 + Self.frogDelay(seed), 4.5 + Self.frogDelay(seed), 0, 40)
        let wingY = base - 10 - Int(18 * sat((age - 3) / 1.5)) - Int((3 * sin(age * 3) * ease(2.4, 1.8, age)).rounded())
        for dx in [-1, 1] {
          pixel(wingX + dx, wingY - flutter, 0xbceff4, ease(4.5, 3.8, age))
          pixel(wingX + dx * 2, wingY, 0x184962, ease(4.5, 3.8, age))
        }
        pixel(wingX, wingY, 0x1e4551, ease(4.5, 3.8, age))
      }
      if !leaps {
        if (0.7..<4.9).contains(age) {
          stamp([".P.F..", ".#FFF.", "YFF###"], x, base + Int(3 * ease(4.4, 4.9, age)), true)
        }
        ring(x: x, y: base + 3, time: age - 4.9, size: 4, pixel: pixel)
        return
      }
      if nearby && age >= 6.7 {
        ring(x: Heron.target, y: base + 4, time: age - 6.7, size: 6, pixel: pixel)
        scatter(x: Heron.target, y: base + 5, time: age - 6.9, spread: 15, pixel: pixel)
        return
      }
      if age >= 7.9 {
        ring(x: x - 33, y: base + 4, time: age - 7.9, size: 5, pixel: pixel)
        return
      }
      if age < 0.7 { return }
      let leap = sat((age - 3) / 0.56)
      if leap < 1 {
        let lift = Int((40 * leap * (1 - leap)).rounded())
        let feet = base + Int(3 * leap) - lift
        let body =
          leap > 0
          ? [".P.F....", "#FFFFF..", ".YYF.F##", "..#....#"]
          : age > 2.67 ? [".P.F..", ".#FFF.", "YFF###"] : [".P.F..", ".#FFF.", "YFF#FF", ".##.##"]
        stamp(body, x - Int(21 * leap), feet, true)
      } else {
        ring(x: x - 21, y: base + 3, time: age - 3.56, size: 9, pixel: pixel)
        if age >= 4.6 {
          let eyes = between(4.6, nearby ? 6.7 : 7.9, x - 22, nearby ? Heron.target : x - 33)
          stamp(["P.P", "#F#"], eyes, base + 4, true)
          for dx in -2...2 { pixel(eyes + dx, base + 5, 0xabddc6, 0.6) }
          ring(x: eyes, y: base + 4, time: age - 7.4, size: 4, pixel: pixel)
        }
      }
    }
  }
}
