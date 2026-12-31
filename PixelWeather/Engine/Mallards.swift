import Foundation

/// Distances run from the entry edge, including when a flock comes from the right.
/// Each follower keeps its own waterline and lands a little after the bird ahead.
struct MallardFlock {
  let seed, count: Int
  let right, fliesIn: Bool
  let takeoff: Double
  var midLake: Double { fliesIn ? 5 : 38 }

  init(seed: Int, alarm: Double = .infinity) {
    self.seed = seed
    count = 1 + Int(3 * hashCell(seed, 220))
    right = hashCell(seed, 221) < 0.5
    fliesIn = hashCell(seed, 222) >= 0.5
    let departure = (fliesIn ? 5.0 : 38.0) + 6 + 8 * hashCell(seed, 225)
    takeoff = min(alarm, hashCell(seed, 223) < 0.5 ? .infinity : departure)
  }

  func drake(_ i: Int) -> Bool { hashCell(seed, 226 + i) >= 0.5 }

  // Touch down at 132, skim for one second, then paddle at four columns per second.
  private func swim(_ t: Double) -> Double {
    guard fliesIn else { return -8 + 4 * t }
    let glide = t - 4
    if glide < 0 { return 132 + 20 * glide - 4 * sq(glide) }
    if glide < 1 { return 132 + 20 * glide - 8 * sq(glide) }
    return 144 + 4 * (t - 5)
  }

  private func distance(_ t: Double) -> Double {
    guard t > takeoff else { return swim(t) }
    // Accelerate through the first wingbeats before settling into level flight.
    let lift = t - takeoff
    return swim(takeoff) + 4 * lift + 46 * (lift < 0.8 ? sq(lift) / 1.6 : lift - 0.4)
  }

  func x(_ i: Int, age: Double) -> Int {
    let d = distance(age - 0.18 * Double(i)) - 12 * Double(i)
    return Int((right ? d : 275 - d).rounded())
  }

  var duration: Double {
    let last = Double(count - 1)
    let exit = 286 + 12 * last
    let paddle = midLake + (exit - 144) / 4
    let end = takeoff < paddle ? min(paddle, takeoff + 0.4 + (exit - swim(takeoff)) / 50) : paddle
    return end + 0.18 * last
  }

  var stops: [Double] {
    let arrival: [Double] = fliesIn ? [1.8, 3.65, 4.12, 4.7, 7] : [5, 23, 38]
    return arrival + (takeoff.isFinite ? [takeoff, takeoff + 0.48, takeoff + 1.4] : [duration - 5])
  }

  // The head stays above the wing root. Keep the white collar and chestnut
  // breast on the drake, a dark eye stripe and speckled flank on the hen.
  private static let drakeAfloat = [".....DD.", "n....D#Y", ".GGGPB..", "..nPPB.."]
  private static let henAfloat = [".....tf.", "h....h#O", ".dttdf..", "..hbtb.."]
  private static let drakeFlying = [".......DD.", "n.GGGGPD#Y", ".nPPPBB..."]
  private static let henFlying = [".......tf.", "h.btbdfh#O", ".ddftbd..."]
  private static let wings: [(bottom: Int, rows: [String])] = [
    (-1, ["n....", "nm...", ".nG..", ".mGP.", "..sG."]),
    (-1, ["nn...", ".mG..", "..GP.", "...G."]),
    (-1, ["nnmG.", "...GP"]),
    (1, ["..sG.", ".mGP.", "nn..."]),
    (3, ["..sG.", "..GP.", ".mG..", ".n...", "n...."]),
    (1, ["..sG.", ".mGP.", ".n..."]),
    (0, [".mGGP", "nn..."]),
    (-1, [".nG..", "..mGP", "...G."]),
  ]

  // The spray falls back at the contact point while the bird moves on.
  private func splash(_ i: Int, at time: Double, age: Double, surface: Int, pixel: LakePose.Plot) {
    let t = age - time
    guard (0..<0.8).contains(t) else { return }
    let center = x(i, age: time)
    let spread = Int((6 * ease(0, 0.8, t)).rounded())
    for side in [-1, 1] {
      let edge = center + side * spread
      pixel(edge, surface + 1, 0xf2f9e3, 1 - t)
      pixel(edge - side, surface + 2, 0x254967, 0.6 - 0.7 * t)
      if t < 0.4 {
        let arc = Int((65 * t * (0.4 - t)).rounded())
        pixel(edge + 2 * side, surface - arc, 0xfff9df, 1 - t)
      }
    }
  }

  func draw(age: Double, shore: Int, stamp: LakePose.Stamp, pixel: LakePose.Plot) {
    let sign = right ? 1 : -1
    for i in 0..<count {
      let x = x(i, age: age)
      guard (-12...287).contains(x) else { continue }
      let delay = 0.18 * Double(i)
      let t = age - delay
      let landing = fliesIn ? t - 4 : .infinity
      let lift = t - takeoff
      let surface = shore + 17 + [0, 4, 1][i]
      let male = drake(i)
      let climb = max(0, lift - 0.32)
      let height = landing < 0 ? 5 * sq(landing) - 3 * landing
        : 31 * climb * ease(0.18, 0.95, lift) / (1 + 0.12 * climb)
      let y = surface - Int(height.rounded())
      if fliesIn { splash(i, at: 4 + delay, age: age, surface: surface, pixel: pixel) }
      splash(i, at: takeoff + delay + 0.24, age: age, surface: surface, pixel: pixel)
      if height < 7 {
        let opacity = 1 - height / 7
        for dx in -2...2 { pixel(x + dx, surface + 1, 0x152a40, 0.64 * opacity) }
        pixel(x + 2 * sign, surface + 2, male ? 0x126052 : 0x754533, 0.52 * opacity)
        let paddle = 0.85 + 0.15 * sin(5 * t + Double(i))
        for d in 1...5 where landing >= 0 && lift < 0.4 {
          let column = x - sign * (d + 3)
          let alpha = (0.65 - Double(d) * 0.1) * opacity * paddle
          pixel(column, surface + d / 3, 0xf2f9e3, alpha)
          if d > 2 { pixel(column, surface - 1, 0xcfedf2, alpha) }
        }
      }
      if landing < 0.48 || lift >= 0 {
        let flare = (-0.5..<0.48).contains(landing)
        let beats = lift >= 0 ? lift * 22 : t * 20 + Double(i)
        let phase = flare ? 0 : Int(beats) % Self.wings.count
        let wing = Self.wings[phase]
        if phase < 2 || phase == 7 {
          stamp(["..G", ".G.", "GG."], x + sign, y - 3, right)
        }
        stamp(male ? Self.drakeFlying : Self.henFlying, x, y - 1, right)
        let bottom = height < 3 ? min(0, wing.bottom) : wing.bottom
        stamp(wing.rows, x - sign, y - 1 + bottom, right)
        if flare || (0..<0.45).contains(lift) { pixel(x - sign, y, 0xe17a34, 1) }
      } else {
        stamp(male ? Self.drakeAfloat : Self.henAfloat, x, y, right)
      }
    }
  }
}

extension LakePose {
  var mallardRoute: MallardFlock {
    // Convert the beginning of the plunge to the crossing clock.
    let alarm = dives ? (crossing?.age ?? 0) - age + Self.plungeStart : .infinity
    return MallardFlock(seed: crossing?.seed ?? seed, alarm: min(alarm, crossing?.takeoff ?? .infinity))
  }
}
