import Foundation

extension Frame {
  var lamp: Double {
    let h = moment.scene
    let overcast = ease(0.05, 0.9, max(weather.drops, weather.flakes, daytimeFog))
    return sat(1 - ease(5.8, 6.6, h) + overcast + ease(18.4, 19.2, h))
  }
}

/// The room schedule follows the city's clock and available light. Only the
/// fire and the passing shadow use animation time, independent of the wind.
struct Cabin {
  private let attic, left, hearth, right: Double
  private let curtain: Double
  private let silhouette: Double?

  static func heat(at temperature: Double) -> Double { ease(25, -5, temperature) }

  init?(frame: Frame) {
    guard let hour = frame.localHour else { return nil }
    curtain = frame.curtain
    let lamp = frame.lamp * frame.cabinDimmer
    let h = frame.moment.scene
    let morning = ease(4.5, 5.4, h) * ease(7, 6, h)
    let evening = ease(12, 16, hour)
    // The solar clock wraps during the night. Keep evening rooms lit
    // through that wrap until their local bedtime, even in polar darkness.
    let dusk = h < 6 ? 24 : h
    right = max(frame.sillLight, lamp * evening * ease(18.9, 19.4, dusk) * ease(22, 21.6, hour))
    left = max(frame.roomLight, lamp * max(morning, evening * ease(19.6, 20.1, dusk) * ease(23.6, 23.2, hour)))
    attic = lamp * evening * ease(20.3, 20.9, dusk) * ease(23.1, 22.7, hour)

    let t = frame.elapsed
    let fire = noise(t * 2.2, 11) * 0.7 + noise(t * 5, 23) * 0.3
    hearth = frame.stokingFire ? 1 :
      lamp * (0.9 + (fire - 0.5) * 0.2 * Self.heat(at: frame.temperature))

    // One short crossing per quiet interval. Leave the overnight lamp alone.
    let cycle = Int(t / 71)
    let age = t - Double(cycle) * 71 - 18 - 24 * hashCell(cycle, 35)
    if frame.watchingStorm {
      silhouette = 187
    } else if let x = frame.passingShadow {
      silhouette = x
    } else if frame.roomLight == 0 && !frame.fisherOutside && left > 0.8 && (0..<1.4).contains(age) {
      let p = age / 1.4
      silhouette = 183 + 8 * (cycle.isMultiple(of: 2) ? p : 1 - p)
    } else {
      silhouette = nil
    }
  }

  private var spill: Double { left * (1 - 0.88 * curtain) }

  // Light from the left room falls on the wall above the porch boards.
  func lightPorch(grid: SceneGrid, pixels: inout [UInt32]) {
    guard spill > 0 else { return }
    for row in 135...137 {
      for x in 180...194 {
        let falloff = 1 - sq(Double(x - 187) / 8) - sq(Double(row - 135) / 4.3)
        let i = (row + grid.extraSky) * 276 + x
        pixels[i] = tint(pixels[i], (255, 189, 102), 0.45 * spill * max(0, falloff))
      }
    }
  }

  // Shade 11 in the winter artwork is reserved for the three window
  // reflections. Use the same positions in the full scene and the ice overlay.
  func lightIce(_ pixels: inout [UInt32], indices: [Int], start: Int, palette: [UInt32]) {
    for i in indices {
      let x = i % 276
      let power = x < 200 ? spill : x < 213 ? hearth : right
      let ice = palette[10 + (x & 1)]
      pixels[i - start] = tint(ice, (255, 195, 115), 0.29 * power)
    }
  }

  // Called only for glass in the material map, so the mullions stay intact.
  func light(x: Int, row: Int) -> Double {
    if row < 128 { return attic }
    if x >= 213 { return right }
    if x >= 200 { return hearth }
    if curtain > 0 {
      return left * (1 - 0.88 * ease(0, 1, Double(abs(x - 187)) + 4 * curtain - 3))
    }
    guard let silhouette, row > 130 else { return left }
    let width = row == 131 ? 0.65 : 1.15
    return left * (1 - 0.88 * ease(width + 0.6, width - 0.35, abs(Double(x) - silhouette)))
  }

  // Sharpen the moving shadow over the room light without painting the frame.
  func drawShadow(grid: SceneGrid, plot: LakePose.Plot) {
    guard let silhouette, left > 0, curtain == 0 else { return }
    let center = Int((silhouette * 2).rounded()) + 1
    for (row, radius) in [(1, 1), (2, 2), (3, 2), (6, 2), (7, 3), (8, 3), (9, 3)] {
      for x in (center - radius)..<(center + radius) where (370..<380).contains(x) && x / 2 != 187 {
        plot(x, 2 * (130 + grid.extraSky) + row, 0x191d32, 0.72 * left)
      }
    }
  }

  // Keep the pools on the narrow snowy bank, above the animated ice.
  func lightSnow(grid: SceneGrid, pixels: inout [UInt32]) {
    for (x, power) in [(187, spill), (202, hearth), (215, right)] where power > 0 {
      for d in 0..<3 {
        for dx in -5...5 {
          let y = grid.shore - 3 + d
          let i = y * 276 + x + dx
          let spread = 1 - sq(Double(dx) / Double(4 + d))
          let light = spread * (0.86 - 0.18 * Double(d))
          if light > Artwork.shared.screen(x + dx, 139 + d) {
            pixels[i] = tint(pixels[i], (255, 190, 96), power * light * 0.78)
          }
        }
      }
    }
  }
}
