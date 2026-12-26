import Foundation

// Project a one-dimensional profile of the moving clouds onto the terrain
// and lake. Use continuous puff outlines so sky dithering cannot cause flicker.
struct CloudShadow {
  typealias Row = (scale: Double, strength: Double)
  private let sunX, level, distance, strength: Double
  private var shade = [Double](repeating: 0, count: 276)

  init?(sun: SkyDisk, weather: Blend, grid: SceneGrid, fair: Double) {
    let light = ease(0, 0.4, weather.cloud) * ease(0, 0.4, weather.clear) * sun.alpha * fair
    guard light > 0.001 else { return nil }
    strength = light
    level = 42 + Double(grid.extraSky) * 0.46
    sunX = sun.x
    distance = max(17, level - sun.y)
  }

  mutating func add(_ cloud: Artwork.Cloud, at x: Double) {
    for puff in cloud.puffs {
      let center = x + puff[0]
      let radius = puff[2]
      let first = max(0, Int((center - radius - 2) * 2))
      let last = min(275, Int((center + radius + 2) * 2))
      guard first <= last else { continue }
      for i in first...last {
        let inset = radius - abs(unit(i) - center)
        let density = ease(-2, 4, inset) * min(1, radius / 5)
        shade[i] = max(shade[i], density)
      }
    }
  }

  mutating func softenEdges() {
    let raw = shade
    for x in shade.indices {
      shade[x] = 0.5 * raw[x] + 0.25 * (raw[max(0, x - 7)] + raw[min(275, x + 7)])
    }
  }

  func row(at height: Double) -> Row {
    let below = height - level
    let scale = distance / (distance + max(-12, below))
    return (scale, strength * ease(-12, 3, below))
  }

  func sample(x: Int, row: Row) -> Double {
    let u = min(275, max(0, mix(2 * sunX + 0.5, Double(x), row.scale)))
    let i = Int(u)
    let j = min(275, i + 1)
    return row.strength * mix(shade[i], shade[j], u - Double(i))
  }
}
