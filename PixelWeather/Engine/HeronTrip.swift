import Foundation

/// The cat waits for touchdown. Both outcomes leave enough time to turn
/// on the boards and to settle back in the shallows before the scene ends.
struct HeronTrip {
  let catYields: Bool
  let launch = 1.0, crossing = 10.0
  var arrival: Double { launch + crossing }
  var warning: Double { arrival + 3.2 }
  var leave: Double { warning + (catYields ? 4.2 : 1.2) }
  var home: Double { leave + crossing }
  var duration: Double { home + 2 }

  init(seed: Int) { catYields = hashCell(seed, 58) < 0.6 }

  // Distance from the reeds. Integrate a one-second acceleration and
  // deceleration so the bird keeps moving between them at a steady speed.
  func progress(_ seconds: Double) -> Double {
    let t = min(crossing, max(0, seconds))
    let start = 0.5 * sq(max(0, 1 - t))
    let end = 0.5 * sq(max(0, t - crossing + 1))
    return (t - 0.5 + start - end) / (crossing - 1)
  }

  var stops: [Double] {
    [launch - 0.2, launch + 0.5, launch + 4, arrival - 0.4, arrival + 0.5,
     warning + 0.3, warning + 1.6, leave + 4, home - 0.6, home + 0.1, home + 1.6]
  }

  func status(at age: Double) -> String {
    if age < arrival { return "Flying to the jetty" }
    if age < warning { return "Cat approaches" }
    if age < warning + 2 { return catYields ? "Cat backs away" : "Heron gives way" }
    if age < leave { return "Heron holds the jetty" }
    return age < home ? "Flying back to the reeds" : "Back in the shallows"
  }
}

extension Woodcutting {
  // The bird turns away from the axe and stays away until the fisher is home.
  var heronLaunch: Double { alarm + 1.4 }
  var heronLanding: Double { home + 4.5 }

  func duration(heron: Bool) -> Double {
    heron && startlesBirds ? heronLanding + 1.2 : home + 2
  }
}

extension Heron {
  // All poses share a shoulder origin, including the two standing silhouettes.
  // Change the amount of detail as the bird recedes, keeping the bill legible.
  fileprivate static let airborne = [
    sprite(["....#W", ".sLLCW**", "##msC"], anchor: 2),
    sprite([".....#W", "..sLLCW**", "#mmsLC"], anchor: 3),
    sprite(["......#W", "..sLLsCW**", "#mmsLLW", "...mmC"], anchor: 3),
    sprite([".......#W", "...LLLsCW***", ".sssssCW", "##mmssC"], anchor: 4),
    sprite(["........#W", "...sLLLsCW***", ".sssss#CW", "##mmmssC", "....mmC"], anchor: 4),
    sprite([".........#W", "....LLL.sCW****", "..sLLssmCW", "##ssmmmLCW", "....mmsC"], anchor: 5),
    sprite(["..........#WW", "....sLLL.sCWW****", "..sLLsssm#CW", ".ssmmmmmsCW", "##..mmssCC"], anchor: 6),
    sprite(["..........##W#", "....sLLL.sCWWW****", "..sLLLsssm#CW", ".ssmmmmmsLCW", "##..mmsssCC", ".....#mmC"]),
    sprite([".........###W#", ".....sLLL.CWWW*****", "...sLLLssm#CW..++", "..ssmmmmsLCW", "##mmmssmsCW", ".....#mmCC"]),
  ]

  fileprivate static func body(near: Double, depth: Double, mark: (Int, Int, Int) -> Void) {
    if near < 0.46 {
      // Shorten the neck one row at a time before tucking the head against
      // the shoulders. The legs move independently below the fifth row.
      let tuck = Int((ease(-0.35, 0.5, near) * 7).rounded())
      for (dx, row, ink) in waiting where row > 5 {
        if row > 9 && row <= 9 + tuck { continue }
        mark(dx, 8 - row + (row > 9 ? tuck : 0), ink)
      }
    } else {
      let shape = airborne[Int((Double(airborne.count - 1) * (1 - depth)).rounded())]
      let shoulder = (shape[0].depth + 1) / 2
      for (dx, row, ink) in shape { mark(dx, shoulder - row, ink) }
    }
  }

  // Add one extra beat during the first four seconds, easing from a
  // strong push off the water into a steady cadence.
  fileprivate static func takeoffBeat(_ t: Double) -> Double {
    1 - sq(1 - sat(t / 4))
  }

