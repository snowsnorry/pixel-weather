import Foundation
import ImageIO

func save(_ bytes: [UInt32], _ name: String) {
  let url = URL(fileURLWithPath: "build/reference/" + name + ".png")
  let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(out, Pixels(rgba: bytes, sky: []).image, nil)
  precondition(CGImageDestinationFinalize(out))
}

func readPixels(_ path: String, height: Int) -> [UInt32] {
  let url = URL(fileURLWithPath: path)
  let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
  let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
  precondition(image.width == 276 && image.height == height)
  var rows = [UInt32](repeating: 0, count: image.width * image.height)
  rows.withUnsafeMutableBytes { bytes in
    let ctx = CGContext(
      data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
      bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
  }
  return rows
}

// Compare the native boat and reflections on open water while keeping
// the original prototype as the reference for land, sky and ice.
func referencePixels(_ original: [UInt32], for name: String) -> [UInt32] {
  guard ["day", "night", "sunset", "fog", "cloud", "rain", "storm"].contains(name) else {
    return original
  }
  let rows = readPixels("Tests/Reflections/\(name).png", height: 74)
  return original.dropLast(rows.count) + rows
}

struct Example: Decodable {
  let name: String, kind: Kind, frozen: Bool, moment: Moment, phase: Int, start: Double, index: Int,
    events: [Event]
  struct Event: Decodable { let label: String, time: Double }
}
@main struct Checks {
  static func main() async throws {
    try await checkWidgetLocations()
    try await checkWidgetForecast()
    try checkCloudCover()
    try checkMETAR()
    try checkMETARRecovery()
    try await checkReportSchedule()
    try checkHours()
    try checkDebugScene()
    checkAtmosphere()
    checkMorningMist()
    checkLakeside()
    checkCabin()
    checkBoatLight()
    checkAlpenglow()
    checkMoonlight()
    checkStars()
    checkProjectedSky()
    checkLightning()
    checkSceneEvents()
    checkLakeLife()
    checkFlock()
    checkRoofBird()
    checkRain()
    checkDriftingSnow()
    checkSummitSnow()
    checkSnowGlints()
    checkVegetation()
    checkEventDays()
    checkDaylightSummary()
    checkAdaptiveScene()
    checkSkyArcs()
    checkLakeContinuity()
    try checkForecast("Tests/Reference/forecast.json")
    if FileManager.default.fileExists(atPath: "build/live.json") {
      try checkForecast("build/live.json")
    }
    let root = URL(fileURLWithPath: "Tests/Reference")
    let samples = try JSONDecoder().decode(
      [Example].self, from: Data(contentsOf: root.appendingPathComponent("cases.json")))
    precondition(
      Set(samples.map(\.name)) == [
        "day", "night", "snow", "ice", "sunset", "rain", "fog", "storm", "cloud", "moon",
      ])
    try checkYear(root.appendingPathComponent("year.json"))
    checkSeasons()
    let original = Landscape()
    for c in samples {
      var w = Blend()
      w.add(c.kind, weight: 1, wet: c.kind == .snow ? 0.46 : c.kind == .rain ? 0.58 : 1)
      let frame = Frame(moment: c.moment, phase: c.phase, weather: w, frozen: c.frozen, wind: 7)
      let pixels = original.render(frame)
      let card = Landscape.card.render(frame, skyOnly: true)
      precondition(card.rgba.count == 276 * Landscape.cardRows)
      precondition(card.sky.count == card.rgba.count && Set(card.rgba).count > 1)
      if c.kind == .cloud || c.kind == .rain {
        var windy = frame
        windy.drift = 8
        precondition(Landscape.card.render(windy, skyOnly: true).rgba != card.rgba)
      }
      let rgb = readPixels("Tests/Reference/\(c.name).png", height: 216)
      let expected = referencePixels(rgb, for: c.name)
      precondition(expected.count == pixels.rgba.count)
      let count = zip(expected, pixels.rgba).filter(!=).count
      let sky = Astronomy(
        start: c.start, end: c.start + 23 * 3600, latitude: 57.5, longitude: -4.76667)
      save(rgb, c.name + "-design")
      save(pixels.rgba, c.name + "-swift")
      precondition(count == 0, "\(c.name): \(count) differing pixels")
      precondition(sky.phase == c.phase)
      let delta = c.events.map { event in
        sky.events.filter { $0.kind.rawValue == event.label }.map { abs($0.time - event.time) }
          .min() ?? 1e5
      }.max()!
      precondition(delta < 1 && sky.events.count == c.events.count)
      let instant = c.start + Double(c.index) * 3600
      precondition(abs(sky.at(instant).scene - c.moment.scene) < 0.001)
      print("\(c.name): \(count) differing pixels, largest event error \(delta) s")
      var moving = frame
      moving.wave = 0.8
      let other = original.render(moving)
      precondition((other.rgba.suffix(276 * 74) == pixels.rgba.suffix(276 * 74)) == c.frozen)
      if c.name == "day" && CommandLine.arguments.contains("--icon") {
        let ctx = CGContext(
          data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.interpolationQuality = .none
        ctx.draw(
          pixels.image.cropping(to: CGRect(x: 37, y: 20, width: 180, height: 180))!,
          in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        for path in ["AppIcon.appiconset/AppIcon.png", "Emblem.imageset/Emblem.png"] {
          let out = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: "PixelWeather/Assets.xcassets/" + path) as CFURL,
            "public.png" as CFString, 1, nil)!
          CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
          precondition(CGImageDestinationFinalize(out))
        }
      }
    }
  }
}

private func checkDebugScene() throws {
  let real = Place(name: "Debug", latitude: 50, longitude: 0, geonameID: 1)
  precondition(real.id != Place.debug.id)
  precondition(WidgetLocation(url: WidgetLocation(city: .debug).url) == nil)
  for preset in DebugScene.Preset.allCases {
    let scene = preset.scene
    let decoded = try JSONDecoder().decode(DebugScene.self, from: JSONEncoder().encode(scene))
    precondition(decoded == scene)
    let day = decoded.makeDay()
    precondition(day.data.place == .debug && day.last == 24)
    precondition(
      day.samples.allSatisfy {
        $0.kind == scene.conditions.kind && $0.temperature == scene.conditions.temperature
      })
    let moment = day.frame(at: scene.hour).moment
    switch preset {
    case .moon: precondition(moment.night && moment.moon != nil && day.sky.phase == 4)
    case .golden: precondition(moment.solar != nil && moment.scene > 19)
    case .morning: precondition(day.frozen && moment.solar != nil)
    case .storm: precondition(moment.night)
    default: break
    }
  }
  var scene = DebugScene()
  let summer = scene.makeDay()
  scene.season = .winter
  let winter = scene.makeDay()
  func sunrise(_ day: Day) -> Double {
    day.daylight.first { $0.kind == .rise }!.time - day.samples[0].time
  }
  precondition(!winter.frozen && sunrise(winter) > sunrise(summer))
  scene.terrain = .ice
  precondition(scene.makeDay().frozen)
  scene.terrain = .water
  scene.conditions = .init(kind: .snow, temperature: -5, intensity: 3, direction: 90)
  let snow = scene.makeDay().frame(at: 23.75)
  precondition(!snow.frozen && snow.wind < 0 && snow.weather.flakes == 1)
  scene.conditions.kind = .rain
  scene.conditions.intensity = 0.1
  let rain = scene.makeDay().frame(at: 0)
  precondition(rain.weather.drops > 0 && rain.weather.drops < 1)
  scene.conditions.kind = .cloud
  let cloud = scene.makeDay().frame(at: 0)
  precondition(cloud.weather.cloud == 0.6 && cloud.weather.drops == 0)
  print("Verified debug presets, scene persistence, seasonal daylight, ice, wind and precipitation")
}

private func checkAtmosphere() {
  let scene = DebugScene.Preset.sunbreaks.scene
  let day = scene.makeDay()
  let frame = day.frame(at: scene.hour)
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    let landscape = Landscape(grid: grid)
    let first = landscape.render(frame)
    var moved = frame
    moved.drift = 70
    let second = landscape.render(moved)
    let start = first.rgba, end = second.rgba
    // Moving clouds may obscure the sky, but leave open air unchanged.
    let clear = first.sky.indices.filter { first.sky[$0] && second.sky[$0] }
    precondition(!clear.isEmpty && clear.allSatisfy { start[$0] == end[$0] })
    // The moving shadow darkens new parts of the mountain and uncovers others.
    let ridge = (0..<(276 * 142)).filter { terrain[$0] == 1 }.map { $0 + grid.extraSky * 276 }
    precondition(ridge.contains { start[$0] < end[$0] })
    precondition(ridge.contains { start[$0] > end[$0] })
    precondition(start.suffix(grid.lake * 276) != end.suffix(grid.lake * 276))
    save(start, "sunbreaks-\(grid.height)")
    save(end, "sunbreaks-\(grid.height)-moved")

    let night = day.frame(at: 0)
    var shifted = night
    shifted.drift = moved.drift
    let dark = landscape.render(night).rgba
    let later = landscape.render(shifted).rgba
    precondition(ridge.allSatisfy { dark[$0] == later[$0] })
  }

  checkWind(frame)
  print("Verified moving cloud shadows, open sky, gust intervals, synchronization and calm")
}

private func checkCabin() {
  let day = DebugScene.Preset.ice.scene.makeDay()
  let evening = day.frame(at: 19)
  let midnight = day.frame(at: 0)
  let sunrise = day.sky.events.first { $0.kind == .rise }!
  let sunset = day.sky.events.first { $0.kind == .set }!
  func rooms(_ frame: Frame) -> [Bool] {
    let cabin = Cabin(frame: frame)!
    return [(187, 124), (185, 130), (200, 130), (213, 130)].map {
      cabin.light(x: $0.0, row: $0.1) > 0.5
    }
  }
  precondition(rooms(day.frame(at: 12)) == [false, false, false, false])
  precondition(rooms(day.frame(at: day.position(sunset.time - 1500))) == [false, false, true, true])
  precondition(rooms(evening) == [true, true, true, true])
  precondition(rooms(day.frame(at: 22.5)) == [true, true, true, false])
  precondition(rooms(midnight) == [false, false, true, false])
  precondition(rooms(day.frame(at: day.position(sunrise.time))) == [false, true, true, false])
  precondition(Cabin.heat(at: -10) == 1 && Cabin.heat(at: 27) == 0)
  precondition(Cabin.heat(at: 5) > Cabin.heat(at: 17))

  var shadow = [Int](), fire = Set<Int>(), motion = SceneMotion()
  for tick in 0...710 {
    motion.advance(to: Double(tick) / 10, frame: evening)
    let cabin = Cabin(frame: motion.applying(to: evening))!
    let power = cabin.light(x: 200, row: 134)
    precondition((0.79...1).contains(power))
    fire.insert(Int(power * 255))
    for x in [185, 186, 188, 189] where cabin.light(x: x, row: 133) < 0.5 {
      shadow.append(x)
      precondition(cabin.light(x: x, row: 130) == 1)
      var outside = motion.applying(to: evening)
      outside.fisherOutside = true
      precondition(Cabin(frame: outside)!.light(x: x, row: 133) == 1)
    }
  }
  precondition(fire.count > 15 && shadow.count < 40 && shadow.first == 185 && shadow.last == 189)

  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    let scene = Landscape(grid: grid)
    var quiet = evening
    quiet.localHour = 0
    let on = scene.render(evening).rgba, off = scene.render(quiet).rgba
    let shore = grid.shore * 276
    let changed = on.indices.filter { on[$0] != off[$0] }
    precondition(changed.contains { $0 / 276 == grid.shore - 2 })
    precondition(changed.contains { $0 >= shore })
    precondition(changed.allSatisfy { !(195...209).contains($0 % 276) })
    precondition(scene.render(evening, skyOnly: true).rgba == scene.render(quiet, skyOnly: true).rgba)
    quiet.wind = 12
    var wind = SceneMotion()
    wind.advance(to: 0.1, frame: quiet)
    let drift = DriftingSnow(frame: quiet, motion: wind)!
    let ice = scene.driftingIce(drift, frame: quiet).rgba
    for i in changed where i >= shore { precondition(ice[i - shore] == off[i]) }

    var water = evening
    water.frozen = false
    let lit = scene.render(water).rgba
    water.localHour = 0
    let dark = scene.render(water).rgba
    precondition(lit[shore...] != dark[shore...])
  }
  print("Verified local cabin schedule, fire, shadow, smoke, snow and reflections")
}

