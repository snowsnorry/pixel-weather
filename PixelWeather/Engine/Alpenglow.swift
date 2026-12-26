import Foundation

/// Keep the last light on the west-facing rock after the solar disk disappears.
struct Alpenglow {
  private let coverage, intensity, shadowLine: Double
  let colors: [UInt32]

  init?(moment: Moment, clear: Double) {
    // The scene clock stretches with day length. Use local sunset for the
    // golden hour and finish by the end of twilight, even on short evenings.
    guard let minutes = moment.minutesFromSunset, minutes > -135, minutes < 40,
      moment.scene > 12.5, moment.scene < 21.8, clear > 0
    else { return nil }
    let evening = ease(-65, 0, minutes)
    let dusk = max(ease(0, 40, minutes), ease(20.5, 21.8, moment.scene))
    // Bring in the warm hue independently of the light level. The ridge
    // already receives its strongest light while the sun is still high.
    let onset = ease(-135, -65, minutes) * ease(12.5, 14, moment.scene)
    coverage = onset * clear * (1 - dusk)
    intensity = 1 - 0.14 * evening - 0.34 * dusk
    // Rows of the original terrain. The summit is at row 62.
    shadowLine = 94 - 18 * evening - 15 * dusk

    let pink = max(dusk, ease(-5, 20, minutes))
    typealias RGB = (Double, Double, Double)
    func tint(_ gold: RGB, _ sunset: RGB, _ rose: RGB) -> UInt32 {
      func channel(_ a: Double, _ b: Double, _ c: Double) -> UInt32 {
        UInt32(mix(mix(a, b, evening), c, pink).rounded())
      }
      let r = channel(gold.0, sunset.0, rose.0)
      let g = channel(gold.1, sunset.1, rose.1)
      let b = channel(gold.2, sunset.2, rose.2)
      return r | (g << 8) | (b << 16) | 0xff00_0000
    }
    colors = [
      tint((218, 116, 68), (202, 86, 80), (174, 76, 115)),
      tint((254, 170, 86), (246, 132, 102), (225, 105, 150)),
      tint((255, 223, 145), (255, 193, 145), (255, 158, 177)),
    ]
  }

  func color(x: Int, row: Int, base: Double, slope: Double, snow: Bool) -> UInt32 {
    guard Double(row) < shadowLine + 8 else { return 0 }
    let face = ease(-0.65, 1.3, slope)
    let ridge = ease(2.14, 2.55, base)
    let height = Double(row) + 6 * (1 - face) - ridge * 2
    let light = ease(shadowLine + 6, shadowLine - 8, height)
    let exposure = 0.06 + 0.67 * face + 0.29 * ridge + (snow ? 0.15 : 0)
    let screen = Artwork.shared.screen(x, row)
    guard light * coverage * exposure > screen else { return 0 }
    let level = light * intensity * (0.69 * face + 1.14 * ridge + (snow ? 0.45 : 0))
    return colors[min(2, Int(level + Artwork.shared.screen(x + 3, row + 2)))]
  }
}