  // The wrist leads the outer feathers through each change of direction.
  fileprivate static func wing(
    back: Bool, size: Double, beat: Double, phase: Double, mark: (Int, Int, Int) -> Void
  ) {
    guard size > 0 else { return }
    let span = max(1, Int((14 * size).rounded()))
    let sweep = back ? 0.56 : -0.88
    let lag = 0.29 * sin(2 * .pi * phase)
    for i in 0...span {
      let f = Double(i) / Double(span)
      let bend = 4 * f * (1 - f)
      let dx = Double(i) * sweep * (1 - 0.42 * abs(beat)) + size * bend
      let dy = -Double(i) * (beat * 0.78 + lag * f) - 1.5 * size * bend
      let width = Int((size * (4 + 2 * bend - 3 * sq(f))).rounded())
      for j in 0...width {
        let color: Int
        if i == span || (f > 0.72 && j > width / 2) { color = 0x293853 }
        else if back { color = 0x526684 }
        else if j == 0 { color = 0xcacdd0 }
        else { color = j * 2 < width ? 0x91a3b6 : 0x526684 }
        mark(Int(dx.rounded()) - j + width / 2, Int(dy.rounded()), color)
      }
    }
  }

  fileprivate static let jetty = sprite(["...W**", "..C", "sLC", "msW", ".#.#", ".#.#"], anchor: 1)
  fileprivate static let pivot = sprite(["..W", "..*", ".LC", ".mC", ".#.#", ".#.#"], anchor: 2)
  fileprivate static let turning = sprite([
    ".....WWW", "...###W#C", "....sCWWW**", "....#CW", "...#CW",
    "...#CW", "....sCW", "..sLLmCW", ".sLCLs#CW", ".sLLssmCW",
    "sLsssmsCW", "sm##msLCW", "#..#mssC", "...#..m", "...#..#", "...#..#", "..m...#", "..#...#",
  ], anchor: 4)
  fileprivate static let front = sprite([
    "..WWW", ".#W#W#", "..C*C", "..C*C", ".sCW", ".sCW", "..sCW",
    ".sLCWs", "sLmCWCL", "sLsCWCs", "mssCWCm", "#msCCm#", ".#mmm#",
    ".#..m", ".#..#", ".#..#", ".#..#", ".#..#",
  ], anchor: 3)

  // Run the same turn in either direction, passing through a head-on pose.
  fileprivate static func turn(at time: Double, water: Int, pixel: LakePose.Plot) {
    let shape = abs(time) >= 0.3 ? waiting : abs(time) < 0.1 ? front : turning
    ripples(x: x, water: water, pixel: pixel)
    for (dx, depth, ink) in shape {
      let col = x + (time < 0 ? -dx : dx)
      pixel(col, water - depth, ink, 1)
      if depth % 4 != 0 { pixel(col, water + depth * 3 / 4, ink, 0.25) }
    }
  }
}

extension LakePose {
  private func drawHeronLegs(
    scale: Double, trailing: Double, crouch: Double, mark: (Int, Int, Int) -> Void
  ) {
    let reach = 11 * scale * trailing
    let drop = Int(((7 * (1 - trailing) - crouch) * scale).rounded())
    for side in [-1, 1] {
      let hip = Int(((side < 0 ? -1.0 : 2.0) * scale).rounded())
      let toe = Int((Double(2 * side) * scale * (1 - trailing) - reach).rounded())
      let end = max(1, drop) + (side == 1 && reach > 4 ? 1 : 0)
      stroke(hip, 1, toe, end, side < 0 ? 0x142137 : 0x293853, 1) { dx, dy, color, _ in
        mark(dx, dy, color)
      }
    }
  }

  func drawStartledHeron(_ logs: Woodcutting, grid: SceneGrid, pixel: Plot) {
    drawHeronFlight(out: age - logs.heronLaunch, back: logs.heronLanding - age, grid: grid, pixel: pixel)
  }

  func drawHeronFlight(out: Double, back: Double, grid: SceneGrid, pixel: Plot) {
    let water = Heron.water(grid)
    ring(x: Heron.x, y: water, time: -back, size: 10, pixel: pixel)
    if out < -1.25 || back < -0.55 {
      Heron.draw(
        grid: grid, age: idleTime ?? age, step: 0, hunting: false, strike: nil,
        alert: out < 0, pixel: pixel)
      return
    }
    if out < -0.55 {
      Heron.turn(at: -out - 0.85, water: water, pixel: pixel)
      return
    }

    ring(x: Heron.x, y: water, time: out, size: 9, pixel: pixel)
    let returning = back < out
    let near = min(out, back)
    if near <= 0 { Heron.ripples(x: Heron.x, water: water, pixel: pixel) }

    // Accelerate away along the bank, then make a lower, slower approach.
    // Reverse direction only when the whole bird is outside the picture.
    let t = max(0, near)
    let ramp = returning ? 1.0 : 0.6
    let speed = returning ? 19.0 : 40.0
    let distance = speed * (t < ramp ? sq(t) / (2 * ramp) : t - ramp / 2)
    guard distance < 76 else { return }
    let climb = 1 - sq(1 - sat(t / (returning ? 2.4 : 1.7)))
    let phase = returning ? -1.1 * t : 1.25 * t + Heron.takeoffBeat(t)
    drawFlight(
      x: Heron.x - Int(distance.rounded()), surface: Double(water), depth: 0.15 * distance / 76,
      near: near, right: returning, landing: returning, phase: phase,
      climb: climb, lift: (returning ? 12 : 15) * climb, pixel: pixel)
  }