private func checkMorningMist() {
  let day = DebugScene.Preset.moon.scene.makeDay()
  let sunrise = day.sky.events.first { $0.kind == .rise }!.time
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    let landscape = Landscape(grid: grid)
    var dawn = day.frame(at: day.position(sunrise))
    dawn.wind = 0
    // Keep the sky and waves fixed. Overcast also rules out alpenglow,
    // which uses the same sunrise time for the summit and its reflection.
    dawn.weather = Blend(cloud: 1)
    func changed(_ frame: Frame) -> Set<Int> {
      var reference = frame
      reference.moment.minutesFromSunrise = nil
      let a = landscape.render(frame).rgba, b = landscape.render(reference).rgba
      return Set(a.indices.filter { a[$0] != b[$0] })
    }
    let first = changed(dawn)
    precondition(first.contains { $0 / 276 < grid.shore })
    precondition(first.contains { $0 / 276 >= grid.shore })
    for i in first {
      precondition((-13...10).contains(i / 276 - grid.shore))
      let material = terrain[i - grid.extraSky * 276]
      precondition(material <= 4 || material == 12)
    }
    var moving = dawn
    moving.wave = 1.5
    let calm = changed(moving)
    precondition(!calm.isEmpty && calm != first)
    moving.drift = 12
    let east = changed(moving)
    moving.drift = -12
    precondition(!east.isEmpty && east != changed(moving))
    var later = dawn
    later.moment.minutesFromSunrise = 70
    let fading = changed(later)
    precondition(!fading.isEmpty && fading.count < first.count)
    for minutes in [-55.0, 110] {
      later.moment.minutesFromSunrise = minutes
      precondition(changed(later).isEmpty)
    }
    var ice = dawn, windy = dawn, headwind = dawn
    ice.frozen = true
    windy.wind = -5
    headwind.towardViewer = 5
    for off in [ice, windy, headwind] { precondition(changed(off).isEmpty) }
    for kind in [Kind.rain, .storm, .fog, .snow] {
      var wet = dawn
      wet.weather = Blend()
      wet.weather.add(kind, weight: 1, wet: 1)
      precondition(changed(wet).isEmpty)
    }
  }
  print("Verified morning mist placement, drift, dissipation, ice and wet weather")
}

private func checkLakeside() {
  let day = DebugScene.Preset.milkyWay.scene.makeDay()
  var warm = day.frame(at: 0)
  warm.temperature = 22
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    func lights(_ frame: Frame, _ time: Double) -> [Int: Double] {
      var result = [Int: Double]()
      let speed = hypot(frame.wind, frame.towardViewer)
      Fireflies.draw(grid: grid, frame: frame, time: time, speed: speed) { x, y, power in
        precondition((1...274).contains(x) && (x < 65 || x > 220))
        precondition(y > grid.shore && y < grid.height - 20 && (0...1).contains(power))
        result[y * 276 + x] = power
      }
      return result
    }
    let first = lights(warm, 1)
    precondition(!first.isEmpty && first == lights(warm, 1) && lights(warm, 0).isEmpty)
    precondition(first.keys.sorted() != lights(warm, 3).keys.sorted())
    var cold = warm, ice = warm, wet = warm, windy = warm
    cold.temperature = 16
    ice.frozen = true
    wet.weather = Blend(rain: 1, drops: 1)
    windy.towardViewer = 5
    for off in [cold, ice, wet, windy, day.frame(at: 12)] {
      precondition(lights(off, 1).isEmpty)
    }

    var frame = warm
    var tilts = Set<Int>(), positions = Set<Int>()
    for step in 0...200 {
      frame.wave = Double(step) / 10
      let boat = BoatPose(frame: frame, grid: grid, wind: 0)
      positions.insert(boat.x)
      tilts.insert(boat.top(0) - boat.top(25))
      for k in 1...25 { precondition(abs(boat.top(k) - boat.top(k - 1)) <= 1) }
      precondition(boat.top(12) > grid.shore + 12 && boat.top(12) < grid.shore + 20)
    }
    precondition(positions == [101, 102, 103] && tilts.min()! < 0 && tilts.max()! > 0)

    let landscape = Landscape(grid: grid)
    let sunset = DebugScene.Preset.golden.scene
    let frameAtSunset = sunset.makeDay().frame(at: sunset.hour)
    var unlit = frameAtSunset
    unlit.moment.observer = nil
    let original = landscape.render(unlit), lit = landscape.render(frameAtSunset)
    precondition(lit.sky == original.sky)
    let changed = lit.sky.indices.filter { lit.rgba[$0] != original.rgba[$0] }
    precondition(!changed.isEmpty && changed.allSatisfy { !lit.sky[$0] })
    precondition(changed.contains { lit.rgba[$0] > original.rgba[$0] })
    var moon = DebugScene.Preset.moon.scene.makeDay().frame(at: 0)
    moon.weather = Blend(clear: 0.65, cloud: 0.35)
    let bright = landscape.render(moon)
    moon.phase = 0
    let dark = landscape.render(moon)
    precondition(dark.sky.indices.filter { dark.sky[$0] && !bright.sky[$0] }.count > 300)
  }
  print("Verified firefly visibility, boat movement, solar rims and moonlit clouds")
}

private func checkBoatLight() {
  let grid = SceneGrid()
  let day = DebugScene.Preset.moon.scene.makeDay()
  let noon = day.frame(at: 12), midnight = day.frame(at: 0)
  let water: UInt32 = 0xff402010
  func render(_ frame: Frame, night: Double) -> (lamp: UInt32, reflection: [UInt32]) {
    let boat = BoatPose(frame: frame, grid: grid, wind: 0)
    var pixels = [UInt32](repeating: water, count: grid.height * 276)
    let colors = Artwork.shared.palette(
      moment: frame.moment, weather: frame.weather, night: night, ice: false).colors
    boat.draw(frame: frame, night: night, palette: colors, pixels: &pixels)
    // The lamp fits into the original 26 x 6 sprite.
    let sprite = Artwork.shared.boat
    precondition(sprite.count == 6 && sprite.allSatisfy { $0.count == 26 })
    for (row, line) in sprite.enumerated() {
      for (k, part) in line.enumerated() {
        let i = (boat.top(k) + row) * 276 + boat.x + k
        let lamp = night > 0 && row < 2 && (19...20).contains(k)
        precondition((pixels[i] != water) == (part != "." || lamp))
      }
    }
    let center = boat.top(12) * 276 + boat.x + 12
    let rim = pixels[center + 2 * 276], keel = pixels[center + 5 * 276]
    precondition(Int(rim & 255) - Int(keel & 255) > 100)
    let lamp = boat.top(19) * 276 + boat.x + 19
    var rows = [UInt32]()
    for d in 6..<16 {
      let i = lamp + d * 276
      rows.append(contentsOf: pixels[(i - 2)...(i + 4)])
    }
    return (pixels[lamp], rows)
  }
  let unlit = render(noon, night: 0)
  precondition(unlit.reflection.allSatisfy { $0 == water })
  let lit = render(midnight, night: 1)
  precondition(lit.lamp != unlit.lamp && lit.lamp & 255 == 255)
  let sparks = lit.reflection.filter { $0 != water }
  precondition(!sparks.isEmpty && sparks.count < 30)
  precondition(sparks.allSatisfy { ($0 & 255) > (($0 >> 8) & 255) })
  var shifted = midnight
  shifted.wave = 0.6
  precondition(render(shifted, night: 1).reflection != lit.reflection)
  print("Verified boat silhouette, rim contrast, lantern and broken reflection")
}

private func checkAlpenglow() {
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    for season in [DebugScene.Season.summer, .winter] {
      var scene = DebugScene.Preset.golden.scene
      scene.season = season
      scene.terrain = season == .winter ? .ice : .water
      let day = scene.makeDay()
      let sunset = day.sky.events.first { $0.kind == .set }!.time
      let dusk = day.sky.events.first { $0.kind == .dusk && $0.time > sunset }!.time
      let peak = day.frame(at: day.position(sunset))
      let later = day.frame(at: day.position(mix(sunset, dusk, 0.45)))
      func glow(_ frame: Frame) -> Alpenglow? {
        Alpenglow(moment: frame.moment, clear: frame.weather.clear)
      }
      precondition(later.moment.solar == nil && glow(later) != nil)
      precondition(glow(day.frame(at: 12)) == nil)
      precondition(glow(day.frame(at: day.position(dusk))) == nil)

      // Measure the same patch of rock throughout the hour. A shrinking
      // lit area alone would not catch a summit that gets brighter.
      let summit = (62 * 276..<73 * 276).filter { terrain[$0] == 1 }
      func brightness(_ frame: Frame) -> Double {
        let pixels = landscape.render(frame).rgba
        return summit.reduce(0.0) { total, i in
          let p = pixels[i + grid.extraSky * 276]
          let red = Double(p & 255), green = Double((p >> 8) & 255), blue = Double((p >> 16) & 255)
          return total + 0.2126 * red + 0.7152 * green + 0.0722 * blue
        }
      }
      let hour = day.frame(at: day.position(sunset - 3600))
      let halfHour = day.frame(at: day.position(sunset - 1800))
      let levels = [hour, halfHour, peak, later].map(brightness)
      precondition(zip(levels, levels.dropFirst()).allSatisfy(>))

      // Only the summit and its reflection use the three warm accents.
      func accents(_ frame: Frame) -> [Int] {
        let colors = glow(frame)?.colors ?? glow(peak)!.colors
        let pixels = landscape.render(frame).rgba
        return pixels.indices.filter { colors.contains(pixels[$0]) }
      }
      let lit = accents(peak)
      let shore = grid.shore * 276
      let rock = lit.filter { $0 < shore }
      let early = accents(hour).filter { $0 < shore }
      let middle = accents(halfHour).filter { $0 < shore }
      precondition(early.count > middle.count && middle.count > rock.count)
      let fading = accents(later).filter { $0 < shore }
      precondition(!fading.isEmpty && fading.count < rock.count && fading.last! < rock.last!)
      precondition(rock.allSatisfy {
        let i = $0 - grid.extraSky * 276
        return i >= 0 && i < 98 * 276 && terrain[i] == 1
      })
      precondition(lit.contains { $0 >= shore } == !peak.frozen)
      var cloudy = peak
      cloudy.weather = Blend(clear: 0.4, cloud: 0.6)
      let muted = accents(cloudy)
      precondition(!muted.isEmpty && muted.count < lit.count)
      cloudy.weather = Blend(cloud: 1)
      precondition(accents(cloudy).isEmpty)

      let sunrise = day.sky.events.first { $0.kind == .rise }!.time
      func morning(_ minutes: Double) -> Frame {
        day.frame(at: day.position(sunrise + minutes * 60))
      }
      let first = morning(-30), peach = morning(-10), rising = morning(0)
      precondition(first.moment.solar == nil && glow(morning(-40)) == nil)
      precondition(glow(morning(60)) == nil)
      // The solar arc appears at sunrise, but the light must remain continuous.
      let beforeRise = landscape.render(morning(-0.0001)).rgba
      let afterRise = landscape.render(morning(0.0001)).rgba
      precondition(beforeRise == afterRise)
      let light = [first, peach, rising, morning(30)].map { frame in
        accents(frame).filter { $0 < shore }
      }
      precondition(!light[0].isEmpty)
      for (a, b) in zip(light, light.dropFirst()) {
        precondition(a.count < b.count && a.last! / 276 < b.last! / 276)
      }
      // The summit is at x = 95. Light spreads mainly to its left at dawn.
      let slope = light[3]
      precondition(slope.filter { $0 % 276 < 95 }.count > slope.count / 2)
      precondition(accents(rising).contains { $0 >= shore } == !rising.frozen)
      precondition(brightness(first) < brightness(rising))
      var overcast = rising
      overcast.weather = Blend(cloud: 1)
      precondition(glow(overcast) == nil)
    }
  }
  print("Verified sunrise and sunset light, twilight, cloud cover and seasonal reflections")
}

private func checkMoonlight() {
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    let mountain = (0..<142 * 276).filter { terrain[$0] == 1 }
    let top = mountain.filter { $0 < 82 * 276 }.map { $0 + grid.extraSky * 276 }
    let foot = mountain.filter { $0 >= 105 * 276 }.map { $0 + grid.extraSky * 276 }
    // Hold the clock and waves still to isolate the lunar contribution.
    func render(_ p: Double?, phase: Int = 4, frozen: Bool = false) -> [UInt32] {
      let moon = p.map { Arc(p: $0, alt: 35) }
      let frame = Frame(
        moment: Moment(scene: 23, moon: moon, night: true), phase: phase,
        weather: Blend(clear: 1), frozen: frozen)
      return landscape.render(frame).rgba
    }
    let dark = render(nil)
    let ice = render(nil, frozen: true)
    for rise in [true, false] {
      func progress(_ distance: Double) -> Double { rise ? distance : 1 - distance }
      for phase in [1, 2, 4, 7] {
        precondition(render(progress(0.00001), phase: phase) == dark)
      }
      precondition(render(progress(0.00001), frozen: true) == ice)
      precondition(render(progress(0.06), phase: 0) == dark)
      let low = render(progress(0.02))
      let high = render(progress(0.06))
      let crescent = render(progress(0.06), phase: 1)
      precondition(foot.allSatisfy { low[$0] == dark[$0] })
      precondition(foot.contains { high[$0] != dark[$0] })
      let remaining = top.filter { low[$0] != dark[$0] }.count
      let lit = top.filter { high[$0] != dark[$0] }.count
      precondition(remaining > 0 && remaining < lit)
      precondition(top.filter { crescent[$0] != dark[$0] }.count < lit)
    }
  }
  print("Verified lunar terrain shading, phases and continuity at both horizons")
}

