import Foundation

/// First and last light on the slopes facing the rising or setting sun.
struct Alpenglow {
  private let morning: Bool
  private let daylight: Double
  private let coverage, intensity, shadowLine: Double
  let colors: [UInt32]

  init?(moment: Moment, clear: Double) {
    guard clear > 0 else { return nil }
    // Use real minutes for the light's motion and the scene clock to keep
    // it inside twilight and on the correct side of noon on short days.
    let h = moment.scene
    let lowSun, twilight, pink, weight: Double
    morning = h < 12.5
    if morning {
      guard let minutes = moment.minutesFromSunrise, minutes > -40, minutes < 60, h > 4
      else { return nil }
      twilight = max(ease(0, -40, minutes), ease(6, 4, h))
      lowSun = ease(32, 0, minutes)
      pink = max(twilight, ease(0, -27, minutes))
      daylight = ease(3, 54, minutes)
      weight = ease(60, 30, minutes) * ease(12.5, 11, h) * (1 - twilight * twilight)
    } else {
      guard let minutes = moment.minutesFromSunset, minutes > -135, minutes < 40,
        h > 12.5, h < 21.8
      else { return nil }
      twilight = max(ease(0, 40, minutes), ease(20.5, 21.8, h))
      lowSun = ease(-65, 0, minutes)
      pink = max(twilight, ease(-5, 20, minutes))
      daylight = 0
      weight = ease(-135, -65, minutes) * ease(12.5, 14, h) * (1 - twilight)
    }
    coverage = weight * clear
    intensity = 1 - 0.14 * lowSun - 0.34 * twilight
    // Rows of the original terrain. The summit is at row 62.
    shadowLine = morning
      ? 94 - 16 * lowSun - 13 * sqrt(twilight)
      : 94 - 18 * lowSun - 15 * twilight

    typealias RGB = (Double, Double, Double)
    func tint(_ gold: RGB, _ horizon: RGB, _ rose: RGB) -> UInt32 {
      func channel(_ a: Double, _ b: Double, _ c: Double) -> UInt32 {
        UInt32(mix(mix(a, b, lowSun), c, pink).rounded())
      }
      let r = channel(gold.0, horizon.0, rose.0)
      let g = channel(gold.1, horizon.1, rose.1)
      let b = channel(gold.2, horizon.2, rose.2)
      return r | (g << 8) | (b << 16) | 0xff00_0000
    }
    if morning {
      colors = [
        tint((223, 148, 87), (225, 133, 91), (191, 128, 159)),
        tint((255, 202, 124), (255, 176, 113), (234, 151, 181)),
        tint((255, 240, 189), (255, 222, 156), (255, 194, 212)),
      ]
    } else {
      colors = [
        tint((218, 116, 68), (202, 86, 80), (174, 76, 115)),
        tint((254, 170, 86), (246, 132, 102), (225, 105, 150)),
        tint((255, 223, 145), (255, 193, 145), (255, 158, 177)),
      ]
    }
  }

  func color(x: Int, row: Int, base: Double, slope: Double, snow: Bool) -> UInt32 {
    guard Double(row) < shadowLine + 8 else { return 0 }
    // The very tip is exposed from either side even though the terrain
    // normals there point west.
    let face = morning ? max(ease(-0.65, 1.3, -slope), ease(70, 62, Double(row)))
      : ease(-0.65, 1.3, slope)
    let ridge = ease(2.14, 2.55, base)
    let height = Double(row) + 6 * (1 - face) - ridge * 2
    let light = ease(shadowLine + 6, shadowLine - 8, height)
    let exposure = 0.06 + 0.67 * face + 0.29 * ridge + (snow ? 0.15 : 0)
    let screen = Artwork.shared.screen(x, row)
    // As the light moves downhill, the crest blends back into daylight first.
    let blend = 1 - daylight * ease(95, 72, Double(row))
    guard light * coverage * blend * exposure > screen else { return 0 }
    let level = light * intensity * (0.69 * face + 1.14 * ridge + (snow ? 0.45 : 0))
    return colors[min(2, Int(level + Artwork.shared.screen(x + 3, row + 2)))]
  }
}
