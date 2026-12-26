import ImageIO
import SwiftUI

@main
struct WidgetDesigns {
  @MainActor static func main() {
    checkMotion()
    checkPortrait()
    checkSettledLandscape(.extraLargePortrait, transitions: [(0, 6), (6, 4), (4, 0)])
    checkSettledLandscape(.large, transitions: [(0, 5), (5, 4), (4, 0)])
    checkSettledLandscape(.medium, transitions: [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)])
    render(
      "Report/Widgets.png", side: 158, locale: "en_GB",
      first: .day, second: .night, medium: .winter, large: .sunset)
    render(
      "build/WidgetsCompact.png", side: 141, locale: "en_US",
      first: .rain, second: .sunset, medium: .night, large: .day)
    render(
      "build/WidgetsWide.png", side: 170, locale: "en_GB",
      first: .winter, second: .day, medium: .rain, large: .night)
    let comparison = HStack(spacing: 24) {
      WidgetPreview(example: .sunset, size: .large)
      WidgetPreview(example: .sunset, size: .large, selectedIndex: 3)
    }
    .padding(32)
    .background(Color(hex: 0xe7ebef))
    .environment(\.locale, Locale(identifier: "en_GB"))
    save(comparison, to: "build/WidgetSelection.png")
    let rows = VStack(spacing: 18) {
      ForEach(0...4, id: \.self) { index in
        WidgetPreview(example: .sunset, size: .medium, selectedIndex: index)
      }
    }
    .padding(24)
    .background(Color(hex: 0xe7ebef))
    .environment(\.locale, Locale(identifier: "en_GB"))
    save(rows, to: "build/MediumSelection.png")
  }

  @MainActor static func checkPortrait() {
    let portrait = WeatherWidget.Size.extraLargePortrait
    let large = WeatherWidget.Size.large
    let medium = WeatherWidget.Size.medium
    precondition(portrait.hourCount == 6)
    precondition(medium.selectionKey(location: "current") == "mediumWidgetHour.current")
    precondition(large.selectionKey(location: "current") == "largeWidgetHour.current")
    let keys = [medium, large, portrait].flatMap { size in
      ["current", "lisbon"].map { size.selectionKey(location: $0) }
    }
    precondition(Set(keys).count == 6)

    // Both sizes must render the same controls, including the selected hour.
    func footer(_ size: WeatherWidget.Size, selected: Int) -> Data {
      let preview = WidgetPreview(example: .sunset, size: size, selectedIndex: selected)
        .environment(\.locale, Locale(identifier: "en_GB"))
      let renderer = ImageRenderer(content: preview)
      renderer.scale = 2
      let image = renderer.cgImage!
      let bytes = image.dataProvider!.data! as Data
      return bytes.suffix(110 * 2 * image.bytesPerRow)
    }
    for index in [0, 3] {
      let reference = footer(large, selected: index)
      let actual = footer(portrait, selected: index)
      precondition(reference.count == actual.count)
      // Rasterizing glyphs at a different vertical origin can round a channel by one.
      precondition(zip(reference, actual).allSatisfy { abs(Int($0) - Int($1)) <= 1 })
    }

    let comparison = HStack(spacing: 24) {
      WidgetPreview(example: .sunset, size: portrait)
      WidgetPreview(example: .sunset, size: portrait, selectedIndex: 3)
    }
    .shadow(color: .ink.opacity(0.17), radius: 7, y: 4)
    .padding(32)
    .background(Color(hex: 0xe7ebef))
    .environment(\.locale, Locale(identifier: "en_GB"))
    save(comparison, to: "Report/PortraitWidget.png")
  }

  @MainActor static func checkSettledLandscape(
    _ family: WeatherWidget.Size, transitions: [(Int, Int)]
  ) {
    let day = pragueEvening()
    let medium = family == .medium
    let portrait = family == .extraLargePortrait
    let size = CGSize(width: 338, height: medium ? 158 : (portrait ? 550 : 353))
    let visibleHeight = medium ? size.height : size.height - 110
    let canvas = CGSize(width: medium ? 158 : 338, height: visibleHeight + (medium ? 12 : 22))
    let header: CGFloat = portrait ? 19 + 338 * 0.44 * 166 / 322 : (medium ? 49 : 30)
    func snapshot(_ view: some View) -> Data {
      let renderer = ImageRenderer(
        content: view.frame(width: size.width, height: size.height, alignment: .topLeading))
      renderer.scale = 3
      let image = renderer.cgImage!
      // Exclude the header, footer and the medium widget's hourly rows.
      let bytes = image.dataProvider!.data! as Data
      var result = Data()
      let end = medium ? 470 : Int(visibleHeight - 53) * 3
      for y in (medium ? 180 : 300)..<end {
        let start = y * image.bytesPerRow
        result.append(bytes[start..<(start + Int(canvas.width) * 3 * image.bitsPerPixel / 8)])
      }
      return result
    }

    // Replay the full sequence independently, including its last tick. The
    // settled widget must show that exact pose even on a return to "now".
    for (from, to) in transitions {
      let sequence = WidgetMotion(day: day, from: from, to: to, size: size, family: family)!
      precondition(sequence.images.count == 24)
      precondition(sequence.images[0].height == Int(ceil(canvas.height * 276 / canvas.width)))
      checkTransitionFrames(sequence)
      var state = SceneMotion()
      for i in 0..<WidgetMotion.count {
        let time = Double(i) * WidgetMotion.step
        let position = mix(Double(from), Double(to), ease(0, WidgetMotion.travel, time))
        state.advance(to: time, wind: day.frame(at: position).wind)
      }
      let frame = day.frame(at: Double(to))
      let expected = WeatherScene(
        frame: frame, base: Palette(frame, day.samples[to].kind).base,
        headerHeight: header, still: true, stillMotion: state
      )
      .frame(width: canvas.width, height: canvas.height)
      .frame(height: visibleHeight, alignment: .top)
      .clipped()
      let widget = WeatherWidget(day: day, size: family, selectedIndex: to, motion: sequence)
      let resting = snapshot(widget)
      precondition(resting == snapshot(expected))
      let initial = snapshot(WeatherWidget(day: day, size: family, selectedIndex: to))
      precondition(resting != initial)
    }
  }

  static func checkTransitionFrames(_ sequence: WidgetMotion) {
    // A black flash in a penultimate frame is invisible to the final snapshot.
    // Check every frame, including the alpha channel of the moving details.
    for (i, image) in sequence.images.enumerated() {
      let data = image.dataProvider!.data! as Data
      var painted = 0
      var visible = 0
      data.withUnsafeBytes { bytes in
        for pixel in bytes.bindMemory(to: UInt32.self) where pixel != 0 {
          painted += 1
          if pixel & 0x00ffffff != 0 { visible += 1 }
        }
      }
      let total = image.width * image.height
      if i < WidgetMotion.firstOverlay {
        precondition(visible > total / 2)
      } else {
        precondition(painted < total / 2)
        precondition(visible > 0)
      }
    }
  }

  @MainActor static func checkMotion() {
    let size = CGSize(width: 350, height: 365)
    func changes(_ motion: WidgetMotion, in area: CGRect) -> Bool {
      // Check the second half, after the selected hour's lighting has settled.
      func pixels(_ image: CGImage) -> Data {
        let crop = image.cropping(to: area)!
        return crop.dataProvider!.data! as Data
      }
      let first = pixels(motion.images[WidgetMotion.count / 2])
      return motion.images.suffix(4).allSatisfy { pixels($0) != first }
    }

    precondition(WidgetMotion.duration == 2)
    let night = WidgetMotion(day: WidgetExample.night.forecast, from: 1, to: 0, size: size)!
    checkTransitionFrames(night)
    precondition(night.images.count == WidgetMotion.count)
    precondition(changes(night, in: CGRect(x: 192, y: 74, width: 40, height: 35))) // Chimney
    let day = WidgetMotion(day: WidgetExample.day.forecast, from: 0, to: 1, size: size)!
    checkTransitionFrames(day)
    precondition(changes(day, in: CGRect(x: 60, y: 150, width: 100, height: 34))) // Lake
    for example in [WidgetExample.rain, .winter] {
      let weather = WidgetMotion(day: example.forecast, from: 0, to: 1, size: size)!
      checkTransitionFrames(weather)
      precondition(changes(weather, in: CGRect(x: 20, y: 20, width: 100, height: 60)))
    }
  }

  @MainActor static func render(
    _ path: String, side: CGFloat, locale: String,
    first: WidgetExample, second: WidgetExample, medium: WidgetExample, large: WidgetExample
  ) {
    let board = HStack(spacing: 24) {
      VStack(spacing: 38) {
        HStack(spacing: 22) {
          WidgetPreview(example: first, size: .small, side: side)
          WidgetPreview(example: second, size: .small, side: side)
        }
        WidgetPreview(example: medium, size: .medium, side: side)
      }
      WidgetPreview(example: large, size: .large, side: side)
    }
    .shadow(color: .ink.opacity(0.17), radius: 7, y: 4)
    .padding(32)
    .background(Color(hex: 0xe7ebef))
    .environment(\.locale, Locale(identifier: locale))
    save(board, to: path)
  }

  @MainActor static func save(_ view: some View, to path: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let url = URL(fileURLWithPath: path)
    let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(out, renderer.cgImage!, nil)
    precondition(CGImageDestinationFinalize(out))
  }
}

func pragueEvening() -> Day {
  let start = ISO8601DateFormatter().date(from: "2026-12-25T12:00:00Z")!.timeIntervalSince1970
  let hours = (0..<24).map { hour -> Sample in
    let rainy = hour == 4
    let time = start + Double(hour) * 3600
    return Sample(
      time: time, temperature: hour < 5 ? 9.0 : 8.0,
      code: rainy ? 61 : 3, speed: rainy ? 4.5 : 0.5, direction: rainy ? 270 : 90,
      precipitation: rainy ? 0.5 : 0.0, cloud: 100, interval: 3600)
  }
  let forecast = Forecast(
    place: Place(name: "Prague 8", latitude: 50.11, longitude: 14.46),
    timezone: "Europe/Prague", updated: start, fetched: start,
    current: hours[0], hours: hours)
  return Day(forecast, at: start)!
}