private func checkStars() {
  let day = DebugScene.Preset.milkyWay.scene.makeDay()
  let midnight = day.frame(at: 0)
  precondition(midnight.phase == 0 && midnight.moment.night)
  let grid = SceneGrid(height: 427, header: 110)
  let landscape = Landscape(grid: grid)
  let field = landscape.starField(for: midnight)!
  let sky = landscape.render(midnight, stars: field).sky
  func star(_ magnitude: Double, in map: StarField) -> StarField.Star {
    map.stars.first { $0.magnitude == magnitude }!
  }
  // Vega, Deneb and Altair in the summer sky at 50 degrees north.
  let vega = star(0.03, in: field)
  let deneb = star(1.25, in: field)
  let altair = star(0.77, in: field)
  precondition(vega.x > altair.x && altair.x > deneb.x && deneb.y < altair.y)
  precondition(field.band[deneb.y * 276 + deneb.x] > 0.5)
  let later = landscape.starField(for: day.frame(at: 1))!
  precondition(star(0.77, in: later).x > altair.x)
  var winter = DebugScene()
  winter.date = DebugScene.calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))!
  let orion = landscape.starField(for: winter.makeDay().frame(at: 0))!
  let belt = [2.23, 1.70, 2.05].map { star($0, in: orion) }
  precondition(belt[0].x > belt[1].x && belt[1].x > belt[2].x)
  precondition(abs(belt[0].y + belt[2].y - 2 * belt[1].y) <= 1)
  let time = winter.date.timeIntervalSince1970
  var south = winter.makeDay().frame(at: 0)
  south.moment = Astronomy(start: time, end: time + 86400, latitude: -50, longitude: 0).at(time)
  let southernSky = landscape.starField(for: south)!
  precondition(star(1.70, in: southernSky).x > star(2.23, in: southernSky).x)
  precondition(southernSky.band.max()! > orion.band.max()!)

  var windy = midnight, full = midnight, cloudy = midnight
  windy.towardViewer = 9
  full.moment.moon = Arc(p: 0.5, alt: 60)
  full.phase = 4
  cloudy.weather = Blend(cloud: 1)
  let moonlit = landscape.starField(for: full)!
  precondition(moonlit.stars.count < field.stars.count / 2 && moonlit.band.isEmpty)
  precondition(landscape.starField(for: windy)!.band.max()! < field.band.max()!)
  precondition(landscape.starField(for: cloudy)!.stars.isEmpty)
  precondition(landscape.starField(for: day.frame(at: 12))!.stars.isEmpty)
  let dawn = day.sky.events.first { $0.kind == .dawn }!
  let early = landscape.starField(for: day.frame(at: day.position(dawn.time)))!
  precondition(!early.stars.isEmpty && early.stars.allSatisfy { $0.magnitude < 3 })
  precondition(early.band.isEmpty)

  func draw(_ time: Double) -> [Int: Double] {
    var pixels = [Int: Double]()
    field.draw(time: time, sky: sky) { x, y, light, _ in
      precondition((0..<276).contains(x) && (grid.header..<grid.shore).contains(y))
      let index = y * 276 + x
      precondition(sky[index] && (0...1).contains(light))
      pixels[index] = light
    }
    return pixels
  }
  let first = draw(0)
  let next = draw(1)
  precondition(!first.isEmpty && first == draw(0) && first != next)
  let steady = field.stars.filter { $0.magnitude > 4.2 && sky[$0.y * 276 + $0.x] }
  precondition(steady.count > first.count / 2)
  precondition(steady.filter { first[$0.y * 276 + $0.x] == next[$0.y * 276 + $0.x] }.count
    > steady.count * 9 / 10)
  field.draw(time: 1, sky: Array(repeating: false, count: sky.count)) { _, _, _, _ in
    preconditionFailure("An occluded sky cannot show stars")
  }
  print("Verified the Summer Triangle, Orion's Belt, twilight, moonlight and star visibility")
}

private func checkProjectedSky() {
  let day = DebugScene.Preset.planets.scene.makeDay()
  let morning = day.frame(at: 5)
  let landscape = Landscape(grid: SceneGrid(height: 336, header: 66))
  let field = landscape.starField(for: morning)!
  let sky = landscape.render(morning, stars: field).sky
  precondition(field.planets.count == 3)
  for body in field.planets {
    let index = body.y * 276 + body.x
    precondition(sky[index])
    var lights = [Double]()
    for t in [0.0, 1.0] {
      field.draw(time: t, sky: sky) { x, y, light, tint in
        if x == body.x && y == body.y {
          precondition((tint == .red) == (body.planet == .mars))
          lights.append(light)
        }
      }
    }
    precondition(lights == [body.light, body.light])
  }
  // Geocentric ecliptic longitudes, 2000-01-01 00:00 UT (Swiss Ephemeris).
  let longitudes: [Planet: Double] = [.venus: 240.95, .mars: 327.57, .jupiter: 25.22]
  let e = 23.43928 * Double.pi / 180
  for (body, p, _) in Planet.positions(days: -0.5) {
    let angle = atan2(p.y * cos(e) + p.z * sin(e), p.x)
    precondition(abs(wrap(angle * 180 / .pi, 360) - longitudes[body]!) < 0.2)
  }

  let card = Landscape.card
  let midnight = day.frame(at: 0)
  let local = card.starField(for: midnight, skyOnly: true)!
  let mask = card.render(midnight, skyOnly: true, stars: local).sky
  precondition(mask.count == 276 * Landscape.cardRows)
  precondition(local.stars.count > 50 && local.band.count == mask.count)
  var tints = Set<StarField.Tint>()
  local.draw(time: 0, sky: mask) { x, y, _, tint in
    precondition((0..<Landscape.cardRows).contains(y) && mask[y * 276 + x])
    tints.insert(tint)
  }
  precondition(tints.isSuperset(of: [.cool, .warm, .white]))
  var other = midnight
  let time = day.samples[0].time
  other.moment = Astronomy(start: time, end: time + 86400, latitude: 50, longitude: 30).at(time)
  let east = card.starField(for: other, skyOnly: true)!
  precondition(east.stars.map(\.x) != local.stars.map(\.x))
  for m in -146..<525 {
    precondition(StarField.brightness(Double(m) / 100) > StarField.brightness(Double(m + 1) / 100))
  }

  // A spring evening crescent at 50 N points down toward the setting Sun.
  var scene = DebugScene()
  scene.date = DebugScene.calendar.date(from: DateComponents(year: 2026, month: 3, day: 21))!
  let evening = scene.makeDay().frame(at: 19)
  let angle = evening.moment.brightLimb!
  precondition(evening.phase == 1 && sin(angle) > 0.8 && cos(angle) > 0)
  var upright = evening
  upright.moment.brightLimb = nil
  let tilted = landscape.render(evening)
  let original = landscape.render(upright)
  precondition(tilted.sky == original.sky && tilted.rgba != original.rgba)
  print("Verified card skies, stellar tints, planet positions and crescent orientation")
}

private func checkFlock() {
  let day = DebugScene.Preset.summer.scene.makeDay()
  let noon = day.frame(at: 12)
  let evening = day.frame(at: 18.75)
  var rain = noon
  rain.weather = Blend(rain: 1, drops: 1)
  precondition(Flock(age: -1, frame: noon, seed: 1) == nil)
  precondition(Flock(age: 12, frame: rain, seed: 1) == nil)
  precondition(Flock(age: 12, frame: day.frame(at: 0), seed: 1) == nil)

  for grid in [SceneGrid(height: 216, header: 24), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    let sun = landscape.render(evening).sun!
    let cell = 688.0 / 276
    var counts = Set<Int>(), directions = Set<Int>()
    var crossings = 0
    for seed in 0..<32 {
      let end = Flock.duration(seed: seed)
      precondition(Flock(age: end - 0.01, frame: noon, seed: seed) != nil)
      precondition(Flock(age: end + 0.01, frame: noon, seed: seed) == nil)
      var first: Double?, last = 0.0, glide = 0, longest = 0, largest = 0
      var wings = Set<Int>()
      for tick in 0...310 {
        let t = Double(tick) / 10
        guard let flock = Flock(age: t, frame: noon, seed: seed) else { continue }
        var positions = [(Double, Double)]()
        flock.draw(grid: grid, sun: nil) { x, y, wing in
          precondition(y - 4 >= Double(grid.header) * cell)
          precondition(y + 6 < Double(grid.shore - 80) * cell)
          precondition(abs(wing) <= 1)
          precondition(positions.allSatisfy { abs(x - $0.0) >= 19 || abs(y - $0.1) >= 6 })
          if positions.isEmpty {
            glide = wing == 0.28 ? glide + 1 : 0
            longest = max(longest, glide)
            wings.insert(Int((wing * 4).rounded()))
          }
          positions.append((x, y))
          if first == nil { first = x }
          last = x
        }
        largest = max(largest, positions.count)
        positions.removeAll(keepingCapacity: true)
        Flock(age: t, frame: evening, seed: seed)?.draw(grid: grid, sun: sun) { x, y, _ in
          precondition(positions.allSatisfy { abs(x - $0.0) >= 19 || abs(y - $0.1) >= 6 })
          positions.append((x, y))
          if hypot(x / cell - 2 * sun.x, y / cell - 2 * sun.y) < 2 * sun.r,
            y / cell < Double(landscape.skyline(at: Int(x / cell)))
          { crossings += 1 }
        }
      }
      precondition(longest >= 10 && wings.contains(-4) && wings.contains(4))
      precondition(abs(last - first!) > 680)
      counts.insert(largest)
      directions.insert(last > first! ? 1 : -1)
    }
    precondition(counts == Set(1...5) && directions.count == 2 && crossings > 0)
  }
  print("Verified flock size, spacing, directions, glides, exit times and sunset crossings")
}

private func checkRoofBird() {
  let day = DebugScene.Preset.summer.scene.makeDay()
  let sunny = day.frame(at: 12)
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    func pixels(_ time: Double, _ frame: Frame = sunny, seed: Int = 12) -> Set<Int> {
      var result = Set<Int>()
      RoofBird(seed: seed).draw(age: time, frame: frame, grid: grid) { x, y, _, opacity in
        precondition((0..<276).contains(x) && y >= grid.header && y < grid.shore)
        let i = (y - grid.extraSky) * 276 + x
        precondition(terrain[i] != 8 && terrain[i] != 7 && (0...1).contains(opacity))
        result.insert(i)
      }
      return result
    }
    let curious = RoofBird(seed: 12)
    let landing = curious.approach
    let departure = landing + curious.stay
    precondition(pixels(landing - 3.6).contains { (120...135).contains($0 % 276) })
    precondition(pixels(departure + 2).contains { (215...230).contains($0 % 276) })
    let perched = pixels(landing + 0.5)
    let base = perched.filter { $0 / 276 == 115 }
    precondition(base.count == 3 && base.allSatisfy { terrain[$0 + 276] == 8 })
    var gusty = sunny
    gusty.gust = Gust(cycles: 0.55, wind: 5)
    precondition(pixels(landing + 0.5, gusty) == base)
    let glide = landing * 0.6
    precondition(pixels(glide, gusty).max()! / 276 < pixels(glide).max()! / 276)
    precondition(perched != pixels(landing + 1.2))
    precondition(perched == pixels(landing + 1.9))
    precondition(pixels(landing + curious.hop(0) + 0.14).max()! / 276 < 115)
    precondition(Set(perched.map { $0 + 2 }) == pixels(landing + 3))
    precondition(pixels(0).isEmpty && pixels(departure + 4.1).isEmpty)
    var windy = sunny, wet = sunny
    windy.towardViewer = 8
    wet.weather = Blend(rain: 1, drops: 1)
    for off in [windy, wet, day.frame(at: 0)] {
      precondition(pixels(landing, off).isEmpty)
    }
    var routes = Set<Int>()
    var behaviors = Set<RoofBird.Behavior>()
    for seed in 0..<128 {
      let visit = RoofBird(seed: seed)
      behaviors.insert(visit.behavior)
      func onRoof(_ time: Double) -> Set<Int> { pixels(visit.approach + time, seed: seed) }
      let contact = onRoof(0)
      if visit.behavior != .flyby {
        precondition(contact.count == 3 && contact.allSatisfy { terrain[$0 + 276] == 8 })
      }
      switch visit.behavior {
      case .rest:
        precondition((10...20).contains(visit.stay))
        precondition(onRoof(0.4) != pixels(visit.stops[2], seed: seed))
      case .hurry: precondition(visit.stay < 1)
      case .peek:
        precondition(onRoof(2.9).contains(115 * 276 + 186))
        precondition(onRoof(visit.stay - 0.3).contains(115 * 276 + 187))
      case .preen:
        precondition(Set([0.4, 1.5, 2.3, 3.8].map(onRoof)).count == 4)
      case .flyby: precondition(!contact.isEmpty && visit.stay == 0)
      case .curious: precondition((1...2).contains(visit.hops))
      }
      var first: Int?, last: Int?
      var previous: (Int, Int)?
      for tick in 0...Int(ceil(visit.duration * 30)) {
        let time = Double(tick) / 30
        let bird = pixels(time, seed: seed)
        guard !bird.isEmpty else { continue }
        let columns = bird.map { $0 % 276 }
        precondition(bird.count <= 4 && columns.max()! - columns.min()! <= 2)
        precondition(bird.max()! / 276 - bird.min()! / 276 <= 1)
        let x = (columns.min()! + columns.max()!) / 2
        let y = bird.max()! / 276
        if visit.behavior == .flyby { precondition(y < 115) }
        if let previous {
          precondition(abs(x - previous.0) <= 3 && abs(y - previous.1) <= 3)
        }
        previous = (x, y)
        if first == nil { first = visit.fromRight ? columns.max() : columns.min() }
        last = visit.toRight ? columns.max() : columns.min()
      }
      precondition(first == (visit.fromRight ? 275 : 0) && last == (visit.toRight ? 275 : 0))
      routes.insert(first! * 276 + last!)
    }
    precondition(routes.count == 4 && behaviors == Set(RoofBird.Behavior.allCases))
  }
  print("Verified six sparrow behaviors, four routes, gusts, roof and chimney clearance")
}

