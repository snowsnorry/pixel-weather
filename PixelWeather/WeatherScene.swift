import SwiftUI

extension StarField {
  var hasLights: Bool { !stars.isEmpty || !planets.isEmpty }

  // Group pixels by tint and brightness so a dark sky needs only a few fills.
  func paint(_ context: inout GraphicsContext, time: Double, sky: [Bool], cell: Double) {
    guard hasLights else { return }
    let levels = 12
    var paths = [Path](repeating: Path(), count: levels * Tint.allCases.count)
    draw(time: time, sky: sky) { x, y, light, tint in
      let level = Int((light * Double(levels)).rounded())
      if level > 0 {
        let rect = CGRect(x: Double(x) * cell, y: Double(y) * cell, width: cell, height: cell)
        paths[tint.rawValue * levels + level - 1].addRect(rect)
      }
    }
    for tint in Tint.allCases {
      let ink: Color
      switch tint {
      case .cool: ink = Color(hex: 0xc3e6ff)
      case .white: ink = Color(hex: 0xfffaeb)
      case .warm: ink = Color(hex: 0xffd69e)
      case .red: ink = Color(hex: 0xff9673)
      }
      for level in 0..<levels {
        let path = paths[tint.rawValue * levels + level]
        guard !path.isEmpty else { continue }
        let color = ink.opacity(Double(level + 1) / Double(levels))
        context.fill(path, with: .color(color), style: FillStyle(antialiased: false))
      }
    }
  }
}

struct WeatherScene: View {
  let frame: Frame, base: Color, headerHeight: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  @State private var painter = Painter()
  var paused = false
  var still = false
  var stillMotion: SceneMotion?
  var lake: LakeSession?
  var seeking = false
  var debug: LakeControls?

  var body: some View {
    if still {
      canvas(time: 0)
    } else {
      TimelineView(
        .animation(minimumInterval: 1 / 30, paused: paused || reduced || phase != .active)
      ) { tick in
        canvas(time: reduced ? 0 : tick.date.timeIntervalSinceReferenceDate)
      }
      .overlay {
        if lake != nil {
          GeometryReader { area in
            LinearGradient(colors: [base.opacity(0), base], startPoint: .top, endPoint: .bottom)
              .frame(height: area.size.width * 64 / 688)
              .frame(maxHeight: .infinity, alignment: .bottom)
          }.allowsHitTesting(false)
        }
      }
    }
  }

  private func canvas(time: Double) -> some View {
    Canvas { ctx, size in
      guard size.width > 0, size.height > 0 else { return }
      let pixel = size.width / 276
      let grid = SceneGrid(
        height: Int(ceil(size.height / pixel)), header: Int(ceil(headerHeight / pixel)))
      let scale = size.width / 688
      ctx.scaleBy(x: scale, y: scale)
      painter.transition.update(
        frame, at: time, animated: lake != nil && debug == nil && !seeking && time > 0)
      var scene = painter.transition.displayed(at: time) ?? frame
      let pose =
        lake?.sample(
          frame: scene, time: time, seeking: seeking, paused: paused || phase != .active,
          debug: debug, flash: painter.previousFlash,
          transitioning: painter.transition.moving(at: time)) ?? LakePose.resting(scene)
      // Keep the boat afloat or the ice solid until the occupants reach land.
      scene.frozen = pose.plan.frozen
      painter.draw(&ctx, scene, lake == nil || still ? base : nil, time, grid,
        stillMotion: stillMotion, pose: pose)
      if let debug {
        pose.inspect(&ctx, grid: grid, debug: debug, seeking: seeking, reduced: reduced)
      }
    }.accessibilityHidden(true)
  }
}

// WidgetKit animates changes between archived views. Render the same two
// seconds of weather up front, on the artwork's pixel grid.
struct WidgetMotion {
  static let count = 24
  static let duration = 2.0
  static let step = duration / Double(count)
  static let travel = 0.85
  static let firstOverlay = Int(ceil(travel / step))
  let images: [CGImage]
  let finalMotion: SceneMotion

