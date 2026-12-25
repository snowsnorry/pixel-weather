import Foundation
import ImageIO

func save(_ bytes: [UInt32], _ name: String) {
  let url = URL(fileURLWithPath: "build/reference/" + name + ".png")
  let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(out, Pixels(rgba: bytes, sky: []).image, nil)
  precondition(CGImageDestinationFinalize(out))
}

// Only the lit, unfrozen lake differs from the archived design. Keep the
// original comparison everywhere else and use native snapshots for those rows.
func referencePixels(_ original: [UInt32], for name: String) -> [UInt32] {
  guard ["day", "night", "sunset", "fog"].contains(name) else { return original }
  let url = URL(fileURLWithPath: "Tests/Reflections/\(name).png")
  let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
  let lake = CGImageSourceCreateImageAtIndex(source, 0, nil)!
  precondition(lake.width == 276 && lake.height == 74)
  var rows = [UInt32](repeating: 0, count: lake.width * lake.height)
  rows.withUnsafeMutableBytes { bytes in
    let ctx = CGContext(
      data: bytes.baseAddress, width: lake.width, height: lake.height, bitsPerComponent: 8,
      bytesPerRow: lake.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(lake, in: CGRect(x: 0, y: 0, width: lake.width, height: lake.height))
  }
  return original.dropLast(rows.count) + rows
}

struct Example: Decodable {
  let name: String, kind: Kind, frozen: Bool, moment: Moment, phase: Int, start: Double, index: Int,
    events: [Event]
  struct Event: Decodable { let label: String, time: Double }
}
@main struct Checks {
  static func main() throws {
    try checkHours()
    checkAdaptiveScene()
    checkSkyArcs()
    checkLakeContinuity()
    if let data = try? Data(contentsOf: URL(fileURLWithPath: "build/live.json")) {
      let place = Place(name: "Prague", latitude: 50.08, longitude: 14.42)
      let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
      let now = (raw["current"] as! [String: Any])["time"] as! Double
      let forecast = try WeatherAPI.decode(data, place: place, now: now)
      precondition(forecast.window(at: now).count == 24)
      precondition(forecast.window(at: now + 5 * 86400).isEmpty)
      try JSONEncoder().encode(forecast).write(to: URL(fileURLWithPath: "build/cached.json"))
    }
    guard CommandLine.arguments.contains("--compare-design") else {
      print("Skipping prototype comparisons because design/ is not present.")
      return
    }
    let root = URL(fileURLWithPath: "build/reference")
    let samples = try JSONDecoder().decode(
      [Example].self, from: Data(contentsOf: root.appendingPathComponent("cases.json")))
    struct CalendarDay: Decodable { let start: Double, phase: Int, events: [Example.Event] }
    let year = try JSONDecoder().decode(
      [CalendarDay].self, from: Data(contentsOf: root.appendingPathComponent("year.json")))
    var maxError = 0.0
    var total = 0
    var phases = Set<Int>()
    for day in year {
      let sky = Astronomy(
        start: day.start, end: day.start + 23 * 3600, latitude: 57.5, longitude: -4.76667)
      phases.insert(sky.phase)
      precondition(sky.phase == day.phase)
      precondition(
        sky.events.count == day.events.count,
        "Event count at \(day.start): \(sky.events) vs \(day.events)")
      for (a, b) in zip(sky.events, day.events) {
        total += 1
        maxError = max(maxError, abs(a.time - b.time))
        precondition(a.kind.rawValue == b.label && maxError < 1, "Event mismatch at \(a) vs \(b)")
      }
    }
    precondition(phases.count == 8)
    print(
      "Checked \(year.count) days, \(total) events, \(phases.count) moon phases. Largest error: \(maxError) s"
    )
    let original = Landscape()
    for c in samples {
      var w = Blend()
      w.add(c.kind, weight: 1, wet: c.kind == .snow ? 0.46 : c.kind == .rain ? 0.58 : 1)
      let frame = Frame(moment: c.moment, phase: c.phase, weather: w, frozen: c.frozen, wind: 7)
      let pixels = original.render(frame)
      let ref = try Data(contentsOf: root.appendingPathComponent(c.name + ".rgb"))
      let rgb = stride(from: 0, to: ref.count, by: 3).map { i -> UInt32 in
        let a = UInt32(ref[i])
        let b = UInt32(ref[i + 1])
        let d = UInt32(ref[i + 2])
        return a | (b << 8) | (d << 16) | 0xff00_0000
      }
      let expected = referencePixels(rgb, for: c.name)
      precondition(expected.count == pixels.rgba.count)
      let count = zip(expected, pixels.rgba).filter(!=).count
      let sky = Astronomy(
        start: c.start, end: c.start + 23 * 3600, latitude: 57.5, longitude: -4.76667)
      precondition(count == 0 && sky.phase == c.phase)
      let delta = c.events.map { event in
        sky.events.filter { $0.kind.rawValue == event.label }.map { abs($0.time - event.time) }
          .min() ?? 1e5
      }.max()!
      precondition(delta < 1 && sky.events.count == c.events.count)
      let instant = c.start + Double(c.index) * 3600
      precondition(abs(sky.at(instant).scene - c.moment.scene) < 0.001)
      print(c.name, count, delta)
      var moving = frame
      moving.wave = 0.8
      let other = original.render(moving)
      precondition((other.rgba.suffix(276 * 74) == pixels.rgba.suffix(276 * 74)) == c.frozen)
      save(rgb, c.name + "-design")
      save(pixels.rgba, c.name + "-swift")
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
    let day = Day(cached, at: now)!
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