private func checkSceneEvents() {
  let day = DebugScene.Preset.summer.scene.makeDay().frame(at: 12)
  let night = DebugScene.Preset.moon.scene.makeDay().frame(at: 0)
  let starTime = 0.4, jumpTime = 0.34
  precondition(SceneEvent(age: 1, frame: night, seed: 12, meteor: true) == nil)
  precondition(SceneEvent(age: 2, frame: day, seed: 12) == nil)
  let star = SceneEvent(age: starTime, frame: night, seed: 12, meteor: true)!
  let fish = SceneEvent(age: jumpTime, frame: day, seed: 12)!
  let rings = SceneEvent(age: jumpTime + 0.9, frame: day, seed: 12)!
  var cloudy = night
  cloudy.weather = Blend(cloud: 1)
  precondition(SceneEvent(age: starTime, frame: cloudy, seed: 12, meteor: true) == nil)
  var windy = day, frozen = day, rainy = day
  windy.towardViewer = 6
  frozen.frozen = true
  rainy.weather = Blend(rain: 1, drops: 1)
  for frame in [windy, frozen, rainy, night] {
    precondition(SceneEvent(age: jumpTime, frame: frame, seed: 12) == nil)
  }

  for grid in [SceneGrid(), SceneGrid(height: 216, header: 24), SceneGrid(height: 422, header: 110)] {
    let sky = Landscape(grid: grid).render(night).sky
    var trail = [Double]()
    star.draw(grid: grid, sky: sky) { x, y, _, alpha in
      precondition(y >= grid.header && sky[y * 276 + x])
      trail.append(alpha)
    }
    precondition(trail.count > 10 && trail.first! < trail.max()!)
    star.draw(grid: grid, sky: Array(repeating: false, count: sky.count)) { _, _, _, _ in
      preconditionFailure("A meteor cannot shine through an occluded sky")
    }
    var atPier = day
    atPier.route = BoatRoute()
    let moored = BoatPose(frame: atPier, grid: grid, wind: 0)
    func span(_ event: SceneEvent) -> (width: Int, height: Int) {
      var xs = [Int](), ys = [Int]()
      event.draw(grid: grid, sky: sky) { x, y, _, alpha in
        precondition((0..<276).contains(x) && (grid.shore..<grid.height).contains(y))
        precondition(!moored.covers(x, y, margin: 2))
        precondition((0...1).contains(alpha))
        xs.append(x)
        ys.append(y)
      }
      return (xs.max()! - xs.min()!, ys.max()! - ys.min()!)
    }
    precondition(span(fish).height > 12 && span(rings).height < 12)
    precondition(span(rings).width > 24)
    for seed in 0..<32 {
      for tick in 0..<60 {
        let time = Double(tick) / 30
        if let event = SceneEvent(age: time, frame: day, seed: seed) { _ = span(event) }
      }
    }
  }
  print("Verified meteor visibility, fish jumps, ripples and weather restrictions")
}

private func checkRain() {
  var frame = DebugScene.Preset.summer.scene.makeDay().frame(at: 12)
  frame.weather = Blend(rain: 1, drops: 0.1)
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    // Follow one drop to its first impact, then reverse the wind.
    func track(depth: Double, x: Int = 150) -> (width: Int, brightness: Double) {
      let point = ((Double(x) + 0.5) / 276, 0.1, 0.7, depth)
      var motion = SceneMotion()
      var radius = 0, brightness = 0.0
      var lastHead = (x: 0, y: 0)
      for tick in 0...360 {
        frame.wind = radius == 0 ? 9 : -9
        motion.advance(to: Double(tick) / 120, frame: frame)
        var falling = [(Int, Int)]()
        var ice = frame
        ice.frozen = true
        Rain(grid: grid, frame: ice, motion: motion).draw(points: [point]) { x, y, width, _ in
          precondition(width == 1)
          falling.append((x, y))
        }
        if let head = falling.first {
          if radius > 0 || head.1 < lastHead.y { break }
          lastHead = head
          continue
        }
        var edges = [Int]()
        Rain(grid: grid, frame: frame, motion: motion).draw(points: [point]) { px, py, width, light in
          precondition(width > 0 && (0...1).contains(light))
          precondition(abs(py - lastHead.y) <= 4 && (grid.shore..<grid.height).contains(py))
          edges.append(contentsOf: [px, px + width - 1])
          brightness = max(brightness, light)
        }
        if edges.isEmpty { break }
        precondition(abs(lastHead.x - x) <= 2 && edges.min()! + edges.max()! == 2 * x)
        let r = edges.max()! - x
        precondition(r >= radius)
        radius = r
      }
      return (radius * 2, brightness)
    }
    let near = track(depth: 0.89)
    let far = track(depth: 0.05)
    precondition(near.width > far.width && far.width > 0 && near.brightness > far.brightness)
    precondition(track(depth: 0.95, x: 15).width == 0)
    precondition(track(depth: 12 / Double(grid.lake - 26), x: 113).width == 0)

    frame.route = BoatRoute()
    precondition(track(depth: 12 / Double(grid.lake - 26), x: 113).width > 0)
    precondition(track(depth: 0.05, x: 166).width == 0)
    frame.route = nil

    let points = (0..<768).map { (hashCell($0, 0), hashCell($0, 1), hashCell($0, 2), hashCell($0, 3)) }
    func streaks(_ amount: Double) -> Int {
      var sample = frame
      sample.weather.drops = amount
      var count = 0
      Rain(grid: grid, frame: sample, motion: SceneMotion()).draw(points: points) { x, y, width, a in
        precondition(x >= 0 && width > 0 && x + width <= 276 && (0..<grid.height).contains(y))
        precondition((0...1).contains(a))
        if y < grid.shore - 14 { count += 1 }
      }
      return count
    }
    precondition(streaks(0) == 0 && streaks(0.1) > 0 && streaks(1) > streaks(0.1))
  }
  print("Verified rain depth, fixed impacts, wind reversal, ice and shoreline clearance")
}

private func checkDriftingSnow() {
  let scene = DebugScene.Preset.driftingSnow.scene
  let frame = scene.makeDay().frame(at: scene.hour)
  var motion = SceneMotion()
  precondition(DriftingSnow(frame: frame, motion: motion) == nil)
  motion.advance(to: 0.1, frame: frame)
  var water = frame, thaw = frame, calm = frame, rain = frame
  water.frozen = false
  thaw.temperature = 0
  calm.wind = 3
  rain.weather = Blend(rain: 1)
  for off in [water, thaw, calm, rain] {
    precondition(DriftingSnow(frame: off, motion: motion) == nil)
  }
  var reversed = frame
  reversed.wind = -frame.wind
  precondition(DriftingSnow(frame: reversed, motion: motion) == nil)
  let distance = motion.snowTravel
  for i in 2...12 { motion.advance(to: Double(i) / 10, frame: reversed) }
  precondition(motion.snowTravel > distance && DriftingSnow(frame: reversed, motion: motion) != nil)
  motion.advance(to: 0, frame: frame)
  precondition(motion.snowTravel == 0)

  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    for hour in [0.0, 12.0, 16.0] {
      let winter = scene.makeDay().frame(at: hour)
      var state = SceneMotion()
      for i in 0...42 { state.advance(to: Double(i) / 30, frame: winter) }
      let drift = DriftingSnow(frame: winter, motion: state)!
      let ice = landscape.render(winter).rgba.suffix(grid.lake * 276)
      let moving = landscape.driftingIce(drift, frame: winter).rgba
      precondition(moving.count == ice.count && !ice.elementsEqual(moving))
      precondition(Set(moving).isSubset(of: Set(ice)))
      precondition(ice.prefix(276).elementsEqual(moving.prefix(276)))
      precondition(ice.suffix(276).elementsEqual(moving.suffix(276)))
    }
    func pixels(_ wind: Frame, _ state: SceneMotion) -> Set<Int> {
      var result = Set<Int>()
      DriftingSnow(frame: wind, motion: state)!.draw(grid: grid) { x, y, steps in
        precondition((0..<276).contains(x) && y > grid.shore && y < grid.height)
        precondition(steps == 1 || steps == 2)
        result.insert(y * 276 + x)
      }
      return result
    }

    for (across, depth) in [(16.0, 0.0), (-16.0, 0.0), (0.0, 16.0), (0.0, -16.0)] {
      var wind = frame, state = SceneMotion()
      wind.wind = across
      wind.towardViewer = depth
      state.advance(to: 0, frame: wind)
      state.advance(to: 0.1, frame: wind)
      let before = pixels(wind, state)
      precondition(!before.isEmpty && before == pixels(wind, state))
      state.advance(to: 0.2, frame: wind)
      let after = pixels(wind, state)
      let step = across == 0 ? (depth > 0 ? 276 : -276) : (across > 0 ? 6 : -6)
      // The texture should follow the wind, including toward the viewer.
      let forward = before.filter { after.contains($0 + step) }
      let reverse = before.filter { after.contains($0 - step) }
      precondition(forward.count > reverse.count)
    }
    var breeze = frame, gust = SceneMotion()
    breeze.wind = 7
    var counts = [Int]()
    for i in 0...180 {
      gust.advance(to: Double(i) / 30, frame: breeze)
      if i > 0 { counts.append(pixels(breeze, gust).count) }
    }
    precondition(counts.min() == 0 && counts.max()! > 100)
  }
  print("Verified drifting snow on cold ice, gusts and wind direction across both axes")
}

private func checkSummitSnow() {
  let day = DebugScene.Preset.driftingSnow.scene.makeDay()
  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    for wind in [-18.0, 0, 6, 11] {
      var frame = day.frame(at: 12), motion = SceneMotion()
      frame.wind = wind
      frame.towardViewer = wind == 0 ? 14 : 0
      var counts = [Int]()
      var releaseRows = Set<Int>()
      for tick in 1...150 {
        motion.advance(to: Double(tick) / 30, frame: frame)
        let snow = DriftingSnow(frame: frame, motion: motion)!
        var count = 0
        snow.drawSummit(landscape: landscape, frame: frame) { x, y, opacity in
          let distance = wind < 0 ? 95 - x : x - 96
          precondition((0...28).contains(distance))
          precondition((56...75).contains(y - grid.extraSky))
          let edge = landscape.skyline(at: x)
          if abs(y - edge) <= 1 { releaseRows.insert(edge - grid.extraSky) }
          precondition(opacity > 0 && opacity < 0.7)
          count += 1
        }
        counts.append(count)
      }
      precondition(counts.min() == 0 && counts.max()! <= 24)
      precondition(abs(wind) > 6 ? counts.max()! >= 10 : counts.max() == 0)
      if abs(wind) > 6 {
        precondition(releaseRows.count >= 5 && releaseRows.contains(62) && releaseRows.max()! >= 69)
      }
    }
  }
  print("Verified sparse gusts of snow anchored to the summit in both wind directions")
}

private func checkSnowGlints() {
  let scene = DebugScene.Preset.ice.scene
  let day = scene.makeDay()
  let noon = day.frame(at: scene.hour)
  let terrain = Artwork.data("Terrain", "bin")
  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    var summer = noon, hidden = noon, grey = noon, broken = noon
    summer.frozen = false
    hidden.moment.solar?.opacity = 0
    grey.weather = Blend(cloud: 1)
    broken.weather = Blend(clear: 0.6, cloud: 0.4)
    for frame in [summer, hidden, grey, day.frame(at: 0)] {
      precondition(landscape.render(frame).snowGlints == nil)
    }
    precondition(Landscape.card.render(noon, skyOnly: true).snowGlints == nil)
    let glints = landscape.render(noon).snowGlints!
    let dim = landscape.render(broken).snowGlints!
    precondition(dim.sunlight < glints.sunlight && dim.shadows != nil)
    var mountain = false, bank = false, roof = false
    for site in glints.sites {
      let row = site.y >= grid.shore
        ? 142 + (site.y - grid.shore) * 74 / grid.lake : site.y - grid.extraSky
      let index = row * 276 + site.x
      if row >= 142 {
        bank = true
      } else if terrain[index] == 8 {
        roof = true
        continue
      } else {
        precondition(terrain[index] == 1)
        mountain = true
      }
      precondition((3...4).contains(terrain[276 * 216 * 2 + index]))
    }
    precondition(mountain && bank && roof)
    func highlights(_ time: Double, speed: Double = 0, drift: DriftingSnow? = nil) -> [Int: Double] {
      var pixels = [Int: Double]()
      glints.draw(time: time, windSpeed: speed, drift: drift) { x, y, opacity in
        precondition((0..<276).contains(x) && (grid.header..<grid.height).contains(y))
        precondition(opacity > 0 && opacity <= 1)
        pixels[y * 276 + x] = opacity
      }
      return pixels
    }
    precondition(highlights(0).isEmpty)
    let first = highlights(1)
    precondition(!first.isEmpty && first == highlights(1) && first != highlights(2))
    for (speed, factor) in [(4.0, 1.0), (6, 0.75), (8, 0.4)] {
      precondition(highlights(1, speed: speed) == first.mapValues { $0 * factor })
    }
    precondition(highlights(1, speed: 10).isEmpty && highlights(1, speed: 16).isEmpty)
    var wind = noon, motion = SceneMotion()
    wind.wind = 8
    var dimmed = false, unchanged = false
    for tick in 1...300 {
      let time = Double(tick) / 30
      motion.advance(to: time, frame: wind)
      let drift = DriftingSnow(frame: wind, motion: motion)!
      let clear = highlights(time, speed: 8)
      let covered = highlights(time, speed: 8, drift: drift)
      for (index, power) in clear {
        let visible = covered[index] ?? 0
        if index < grid.shore * 276 {
          precondition(visible == power)
        } else {
          if visible < power * 0.7 { dimmed = true }
          if visible == power { unchanged = true }
        }
      }
    }
    precondition(dimmed && unchanged)
    let pulses = (1...150).map { highlights(Double($0) / 30) }
    precondition(pulses.contains { $0.values.contains(1) })
    precondition(pulses.contains { $0.keys.contains { $0 >= grid.shore * 276 } })
    precondition(pulses.contains { $0.keys.contains { $0 < grid.shore * 276 } })
  }
  print("Verified sunlit snow glints, terrain placement, clouds and static frames")
}