  @MainActor
  init?(day: Day, from start: Int, to end: Int, size: CGSize, family: WeatherWidget.Size = .large) {
    guard family != .small, size.width > 0, size.height > 0 else { return nil }
    let layout = WidgetSceneLayout(size: size, family: family)
    let pixel = layout.canvasSize.width / 276
    let grid = SceneGrid(
      height: Int(ceil(layout.canvasSize.height / pixel)),
      header: Int(ceil(layout.headerHeight / pixel)))
    let width = 276
    let length = width * grid.height
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let format = CGImageAlphaInfo.premultipliedLast.rawValue

    // Draw into owned RGBA bytes. Never archive a temporary renderer surface
    // or an empty frame if the renderer cannot produce the terrain.
    func render(_ painter: Painter, at position: Double, time: Double) -> [UInt32]? {
      let frame = day.frame(at: position)
      let base = Palette(frame, day.samples[Int(position.rounded())].kind).base
      var pixels = [UInt32](repeating: 0, count: length)
      let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
        guard let bitmap = CGContext(
          data: bytes.baseAddress, width: width, height: grid.height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: colorSpace, bitmapInfo: format)
        else { return false }
        let canvas = Canvas { context, _ in
          context.scaleBy(x: 276.0 / 688, y: 276.0 / 688)
          painter.draw(&context, frame, base, time, grid, singleResolution: true)
        }.frame(width: 276, height: CGFloat(grid.height))
        ImageRenderer(content: canvas).render { _, draw in draw(bitmap) }
        return true
      }
      guard drawn, pixels.allSatisfy({ $0 >> 24 == 255 }),
        pixels.contains(where: { $0 & 0x00ffffff != 0 })
      else { return nil }
      return pixels
    }

    // Once the light has settled, the actual forecast canvas stays visible.
    // Only pixels that moved (including those restored behind a particle)
    // need to be painted on top of it.
    guard var previous = render(Painter(), at: Double(end), time: 0) else { return nil }
    let painter = Painter()
    var frames = [CGImage]()
    for i in 0..<Self.count {
      let time = Double(i) * Self.step
      let position = mix(Double(start), Double(end), ease(0, Self.travel, time))
      guard var pixels = autoreleasepool(invoking: { render(painter, at: position, time: time) })
      else { return nil }
      if i >= Self.firstOverlay {
        let current = pixels
        for j in pixels.indices where pixels[j] == previous[j] { pixels[j] = 0 }
        previous = current
      }
      let data = pixels.withUnsafeBytes { Data($0) }
      guard let provider = CGDataProvider(data: data as CFData),
        let image = CGImage(
          width: width, height: grid.height, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: width * 4, space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: format),
          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
      else { return nil }
      frames.append(image)
    }
    images = frames
    // Keep the exact pose that produced the last overlay for the resting canvas.
    finalMotion = painter.motion
  }
}

