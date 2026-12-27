import Foundation

private let location = Place(name: "Highlands", latitude: 57.5, longitude: -4.76667)

// Recreate the prototype's timeline starting at local noon using the app's local clock and event positions.
private func timeline(_ start: Double) -> Day {
  let hours = (0..<24).map { hour in
    Sample(
      time: start + Double(hour) * 3600, temperature: 5, code: 0, speed: 0, direction: 0,
      precipitation: 0, cloud: 0, interval: 3600)
  }
  let forecast = Forecast(
    place: location, timezone: "Europe/London", updated: start, fetched: start,
    current: hours[0], hours: hours)
  return Day(forecast, at: start)!
}

func checkYear(_ file: URL) throws {
  struct CalendarDay: Decodable { let start: Double, phase: Int, events: [Example.Event] }
  let year = try JSONDecoder().decode([CalendarDay].self, from: Data(contentsOf: file))
  precondition(year.count == 365)
  let gb = Locale(identifier: "en_GB")
  var maxError = 0.0
  var total = 0
  var phases = Set<Int>()
  for (index, reference) in year.enumerated() {
    let day = timeline(reference.start)
    let sky = day.sky
    let calendar = day.data.calendar
    let start = Date(timeIntervalSince1970: reference.start)
    precondition(calendar.component(.year, from: start) == 2026)
    precondition(calendar.ordinality(of: .day, in: .year, for: start) == index + 1)
    func hourAt(_ slot: Int) -> Int {
      calendar.component(.hour, from: Date(timeIntervalSince1970: day.samples[slot].time))
    }
    precondition(hourAt(0) == 12 && hourAt(12) == 0)
    let date = calendar.dateComponents([.month, .day], from: start)
    if date.month == 3 && date.day == 28 { precondition(hourAt(14) == 3) }
    if date.month == 10 && date.day == 24 { precondition(hourAt(14) == 1) }

    phases.insert(sky.phase)
    precondition(sky.phase == reference.phase)
    for kind in [SkyEvent.EventKind.dawn, .rise, .noon, .set, .dusk] {
      precondition(sky.events.filter { $0.kind == kind }.count == 1, "\(start) \(kind)")
    }
    precondition(sky.events.count == reference.events.count, "Event count at \(start)")
    for (event, expected) in zip(sky.events, reference.events) {
      total += 1
      maxError = max(maxError, abs(event.time - expected.time))
      precondition(
        event.kind.rawValue == expected.label && maxError < 1,
        "Event mismatch at \(event) vs \(expected)")
      let position = day.position(event.time)
      let instant = reference.start + 3600 * position
      precondition(day.data.clock(instant, locale: gb) == day.data.clock(event.time, locale: gb))
      let before = sky.at(instant - 3.6)
      let after = sky.at(instant + 3.6)
      switch event.kind {
      case .rise: precondition(before.solar == nil && after.solar != nil)
      case .set: precondition(before.solar != nil && after.solar == nil)
      case .moonrise: precondition(before.moon == nil && after.moon != nil)
      case .moonset: precondition(before.moon != nil && after.moon == nil)
      default: break
      }
    }
    var previous = day.frame(at: 0).moment.scene
    for step in 1...(23 * 16) {
      let scene = day.frame(at: Double(step) / 16).moment.scene
      let delta = abs(scene - previous)
      precondition(
        (0...24).contains(scene) && (delta < 0.5 || delta > 23.5),
        "Lighting jump at \(start), step \(step)")
      previous = scene
    }
  }
  precondition(phases.count == 8 && total == 2500)
  print(
    "Checked \(year.count) days, \(total) events, \(phases.count) moon phases. Largest error: \(maxError) s"
  )
}

func checkSeasons() {
  let landscape = Landscape()
  let lakeSize = 276 * 74
  let size = 276 * 216
  // The third terrain plane stores ice indices. Compare each frame against
  // the same indices with its own palette, since lighting changes the RGB values.
  let mask = Artwork.data("Terrain", "bin").prefix(3 * size).suffix(lakeSize)
  precondition(mask.allSatisfy { $0 > 0 })
  @discardableResult
  func render(_ moment: Moment, frozen: Bool, kind: Kind = .clear, wave: Double = 0, phase: Int = 4)
    -> [UInt32]
  {
    var weather = Blend()
    weather.add(kind, weight: 1, wet: kind == .snow ? 0.46 : kind == .rain ? 0.58 : 1)
    let frame = Frame(
      moment: moment, phase: phase, weather: weather, frozen: frozen,
      drift: wave * 7, wind: 7, wave: wave)
    let pixels = landscape.render(frame).rgba
    let h = moment.scene
    let night = 1 - ease(4.6, 6.4, h) * (1 - ease(19.4, 21, h))
    let colors = Artwork.shared.palette(moment: moment, weather: weather, night: night, ice: frozen).0
    precondition(pixels.count == size)
    let palette = Set(colors)
    if frozen {
      precondition(Set(pixels).isSubset(of: palette))
      precondition(pixels.suffix(lakeSize).elementsEqual(mask.map { colors[3 + Int($0)] }))
    } else {
      // Only the wooden hull, lamp and its narrow reflection may introduce
      // colors outside the terrain palette. Follow the moving sprite.
      let boat = BoatPose(frame: frame, grid: landscape.grid, wind: 0.5)
      let sprite = Artwork.shared.boat.map(Array.init)
      let reflection = boat.top(19) + 6
      let lamp = h < 6.6 || h > 19
      for i in pixels.indices where !palette.contains(pixels[i]) {
        let k = i % 276 - boat.x, y = i / 276
        if lamp && (17...23).contains(k) && (reflection..<reflection + 10).contains(y) { continue }
        precondition((0..<26).contains(k))
        let row = y - boat.top(k)
        precondition((0..<6).contains(row))
        precondition(sprite[row][k] != "." || (lamp && row < 2 && (19...20).contains(k)))
      }
    }
    return pixels
  }
  func noon(_ month: Int, _ day: Int) -> Day {
    let date = DateComponents(
      calendar: Calendar(identifier: .gregorian),
      timeZone: TimeZone(identifier: "Europe/London"), year: 2026, month: month, day: day, hour: 12)
    return timeline(date.date!.timeIntervalSince1970)
  }
  let winter = noon(12, 24)
  let midday = winter.frame(at: 0).moment
  let midnight = winter.frame(at: 12).moment
  let water = render(midday, frozen: false)
  let ice = render(midday, frozen: true)
  precondition(water.suffix(lakeSize) != render(midday, frozen: false, wave: 0.8).suffix(lakeSize))
  precondition(ice.suffix(lakeSize) == render(midday, frozen: true, wave: 0.8).suffix(lakeSize))
  precondition(water == render(midday, frozen: false))
  precondition(ice == render(midday, frozen: true))
  precondition(ice.suffix(lakeSize) != render(midnight, frozen: true).suffix(lakeSize))
  let phases = (0..<8).map { render(midnight, frozen: true, phase: $0) }
  precondition(Set(phases).count == 8)
  for day in [noon(6, 21), noon(12, 21)] {
    for frozen in [false, true] {
      for (i, kind) in Kind.allCases.enumerated() {
        render(day.frame(at: Double(i * 4) + 0.5).moment, frozen: frozen, kind: kind, wave: 1)
      }
      for event in day.sky.events { render(day.sky.at(event.time), frozen: frozen) }
    }
  }
  print("Verified both solstices, water motion, ice coverage, all moon phases and weather types")
}