private func checkLightning() {
  let scene = DebugScene.Preset.storm.scene
  let day = scene.makeDay()
  let terrain = Artwork.data("Terrain", "bin")
  precondition(Lightning(time: 0, storm: 1) == nil)
  precondition(Lightning(time: 0.85, storm: 0.55) == nil)
  precondition(Lightning(time: 23.0 / 12, storm: 1) == nil)
  var starts = [Int]()
  var active = false
  for tick in 0...1800 {
    let flash = Lightning(time: Double(tick) / 30, storm: 1)
    if !active && flash != nil { starts.append(tick) }
    active = flash != nil
  }
  let gaps = zip(starts.dropFirst(), starts).map(-)
  precondition(Set(gaps).count > 1 && gaps.allSatisfy { $0 > 45 })
  let flashes = starts.map { Lightning(time: Double($0 + 2) / 30, storm: 1)! }
  let first = flashes[0]
  precondition(first.kind == .fork)
  let other = flashes.dropFirst().first { $0.kind == .fork }!
  let cloud = flashes.first { $0.kind == .cloud }!
  let distant = flashes.first { $0.kind == .distant }!

  for grid in [SceneGrid(), SceneGrid(height: 422, header: 110)] {
    let landscape = Landscape(grid: grid)
    let shore = grid.shore * 276
    for hour in [12.0, scene.hour] {
      var frame = day.frame(at: hour)
      let base = landscape.render(frame).rgba
      let lit = landscape.render(frame, lightning: first).rgba
      precondition(lit == landscape.render(frame, lightning: first).rgba)
      precondition(lit.prefix(grid.header * 276) == base.prefix(grid.header * 276))
      let channel = (0..<shore).filter { lit[$0] == Lightning.highlight }
      precondition(!channel.isEmpty && channel.allSatisfy {
        $0 < grid.extraSky * 276 || terrain[$0 - grid.extraSky * 276] == 0
      })
      let next = landscape.render(frame, lightning: other).rgba
      precondition(channel.contains { next[$0] != Lightning.highlight })
      precondition(lit[shore...].contains(Lightning.highlight))
      let sheet = landscape.render(frame, lightning: cloud).rgba
      let ridge = landscape.render(frame, lightning: distant).rgba
      precondition(sheet != base && ridge != base && sheet != ridge)
      precondition(!sheet.contains(Lightning.highlight) && !ridge.contains(Lightning.highlight))
      frame.frozen = true
      let ice = landscape.render(frame).rgba
      let frozen = landscape.render(frame, lightning: first).rgba
      precondition(ice[shore...] == frozen[shore...])
    }
  }
  print("Verified lightning timing, terrain occlusion, cloud flashes and lake reflections")
}

private func checkWind(_ input: Frame) {
  var frame = input
  frame.towardViewer = 0
  for (speed, bounds) in [
    (2.0, 8.0...14.0), (4.0, 5.0...8.0), (7.0, 3.0...5.0),
    (12.0, 2.0...3.0), (20.0, 1.2...2.0), (30.0, 0.8...1.5),
  ] {
    frame.wind = speed
    var reversed = frame
    reversed.wind = -speed
    var motion = SceneMotion(), mirror = SceneMotion()
    var peaks = [Double]()
    var last = 0.0, rising = false
    for i in 0...3600 {
      let time = Double(i) / 30
      let previous = motion
      motion.advance(to: time, frame: frame)
      mirror.advance(to: time, frame: reversed)
      let gust = motion.gust
      let left = gust.at(x: 0.1, row: 0.5)
      precondition(abs(left - mirror.gust.at(x: 0.9, row: 0.5)) < 1e-8)
      precondition(abs(motion.drift + mirror.drift) < 1e-8)
      if rising && gust.strength <= last { peaks.append(time) }
      rising = gust.strength > last
      last = gust.strength
      if i > 0 && gust.strength > 0.7 {
        precondition(motion.drift - previous.drift > speed / 30)
        precondition(motion.waves - previous.waves > (0.24 + 2.2 * tanh(speed / 11)) / 30)
      }
      if speed >= 15 {
        precondition(gust.sway(x: 34, near: true) > 0 && gust.sway(x: 264, near: false) > 0)
        if gust.at(x: 525.0 / 688, row: 0) > 0.7 {
          precondition(motion.smokeLean > 80)
        }
      }
    }
    let intervals = zip(peaks.dropFirst(), peaks).map(-)
    precondition(intervals.count >= 7 && intervals.max()! - intervals.min()! > 0.1)
    // Peak times are sampled at 30 Hz.
    precondition(intervals.allSatisfy {
      $0 >= bounds.lowerBound - 0.04 && $0 <= bounds.upperBound + 0.04
    })
  }

  var motion = SceneMotion()
  frame.wind = 0
  for i in 0...300 {
    motion.advance(to: Double(i) / 30, frame: frame)
    precondition(motion.drift == 0 && motion.smokeLean == 0 && motion.gust.strength == 0)
    precondition(motion.gust.sway(x: 34, near: true) == 0)
  }
  frame.towardViewer = 15
  motion.advance(to: 0, frame: frame)
  motion.advance(to: 0.1, frame: frame)
  precondition(motion.drift == 0 && motion.applying(to: frame).depthDrift > 0)
  frame.towardViewer = 0
  frame.wind = 20
  motion.advance(to: 0, frame: frame)
  for i in 1...120 {
    if i == 61 { frame.wind = -20 }
    let previous = motion
    motion.advance(to: Double(i) / 30, frame: frame)
    precondition(abs(motion.drift - previous.drift) < 1.1 && motion.waves > previous.waves)
    if i == 61 { precondition(motion.wind > 0) }
  }
  precondition(motion.wind < 0)
  motion.advance(to: 0, frame: frame)
  precondition(motion.drift == 0 && motion.waves == 0 && motion.smokePhase == 0)
}

private func checkVegetation() {
  let terrain = Artwork.data("Terrain", "bin")
  let size = 276 * 216
  // A light breeze lets the stem spring back past vertical.
  precondition((0...80).contains {
    Gust(cycles: Double($0) / 80, wind: 4).sway(x: 34, near: true) < -0.1
  })
  let original = Array(terrain.prefix(size))
  var bank = Array(terrain[size..<(2 * size)])
  let plants = Vegetation(grid: SceneGrid(), materials: original, bank: &bank)
  let baseMask = bank.map(UInt32.init)
  var peakGust = Gust()
  for sign in [-1, 1] {
    var tree = [Int](), reed = [Int]()
    for step in 0...80 {
      let gust = Gust(cycles: Double(step) / 80, wind: Double(sign) * 7)
      var mat = original
      let offsets = plants.canopy(gust, materials: &mat)
      let tip = 84 * 276 + 264
      let dx = (-4...4).filter { mat[tip + $0] == 4 }
      precondition(dx.count == 1)
      tree.append(sign * dx[0])
      if !offsets.isEmpty {
        precondition(Int(offsets[tip + dx[0]]) == -dx[0])
        precondition(mat[(132 * 276)...] == original[(132 * 276)...])
      }
      var mask = baseMask
      plants.drawReeds(gust, ink: 1, pixels: &mask)
      let head = 150 * 276 + 34
      let shift = (-9...9).filter { mask[head + $0] == 1 }
      precondition(shift.count == 1)
      reed.append(sign * shift[0])
      precondition(mask[(203 * 276)...] == baseMask[(203 * 276)...])
    }
    for motion in [tree, reed] {
      let peak = motion.firstIndex(of: motion.max()!)!
      precondition(motion[peak] >= 2)
      precondition(motion[peak...].contains { $0 <= motion[peak] - 2 })
    }
    let treePeak = tree.firstIndex(of: tree.max()!)!
    let reedPeak = reed.firstIndex(of: reed.max()!)!
    precondition((reedPeak < treePeak) == (sign > 0))
    if sign > 0 { peakGust = Gust(cycles: Double(treePeak) / 80, wind: 7) }
  }
  // Use a cloudless sky so the moving tip exposes open sky rather than a cloud.
  let scene = DebugScene.Preset.moon.scene
  var frame = scene.makeDay().frame(at: scene.hour)
  let grid = SceneGrid(height: 427, header: 110)
  let landscape = Landscape(grid: grid)
  for ice in [false, true] {
    frame.frozen = ice
    frame.gust = Gust()
    let resting = landscape.render(frame)
    frame.gust = peakGust
    let bent = landscape.render(frame)
    let tip = (grid.extraSky + 84) * 276 + 264
    precondition(!resting.sky[tip] && bent.sky[tip])
    let lake = grid.lake * 276
    precondition((resting.rgba.suffix(lake) == bent.rgba.suffix(lake)) == ice)
  }
  print("Verified anchored reeds and trees, wind reversal, rebound and frozen shoreline")
}

