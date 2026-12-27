import Foundation

// A moving front shared by the sky, water and plants. Phase is measured
// in cycles, so a change of speed can accelerate a gust already in flight.
struct Gust: Equatable {
  private let phase, previous, current, next: Double
  private let across, depth, force, steady, width, travel: Double

  static func interval(speed: Double, cycle: Int) -> Double {
    // Seconds between peaks at the two ends of each wind speed band (m/s).
    let bounds: (low: Double, high: Double, slow: Double, fast: Double)
    switch speed {
    case ..<1: return 14
    case ..<3: bounds = (1, 3, 14, 8)
    case ..<6: bounds = (3, 6, 8, 5)
    case ..<10: bounds = (6, 10, 5, 3)
    case ..<15: bounds = (10, 15, 3, 2)
    case ..<25: bounds = (15, 25, 2, 1.2)
    default: bounds = (25, 30, 1.5, 0.8)
    }
    let position = sat((speed - bounds.low) / (bounds.high - bounds.low))
    return mix(bounds.slow, bounds.fast, mix(position, hashCell(cycle, 17), 0.55))
  }

  init(cycles: Double = 0, wind: Double = 0, towardViewer: Double = 0) {
    let speed = hypot(wind, towardViewer)
    let cycle = Int(floor(cycles))
    phase = cycles - Double(cycle) - 0.5
    let amplitude = ease(0.6, 3.5, speed)
    func peak(_ index: Int) -> Double { amplitude * (0.78 + 0.22 * hashCell(index, 29)) }
    previous = peak(cycle - 1)
    current = peak(cycle)
    next = peak(cycle + 1)
    across = wind / max(1, speed)
    depth = towardViewer / max(1, speed)
    force = tanh(speed / 5.5)
    steady = 0.33 * ease(3, 10, speed) + 0.21 * ease(10, 24, speed)
    width = 0.09 + 0.20 * ease(1, 10, speed) + 0.12 * ease(10, 25, speed)
    travel = 0.21 + 0.16 * ease(2, 9, speed)
  }

  // Local delays can put different ends of the lake in adjacent cycles.
  private func pulse(_ t: Double, radius: Double) -> Double {
    let age = t < -0.5 ? t + 1 : t > 0.5 ? t - 1 : t
    let amplitude = t < -0.5 ? previous : t > 0.5 ? next : current
    return amplitude * sq(max(0, 1 - sq(age / radius)))
  }

  var strength: Double { pulse(phase, radius: width) }
  var boost: Double { 1 + 0.55 * strength }

  private func age(x: Double, row: Double) -> Double {
    phase - travel * ((x - 0.5) * across + (row - 0.5) * depth * 0.65)
  }

  func at(x: Double, row: Double, lag: Double = 0) -> Double {
    pulse(age(x: x, row: row) - lag, radius: width)
  }

  // The baseline bend persists between peaks. Crowns lag behind the water
  // longer than reeds and recoil less as the pressure drops.
  func sway(x: Int, near: Bool) -> Double {
    let variation = hashCell(x, 73)
    let lag = (near ? 0.07 : 0.22) + variation * 0.12
    let t = age(x: Double(x) / 276, row: near ? 1 : 0) - width * lag
    let push = pulse(t, radius: width)
    let rebound = pulse(t - width * 1.14, radius: width * 0.66)
      * (near ? 0.33 : 0.23) * (1 - steady)
    let flutter = sin(2 * .pi * (t * 2 + variation)) * 0.09
    let base = steady + flutter * ease(0, 0.2, steady)
    let lateral = across + depth * (variation - 0.5) * 0.65
    return min(1, base + (1 - steady) * (push - rebound)) * force * lateral
  }
}

// Integrate motion so changing wind while scrubbing never resets the wave
// phase or teleports clouds. Widgets also keep this pose for their last frame.
struct SceneMotion {
  private var last = 0.0, cycles = 0.0, depthDrift = 0.0
  private(set) var horizontal = 0.0, towardViewer = 0.0
  private(set) var elapsed = 0.0, drift = 0.0, waves = 0.0
  private(set) var snowTravel = 0.0
  private(set) var smokePhase = 0.0
  private(set) var gust = Gust()
  var wind: Double { horizontal * gust.boost }
  private var chimneyPressure: Double { gust.at(x: 525.0 / 688, row: 0) }

  // Apply the local gust after limiting the base lean, leaving enough
  // room for the plume to respond even in a gale.
  var smokeLean: Double {
    tanh(horizontal / 10) * (70 + 27 * chimneyPressure)
  }

  mutating func advance(to time: Double, frame: Frame) {
    if time == 0 { self = SceneMotion() }
    let dt = max(0, min(time - last, 0.1))
    let blend = last == 0 ? 1 : 1 - exp(-5 * dt)
    last = time
    elapsed += dt
    horizontal = mix(horizontal, frame.wind, blend)
    towardViewer = mix(towardViewer, frame.towardViewer, blend)
    let speed = hypot(horizontal, towardViewer)
    cycles += dt / Gust.interval(speed: speed, cycle: Int(cycles))
    gust = Gust(cycles: cycles, wind: horizontal, towardViewer: towardViewer)
    drift += wind * dt
    depthDrift += towardViewer * gust.boost * dt
    // Distance along the flow stays continuous when the wind turns.
    snowTravel += dt * 71 * tanh(speed / 15) * gust.boost
    smokePhase += dt * (0.35 + 0.16 * tanh(speed / 12) + 0.18 * chimneyPressure)
    // Keep individual crests readable at the terrain pass's lower frame rate.
    waves += dt * (0.24 + 2.2 * tanh(speed / 11) * (1 + 0.35 * gust.strength))
  }

  func applying(to frame: Frame) -> Frame {
    var f = frame
    f.elapsed = elapsed
    f.wave = waves
    f.wind = wind
    f.towardViewer = towardViewer * gust.boost
    f.drift = drift
    f.depthDrift = depthDrift
    f.gust = gust
    return f
  }
}
