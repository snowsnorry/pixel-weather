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

  func row(_ hull: BoatPose, shore: Int, figure: Figure, fine: Plot, pixel: Plot) {
    let x = hull.x + 13
    let seat = hull.top(13) + 1
    let returning = routeAge > 22
    let t = doorTime
    if t < 6.4 {
      let feet = Int(mix(Double(shore - 1), Double(seat), ease(5.4, 6.4, t)).rounded())
      figure(.walk(age), x, feet, returning)
      return
    }
    stroke(2 * x - 2, 2 * seat - 1, 2 * x + 1, 2 * seat - 1, 0x754533, 1, fine)
    // Keep the seat behind the near rim. Break the reflection below the keel.
    for i in 0..<4 {
      pixel(x + i % 2, seat + 8 + i, i == 3 ? 0xab3e23 : 0xe77942, 0.42 - 0.06 * Double(i))
    }
    if t >= 14 {
      let pose = cast(x: x, feet: seat, water: seat + 13, start: 14, fine: fine, pixel: pixel)
      figure(pose, x, seat, false)
      return
    }
    let sign = returning ? -1 : 1
    let phase = age * 4.8
    let swing = sin(phase)
    let reach = Int(swing.rounded())
    let bladeX = 2 * x + sign * Int((18 + 10 * swing).rounded())
    let bladeY = 2 * seat + 14 + Int((4 * cos(phase)).rounded())
    let grip = 2 * x + (returning ? -4 : 3) + 2 * reach * sign
    let hand = 2 * seat - 4
    stroke(grip, hand, bladeX, bladeY, 0x76432d, 1, fine)
    let neck = bladeX - (bladeX - grip) * 4 / (bladeY - hand)
    stroke(neck, bladeY - 4, bladeX + sign, bladeY, 0xc07d49, 1, fine)
    stroke(neck + sign, bladeY - 3, bladeX + 2 * sign, bladeY - 1, 0xe7a15c, 1, fine)
    figure(reach > 0 ? .rowReach : reach < 0 ? .rowPull : .rowMiddle, x, seat, !returning)
    let push = wrap(phase + .pi / 2, 2 * .pi)
    if push < .pi && cos(phase) > 0 {
      ring(x: bladeX / 2, y: bladeY / 2 + 1, time: push / .pi, size: 3, pixel: pixel)
    }
    if cos(phase) > 0 { fine(bladeX, bladeY + 1, 0xfcf1cd, 1) }
    let strength = sin(.pi * route.progress)
    for i in 1...17 {
      let dx = sign * (11 + i)
      for side in [-1, 1] where (i + Int(age * 8)) % 5 != 0 {
        pixel(x + dx, seat + 4 + side * (i / 5 + 1), 0xe7fbdf, strength * (0.85 - Double(i) / 22))
      }
    }
  }
}