private func checkReportSchedule() async throws {
  let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
  let hour = 1767268800.0
  let iso = ISO8601DateFormatter()
  iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  func report(_ id: String, _ minutes: Int, delay: Double = 135, special: Bool = false)
    -> [String: Any]
  {
    let time = hour + Double(minutes * 60)
    return [
      "icaoId": id, "obsTime": time, "metarType": special ? "SPECI" : "METAR",
      "receiptTime": iso.string(from: Date(timeIntervalSince1970: time + delay)),
      "lat": 50.08, "lon": 14.42, "temp": minutes == 0 ? 8 : 10,
    ]
  }
  func batch(_ rows: [[String: Any]], _ minutes: Int) throws -> METAR.Batch {
    try METAR.decode(
      JSONSerialization.data(withJSONObject: rows), near: place, now: hour + Double(minutes * 60))
  }

  let prague = [-120, -90, -60, -30].map { report("LKPR", $0) }
  let kbely = [-180, -120, -60].map { report("LKKB", $0, delay: 315) }
  let rotterdam = [-95, -65, -35, -5].map { report("EHRD", $0, delay: 190) }
  let first = try batch(prague + kbely, -1)
  precondition(first.schedule.next == hour + 3 * 60 && first.observations.count == 2)
  let hourly = try batch(kbely, 1)
  precondition(hourly.schedule.next == hour + 6 * 60 && hourly.observations.isEmpty)
  let received = try batch([report("LKPR", 0)] + prague + kbely, 3)
  precondition(received.schedule.next == hour + 6 * 60 && received.observations.count == 1)
  let both = try batch([report("LKPR", 0), report("LKKB", 0, delay: 315)] + prague + kbely, 6)
  precondition(both.schedule.next == hour + 33 * 60)
  let shifted = try batch(rotterdam, 0)
  precondition(shifted.schedule.next == hour + 29 * 60)
  let neighboring = [-180, -120, -60].map { report("SECOND", $0, delay: 190) }
  let grouped = try batch(prague + neighboring, 0)
  precondition(grouped.schedule.next == hour + 4 * 60)
  let interrupted = try batch([-150, -120, -60, -30].map { report("LKPR", $0) }, 0)
  precondition(interrupted.schedule.next == hour + 180)
  let special = try batch([report("LKPR", -10, special: true), report("LKPR", -30, delay: 800)] + prague, 0)
  precondition(special.schedule.next == hour + 180 && special.observations[0].time == hour - 600)
  let missing = try batch(prague, 3)
  let retry = try batch(prague, 5)
  precondition(missing.schedule.next == hour + 300 && retry.schedule.next == hour + 1980)
  let unknown = try batch([report("NEW", -10)], 0)
  let absent = try batch([], 0)
  precondition(unknown.schedule.next == hour + 900 && absent.schedule.next == hour + 3600)
  for batch in [unknown, absent, shifted] {
    precondition(batch.schedule.deadline(for: .app, at: hour) == hour + 300)
    precondition(batch.schedule.deadline(for: .widget, at: hour) == batch.schedule.next)
  }
  // An early release replaces the poll. Wait up to a minute for a later one.
  precondition(first.schedule.deadline(for: .app, at: hour) == hour + 180)
  precondition(hourly.schedule.deadline(for: .app, at: hour) == hour + 360)
  precondition(missing.schedule.deadline(for: .app, at: hour) == hour + 300)
  let merge = METAR.Schedule(checked: hour, next: hour + 360)
  let separate = METAR.Schedule(checked: hour, next: hour + 361)
  precondition(merge.deadline(for: .app, at: hour) == hour + 360)
  precondition(separate.deadline(for: .app, at: hour) == hour + 300)
  precondition(separate.canReuseRequest(started: hour + 250, at: hour + 300))
  precondition(!separate.canReuseRequest(started: hour + 239, at: hour + 300))
  precondition(!merge.canReuseRequest(started: hour + 359, at: hour + 360))
  precondition(merge.canReuseRequest(started: hour + 360, at: hour + 375))

  let bytes = try Data(contentsOf: URL(fileURLWithPath: "Tests/Reference/forecast.json"))
  let now = hour + 900
  var model = try WeatherAPI.decode(bytes, place: place, now: now)
  let regular = [report("LKPR", 0)] + prague
  model.recordMETAR(try batch(regular, 15), at: now)
  let due = hour + 1980
  let poll = now + 300
  precondition(!model.metarDue(at: poll - 1) && model.metarDue(at: poll))
  precondition(model.metarDue(at: poll + 30) && !model.metarDue(at: poll + 30, for: .widget))
  // Return from the background just outside or inside the merge window.
  precondition(model.metarDue(at: due - 61) && !model.metarDue(at: due - 60))
  precondition(model.nextRefresh(modelDue: due + 600, at: due - 10) == due)
  precondition(model.metarDue(at: due))
  precondition(model.nextRefresh(modelDue: now + 900, at: now) == poll)
  precondition(model.nextRefresh(modelDue: now + 120, at: now) == now + 120)
  var foreground = model
  let withSpecial = [report("LKPR", 19, delay: 30, special: true)] + regular
  foreground.recordMETAR(try batch(withSpecial, 20), at: poll)
  precondition(foreground.observations?.first?.time == hour + 19 * 60)
  precondition(foreground.fetched == now && foreground.metarSchedule?.next == due)
  precondition(foreground.nextRefresh(modelDue: now + 900, at: poll) == poll + 300)
  foreground.recordMETAR(try batch(withSpecial, 27), at: hour + 27 * 60)
  precondition(!foreground.metarDue(at: due - 1) && foreground.metarDue(at: due))
  precondition(foreground.nextRefresh(modelDue: due + 600, at: hour + 27 * 60) == due)
  precondition(WidgetForecast.nextReload(for: model, at: now) == due)
  let cache = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: cache) }
  let widget = WidgetForecast(place: place, forecast: model)
  let early = await widget.refreshed(at: due - 1, cache: cache, updateMETAR: { _ in
    fatalError("Premature report request")
  }) { _ in fatalError("Premature forecast request") }
  precondition(early?.revision == now)
  let next = try batch([report("LKPR", 30), report("LKPR", 0)] + prague, 33)
  let revised = await widget.refreshed(at: due, cache: cache, updateMETAR: { previous in
    var updated = previous
    updated.recordMETAR(next, at: due)
    return updated
  }) { _ in fatalError("METAR should not reload Open-Meteo") }
  precondition(revised?.fetched == now && revised?.revision == due)
  precondition(widget.latest(in: cache)?.metarSchedule?.next == hour + 63 * 60)
  precondition(WidgetForecast.nextReload(for: revised, at: due) == now + 1800)
  let newerModel = try WeatherAPI.decode(bytes, place: place, now: now + 900)
  let combined = WidgetForecast.matching(WidgetLocation(city: place), shared: newerModel, cached: revised)
  precondition(combined?.fetched == newerModel.fetched && combined?.revision == due)
  // An airport can publish just after the hour, before WidgetKit renews the model.
  let nextHour = hour + 3780
  let afterBoundary = try batch([report("LKPR", 60), report("LKPR", 30)] + prague, 63)
  var awaitingModel = newerModel
  awaitingModel.recordMETAR(afterBoundary, at: nextHour)
  precondition(awaitingModel.window(at: nextHour)[0].usesMETAR)
  precondition(!awaitingModel.window(at: nextHour)[1].usesMETAR)
  model.recordMETAR(nil, at: due)
  precondition(model.metarSchedule?.next == due + 120 && model.window(at: due)[0].usesMETAR)
  model.recordMETAR(nil, at: due + 120)
  precondition(model.metarSchedule?.next == due + 1020)
  precondition(!model.metarDue(at: due + 420))
  print("Verified five-minute polls, merged station releases, SPECI, retries and independent widget refresh")
}

private func checkMETARRecovery() throws {
  let place = Place(name: "Rotterdam", latitude: 51.9225, longitude: 4.47917)
  let now = 1767269700.0
  let bytes = try Data(contentsOf: URL(fileURLWithPath: "Tests/Reference/forecast.json"))
  let model = try WeatherAPI.decode(bytes, place: place, now: now)
  let report = METAR(time: now - 60, proximity: 1, temperature: model.current.temperature + 1)
  let good = METAR.Batch(
    observations: [report], schedule: .init(checked: now, next: now + 1200))
  func empty(_ time: Double) throws -> METAR.Batch {
    try METAR.decode(Data("[]".utf8), near: place, now: time)
  }
  var forecast = model
  forecast.recordMETAR(good, at: now)
  forecast.recordMETAR(try empty(now + 1), at: now + 1)
  precondition(forecast.observations == [report] && forecast.window(at: now + 1)[0].usesMETAR)
  precondition(!forecast.metarDue(at: now + 5) && forecast.metarDue(at: now + 6))
  precondition(!forecast.metarDue(at: now + 6, for: .widget))
  let saved = try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(forecast))
  precondition(saved.hasUsableMETAR(at: now + 6) && saved.metarDue(at: now + 6))
  precondition(Day(saved, at: now + 6)!.showsMETAR(at: 0))
  precondition(saved.metarSchedule?.next == good.schedule.next)
  forecast.recordMETAR(try empty(now + 6), at: now + 6)
  precondition(forecast.nextRefresh(modelDue: now + 900, at: now + 6) == now + 306)
  precondition(!forecast.hasUsableMETAR(at: report.expires))
  forecast.recordMETAR(try empty(report.expires), at: report.expires)
  precondition(forecast.observations?.isEmpty == true)
  precondition(!forecast.window(at: report.expires)[0].usesMETAR)
  precondition(forecast.metarDue(at: report.expires + 1, onOpen: true))
  precondition(!forecast.metarDue(at: report.expires + 1))

  var failed = model
  failed.recordMETAR(nil, at: now)
  precondition(!failed.hasUsableMETAR(at: now))
  precondition(failed.nextRefresh(modelDue: now + 900, at: now) == now + 5)
  precondition(WidgetForecast.nextReload(for: failed, at: now) == now + 120)
  failed.recordMETAR(nil, at: now + 5)
  precondition(!failed.metarDue(at: now + 10) && failed.metarDue(at: now + 125))
  failed.recordMETAR(nil, at: now + 125)
  precondition(!failed.metarDue(at: now + 126) && failed.metarDue(at: now + 1025))
  precondition(failed.metarDue(at: now + 126, onOpen: true))
  precondition(!failed.metarDue(at: now + 126, for: .widget, onOpen: true))
  failed.recordMETAR(good, at: now + 130)
  precondition(failed.hasUsableMETAR(at: now + 130) && failed.metarSchedule?.failed == false)
  failed.recordMETAR(nil, at: now + 131)
  precondition(failed.metarDue(at: now + 136) && failed.window(at: now + 136)[0].usesMETAR)
  var same = model
  let identical = METAR(time: now, proximity: 1, temperature: model.current.temperature)
  same.recordMETAR(.init(observations: [identical], schedule: good.schedule), at: now)
  precondition(same.hasUsableMETAR(at: now) && !same.window(at: now)[0].usesMETAR)
  let matchingDay = Day(same, at: now)!
  precondition(matchingDay.showsMETAR(at: 0))
  precondition(!matchingDay.showsMETAR(at: 0.1) && !matchingDay.showsMETAR(at: 1))
  precondition(!Day(same, at: identical.expires)!.showsMETAR(at: 0))
  precondition(!Day(model, at: now)!.showsMETAR(at: 0))
  precondition(!same.metarDue(at: now + 1, onOpen: true))
  print("Verified METAR cache retention, expiry, quick retry, backoff and attribution")
}

