import SwiftUI

struct CityRow: View {
  let card: CityCard
  let store: WeatherStore
  let visible: Bool
  @Environment(\.scenePhase) private var phase
  @Environment(\.openURL) private var openURL
  @State private var date = Date.now
  @State private var onScreen = false

  private var running: Bool { visible && onScreen && phase == .active }

  var body: some View {
    Button(action: choose) {
      CityLabel(
        card: card, date: date, running: running, scene: card.place == .debug ? store.scene : nil)
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("card." + card.id)
    .onAppear { onScreen = true }
    .onDisappear { onScreen = false }
    .task(id: [running, store.connected]) {
      guard running, card.place != .debug else { return }
      var scheduled = false
      while !Task.isCancelled {
        date = .now
        await card.refresh(using: store, scheduled: scheduled)
        scheduled = true
        date = .now
        let now = date.timeIntervalSince1970
        let next = card.forecast.map { $0.nextRefresh(modelDue: $0.fetched + 900, at: now) }
        let minimum = card.forecast?.metarSchedule?.quickRetryAt == nil ? 15.0 : 1.0
        let interval = card.failed ? 120 : card.needsAccess ? 900 : max(minimum, (next ?? now) - now)
        do { try await Task.sleep(for: .seconds(interval)) } catch { return }
      }
    }
    .task(id: running) {
      guard running, card.place != .debug else { return }
      while !Task.isCancelled {
        let delay = 60 - Date.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        date = .now
      }
    }
  }

  private func choose() {
    if card.place == nil && !store.canLocate {
      if store.mayAskForLocation {
        Task {
          if (try? await store.currentPlace()) != nil, store.panel == .places {
            store.select(nil)
          }
        }
      } else if let settings = URL(string: UIApplication.openSettingsURLString) {
        openURL(settings)
      }
    } else {
      store.select(card.place, preview: card.forecast)
    }
  }
}

private struct CityLabel: View {
  let card: CityCard
  let date: Date
  let running: Bool
  let scene: DebugScene?
  @Environment(\.locale) private var locale
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.dynamicTypeSize) private var typeSize
  @ScaledMetric(relativeTo: .title2) private var nameSize = 21.6
  @ScaledMetric(relativeTo: .subheadline) private var detailSize = 15.5
  @ScaledMetric(relativeTo: .largeTitle) private var temperatureWidth = 84
  @ScaledMetric(relativeTo: .body) private var height = 110

  private func degrees(_ value: Double) -> String {
    let n = DisplayPreferences.temperature(value, locale: locale).value
    return n.formatted(.number.precision(.fractionLength(0)).locale(locale)) + "°"
  }

