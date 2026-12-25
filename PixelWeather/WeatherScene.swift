import SwiftUI

struct WeatherScene: View {
  let frame: Frame, base: Color, headerHeight: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  @State private var painter = Painter()
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: reduced || phase != .active)) { tick in
      let time = reduced ? 0 : tick.date.timeIntervalSinceReferenceDate
      Canvas { ctx, size in
        guard size.width > 0, size.height > 0 else { return }
        let pixel = size.width / 276
        let grid = SceneGrid(
          height: Int(ceil(size.height / pixel)), header: Int(ceil(headerHeight / pixel)))
        let scale = size.width / 688
        ctx.scaleBy(x: scale, y: scale)
        painter.draw(&ctx, frame, base, time, grid)
      }
    }.accessibilityHidden(true)
  }
}

// Each view owns a clock and the previous terrain pass. Particle motion runs
// independently of the slower reflection and lighting updates.
private final class Painter {
  private var elapsed = 0.0, last = 0.0, printTime = -1.0, wind = 0.0, drift = 0.0, waves = 0.0
  private var landscape: Landscape?
  private var previous: Frame?, image: Image?, visible = [Bool]()
  private var seed = 59
  private func random() -> Double {
    seed = seed * 16807 % 2_147_483_647
    return Double(seed) / 2_147_483_647
  }
  private lazy var points = (0..<768).map { _ in
    (self.random(), self.random(), self.random(), self.random())
  }
  func draw(
    _ ctx: inout GraphicsContext, _ frame: Frame, _ base: Color, _ time: Double, _ grid: SceneGrid
  ) {
    if landscape?.grid != grid {
      landscape = Landscape(grid: grid)
      previous = nil
    }
    guard let landscape else { return }
    // Overlay artwork uses 688 units across the same square pixel grid.
    let cell = 688.0 / 276
    let height = Double(grid.height) * cell
    let shore = Double(grid.shore) * cell
    let header = Double(grid.header) * cell
    let dt = max(0, min(time - last, 0.1))
    if last == 0 || time == 0 { wind = frame.wind }
    if time == 0 {
      elapsed = 0
      drift = 0
      waves = 0
      printTime = -1
    }
    elapsed += dt
    last = time
    wind += (frame.wind - wind) * (1 - exp(-5 * dt))
    drift += wind * dt
    waves += dt * (0.24 + abs(wind) * 0.22)
    let m = frame.moment
    let w = frame.weather
    if elapsed - printTime >= 0.08 || previous?.moment.scene != m.scene || previous?.weather != w
      || previous?.phase != frame.phase || previous?.frozen != frame.frozen
      || previous?.wind != frame.wind
    {
      var f = frame
      f.wave = waves
      f.wind = wind
      f.drift = drift
      let p = landscape.render(f)
      image = Image(decorative: p.image, scale: 1).interpolation(.none)
      visible = p.sky
      previous = frame
      printTime = elapsed
    }
    guard let image else { return }
    let bounds = CGRect(x: 0, y: 0, width: 688, height: height)
    ctx.draw(image, in: bounds)
    let hour = Int(m.scene.rounded()) % 24
    let t = elapsed
    if w.clear > 0 && (hour < 6 || hour >= 20) {
      let skyHeight = shore - 100
      for (a, b, c, d) in points.prefix(Int(skyHeight * 0.85)) {
        let p = sin(t * (1 + c * 2) + d * 65)
        if p < 0.6 { continue }
        let x = floor(a * 688)
        let y = floor(b * skyHeight)
        if y < header || !visible[Int(y / cell) * 276 + Int(x / cell)] { continue }
        var path = Path(CGRect(x: x - 2, y: y, width: 6, height: 2))
        path.addRect(CGRect(x: x, y: y - 2, width: 2, height: 6))
        ctx.fill(path, with: .color(Color(hex: 0xfff6d5).opacity(w.clear * (p - 0.6) * 2.5)))
      }
    }
    var chimney = ctx
    chimney.translateBy(x: 0, y: shore - 358)
    smoke(&chimney, t, hour < 6 || hour >= 20 || w.rain + w.storm > 0.5)
    if w.storm > 0.55 && time != 0 {
      let p = wrap(t + 4.5, 5)
      if p < 0.085 || (p > 0.29 && p < 0.42) {
        ctx.fill(Path(bounds), with: .color(Color(hex: 0xfff2b9).opacity(0.55)))
        var bolt = Path()
        bolt.addLines([
          CGPoint(x: 420, y: 0), CGPoint(x: 316, y: 123), CGPoint(x: 345, y: 117),
          CGPoint(x: 240, y: 260),
        ])
        bolt.move(to: CGPoint(x: 319, y: 125))
        bolt.addLine(to: CGPoint(x: 277, y: 138))
        bolt.addLine(to: CGPoint(x: 252, y: 180))
        let stretch = CGAffineTransform(scaleX: 1, y: shore / 358)
        ctx.stroke(bolt.applying(stretch), with: .color(.paper), lineWidth: 4)
      }
    }
    let slope = 0.65 * tanh(wind / 8)
    let density = min(Double(points.count), 205 * height / 544)
    for (i, particle) in points.prefix(Int(ceil(density * max(w.drops, w.flakes)))).enumerated() {
      let (a, b, c, d) = particle
      let rain = sat((density * w.drops - Double(i)) / 6)
      let snow = sat((density * w.flakes - Double(i)) / 6)
      if rain > 0 {
        let distance = (shore + d * (height - shore - 34)) / 0.93
        let z = wrap(t * (330 + c * 300) / distance + b, 1)
        let x = wrap(a * 688 + slope * z * distance, 688).rounded()
        let y = (z * distance).rounded()
        var path = Path()
        if z < 0.93 {
          for j in 0..<Int(ceil(3 + c * 10)) {
            path.addRect(
              CGRect(
                x: x + (slope * Double(j) * 2).rounded(), y: y + Double(j * 2), width: 2, height: 3)
            )
          }
        } else if !frame.frozen {
          let r = ((z - 0.93) * 210).rounded()
          let top = (distance * 0.93).rounded()
          path.addRect(CGRect(x: x - r, y: top, width: r, height: 2))
          path.addRect(CGRect(x: x + 4, y: top, width: r, height: 2))
          path.addRect(CGRect(x: x - r + 4, y: top + 3, width: 2 * r - 4, height: 2))
        }
        ctx.fill(path, with: .color(Color(hex: 0xe1f3eb).opacity((0.28 + c * 0.58) * rain)))
      }
      if snow > 0 {
        let y = wrap(b + t * (36 + c * 67) / height, 1)
        let s = (2 + 4 * c).rounded()
        let x = wrap(a * 688 + sin(d * 50 + t) * 17 + drift * (3 + c * 3), 688)
        ctx.fill(
          Path(CGRect(x: floor(x), y: floor(y * height), width: s, height: s)),
          with: .color(Color(hex: 0xfefdf8).opacity((0.4 + c * 0.6) * snow)))
      }
    }
    if w.fog > 0 { fog(&ctx, m.scene, w.fog, shore, height) }
    if w.clear > 0 && (9...17).contains(hour) {
      var path = Path()
      for bird in 0...2 {
        let i = Double(bird)
        let x = floor(wrap(t * 32 + 54 + i * 27, 850)) - 105
        let y = (header + (shore - header) * 0.34 + sin(t * 0.6 + i) * 7 + i * 10).rounded()
        for k in -4...4 {
          let j = Double(k)
          path.addRect(
            CGRect(x: x + 2 * j, y: y - (abs(j) * sin(t * 5 + i)).rounded(), width: 3, height: 2))
        }
      }
      ctx.fill(path, with: .color(Color(hex: 0x193849).opacity(w.clear)))
    }
    ctx.fill(
      Path(CGRect(x: 0, y: height - 64, width: 688, height: 64)),
      with: .linearGradient(
        Gradient(colors: [base.opacity(0), base]), startPoint: CGPoint(x: 0, y: height - 64),
        endPoint: CGPoint(x: 0, y: height)))
  }
  private func smoke(_ ctx: inout GraphicsContext, _ t: Double, _ dark: Bool) {
    let lean = 76 * tanh(wind / 9)
    let dither = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    for j in 0..<8 {
      let i = Double(j)
      let age = wrap(t * 0.35 + i / 8, 1)
      let x = 525 + age * (lean + 11 * sin(t * 2.9 - age * 10)) + 4 * sin(t * 4 - age * 13)
      let y = 281 - age * (81 - abs(lean) * 0.38)
      let r = 4 + age * 10 + sin(age * 12 + i)
      var path = Path()
      for dy in -6...6 {
        for dx in -7...7 {
          let d = sq(Double(dx) * 2 / r) + sq(Double(dy) / 4.5)
          let px = Int((x / 2).rounded()) + dx
          let py = Int((y / 2).rounded()) + dy
          if py >= 140 || d >= 1
            || Double(dither[(px & 3) + 4 * (py & 3)]) >= 16 * (1 - age * age) * (0.99 - 0.48 * d)
          {
            continue
          }
          path.addRect(CGRect(x: px * 2, y: py * 2, width: 2, height: 2))
        }
      }
      ctx.fill(
        path,
        with: .color(
          Color(hex: dark ? 0xa1c9df : 0xfff0ce).opacity((dark ? 0.75 : 0.72) * (1 - age * 0.58))))
    }
  }
  private lazy var field: [Double] = {
    var grid = [Double](repeating: 0, count: 512 * 256)
    var amp = 1.0
    var size = 64
    while size >= 2 {
      let cols = 512 / size
      let data = (0..<(cols * (256 / size))).map { _ in random() * 2 - 1 }
      for y in 0..<256 {
        let a = y / size * cols
        let b = (a + cols) % data.count
        let v = ease(0, Double(size), Double(y % size))
        for x in 0..<512 {
          let i = x / size
          let j = (i + 1) % cols
          let u = ease(0, Double(size), Double(x % size))
          grid[y * 512 + x] +=
            amp * mix(mix(data[a + i], data[a + j], u), mix(data[b + i], data[b + j], u), v)
        }
      }
      size /= 2
      amp *= 0.52
    }
    return grid
  }()
  private func fog(
    _ ctx: inout GraphicsContext, _ hour: Double, _ opacity: Double, _ shore: Double,
    _ height: Double
  ) {
    let field = self.field
    let t = elapsed
    func sample(_ x: Double, _ y: Double) -> Double {
      let ix = Int(floor(x))
      let iy = Int(floor(y))
      let u = x - floor(x)
      let v = y - floor(y)
      let a = (iy & 255) * 512
      let b = ((iy + 1) & 255) * 512
      let i = ix & 511
      let j = (ix + 1) & 511
      return mix(mix(field[a + i], field[a + j], u), mix(field[b + i], field[b + j], u), v)
    }
    let night = sat(max(6 - hour, hour - 20))
    let color = Color(
      red: (238 - 90 * night) / 255, green: (245 - 65 * night) / 255, blue: (238 - 37 * night) / 255
    )
    let rows = Int(ceil(height / 2))
    var pixels = [UInt8](repeating: 0, count: 344 * rows)
    for j in 0..<rows {
      let h = Double(j * 2) - shore + 358
      let v = Double(j - 62)
      let vertical = v * 1.14 + t * 0.9
      let lake = exp(-sq((h - 360) / 66))
      let rise = 0.16 + 0.84 * ease(130, 366, h)
      let fade = ease(height, height - 78, Double(j * 2))
      let cabin = 0.55 * exp(-sq((h - 322) / 44))
      for i in 0..<344 {
        let x = Double(i)
        let s = sample(x - drift * 0.9, vertical)
        let f = sample(x * 1.18 + 13 * s - drift * 1.73, v * 1.65 - 24 * s - t * 1.1 + 97)
        let curl = sample(x * 1.8 - 12 * f - drift * 2.57, v * 3 + 17 * s + 9 * f)
        let density = min(
          0.93,
          sat(0.29 + 0.26 * sq((x - 172) / 172) + 0.28 * lake + 0.35 * s + 0.3 * f + 0.16 * curl))
        let a = rise * fade * (1 - cabin / (1 + sq(sq((x - 250) / 39)))) * density * sqrt(density)
        pixels[j * 344 + i] = UInt8(255 - Int((24 * a).rounded()) * 10)
      }
    }
    if let mask = CGImage(
      maskWidth: 344, height: rows, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 344,
      provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil, shouldInterpolate: false
    ) {
      var layer = ctx
      layer.clipToLayer { g in
        g.draw(
          Image(decorative: mask, scale: 1).interpolation(.none),
          in: CGRect(x: 0, y: 0, width: 688, height: height))
      }
      layer.fill(
        Path(CGRect(x: 0, y: 0, width: 688, height: height)), with: .color(color.opacity(opacity)))
    }
  }
}
