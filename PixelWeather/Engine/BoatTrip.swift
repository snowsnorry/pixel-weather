import Foundation

struct BoatRoute: Equatable {
  var progress = 0.0
  var dip = 0.0
}

extension BoatPose {
  func covers(_ column: Int, _ row: Int, margin: Int = 0) -> Bool {
    let k = column - x
    guard (-margin...25 + margin).contains(k) else { return false }
    let depth = row - top(min(25, max(0, k)))
    return (-margin...5 + margin).contains(depth)
  }
}

extension LakePose {
  // A short morning and late-afternoon window can already be in progress
  // when the app opens. Sample it directly even on a static widget.
  static func outing(_ frame: Frame, plan: LakePlan, now: Double?, seed: Int) -> LakePose? {
    guard LakeAction.rowing.available(plan, frame), let time = frame.lakeTime else { return nil }
    let local = time.localTime(now: now)
    let day = Int(floor(local / 86400))
    let hour = wrap(local / 3600, 24)
    let start = (hour < 12 ? 7.0 : 16.0) + hashCell(time.place, day)
    let phase = (hour - start) * 2
    guard (0..<1).contains(phase) else { return nil }
    // Keep the same hull position for the widget and the live visit, even with different bites.
    let duration = LakeAction.rowing.duration(seed: seed)
    let travel = 0.125  // Reserve one eighth of the forecast window for each leg.
    let age: Double
    if phase < travel {
      age = 14 * phase / travel
    } else if phase > 1 - travel {
      age = duration - 14 * (1 - phase) / travel
    } else {
      age = mix(14, duration - 14, (phase - travel) / (1 - 2 * travel))
    }
    return LakePose(plan: plan, action: .rowing, seed: seed, age: age, remaining: duration - age)
  }

  static func resting(_ frame: Frame, plan: LakePlan? = nil, now: Double? = nil) -> LakePose {
    let routine = plan ?? LakePlan(frame, now: now)
    return outing(frame, plan: routine, now: now, seed: 0) ?? LakePose(plan: routine)
  }

  var route: BoatRoute {
    guard action == .rowing else { return BoatRoute() }
    let t = doorTime
    let step = sat((t - 5.85) / 0.8)
    return BoatRoute(progress: ease(6.4, 14, t), dip: 4 * step * (1 - step))
  }

  var offering: Bool {
    action == .rowing && !earlyReturn && caught && plan.catX != nil && (31.7..<32.45).contains(routeAge)
  }
  var boatStatus: String {
    let age = routeAge
    if offering { return "Share the catch" }
    if earlyReturn {
      if age < 22 { return "Reel in" }
      if age < 29.6 { return "Weather turns → row home" }
      if age < 31.4 { return "Secure the boat" }
      return "Back to shelter"
    }
    if doorTime < 5.4 { return age < 18 ? "Walk to berth" : "Return home" }
    if doorTime < 6.4 { return age < 18 ? "Boarding" : "Step ashore" }
    if doorTime < 14 { return age < 18 ? "Row out" : "Row back" }
    return lineStatus(since: 14)
  }

  func row(_ hull: BoatPose, shore: Int, stamp: Stamp, pixel: Plot) {
    let x = hull.x + 13
    let seat = hull.top(13) + 1
    let returning = routeAge > 22
    let t = doorTime
    if t < 6.4 {
      let feet = Int(mix(Double(shore - 1), Double(seat), ease(5.4, 6.4, t)).rounded())
      walkFisher(x, feet: feet, right: returning, walking: true, stamp: stamp)
      return
    }
    let rowing = t < 14
    let phase = age * 4.8
    let lean = rowing ? sin(phase) < -0.15
      : !earlyReturn && (FishingTrip(seed: seed).bite(at: age - 14)?.age ?? 3) < 0.8
    stamp(
      lean
        ? [".CR..", ".RRR.", ".#S..", ".VJJ.", "..VJS", "..##.", ".###."]
        : ["CR...", "RRR..", "#S...", "VJJ..", "VJS..", ".##..", ".###."],
      x, seat, !returning)
    // Keep the seat behind the near rim. Break the reflection below the keel.
    for i in 0..<4 {
      pixel(x + i % 2, seat + 8 + i, i == 3 ? 0xab3e23 : 0xe77942, 0.42 - 0.06 * Double(i))
    }
    if !rowing {
      cast(x: x, hand: seat - 2, water: seat + 13, start: 14, pixel: pixel)
      return
    }
    let sign = returning ? -1 : 1
    let bladeX = x + sign * Int((9 + 5 * sin(phase)).rounded())
    let bladeY = seat + 7 + Int((2 * cos(phase)).rounded())
    stroke(x + (lean ? 2 : 0) * sign, seat - 2, bladeX, bladeY, 0x76432d, 1, pixel)
    let push = wrap(phase + .pi / 2, 2 * .pi)
    if push < .pi && cos(phase) > 0 {
      ring(x: bladeX, y: bladeY + 1, time: push / .pi, size: 3, pixel: pixel)
    }
    pixel(bladeX + sign, bladeY, 0xc07d49, 1)
    if cos(phase) > 0 { pixel(bladeX, bladeY + 1, 0xfcf1cd, 0.9) }
    let strength = sin(.pi * route.progress)
    for i in 1...17 {
      let dx = sign * (11 + i)
      for side in [-1, 1] where (i + Int(age * 8)) % 5 != 0 {
        pixel(x + dx, seat + 4 + side * (i / 5 + 1), 0xe7fbdf, strength * (0.85 - Double(i) / 22))
      }
    }
  }
}