  var body: some View {
    let day = scene?.makeDay() ?? card.forecast.flatMap { Day($0, at: date.timeIntervalSince1970) }
    let pos = scene?.hour ?? 0
    let now = (day?.samples.first?.time ?? date.timeIntervalSince1970) + pos * 3600
    let frame = day?.frame(at: pos)
    let sample = day?.samples[Int(pos.rounded())]
    let light = if let frame, let sample { Palette(frame, sample.kind).light } else { Color.paper }
    let current = String(localized: "Current location")
    let name = card.place?.name ?? day?.data.place.name ?? current
    let row =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    VStack(alignment: .leading, spacing: 3) {
      row {
        VStack(alignment: .leading, spacing: 2) {
          Text(name).font(.system(size: nameSize, weight: .semibold))
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
          if let data = day?.data {
            Text(card.place == nil ? current : data.clock(now, locale: locale))
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
        if let sample {
          let reading = DisplayPreferences.temperature(sample.temperature, locale: locale)
          Temperature(
            spoken: DisplayPreferences.spoken(reading, locale: locale),
            value: Int(reading.value), color: light
          ).frame(width: temperatureWidth)
        }
      }
      Spacer(minLength: 2)
      if let day, let frame, let sample {
        row {
          Text(sample.label(frame.moment))
            .contentTransition(.opacity)
            .frame(maxWidth: .infinity, alignment: .leading)
          if scene == nil, let range = day.data.temperatureRange(at: now) {
            HStack(spacing: 8) {
              Text(String(localized: "H:") + degrees(range.upperBound))
              Text(String(localized: "L:") + degrees(range.lowerBound))
            }.fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
          }
        }
        if card.failed {
          Text(
            String(localized: "Saved") + " · "
              + day.data.clock(day.data.updated, day: true, locale: locale)
          )
          .font(.caption)
        }
      } else if card.needsAccess {
        HStack(spacing: 7) {
          Image(systemName: "location.fill").accessibilityHidden(true)
          Text(String(localized: "Enable location access"))
        }
      } else {
        Text(
          card.failed
            ? String(localized: "Forecast unavailable") : String(localized: "Loading forecast…"))
      }
    }
    .font(.system(size: detailSize))
    .foregroundStyle(light)
    .animation(
      reduced || !running || scene != nil ? nil : .easeInOut(duration: WeatherTransition.duration),
      value: sample)
    .shadow(color: .ink.opacity(0.75), radius: 2, y: 1)
    .padding(.horizontal, 16).padding(.vertical, 12)
    .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
    .background {
      CardScene(frame: frame, running: running, framing: .sky)
      LinearGradient(
        colors: [.black.opacity(0.24), .clear, .black.opacity(0.36)],
        startPoint: .top, endPoint: .bottom)
      LinearGradient(
        colors: [.black.opacity(0.22), .clear, .black.opacity(0.24)],
        startPoint: .leading, endPoint: .trailing)
    }
    .clipShape(.rect(cornerRadius: 19))
    .contentShape(.rect(cornerRadius: 19))
    .accessibilityElement(children: .combine)
  }
}

struct CardScene: View {
  enum Framing { case sky, horizon, solarNoon }
  let frame: Frame?
  let running: Bool
  let framing: Framing
  private var skyOnly: Bool { framing == .sky }
  @Environment(\.accessibilityReduceMotion) private var reduced
  private struct Rendered {
    let image: CGImage
    let field: StarField?
    let sky: [Bool]
    let frame: Frame
    let time: Double
  }
  @State private var rendered: Rendered?
  @State private var transition = WeatherTransition()
  @State private var origin = Date.now

  private static let neutral: Frame = {
    var weather = Blend()
    weather.add(.cloud, weight: 1)
    return Frame(moment: Moment(scene: 9, night: false), phase: 0, weather: weather, frozen: false)
  }()

  private struct RenderKey: Equatable {
    let frame: Frame?, skyOnly: Bool, running: Bool, moving: Bool
  }

  var body: some View {
    let moving = running && !reduced && frame != nil
    ZStack {
      Color(hex: 0x224560)
      if let rendered {
        let image = rendered.image
        GeometryReader { area in
          let height = area.size.width * CGFloat(image.height) / CGFloat(image.width)
          let overflow = max(0, height - area.size.height)
          // A panoramic card can only show a strip of the scene. Keep the lake
          // in view at the horizon, or follow the sun up to its midday peak.
          let focus = framing == .solarNoon ? 0.12 : skyOnly ? 0.5 : 0.59
          Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFill()
            .overlay {
              if let field = rendered.field, field.hasLights {
                TimelineView(.animation(minimumInterval: 1 / 12, paused: !moving)) { tick in
                  Canvas { context, size in
                    let time = moving ? tick.date.timeIntervalSince(origin) : 0
                    field.paint(&context, time: time, sky: rendered.sky, cell: size.width / 276)
                  }
                }
              }
            }
            .frame(width: area.size.width, height: area.size.height)
            .offset(y: overflow * (0.5 - focus))
            .saturation(frame == nil ? 0.25 : 1)
        }
      }
      if let rendered, rendered.frame.weather.drops + rendered.frame.weather.flakes > 0 {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !moving)) { tick in
          particles(rendered, time: moving ? tick.date.timeIntervalSince(origin) : 0)
        }
      }
    }
    .accessibilityHidden(true)
    .task(
      id: RenderKey(frame: frame, skyOnly: skyOnly, running: running, moving: moving)
    ) {
      guard running else { return }
      let target = frame ?? Self.neutral
      transition.update(target, at: Date.now.timeIntervalSince(origin), animated: moving && skyOnly)
      var field: StarField?
      repeat {
        let time = moving ? Date.now.timeIntervalSince(origin) : 0
        let blending = transition.moving(at: time)
        var sky = transition.displayed(at: time) ?? target
        let wind = max(-6, min(6, sky.wind))
        // A wind correction changes the velocity of the clouds, not their position.
        if moving, let rendered {
          sky.drift = rendered.frame.drift + max(0, time - rendered.time) * wind
        }
        let result = await Self.render(sky, time: time, skyOnly: skyOnly, field: field)
        guard !Task.isCancelled else { return }
        field = blending ? nil : result.field
        rendered = result
        // Cloud movement is much slower than precipitation. Keep the two clocks separate.
        let drifting = abs(wind) > 0.1 && (!sky.moment.night || sky.weather.clear < 1)
        guard moving && (blending || drifting) else { return }
        let interval = blending ? 1.0 / 12 : max(skyOnly ? 0.25 : 0.75, 1 / abs(wind))
        do { try await Task.sleep(for: .seconds(interval)) } catch { return }
      } while !Task.isCancelled
    }
  }

  @concurrent private static func render(
    _ sky: Frame, time: Double, skyOnly: Bool, field: StarField?
  ) async -> Rendered {
    let landscape = Landscape.card
    let stars = field ?? landscape.starField(for: sky, skyOnly: skyOnly)
    let pixels = landscape.render(sky, skyOnly: skyOnly, stars: stars)
    return Rendered(image: pixels.image, field: stars, sky: pixels.sky, frame: sky, time: time)
  }

  private func particles(_ rendered: Rendered, time: Double) -> some View {
    Canvas { context, size in
      let scale = size.width / 276
      guard scale > 0 else { return }
      context.scaleBy(x: scale, y: scale)
      let height = size.height / scale
      let sky = rendered.frame
      let drift = sky.drift + max(0, time - rendered.time) * max(-6, min(6, sky.wind))
      for snow in [false, true] {
        let wet = snow ? sky.weather.flakes : sky.weather.drops
        guard wet > 0 else { continue }
        var path = Path()
        for i in 0..<Int(80 * wet) {
          let a = hashCell(i, 13)
          let b = hashCell(i, 27)
          let c = hashCell(i, 46)
          let y = wrap(b * height + time * (0.6 + c) * (snow ? 18 : 110), height)
          let x = wrap(a * 276 + drift * 2 + (snow ? sin(time + c * 12) * 4 : 0), 276)
          path.addRect(CGRect(x: floor(x), y: floor(y), width: snow ? 2 : 1, height: snow ? 2 : 5))
        }
        context.fill(path, with: .color(.white.opacity(snow ? 0.8 : 0.53)))
      }
    }
  }
}