private func checkMETAR() throws {
  let place = Place(name: "Rotterdam", latitude: 51.9225, longitude: 4.47917)
  let now = 1798626600.0
  let model = Sample(
    time: now, temperature: 9.8, code: 61, speed: 6.9, direction: 234, precipitation: 0.48,
    cloud: 100, interval: 900, visibility: 11400)
  func read(_ fields: String) throws -> METAR {
    let json = """
      [{"icaoId":"EHRD","lat":51.954,"lon":4.444,"obsTime":1798626300,\(fields)}]
      """
    return try METAR.decode(Data(json.utf8), near: place, now: now).observations[0]
  }
  func apply(_ reports: [METAR], to sample: Sample = model, after: Double = 0) -> Sample {
    METAR.corrected(sample, using: reports, at: now + after)
  }
  let airport = try read("""
    "temp":10,"wspd":9,"wdir":210,"visib":"6+","wxString":"-DZ -RA",
    "clouds":[{"cover":"FEW","base":1500},{"cover":"BKN","base":4600}]
    """)
  let cached = try JSONDecoder().decode(METAR.self, from: JSONEncoder().encode(airport))
  let rain = apply([cached])
  precondition(rain.usesMETAR && rain.kind == .rain && rain.wet && rain.code == 61)
  precondition((75..<80).contains(rain.cloudCover) && (9.9..<10).contains(rain.temperature))
  precondition((4.63..<5).contains(rain.speed) && (210..<215).contains(rain.direction))
  precondition(rain.visibility == model.visibility && rain.precipitation == model.precipitation)
  var blend = Blend()
  rain.blend(1, into: &blend)
  precondition(blend.clear > 0 && blend.drops > 0 && blend.drops < model.intensity)
  precondition(apply([airport], after: 1200).speed > rain.speed)
  precondition(apply([airport], after: 3300) == model)
  let distant = METAR(time: now, proximity: 0.1, speed: airport.speed, weather: airport.weather)
  precondition(apply([distant]).speed > rain.speed && apply([distant]).intensity == model.intensity)

  let temp = try read(#""temp":5,"wdir":"VRB","wspd":null,"visib":"///""#)
  let wind = try read(#""wspd":10,"wdir":"VRB","temp":"missing""#)
  let partial = apply([temp, wind])
  precondition(partial.usesMETAR && partial.temperature < 6 && partial.speed < 5.5)
  precondition(partial.direction == model.direction && partial.visibility == model.visibility)
  precondition(partial.code == model.code && partial.metarCloud == nil)
  let missing = try read(#""temp":null,"wxString":"VCSH","wspd":-1,"wdir":999,"visib":"6+""#)
  precondition(apply([missing]) == model && !apply([missing]).usesMETAR)
  var north = model
  north.direction = 350
  let across = METAR(time: now, proximity: 0.5, direction: 10)
  precondition(abs(apply([across], to: north).direction) < 0.001)
  let calm = try read(#""wspd":0,"wdir":0"#)
  precondition(apply([calm]).direction == model.direction)
  let dense = try read(#""visib":0.25,"wxString":"FZFG""#)
  let fog = apply([dense])
  precondition(fog.code == 48 && !fog.wet && fog.visibility! < 1500)
  let dry = try read(#""cover":"CAVOK","visib":"6+""#)
  let cleared = apply([dry], to: fog)
  precondition(cleared.sky != nil && !cleared.wet && cleared.visibility! > 8000)
  precondition(!apply([dry]).wet && apply([dry]).precipitation == model.precipitation)
  let mist = try read(#""wxString":"-RA FG","visib":"0.5""#)
  let mixed = apply([mist])
  blend = Blend()
  mixed.blend(1, into: &blend)
  precondition(mixed.kind == .rain && blend.drops > 0 && blend.haze > 0)
  var dryModel = model
  dryModel.code = 3
  dryModel.precipitation = 0
  let heavy = try read(#""wxString":"+RA""#)
  let started = apply([airport, heavy], to: dryModel)
  precondition(started.kind == .rain && started.wet && started.precipitation == 0)
  precondition(started.intensity > 0.32 && started.intensity < 1)
  let stopped = try read(#""rawOb":"METAR EHRD 301025Z 21009KT 9999 BKN046 10/08 Q1002 TEMPO 6000 RADZ""#)
  precondition(!apply([stopped]).wet)
  precondition(apply([stopped], after: 2100).wet)
  // Rotterdam reported dry conditions five minutes before the hour while
  // both the current and hourly model predicted rain. Rebuild the cached day
  // at rollover, then renew the model without requesting another METAR.
  let boundary = floor(now / 3600) * 3600
  func rainy(_ time: Double) -> Sample {
    var sample = model
    sample.time = time
    return sample
  }
  let dryReport = METAR(
    time: boundary - 300, cover: 75, proximity: stopped.proximity, weather: stopped.weather)
  func rotterdam(_ updated: Double) -> Forecast {
    Forecast(
      place: place, timezone: "Europe/Amsterdam", updated: updated, fetched: updated + 3,
      current: rainy(updated), hours: (-1...2).map { rainy(boundary + Double($0 * 3600)) },
      observations: [dryReport],
      metarSchedule: .init(checked: boundary - 40, next: boundary + 29 * 60))
  }
  let saved = rotterdam(boundary - 900)
  let renewed = rotterdam(boundary)
  for (forecast, time) in [(saved, boundary - 2), (saved, boundary), (renewed, boundary + 3)] {
    let day = Day(forecast, at: time)!
    precondition(day.samples[0].usesMETAR && day.samples[0].sky == .mostlyCloudy)
    precondition(!day.samples[0].wet && day.frame(at: 0).weather.drops == 0)
    precondition(day.samples.dropFirst().allSatisfy { !$0.usesMETAR && $0.wet })
  }
  let entries = WidgetForecast.entries(for: saved, at: boundary - 2)
  precondition(entries[1].time == boundary && !entries[1].day!.samples[0].wet)
  precondition(entries[2].time == dryReport.expires && entries[2].day!.samples[0].wet)
  precondition(!entries[2].day!.samples[0].usesMETAR)
  let variable = try read(#""wdir":"VRB","wspd":9,"wxString":"//""#)
  precondition(apply([variable]).wet && apply([variable]).direction == model.direction)
  let identical = METAR(time: now, proximity: 1, temperature: 9.8, speed: 6.9, direction: 234)
  precondition(!apply([identical]).usesMETAR)
  let temperatureOnly = METAR(time: now, proximity: 1, temperature: 3)
  precondition(apply([temperatureOnly]).usesMETAR && apply([temperatureOnly]).temperature == 3)
  let snow = try read(#""wxString":"+SN","temp":-1"#)
  let conflict = apply([airport, snow])
  precondition(conflict.code == model.code && conflict.temperature < model.temperature)
  precondition(apply([snow]).code == 75 && apply([snow]).wet)
  for (group, code) in [("-DZ", 51), ("+RA", 65), ("SHRA", 81), ("-FZRA", 66),
                         ("TSRAGR", 96), ("-SHSN", 85), ("FG", 45)] {
    let report = try read("\"wxString\":\"\(group)\"")
    precondition(apply([report]).code == code)
  }
  print("Verified METAR rain, snow, fog, visibility limits, wind, independent fields and fallback")
}

private func checkCloudCover() throws {
  let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
  let now = 1767269700.0
  let bytes = try Data(contentsOf: URL(fileURLWithPath: "Tests/Reference/forecast.json"))
  let original = try WeatherAPI.decode(bytes, place: place, now: now)
  precondition(original.current.layers == nil && original.observations == nil)
  var payload = try JSONSerialization.jsonObject(with: bytes) as! [String: Any]
  var fields = payload["current"] as! [String: Double]
  fields["weather_code"] = 3
  fields["cloud_cover"] = 97
  fields["cloud_cover_low"] = 57
  fields["cloud_cover_mid"] = 90
  fields["cloud_cover_high"] = 42
  payload["current"] = fields
  var forecast = try WeatherAPI.decode(
    JSONSerialization.data(withJSONObject: payload), place: place, now: now)
  let model = forecast.current
  precondition(model.layers?.mid == 90 && model.sky == .mostlyCloudy)
  let reports = """
    [
      {"icaoId":"LKPR","lat":50.101,"lon":14.26,"obsTime":1767268800,"clouds":[{"cover":"FEW"}]},
      {"icaoId":"LKPR","lat":50.101,"lon":14.26,"obsTime":1767267900,"cover":"OVC"},
      {"icaoId":"LKKB","lat":50.123,"lon":14.538,"obsTime":1767267900,
       "clouds":[{"cover":"FEW"},{"cover":"BKN"}]},
      {"icaoId":"OLD","lat":50.08,"lon":14.42,"obsTime":1767266100,"cover":"OVC"},
      {"icaoId":"FUTURE","lat":50.08,"lon":14.42,"obsTime":1767269900,"cover":"OVC"},
      {"icaoId":"FAR","lat":50.5,"lon":14.42,"obsTime":1767269700,"cover":"OVC"},
      {"icaoId":"UNKNOWN","lat":50.08,"lon":14.42,"obsTime":1767269700,"cover":"OVX"},
      {"icaoId":"MISSING","clouds":null}
    ]
    """
  let stations = try METAR.decode(Data(reports.utf8), near: place, now: now).observations
  precondition(stations.count == 2 && stations[0].cover == 75 && stations[1].cover == 18.75)
  precondition(stations[0].proximity > stations[1].proximity)
  let local = METAR(time: now, cover: 18.75, proximity: 1)
  let opposite = METAR(time: now, cover: 100, proximity: 1)
  func adjust(_ sample: Sample, _ stations: [METAR], after: Double = 0) -> Double {
    METAR.corrected(sample, using: stations, at: now + after).cloudCover
  }
  precondition(adjust(model, [local, opposite]) == model.cloud)
  let match = METAR(time: now, cover: model.cloud, proximity: 0.8)
  for reports in [[], [match], [local, opposite]] {
    precondition(METAR.corrected(model, using: reports, at: now).metarCloud == nil)
  }
  precondition(METAR.corrected(model, using: [local], at: now + 3600).metarCloud == nil)
  precondition(adjust(model, [local]) < adjust(model, [local], after: 1800))
  precondition(adjust(model, [local], after: 3600) == model.cloud)
  precondition(adjust(model, [local]) > local.cover!)
  var low = model
  low.layers = .init(low: 97, mid: 0, high: 0)
  precondition(adjust(low, [local]) == local.cover)
  for code in [45, 48, 61, 71, 95] {
    var sample = low
    sample.code = code
    precondition(sample.sky == nil && adjust(sample, [local]) == local.cover)
  }
  low.precipitation = 0.1
  precondition(adjust(low, [local]) == local.cover)

  forecast.observations = stations
  let cached = try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(forecast))
  let day = Day(cached, at: now)!
  precondition(day.samples[0].metarCloud != nil && day.samples[0].cloudCover < model.cloud)
  precondition(day.samples[0].temperature == model.temperature && cached.current.metarCloud == nil)
  precondition(day.samples.dropFirst().allSatisfy { $0.metarCloud == nil })
  precondition(day.samples[1].cloudCover == original.window(at: now)[1].cloud)
  let timeline = WidgetForecast.entries(for: cached, at: now)
  precondition(timeline[1].time == now + 1800 && timeline[1].day!.samples[0].cloudCover < model.cloud)
  precondition(timeline[2].time == now + 2700 && timeline[2].day!.samples[0].cloudCover == 20)
  precondition(timeline[2].day!.samples[0].metarCloud == nil)

  var frame = day.frame(at: 0)
  let cases: [(Double, Sample.Sky)] = [
    (0, .clear), (5, .mostlyClear), (30, .partlyCloudy), (60, .mostlyCloudy),
    (76, .mostlyCloudy), (97, .mostlyCloudy), (98, .overcast), (100, .overcast),
  ]
  for (cover, expected) in cases {
    var sample = model
    sample.cloud = cover
    precondition(sample.sky == expected)
    if expected == .mostlyCloudy {
      precondition(sample.label(frame.moment) == String(localized: "Mostly cloudy"))
    }
    frame.weather = Blend()
    sample.blend(1, into: &frame.weather)
    precondition(frame.weather.cloud == cover / 100 && frame.weather.clear == 1 - cover / 100)
  }
  // A moonless sky isolates the deck from the disks and fair-weather clouds.
  let portrait = Landscape(grid: SceneGrid(height: 422, header: 110))
  func edge(_ cover: Double, drift: Double = 0, depth: Double = 0) -> [Int] {
    let night = Frame(
      moment: Moment(scene: 0, night: true), phase: 0,
      weather: Blend(clear: 1 - cover, cloud: cover), frozen: false,
      drift: drift, depthDrift: depth)
    let sky = portrait.render(night).sky
    return (0..<276).map { x in
      (0..<portrait.skyline(at: x)).first { y in sky[y * 276 + x] }!
    }
  }
  let mostly = edge(0.90)
  precondition(mostly.allSatisfy { $0 >= portrait.grid.header })
  precondition(zip(edge(0.75), mostly).allSatisfy(<))
  precondition(zip(mostly, edge(1)).allSatisfy(<))
  for cover in [0.55, 0.75, 0.90] {
    let still = edge(cover)
    precondition(Set(still).count > 1)
    for depth in [-48.0, 24.0] {
      precondition(edge(cover, depth: depth) == still)
      // The lowest layer travels half a source pixel per unit of drift.
      let right = edge(cover, drift: 16, depth: depth)
      let left = edge(cover, drift: -16, depth: depth)
      precondition(right.dropFirst(8) == still.dropLast(8))
      precondition(left.dropLast(8) == still.dropFirst(8))
    }
  }
  print("Verified METAR weighting, layers, fallback, expiry, sky labels and cloud drift")
}

func checkForecast(_ path: String) throws {
  struct Response: Decodable {
    struct Current: Decodable { let time: Double }
    let current: Current
  }
  let data = try Data(contentsOf: URL(fileURLWithPath: path))
  let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
  let now = try JSONDecoder().decode(Response.self, from: data).current.time
  let forecast = try WeatherAPI.decode(data, place: place, now: now)
  precondition(forecast.window(at: now).count == 24)
  precondition(forecast.window(at: now + 5 * 86400).isEmpty)
  try JSONEncoder().encode(forecast).write(to: URL(fileURLWithPath: "build/cached.json"))
  print("Verified forecast decoding and expiry for", path)
}

func checkDaylightSummary() {
  let evening = ISO8601DateFormatter().date(from: "2026-12-26T17:42:00+01:00")!.timeIntervalSince1970
  let hours = (-12...36).map { hour in
    Sample(
      time: evening - 42 * 60 + Double(hour) * 3600, temperature: 9, code: 3,
      speed: 1, direction: 90, precipitation: 0, cloud: 100, interval: 3600)
  }
  let forecast = Forecast(
    place: Place(name: "Prague 8", latitude: 50.107, longitude: 14.475),
    timezone: "Europe/Prague", updated: evening, fetched: evening, current: hours[12], hours: hours)
  let day = Day(forecast, at: evening)!
  let locale = Locale(identifier: "en_GB")
  precondition(forecast.clock(day.samples.last!.time, locale: locale) == "16:00")
  precondition(day.daylight.map(\.kind) == [.rise, .set])
  let sunset = day.daylight[1]
  precondition(forecast.clock(sunset.time, locale: locale) == "16:05")
  precondition(sunset.time > day.samples.last!.time)
  precondition(!day.sky.events.contains { $0.kind == .set })

  let morning = Day(forecast, at: evening - 9 * 3600)!
  precondition(morning.daylight.map(\.kind) == [.set, .rise])
  precondition(morning.daylight[1].time > morning.samples.last!.time)
  precondition(!morning.sky.events.contains { $0.kind == .rise })
  print("Verified Prague sunrise and sunset beyond the selectable forecast")
}

func checkEventDays() {
  // The sunset and moonrise both fall on the following UTC date in Honolulu.
  let now = ISO8601DateFormatter().date(from: "2026-12-26T23:15:00Z")!.timeIntervalSince1970
  let hours = (0...24).map { hour in
    Sample(
      time: now - 900 + Double(hour) * 3600, temperature: 24, code: hour < 5 ? 0 : 61,
      speed: 3, direction: 90, precipitation: hour < 5 ? 0 : 1, cloud: 50, interval: 3600)
  }
  let forecast = Forecast(
    place: Place(name: "Honolulu", latitude: 21.31, longitude: -157.86),
    timezone: "Pacific/Honolulu", updated: now, fetched: now, current: hours[0], hours: hours)
  let day = Day(forecast, at: now)!
  let groups = day.eventDays
  precondition(groups.map { forecast.calendar.component(.day, from: $0.date) } == [26, 27])
  precondition(groups.flatMap { $0.events.map(\.id) } == day.sky.events.map(\.id))
  precondition(groups[0].events.contains { $0.kind == .set })
  precondition(groups[1].events.contains { $0.kind == .rise })
  let sunset = groups[0].events.first { $0.kind == .set }!
  let frame = day.frame(at: day.position(sunset.time))
  precondition(frame.moment == day.sky.at(sunset.time))
  precondition(frame.weather.rain > 0 && frame.weather.rain < 1)
  precondition(Day(forecast, at: hours.last!.time)!.eventDays.isEmpty)
}

func checkHours() throws {
  let place = Place(name: "London", latitude: 51.5, longitude: -0.1)
  for date in ["2026-03-29T00:45:00Z", "2026-10-25T00:45:00Z"] {
    let now = ISO8601DateFormatter().date(from: date)!.timeIntervalSince1970
    let hours = (-12...36).map { i in
      Sample(
        time: now - 2700 + 3600 * Double(i), temperature: i < 0 ? -3 : 5, code: i < 2 ? 0 : 61,
        speed: 5, direction: 90, precipitation: 0.5, cloud: 50, interval: 3600)
    }
    let current = Sample(
      time: now, temperature: -7, code: 0, speed: 0, direction: 0, precipitation: 0, cloud: 0,
      interval: 900)
    let forecast = Forecast(
      place: place, timezone: "Europe/London", updated: now, fetched: now, current: current,
      hours: hours)
    let cached = try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(forecast))
    // London changes clocks on both dates. The previous UTC hour belongs to
    // this local day only in October, which has 25 hours.
    let low = date.contains("-03-") ? 5.0 : -3.0
    precondition(cached.temperatureRange(at: now) == low...5)
    precondition(cached.temperatureRange(at: hours.last!.time) == nil)
    let day = Day(cached, at: now)!
    precondition(day.frame(at: 1.5).localHour == (date.contains("-03-") ? 2.5 : 1.5))
    precondition(day.position(now + 450) == 0.5 && day.samples.count == 24)
    precondition(day.samples[0].temperature == -7 && day.samples[1].wind == -5)
    precondition(day.frame(at: 1.5).weather.rain == 0.5)
    var snow = current
    snow.code = 73
    precondition(snow.label(day.frame(at: 0).moment) == String(localized: "Snow"))
    let localTime = day.data.clock(day.samples[1].time, locale: Locale(identifier: "en_GB"))
    precondition(localTime.drop(while: { $0 == "0" }) == (date.contains("-03-") ? "2:00" : "1:00"))
    let us = Locale(identifier: "en_US")
    let gb = Locale(identifier: "en_GB")
    let cz = Locale(identifier: "cs_CZ")
    let ru = Locale(identifier: "ru_RU")
    let metricUS = Locale(identifier: "en_US@measure=metric")
    precondition(DisplayPreferences.temperature(0, locale: metricUS).value == 0)
    precondition(day.samples[1].windLabel(locale: metricUS).contains("km/h"))
    precondition(DisplayPreferences.temperature(0, locale: us).value == 32)
    precondition(DisplayPreferences.temperature(-7, locale: gb).value == -7)
    precondition(DisplayPreferences.temperature(40, locale: us).value == 104)
    precondition(day.samples[1].windLabel(locale: us).contains("11.2 mph"))
    precondition(day.samples[1].windLabel(locale: gb).contains("mph"))
    precondition(day.samples[1].windLabel(locale: cz).contains("km/h"))
    let metricWind = Measurement(value: 5, unit: UnitSpeed.metersPerSecond)
      .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(ru))
    precondition(day.samples[1].windLabel(locale: ru).hasSuffix(metricWind))
    precondition(day.data.clock(day.samples[1].time, locale: us).contains("AM"))
    let last = hours.last!.time
    precondition(cached.window(at: last - 3600).count == 2 && cached.window(at: last).count == 1)
    precondition(cached.window(at: last + 3600).isEmpty)
    precondition(cached.window(at: now + 3600)[0].temperature == 5)
  }
  print("Verified locale formats, DST, short first hour, wind, weather mixing, offline expiry")
}

func checkAdaptiveScene() {
  let moment = Moment(scene: 12, solar: Arc(p: 0.5, alt: 60), moon: nil, night: false)
  for height in [216, 217, 339, 427, 436] {
    let grid = SceneGrid(height: height, header: height > 300 ? 115 : 0)
    precondition(grid.height == height)
    precondition(abs(Double(grid.extraSky) - Double(height - 216) * 0.75) <= 0.5)
    let landscape = Landscape(grid: grid)
    for kind in Kind.allCases {
      var weather = Blend()
      weather.add(kind, weight: 1, wet: 1)
      var frame = Frame(moment: moment, phase: 4, weather: weather, frozen: kind == .snow)
      let still = landscape.render(frame)
      precondition(still.sky.count == 276 * grid.shore)
      precondition(still.image.height == height && still.image.width == 276)
      precondition(still.rgba.count == height * 276)
      if kind == .clear {
        let center = 107
        let first = (0..<grid.shore).first { !still.sky[$0 * 276 + center] }!
        precondition(first >= grid.header && first < grid.shore - 78)
      }
      frame.wave = 1
      let moving = landscape.render(frame)
      let lake = grid.lake * 276
      precondition((still.rgba.suffix(lake) == moving.rgba.suffix(lake)) == frame.frozen)
      precondition(still.rgba.prefix(276 * grid.shore) == moving.rgba.prefix(276 * grid.shore))
    }
  }
  print("Verified adaptive sky, lake, and frozen terrain at five heights")
}

func checkSkyArcs() {
  for grid in [
    SceneGrid(height: 339, header: 88), SceneGrid(height: 427, header: 113),
    SceneGrid(height: 436, header: 110),
  ] {
    let summit = Double(grid.shore - 78) / 2
    let edge = (0..<276).map { $0 == 96 ? summit : summit + 24 }
    for moon in [false, true] {
      func disk(_ altitude: Double, _ progress: Double) -> SkyDisk {
        SkyDisk(Arc(p: progress, alt: altitude), moon: moon, edge: edge, grid: grid)
      }
      let low = disk(28, 0.5)
      let high = disk(75, 0.5)
      precondition(high.y < low.y && low.y + low.r <= summit)
      precondition(high.y - high.r >= Double(grid.header) / 2)
      for end in [0.0, 1.0] {
        precondition(disk(28, end).y == disk(75, end).y)
      }
    }
  }
  print("Verified distinct transit heights and fixed rise/set positions for both disks")
}

func checkLakeContinuity() {
  let grid = SceneGrid(height: 427, header: 113)
  let landscape = Landscape(grid: grid)
  let arc = Arc(p: 0.5, alt: 28)
  for night in [false, true] {
    let moment = Moment(
      scene: night ? 23 : 12, solar: night ? nil : arc, moon: night ? arc : nil, night: night)
    func lake(_ wave: Double, wind: Double = 2.6) -> ArraySlice<UInt32> {
      let frame = Frame(
        moment: moment, phase: 4, weather: Blend(clear: 1), frozen: false, wind: wind, wave: wave)
      return landscape.render(frame).rgba.suffix(grid.lake * 276)
    }
    let still = lake(0, wind: 0)
    precondition(still != lake(0, wind: 10))
    precondition(still == lake(0, wind: 0))
    // A few pixels can cross a dithering threshold, but neither a noise
    // transition nor a glint cycle may switch the whole lake at once.
    for wave in [0.4, 0.8, 1.2, 9.6, 6 * Double.pi / 2.618] {
      let before = lake(wave - 0.0001)
      let after = lake(wave + 0.0001)
      let changed = zip(before, after).filter(!=).count
      precondition(changed < before.count / 100, "Lake jumped at wave phase \(wave)")
    }
  }
  print("Verified continuous sunlight and moonlight across wave and glint cycles")
}

func checkWidgetForecast() async throws {
  let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
  let other = Place(name: "London", latitude: 51.5, longitude: -0.1)
  let now = 1767269700.0
  let bytes = try Data(contentsOf: URL(fileURLWithPath: "Tests/Reference/forecast.json"))
  let data = try WeatherAPI.decode(bytes, place: place, now: now)
  let shared = WidgetForecast(place: place, forecast: data)
  let cache = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: cache) }
  let empty = WidgetForecast(place: nil, forecast: nil)
  let missing = await empty.refreshed(at: now, cache: cache) { _ in fatalError("Missing city") }
  precondition(missing == nil && WidgetForecast.entries(for: missing, at: now).first?.day == nil)
  let fresh = await shared.refreshed(at: now + 60, cache: cache) { _ in fatalError("Fresh cache") }
  precondition(fresh?.place == place)
  let entries = WidgetForecast.entries(for: fresh, at: now)
  precondition(entries.count == 7 && entries[0].time == now)
  for (i, entry) in entries.enumerated() {
    precondition(entry.day?.samples.first?.time == entry.time)
    if i > 0 { precondition(entry.time == data.hours[i].time) }
  }
  let current = entries[0].day!
  for i in 1...6 {
    let tap = WidgetHour(time: current.samples[i].time, tapped: now)
    let restored = try JSONDecoder().decode(WidgetHour.self, from: JSONEncoder().encode(tap))
    precondition(restored.index(in: current) == i)
    precondition(restored.index(in: current, limit: 4) == (i <= 4 ? i : 0))
    precondition(restored.index(in: current, limit: 0) == 0)
    precondition(restored.index(in: entries[1].day!) == 0)
    precondition(restored.isRecent(for: data, at: now + 1))
    precondition(!restored.isRecent(for: data, at: now + 60))
  }
  let reset = WidgetHour(time: 0, tapped: now)
  let hidden = WidgetHour(time: current.samples[7].time, tapped: now)
  let old = WidgetHour(time: current.samples[2].time, tapped: now - 1)
  precondition([reset, hidden, old].allSatisfy { $0.index(in: current) == 0 })
  let later = now + WidgetForecast.refreshInterval
  let tap = WidgetHour(time: current.samples[4].time, tapped: now)
  precondition(tap.index(in: Day(data, at: later)!) == 0)
  let updated = await shared.refreshed(at: later, cache: cache) { city in
    precondition(city == place)
    return try WeatherAPI.decode(bytes, place: city, now: later)
  }
  precondition(updated?.fetched == later && shared.latest(in: cache)?.fetched == later)
  let offline = await shared.refreshed(at: now + 7200, cache: cache) { _ in
    throw URLError(.notConnectedToInternet)
  }
  precondition(offline?.fetched == later)
  let switched = WidgetForecast(place: other, forecast: data)
  precondition(switched.latest(in: cache) == nil)
  let last = data.hours.last!.time
  let expiry = WidgetForecast.entries(for: offline, at: last + 300)
  precondition(expiry.count == 2 && expiry[0].day != nil && expiry[1].day == nil)
  precondition(expiry[1].time == last + 3600)
  precondition(WidgetForecast.entries(for: offline, at: last + 3600)[0].day == nil)
  print("Verified widget selection, refresh, hourly entries, offline fallback, and expiry")
}

func checkWidgetLocations() async throws {
  let prague = Place(name: "Prague", latitude: 50.08, longitude: 14.42, region: "Czechia")
  let london = Place(
    name: "London", latitude: 51.5, longitude: -0.1, language: "en", geonameID: 2643743,
    region: "England, United Kingdom")
  let oslo = Place(name: "Oslo", latitude: 59.9, longitude: 10.75)
  let a = WidgetLocation(city: prague)
  let b = WidgetLocation(city: london)
  let saved = [london, prague]
  precondition(WidgetLocation.matches("", saved: saved, results: []) == [.current, b, a])
  precondition(WidgetLocation.matches("czech", saved: saved, results: []) == [a])
  precondition(WidgetLocation.matches(" lon ", saved: saved, results: [london]) == [b])
  precondition(WidgetLocation.matches("oslo", saved: saved, results: [oslo]) == [.init(city: oslo)])
  precondition(WidgetLocation.matches("", saved: [prague], results: []) == [.current, a])
  // A deleted or unsaved city is restored without consulting the list or network.
  let island = Place(
    name: "São Tomé", latitude: 0.34, longitude: 6.73, region: "São Tomé & Príncipe")
  for choice in [a, b, .current, WidgetLocation(city: island)] {
    precondition(WidgetLocation(identifier: choice.identifier) == choice)
    precondition(WidgetLocation(url: choice.url) == choice)
  }
  for invalid in ["", "v2.invalid", "v1.bad", "current?"] {
    precondition(WidgetLocation(identifier: invalid) == nil)
  }
  for invalid in [
    "pixelweather://other?location=current", "https://forecast?location=current",
    "pixelweather://forecast?location=current&location=current", "pixelweather://forecast",
  ] {
    precondition(WidgetLocation(url: URL(string: invalid)!) == nil)
  }
  let invalid = WidgetLocation(city: Place(name: "Unknown", latitude: 91, longitude: 0))
  precondition(WidgetLocation(url: invalid.url) == nil)
  var device = prague
  device.automatic = true
  precondition(WidgetLocation(city: device).url == WidgetLocation.current.url)
  precondition(Set([a.cache, b.cache, WidgetLocation.current.cache]).count == 3)

  let bytes = try Data(contentsOf: URL(fileURLWithPath: "Tests/Reference/forecast.json"))
  let now = 1767269700.0
  let first = try WeatherAPI.decode(bytes, place: prague, now: now)
  let second = try WeatherAPI.decode(bytes, place: london, now: now + 60)
  let local = try WeatherAPI.decode(bytes, place: device, now: now)
  precondition(WidgetForecast.matching(a, shared: second, cached: first)?.place == prague)
  precondition(WidgetForecast.matching(b, shared: first, cached: second)?.place == london)
  precondition(WidgetForecast.matching(a, shared: local, cached: second) == nil)
  precondition(WidgetForecast.matching(.current, shared: first, cached: local)?.place == device)
  precondition(WidgetForecast.matching(.current, fix: london, shared: second, cached: local) == nil)
  let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  let wrong = await WidgetForecast(place: prague, forecast: nil).refreshed(at: now, cache: file) {
    _ in second
  }
  precondition(wrong == nil && !FileManager.default.fileExists(atPath: file.path))
  print("Verified widget location search, offline identity, links and forecast isolation")
}