  func drawCrossing(grid: SceneGrid, pixel: Plot) {
    let trip = heronTrip
    let water = Heron.water(grid)
    let returning = age >= trip.leave - 0.7
    let t = age - (returning ? trip.leave : trip.launch)
    let near = returning ? trip.crossing - t : t
    let far = trip.crossing - near
    ring(x: Heron.x, y: water, time: age - trip.launch, size: 9, pixel: pixel)
    ring(x: Heron.x, y: water, time: age - trip.home, size: 10, pixel: pixel)

    if near < -0.55 {
      let turn = age - trip.home
      if returning && turn < 1.35 {
        Heron.turn(at: turn - 1.05, water: water, pixel: pixel)
      } else {
        Heron.draw(
          grid: grid, age: idleTime ?? age, step: 0, hunting: false, strike: nil,
          alert: false, pixel: pixel)
      }
      return
    }
    if near <= 0 { Heron.ripples(x: Heron.x, water: water, pixel: pixel) }

    // Project the whole waterline, including the extra lake on tall grids.
    let u = trip.progress(near)
    let depth = u / (0.58 + 0.42 * u)
    let scale = mix(1, 0.33, depth)
    let arc = sin(.pi * u)
    let x = Int((mix(Double(Heron.x), 157, depth) - (returning ? 6 * arc : 0)).rounded())
    let surface = mix(Double(water), Double(grid.shore), depth)

    // Twelve full beats put the wings up for both takeoff and touchdown.
    // Time keeps advancing even as perspective slows the bird on screen.
    let phase = 11 * sat(t / trip.crossing) + Heron.takeoffBeat(t)
    // Push off swiftly, then ease up into clear air above the tree line.
    let climb = (1 - sq(1 - sat(t / 2.5))) * (1 - sq(1 - sat((trip.crossing - t) / 3)))
    let lift = (26 * scale + 14 * arc) * climb
    let warning = age - trip.warning
    let flare = ease(-0.3, 0, warning) * ease(0.9, 0.5, warning)
    drawFlight(
      x: x, surface: surface, depth: depth, near: near, far: far, right: !returning,
      landing: t >= trip.crossing / 2, phase: phase, climb: climb, lift: lift,
      flare: flare, pixel: pixel)
  }

  // Distances in time from each bank are positive in the air and negative
  // while standing. A flight along the reeds never approaches the jetty.
  private func drawFlight(
    x: Int, surface: Double, depth: Double, near: Double, far: Double = .infinity,
    right: Bool, landing: Bool, phase: Double, climb: Double, lift: Double,
    flare: Double = 0, pixel: Plot
  ) {
    let scale = mix(1, 0.33, depth)
    let contact = min(near, far)
    // A quicker downstroke leaves more time to recover and spread the tips.
    let strokePhase = phase + 0.04 * (1 - cos(2 * .pi * phase))
    let beat = cos(2 * .pi * strokePhase)
    let open = max(ease(-0.4, 0, contact), flare)
    let crouch = 1.5 * ease(-0.55, -0.2, contact) * ease(0.08, -0.2, contact)
    let height = mix(8, 3, depth) + lift - (crouch + beat * climb) * scale
    let y = Int((surface - height).rounded())
    let direction = right ? 1 : -1
    let reflection = ease(0.85, 0.35, depth) * ease(25, 4, lift)
    func mark(_ dx: Int, _ dy: Int, _ ink: Int) {
      let col = x + direction * dx
      let row = y + dy
      pixel(col, row, ink, 1)
      let gap = Int(surface.rounded()) - row
      if reflection > 0 && gap > 0 && gap % 4 != 0 {
        let wave = Int(sin(Double(gap) * 2 + age * 4).rounded())
        pixel(col + wave, row + gap + gap * 3 / 4, ink, 0.25 * reflection)
      }
    }

    func wing(_ back: Bool) {
      // Keep the first and last downstrokes clear of the water and deck.
      let stroke = beat < 0 ? beat * mix(0.42, 1, ease(0.3, 1.15, contact)) : beat
      Heron.wing(back: back, size: scale * open, beat: stroke, phase: strokePhase, mark: mark)
    }
    wing(true)
    if far < 0.35 {
      let trip = heronTrip
      let pivot = (trip.leave - 0.85..<trip.leave - 0.55).contains(age)
      for (dx, depth, ink) in pivot ? Heron.pivot : Heron.jetty {
        mark(dx, 3 - depth, ink)
      }
    } else {
      let trailing = ease(0, landing ? 1.15 : 0.8, contact)
      drawHeronLegs(scale: scale, trailing: trailing, crouch: crouch, mark: mark)
      Heron.body(near: near, depth: depth, mark: mark)
    }
    wing(false)
  }
}
