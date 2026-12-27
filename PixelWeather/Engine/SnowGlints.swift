import Foundation

/// A crystal stays on the same patch of snow for its entire flash.
struct SnowGlints {
  struct Site {
    let x, y: Int
    let slope: Double
  }

  let sites: [Site]
  let grid: SceneGrid
  let sunlight, direction: Double
  let shadows: CloudShadow?

  // Use sustained wind in m/s here. Gusts affect the local snow cover below.
  static func visibility(windSpeed: Double) -> Double {
    switch windSpeed {
    case ...4: return 1
    case ..<6: return mix(1, 0.75, ease(4, 6, windSpeed))
    case ..<8: return mix(0.75, 0.4, ease(6, 8, windSpeed))
    case ..<10: return 0.4 * ease(10, 8, windSpeed)
    default: return 0
    }
  }

  func draw(
    time: Double, windSpeed: Double, drift: DriftingSnow?, plot: (Int, Int, Double) -> Void
  ) {
    let visibility = Self.visibility(windSpeed: windSpeed)
    guard time > 0, visibility > 0, !sites.isEmpty else { return }
    // Independent clocks avoid a simultaneous change of all highlights.
    for lane in 0..<18 {
      let interval = 1.02 + 0.8 * hashCell(lane, 71)
      let clock = time / interval + hashCell(lane, 72)
      let event = Int(clock)
      let age = (clock - Double(event)) * interval
      let duration = 0.34 + 0.25 * hashCell(event, lane + 73)
      guard age < duration else { continue }
      let site = sites[Int(hashCell(event, lane + 101) * Double(sites.count))]
      let x = site.x, y = site.y
      let near = y >= grid.shore
      let height = near
        ? unit(grid.shore) + 14 * Double(y - grid.shore) / Double(grid.lake)
        : unit(y)
      let shade = shadows.map { $0.sample(x: x, row: $0.row(at: height)) } ?? 0
      let exposure = sunlight * ease(0.7, 0, shade) * ease(-0.65, 0, site.slope * direction)
      let p = age / duration
      let pulse = ease(0, 0.27, p) * ease(1, 0.35, p)
      let power = exposure * pulse * ease(0, 0.22, time)
      guard power > 0.1 else { continue }
      // Attenuate the whole crystal after quantization to keep the pulse
      // duration and pixel silhouette unchanged as wind picks up.
      let cover = drift?.density(x: x, y: y, grid: grid) ?? 0
      let light = visibility * ease(0.45, 0, cover)
      guard light > 0 else { continue }
      plot(x, y, (power * 5).rounded() / 5 * light)
      // Only nearby facets grow a second pair of pixels at peak light.
      let size = hashCell(event, lane + 137)
      if power > 0.63 && size < (near ? 0.46 : 0.09) {
        let radius = near && size < 0.18 && power > 0.9 ? 2 : 1
        for r in 1...radius {
          let ray = (r == 1 && power > 0.86 ? 0.8 : 0.4) * light
          plot(x - r, y, ray)
          plot(x + r, y, ray)
          plot(x, y - r, ray)
          plot(x, y + r, ray)
        }
      }
    }
  }
}