// Each view owns a clock and the previous terrain pass. Particle motion runs
// independently of the slower reflection and lighting updates.
private final class Painter {
  var transition = WeatherTransition()
  private(set) var motion = SceneMotion()
  private var printTime = -1.0
  private var landscape: Landscape?
  private var previous: Frame?, image: Image?, visible = [Bool]()
  private(set) var previousFlash: Lightning?
  private var snowGlints: SnowGlints?
  private var sun: SkyDisk?
  private var boat: BoatPose?
  private var cabin: Cabin?
  private var reeds = Set<Int>()
  private var terrainGust = Gust()
  private var starField: StarField?
  private var seed = 59
  private func random() -> Double {
    seed = seed * 16807 % 2_147_483_647
    return Double(seed) / 2_147_483_647
  }
  private lazy var points = (0..<768).map { _ in
    (self.random(), self.random(), self.random(), self.random())
  }
  func draw(
    _ ctx: inout GraphicsContext, _ frame: Frame, _ base: Color?, _ time: Double, _ grid: SceneGrid,
    stillMotion: SceneMotion? = nil, pose snapshot: LakePose? = nil, singleResolution: Bool = false
  ) {
    let pose = snapshot ?? LakePose.resting(frame)
    var frame = frame
    frame.route = pose.route
    frame.fisherOutside = pose.fisherOutside
    frame.stokingFire = pose.stokingFire
    frame.roomLight = pose.roomLight
    frame.sillLight = pose.sillLight
    frame.passingShadow = pose.passingShadow
    frame.curtain = pose.curtain
    frame.cabinDimmer = pose.action == .fox ? 1 - ease(0,1.8,pose.age)*ease(10,7,pose.age) : 1
    frame.watchingStorm = pose.alarm.map { (0.65..<2.1).contains($0) } ?? false
    if landscape?.grid != grid {
      landscape = Landscape(grid: grid)
      previous = nil
    }
    guard let landscape else { return }
    // Overlay artwork uses 688 units across the same square pixel grid.
    let cell = 688.0 / 276
    let height = Double(grid.height) * cell
    let shore = Double(grid.shore) * cell
    if let stillMotion {
      motion = stillMotion
    } else {
      motion.advance(to: time, frame: frame)
    }
    if time == 0 { printTime = -1 }
    let elapsed = motion.elapsed, drift = motion.drift
    let m = frame.moment
    let w = frame.weather
    let flash = Lightning(time: pose.stagedFlash ? pose.age : elapsed, storm: w.storm)
    let skyChanged = previous?.moment != m || previous?.weather != w || previous?.phase != frame.phase
      || previous?.wind != frame.wind || previous?.towardViewer != frame.towardViewer
    if skyChanged { starField = landscape.starField(for: frame) }
    if flash != previousFlash || elapsed - printTime >= 0.08 || skyChanged
      || abs((previous?.route?.progress ?? 0) - pose.route.progress) > 0.03
      || previous?.frozen != frame.frozen || previous?.localHour != frame.localHour
      || previous?.temperature != frame.temperature || previous?.watchingStorm != frame.watchingStorm
      || previous?.fisherOutside != frame.fisherOutside || previous?.stokingFire != frame.stokingFire
    {
      let p = landscape.render(motion.applying(to: frame), lightning: flash, stars: starField)
      previousFlash = flash
      image = Image(decorative: p.image, scale: 1).interpolation(.none)
      visible = p.sky
      snowGlints = p.snowGlints
      sun = p.sun
      boat = p.boat
      cabin = p.cabin
      terrainGust = motion.gust
      reeds.removeAll(keepingCapacity: true)
      previous = frame
      printTime = elapsed
    }
    guard let image else { return }
    let bounds = CGRect(x: 0, y: 0, width: 688, height: height)
    ctx.draw(image, in: bounds)
    let hour = Int(m.scene.rounded()) % 24
    let t = elapsed
    starField?.paint(&ctx, time: t, sky: visible, cell: cell)
    func snowPixel(_ x: Int, _ y: Int, _ opacity: Double) {
      let rect = CGRect(x: Double(x) * cell, y: Double(y) * cell, width: cell, height: cell)
      ctx.fill(Path(rect), with: .color(.white.opacity(opacity)), style: FillStyle(antialiased: false))
    }
    let driftSnow = DriftingSnow(frame: frame, motion: motion)
    if let snow = driftSnow {
      snow.drawSummit(landscape: landscape, frame: frame, plot: snowPixel)
      let lake = landscape.driftingIce(snow, frame: motion.applying(to: frame))
      let ice = Image(decorative: lake.image, scale: 1).interpolation(.none)
      ctx.draw(ice, in: CGRect(x: 0, y: shore, width: 688, height: height - shore))
    }
    let speed = hypot(frame.wind, frame.towardViewer)
    snowGlints?.draw(time: t, windSpeed: speed, drift: driftSnow, plot: snowPixel)
    func eventPixel(_ x: Int, _ y: Int, _ ink: SceneEvent.Ink, _ opacity: Double) {
      let rect = CGRect(x: Double(x) * cell, y: Double(y) * cell, width: cell, height: cell)
      let color: Color = switch ink {
      case .light: Color(hex: 0xfff6d5)
      case .dark: Color.ink
      case .feather: Color(hex: 0xb4926d)
      }
      ctx.fill(
        Path(rect), with: .color(color.opacity(opacity)), style: FillStyle(antialiased: false))
    }
    let water = pose.waterPose
    if let age = water.jumpAge {
      SceneEvent(age: age, frame: water.initialFrame ?? frame, seed: water.seed)?.draw(
        grid: grid, sky: visible, plot: eventPixel)
    }
    let skyEvent = pose.skyPose
    if let skyEvent, skyEvent.action == .meteor {
      SceneEvent(age: skyEvent.age, frame: skyEvent.initialFrame ?? frame, seed: skyEvent.seed, meteor: true)?.draw(
        grid: grid, sky: visible, plot: eventPixel)
    }
    var chimney = ctx
    chimney.translateBy(x: 0, y: shore - 358)
    smoke(
      &chimney, t, hour < 6 || hour >= 20 || w.rain + w.storm > 0.5,
      heat: pose.stokingFire ? 1 : Cabin.heat(at: frame.temperature))
    let roof = pose.detail?.pose(pose.plan) ?? pose
    if roof.action == .roof {
      var birdFrame = roof.initialFrame ?? frame
      birdFrame.gust = motion.gust
      RoofBird(seed: roof.seed).draw(age: roof.age, frame: birdFrame, grid: grid, plot: eventPixel)
    }
    if pose.duckPose != nil && reeds.isEmpty {
      reeds = landscape.foregroundReeds(terrainGust)
    }
    func square(_ x: Int, _ y: Int, _ size: Double, _ hex: Int, _ opacity: Double) {
      let rect = CGRect(x: Double(x) * size, y: Double(y) * size, width: size, height: size)
      // Only the archived widget frames have one sample per landscape pixel.
      // In those frames use area coverage so half-cell details survive.
      ctx.fill(
        Path(rect), with: .color(Color(hex: hex).opacity(opacity)),
        style: FillStyle(antialiased: singleResolution && size < cell))
    }
    func fine(_ x: Int, _ y: Int, _ hex: Int, _ opacity: Double) {
      square(x, y, cell / 2, hex, opacity)
    }
    if let skyEvent, skyEvent.action == .witch {
      WitchSprite.fly(
        age: skyEvent.age, seed: skyEvent.seed, frame: skyEvent.initialFrame ?? frame,
        landscape: landscape, plot: fine)
    }
    landscape.summitFire(frame: frame, motion: motion) { x, y, ink, opacity in
      square(x, y, cell, ink, opacity)
    }
    // In a 276-column widget transition, composite each occupied square
    // once. Four separate quarter-opacity fills would leak the background.
    // Keep only the top color where a hand covers a handle or a line meets the float.
    var samples = [Int: SIMD4<Int>]()
    func fisher(_ x: Int, _ y: Int, _ hex: Int, _ opacity: Double) {
      guard singleResolution else { return fine(x, y, hex, opacity) }
      let index = y / 2 * 276 + x / 2
      samples[index, default: SIMD4(repeating: -1)][2 * (y % 2) + x % 2] = hex
    }
    cabin?.drawShadow(grid: grid, plot: fine)
    pose.drawShore(
      grid: grid, frame: frame, boat: boat,
      hidesDuck: { x, y in
        let index = y * 276 + x
        return landscape.onBank(index) || self.reeds.contains(index)
      }, fine: fisher
    ) { x, y, hex, opacity in
      square(x, y, cell, hex, opacity)
    }
    for (index, colors) in samples {
      var r = 0, g = 0, b = 0, count = 0
      for i in 0..<4 where colors[i] >= 0 {
        r += colors[i] >> 16
        g += (colors[i] >> 8) & 255
        b += colors[i] & 255
        count += 1
      }
      let hex = ((r / count) << 16) | ((g / count) << 8) | (b / count)
      square(index % 276, index / 276, cell, hex, Double(count) / 4)
    }
    pose.drawCat(grid: grid, dark: frame.lamp > 0.5, plot: fine)
    if w.drops > 0 {
      // Batch the rain into a handful of ink levels, keeping the pixel edges crisp.
      var paths = [Path](repeating: Path(), count: 8)
      Rain(grid: grid, frame: frame, motion: motion, boat: boat).draw(points: points) { x, y, width, opacity in
        let level = Int((opacity * 8).rounded())
        if level > 0 {
          let rect = CGRect(
            x: Double(x) * cell, y: Double(y) * cell, width: Double(width) * cell, height: cell)
          paths[level - 1].addRect(rect)
        }
      }
      for (i, path) in paths.enumerated() where !path.isEmpty {
        let ink = Color(hex: 0xe1f3eb).opacity(Double(i + 1) / 8)
        ctx.fill(path, with: .color(ink), style: FillStyle(antialiased: false))
      }
    }
    let density = min(Double(points.count), 205 * height / 544)
    for (i, particle) in points.prefix(Int(ceil(density * w.flakes))).enumerated() {
      let (a, b, c, d) = particle
      let snow = sat((density * w.flakes - Double(i)) / 6)
      if snow > 0 {
        let y = wrap(b + t * (36 + c * 67) / height, 1)
        let s = (2 + 4 * c).rounded()
        let x = wrap(a * 688 + sin(d * 50 + t) * 17 + drift * (3 + c * 3), 688)
        ctx.fill(
          Path(CGRect(x: floor(x), y: floor(y * height), width: s, height: s)),
          with: .color(Color(hex: 0xfefdf8).opacity((0.4 + c * 0.6) * snow)))
      }
    }
    let mist = max(w.fog, 0.6 * sat(w.haze))
    if mist > 0 { fog(&ctx, m.scene, mist, shore, height) }
    Fireflies.draw(grid: grid, frame: frame, time: t, speed: speed, disturbance: water.frogNearHeron ? 0 : water.startle) { x, y, light in
      let core = CGRect(x: Double(x) * cell, y: Double(y) * cell, width: cell, height: cell)
      let style = FillStyle(antialiased: false)
      if light > 0.45 {
        var glow = Path(core.insetBy(dx: -cell, dy: 0))
        glow.addRect(core.insetBy(dx: 0, dy: -cell))
        ctx.fill(
          glow, with: .color(Color(hex: 0xffc333).opacity((light - 0.45) * 0.55)), style: style)
      }
      ctx.fill(Path(core), with: .color(Color(hex: 0xffed83).opacity(light)), style: style)
    }
    if let skyEvent, skyEvent.action == .flock || skyEvent.action == .migration,
       let flock = Flock(age: skyEvent.age, frame: skyEvent.initialFrame ?? frame, seed: skyEvent.seed,
                         migration: skyEvent.action == .migration) {
      var path = Path()
      flock.draw(grid: grid, sun: sun) { x, y, wing in
        for k in -4...4 {
          let j = Double(k)
          let elbow = abs(k) == 2 ? 1.0 : 0.0
          let rise = (abs(j) * wing + elbow).rounded()
          path.addRect(CGRect(x: x + 2 * j, y: y - rise, width: 3, height: k == 0 ? 3 : 2))
        }
      }
      ctx.fill(path, with: .color(Color(hex: 0x193849).opacity(flock.opacity)))
    }
    guard let base else { return }
    ctx.fill(
      Path(CGRect(x: 0, y: height - 64, width: 688, height: 64)),
      with: .linearGradient(
        Gradient(colors: [base.opacity(0), base]), startPoint: CGPoint(x: 0, y: height - 64),
        endPoint: CGPoint(x: 0, y: height)))
  }
  private func smoke(_ ctx: inout GraphicsContext, _ t: Double, _ dark: Bool, heat: Double) {
    guard heat > 0.02 else { return }
    let lean = motion.smokeLean
    let dither = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    for j in 0..<8 {
      let i = Double(j)
      let age = wrap(motion.smokePhase + i / 8, 1)
      let strength = heat * ease(0.35 + heat, heat * 0.65, age)
      guard strength > 0.02 else { continue }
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
          Color(hex: dark ? 0xa1c9df : 0xfff0ce)
            .opacity((dark ? 0.75 : 0.72) * (1 - age * 0.58) * strength)))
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
    let t = motion.elapsed
    let drift = motion.drift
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

extension LakePose {
  fileprivate func inspect(
    _ context: inout GraphicsContext, grid: SceneGrid, debug: LakeControls,
    seeking: Bool, reduced: Bool
  ) {
    let cell = 688.0 / 276
    if debug.guides {
      var route = Path()
      for (x, y) in [(149, 142), (178, 142), (181, 138), (193, 138), (208, 138), (193, 116), (Heron.x, Heron.water(grid) - grid.extraSky)] {
        let point = CGPoint(x: Double(x) * cell, y: Double(y + grid.extraSky) * cell)
        if x == 149 || y == 116 || x == Heron.x {
          route.move(to: point)
        } else {
          route.addLine(to: point)
        }
        route.addRect(CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
        route.move(to: point)
      }
      context.stroke(route, with: .color(.cyan), lineWidth: 1.5)
    }
    if debug.inspect || blocked {
      let label = reduced ? "Reduce Motion · still" : seeking ? "Forecast preview" : status
      let clock = action == nil
        ? String(format: " · Next check in %.2fs", remaining)
        : String(format: "  %.2fs  +%.2fs", age, remaining)
      let layers = [crossing, sky, detail].compactMap { $0 }.map {
        String(format: "%@ %.1fs", $0.action.rawValue, $0.age)
      }
      let extra = layers.isEmpty ? "" : "\n" + layers.joined(separator: " · ")
      let text = Text(verbatim: label + (blocked || seeking || reduced ? "" : clock + extra))
        .font(.system(size: 19, weight: .medium, design: .monospaced)).foregroundColor(.white)
      let height = layers.isEmpty ? 40.0 : 64.0
      let box = CGRect(x: 12, y: Double(grid.height) * cell - height - 10, width: 664, height: height)
      context.fill(Path(roundedRect: box, cornerRadius: 9), with: .color(.black.opacity(0.75)))
      context.draw(text, at: CGPoint(x: box.midX, y: box.midY))
    }
  }
}
