import Foundation

extension LakePose {
  // Hand position shared by all four loaded walking frames and the standing hold.
  // The props and their moving endpoints stay on the 552-column grid.
  struct Grip {
    let x, y, direction: Int

    init(x: Int, feet: Int, right: Bool) {
      self.x = 2 * x + (right ? 3 : -4)
      y = 2 * feet - 4
      direction = right ? 1 : -1
    }
  }

  func drawBucket(center: Int, bottom: Int, fine: Plot, pixel: Plot) {
    if tipped && (23..<31.5).contains(routeAge) {
      FisherSprite.tippedBucket.drawFine(center: center - 2, bottom: bottom, plot: fine)
      let t = (routeAge - 23) / 0.85
      if t < 1 {
        let fx = center - 5 - Int((17 * t).rounded())
        let fy = bottom - 2 + Int((20 * t * t - 6 * t).rounded())
        FisherSprite.catchInHand.drawFine(center: fx, bottom: fy, plot: fine)
      }
      ring(x: center / 2 - 11, y: bottom / 2 + 6, time: routeAge - 23.85, size: 6, pixel: pixel)
    } else {
      FisherSprite.bucket.drawFine(center: center, bottom: bottom, plot: fine)
      if !tipped && routeAge < 31.5 && FishingTrip(seed: seed).hasFish(at: age - 6.7) {
        let tail = center + Int((1.5 * sin(age * 8)).rounded())
        fine(tail, bottom - 4, 0xb9f9e9, 1)
        fine(tail + 1, bottom - 5, 0x357971, 1)
      }
    }
  }

  func drawLamp(_ hand: Grip, light: Double, fine: Plot, pixel: Plot) {
    let center = hand.x + hand.direction
    if light > 0 {
      for dx in -2...2 {
        pixel(center / 2 + dx, (hand.y + 3) / 2, 0xffad48, light * (0.5 - 0.16 * Double(abs(dx))))
      }
    }
    let lamp = light > 0.25 ? FisherSprite.lamp : .unlitLamp
    lamp.drawFine(center: center, bottom: hand.y + 5, plot: fine)
  }

  func drawCan(_ hand: Grip, pouring: Bool, fine: Plot) {
    let right = hand.direction > 0
    let center = hand.x + 3 * hand.direction
    guard pouring, let reach = wateringReach else {
      FisherSprite.wateringCan.drawFine(center: center, bottom: hand.y + 5, right: right, plot: fine)
      return
    }
    FisherSprite.pouringCan.drawFine(center: center, bottom: hand.y + 4, right: right, plot: fine)
    // A longer arc reaches the second flower bed without moving the spout.
    let spout = center + 4 * hand.direction
    for offset in [0.0, 0.5] {
      let t = wrap(age * 2.4 + offset, 1)
      let x = spout + hand.direction * Int((Double(reach == 1 ? 5 : 10) * t).rounded())
      let y = hand.y + 2 + Int((7 * t * t - 4 * t).rounded())
      fine(x, y, 0x93e2ee, 1)
    }
  }

  func drawRod(from x: Int, _ y: Int, to tipX: Int, _ tipY: Int, fine: Plot) {
    stroke(x, y, tipX, tipY, 0x402e31, 1, fine)
    let side = tipX < x ? -1 : 1
    fine(x + side, y, 0xc07d49, 1)
    fine(x + 2 * side, y + 1, 0x354854, 1)
    fine(x + 2 * side, y, 0x829eaa, 1)
  }

  // The line meets the float at its waterline. Keep rings on the landscape grid.
  func cast(x: Int, feet: Int, water: Int, start: Double, fine: Plot, pixel: Plot) -> FisherSprite {
    let time = age - start
    let bite = earlyReturn ? nil : FishingTrip(seed: seed).bite(at: time)
    let t = bite?.age ?? -1
    let landed = bite?.landed == true
    let cast = ease(0, 0.8, doorTime - start)
    let tug = ease(0.25, 0.8, t) * ease(2.95, 1.85, t)
    let pulling = (0.25..<1.9).contains(t)
    let gripX = 2 * x - (action == .rowing && !pulling ? 4 : 3)
    let gripY = 2 * feet - (pulling ? 5 : 4)
    let tipX = 2 * x - 4 - Int((14 * cast - 8 * tug).rounded())
    let tipY = gripY - 16 + Int((10 * cast - 8 * tug).rounded())
    let bobX = tipX - Int((12 * cast * (1 - tug)).rounded())
    let pull = landed ? tug : 0
    let dip = (0..<0.4).contains(t)
    let drift = sin(time * 1.7) + 0.6 * sin(time * 2.3)
    let surface = 2 * water + (dip ? 4 : Int((2 * drift).rounded()))
    let bobY = tipY + 8 + Int((Double(surface - tipY - 8) * cast * (1 - pull)).rounded())
    drawRod(from: gripX, gripY, to: tipX, tipY, fine: fine)
    stroke(tipX, tipY + 1, bobX, bobY, 0xc5d5cd, 1, fine)
    ring(x: x - 15, y: water, time: time - 0.8, size: 4, pixel: pixel)
    ring(x: x - 15, y: water, time: t, size: 6, pixel: pixel)
    if landed { ring(x: x - 15, y: water, time: t - 2.85, size: 4, pixel: pixel) }
    if !dip { FisherSprite.float.drawFine(center: bobX, bottom: bobY + 1, plot: fine) }
    if landed && (0.45..<1.9).contains(t) {
      FisherSprite.catchOnLine.drawFine(center: bobX, bottom: bobY + 6, right: sin(t * 21) > 0, plot: fine)
    }
    if action == .rowing { return pulling ? .reel : .rowMiddle }
    return pulling ? .pull : .pier
  }
}
