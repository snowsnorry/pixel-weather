import Foundation

enum Fireflies {
  // Anchors follow the foreground reeds, which stay fixed to the bottom
  // of the artwork as the lake grows. Keep the central light path clear.
  private static let reeds = [(13, 43), (248, 39), (36, 54), (265, 33), (54, 35), (231, 30), (25, 30)]

  static func draw(
    grid: SceneGrid, frame: Frame, time: Double, speed: Double, disturbance: Double = 0,
    plot: (_ x: Int, _ y: Int, _ brightness: Double) -> Void
  ) {
    guard time > 0, !frame.frozen, frame.temperature > 16, speed < 4,
      let altitude = frame.moment.observer?.sunAltitude, altitude < 1
    else { return }
    let dry = frame.weather.clear + frame.weather.cloud
    let light = ease(1, -5, altitude) * ease(16, 19, frame.temperature)
      * ease(4, 1.5, speed) * ease(0.85, 1, dry) * ease(0, 0.6, time)
    guard light > 0 else { return }

    for (i, reed) in reeds.enumerated() {
      let phase = Double(i) * 2.4
      let pulse = sin(time * (1.4 + 0.8 * hashCell(i, 34)) + phase)
      let shimmer = 0.91 + 0.09*sin(time*6.4 + phase)
      let power = light * ease(-0.74, 0.92, pulse) * shimmer
      guard power > 0.05 else { continue }
      let drift = time * (0.44 + 0.14*hashCell(i,35))
      let x = 6 * sin(drift + phase) + 2 * sin(time * 1.24 - phase)
      let rise = i == 2 ? 9 * ease(0.5, 1, sin(time * 0.38)) : 0
      let y = 4 * sin(time * 0.84 - phase) + 2 * cos(time * 1.7 + phase) + rise
      let startle = reed.0 >= 220 ? disturbance : 0
      plot(reed.0 + Int((x + 5 * startle).rounded()),
           grid.height - reed.1 - Int((y + 8 * startle).rounded()), power * (1 - 0.6 * startle))
    }
  }
}
