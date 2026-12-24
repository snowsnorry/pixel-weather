import SwiftUI

@main struct PixelWeatherApp: App {
  var body: some Scene { WindowGroup { WeatherHome() } }
}

private struct WeatherHome: View {
  @State private var store = WeatherStore()
  @Environment(\.scenePhase) private var phase
  var body: some View {
    Group {
      if let day = store.day {
        Dashboard(store: store, day: day).id(day.data.place.id)
      } else {
        ZStack {
          Color(hex: 0xffd5aa).ignoresSafeArea()
          VStack(spacing: 18) {
            Image("Emblem").resizable().interpolation(.none).scaledToFill().frame(
              width: 110, height: 110
            ).clipShape(.rect(cornerRadius: 25))
              .shadow(color: .ink.opacity(0.18), radius: 12, y: 6)
            Text(
              store.loading
                ? String(localized: "Loading forecast…") : store.notice ?? "Pixel Weather"
            ).font(
              .title3.bold())
            if store.loading {
              ProgressView().tint(.ink)
            } else {
              Button(String(localized: "Retry"), systemImage: "arrow.clockwise") { store.refresh() }
                .frame(
                  minHeight: 44)
            }
            Button(String(localized: "Choose a city"), systemImage: "magnifyingglass") {
              store.panel = .places
            }
            .padding(.horizontal, 22).frame(height: 50).foregroundStyle(Color.paper).background(
              Color.ink, in: Capsule())
          }.padding(.horizontal).multilineTextAlignment(.center).foregroundStyle(Color.ink)
            .buttonStyle(.plain)
        }
      }
    }
    .sheet(
      isPresented: Binding(get: { store.panel == .places }, set: { if !$0 { store.panel = nil } })
    ) { Places(store: store) }
    .onChange(of: phase, initial: true) { store.setActive(phase == .active) }
    .task {
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(15)) } catch { return }
        store.tick()
      }
    }
  }
}

private struct Dashboard: View {
  let store: WeatherStore, day: Day
  @Environment(\.locale) private var locale
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  @State private var cursor = 0.0
  @State private var playing = false
  @State private var event: SkyEvent?
  @State private var previous: Day?
  @State private var glide: Task<Void, Never>?
  private var pos: Double { max(0, min(day.last, cursor)) }
  private var selected: Int { Int(pos.rounded()) }
  var body: some View {
    let frame = day.frame(at: pos)
    let sample = day.samples[selected]
    let palette = Palette(frame, sample.kind)
    let reading = DisplayPreferences.temperature(sample.temperature, locale: locale)
    let spoken = DisplayPreferences.spoken(reading, locale: locale)
    GeometryReader { geo in
      let landscape = geo.size.width > geo.size.height
      let w = max(
        1,
        landscape
          ? min(geo.size.height - 20, geo.size.width * 0.52)
          : min(geo.size.width * 0.94, geo.size.height - 170))
      let layout =
        landscape ? AnyLayout(HStackLayout(spacing: 22)) : AnyLayout(VStackLayout(spacing: 22))
      ZStack {
        palette.back.ignoresSafeArea().animation(
          reduced ? nil : .easeInOut(duration: 0.45), value: palette.back)
        Image(decorative: Self.grain, scale: 1).resizable(resizingMode: .tile).opacity(0.095)
          .blendMode(.multiply).ignoresSafeArea()
        layout {
          ZStack(alignment: .top) {
            palette.base
            WeatherScene(frame: frame, base: palette.base).frame(width: w, height: w * 544 / 688)
            HStack(alignment: .top, spacing: 4) {
              Button {
                open(.places)
              } label: {
                VStack(alignment: .leading, spacing: w * 0.005) {
                  HStack(spacing: 4) {
                    Text(day.data.place.name).font(.system(size: w * 0.0495))
                    Image(systemName: "chevron.down").font(.system(size: w * 0.027, weight: .bold))
                  }
                  Text(sample.label(frame.moment)).font(.system(size: w * 0.0355))
                }.lineLimit(1).minimumScaleFactor(0.65).frame(
                  maxWidth: .infinity, minHeight: 44, alignment: .topLeading
                ).contentShape(Rectangle())
              }.accessibilityIdentifier("city").buttonStyle(.plain).shadow(
                color: .ink.opacity(0.75), radius: 2, y: 1)
              Temperature(spoken: spoken, value: Int(reading.value), color: palette.light).frame(
                width: w * 0.4669)
            }
            .foregroundStyle(palette.light).padding(.top, w * 0.05).padding(.leading, w * 0.07)
            .padding(.trailing, w * 0.054)
            VStack(spacing: 0) {
              Spacer()
              HourScale(
                day: day, frame: frame, palette: palette, pos: pos, event: event,
                stale: store.cached, spoken: spoken, seek: seek
              ).frame(height: w * 0.24)
            }
          }
          .frame(width: w, height: w * 0.994).clipShape(.rect(cornerRadius: w * 0.067))
          .shadow(color: Color(hex: 0x57220c).opacity(0.24), radius: w * 0.04, y: w * 0.025)
          controls(sample, palette).frame(
            width: landscape ? min(330, geo.size.width - w - 30) : w * 0.985)
        }
      }
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .onChange(of: day.samples.first?.time, initial: true) {
      if cursor > 0, let previous {
        let i = min(Int(cursor.rounded()), previous.samples.count - 1)
        seek(day.position(event?.time ?? previous.samples[max(0, i)].time))
      }
      previous = day
    }
    .onChange(of: phase) { if phase != .active { stop() } }
    .onDisappear { stop() }
    .sheet(
      isPresented: Binding(get: { store.panel == .events }, set: { if !$0 { store.panel = nil } })
    ) {
      Events(day: day) { picked in
        open(nil)
        jump(picked)
      }
    }
    .task(id: playing) {
      guard playing else { return }
      var last = Date.now
      var rewind = 0.0
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(reduced ? 1250 : 33)) } catch { return }
        guard playing else { return }
        let dt = min(0.064, Date.now.timeIntervalSince(last))
        last = .now
        if reduced {
          cursor = pos >= day.last ? 0 : pos + 1
        } else if pos >= day.last || rewind > 0 {
          rewind += dt
          cursor = day.last * (1 - ease(0, 1.9, rewind))
          if rewind >= 1.9 { rewind = 0 }
        } else {
          cursor = min(day.last, pos + dt / 1.25)
        }
      }
    }
  }
  static let grain: CGImage = {
    let bytes = (0..<16384).map { UInt8(hashCell($0, 8) * 255) }
    return CGImage(
      width: 128, height: 128, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 128,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
      provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false,
      intent: .defaultIntent)!
  }()
  private func stop() {
    playing = false
    glide?.cancel()
  }
  private func open(_ panel: Panel?) {
    stop()
    store.panel = panel
  }
  private func seek(_ value: Double) {
    stop()
    event = nil
    cursor = max(0, min(day.last, value))
  }
  private func jump(_ picked: SkyEvent) {
    let start = pos
    let target = day.position(picked.time)
    seek(start)
    if reduced {
      cursor = target
      event = picked
      return
    }
    glide = Task { @MainActor in
      let began = Date.now
      while !Task.isCancelled {
        let p = Date.now.timeIntervalSince(began) / 0.55
        cursor = mix(start, target, ease(0, 1, p))
        if p >= 1 {
          event = picked
          return
        }
        do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
      }
    }
  }
  private func eventTime(_ kind: SkyEvent.EventKind) -> String {
    guard let item = day.sky.events.first(where: { $0.kind == kind }) else { return "—" }
    return day.data.clock(item.time)
  }
  private func forecastSummary(_ sample: Sample, spacing: CGFloat) -> some View {
    HStack(spacing: spacing) {
      Image(systemName: "sunrise")
      Text(eventTime(.rise))
      Spacer(minLength: 2)
      Image(systemName: "sunset")
      Text(eventTime(.set))
      Spacer(minLength: 2)
      Text(sample.windLabel(locale: locale))
    }
  }
  private func controls(_ sample: Sample, _ p: Palette) -> some View {
    VStack(spacing: 12) {
      HStack(spacing: 9) {
        Button {
          glide?.cancel()
          event = nil
          playing.toggle()
        } label: {
          Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 20)).frame(
            width: 50, height: 50
          ).background(Color.ink, in: Circle()).foregroundStyle(Color.paper)
        }.accessibilityIdentifier("playback").accessibilityLabel(
          playing ? String(localized: "Pause") : String(localized: "Play forecast")
        ).disabled(day.last == 0)
        Button {
          open(.events)
        } label: {
          HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
              forecastSummary(sample, spacing: 5).font(.system(size: 15, weight: .medium))
              forecastSummary(sample, spacing: 3).font(.system(size: 13, weight: .medium))
              VStack(spacing: 2) {
                HStack(spacing: 5) {
                  Image(systemName: "sunrise")
                  Text(eventTime(.rise))
                  Image(systemName: "sunset")
                  Text(eventTime(.set))
                }
                Text(sample.windLabel(locale: locale))
              }.font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity)
            }
            Image(systemName: "chevron.forward").font(.caption.bold())
          }.lineLimit(1).minimumScaleFactor(0.8).monospacedDigit()
            .padding(.horizontal, 14).frame(height: 50).foregroundStyle(Color.ink).background(
              Color.paper.opacity(0.84), in: Capsule())
        }.accessibilityIdentifier("events").accessibilityHint(
          String(localized: "Sun, Moon and wind"))
      }.shadow(color: Color(hex: 0x57220c).opacity(0.14), radius: 5, y: 3)
      HStack(spacing: 8) {
        Button {
          open(.places)
        } label: {
          HStack(spacing: 5) {
            Image(systemName: day.data.place.automatic ? "location.fill" : "mappin.and.ellipse")
            Text(status).lineLimit(2).minimumScaleFactor(0.7)
          }.frame(minHeight: 44)
        }.accessibilityIdentifier("source")
        Spacer(minLength: 0)
        Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).frame(
          minHeight: 44)
        Button {
          store.refresh()
        } label: {
          Group {
            if store.loading {
              ProgressView().tint(p.ink)
            } else {
              Image(systemName: "arrow.clockwise")
            }
          }.frame(width: 44, height: 44).contentShape(Rectangle())
        }.disabled(store.loading).accessibilityLabel(String(localized: "Refresh"))
      }.padding(.leading, 8).foregroundStyle(p.ink).font(.system(size: 14, weight: .medium))
    }.buttonStyle(.plain)
  }
  private var status: String {
    let label =
      store.cached
      ? String(localized: "Saved")
      : store.notice
        ?? (day.data.place.automatic ? String(localized: "Location") : String(localized: "Updated"))
    return label + " · " + day.data.clock(day.data.updated, day: store.cached)
  }
}

private struct HourScale: View {
  let day: Day, frame: Frame, palette: Palette, pos: Double, event: SkyEvent?, stale: Bool,
    spoken: String,
    seek: (Double) -> Void
  private var selected: Int { Int(pos.rounded()) }
  private var label: String {
    if let event { return day.data.clock(event.time) }
    return selected == 0 && !stale
      ? String(localized: "Now") : day.data.clock(day.samples[selected].time)
  }
  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let x = w * (0.0809 + 0.8382 * pos / 23)
      let sample = day.samples[selected]
      ZStack(alignment: .topLeading) {
        Canvas { ctx, size in
          // Normalize before rounding so the chart is independent of the display unit.
          let values = day.samples.map(\.temperature)
          let low = values.min() ?? 0
          let range = max(1, (values.max() ?? 0) - low)
          for (i, s) in day.samples.enumerated() {
            let x = w * (0.0809 + 0.8382 * Double(i) / 23)
            let v = (s.temperature - low) / range
            let height = w * 0.104 * (i == selected ? (s.wet ? 0.16 : 0.07) : 0.17 + 0.83 * v)
            let width = w * 0.0218
            let y = w * 0.1602 - height
            let rect = CGRect(x: x - width / 2, y: y, width: width, height: height)
            ctx.fill(Path(rect), with: .color(i <= selected ? palette.accent : palette.bar))
            if s.wet {
              let side = width / 6
              var path = Path()
              for row in 1..<max(1, Int(height / side)) {
                for col in stride(from: row % 2, to: 6, by: 2) {
                  path.addRect(
                    CGRect(
                      x: rect.minX + Double(col) * side, y: y + Double(row) * side, width: side,
                      height: side))
                }
              }
              ctx.fill(path, with: .color(palette.base), style: FillStyle(antialiased: false))
            }
            if i % 6 == 0 {
              let text = day.data.clock(s.time)
              ctx.draw(
                Text(verbatim: text).font(.system(size: w * (text.count > 6 ? 0.028 : 0.032)))
                  .monospacedDigit()
                  .foregroundStyle(palette.accent), at: CGPoint(x: x + w * 0.024, y: w * 0.196))
            }
          }
        }
        WeatherMark(
          kind: sample.kind, night: frame.moment.night, phase: day.sky.phase, color: palette.light
        )
        .frame(width: w * 0.07, height: w * 0.07).shadow(color: .ink, radius: 1, y: 1).position(
          x: x, y: w * 0.101)
        Text(label).font(.system(size: w * 0.035, weight: .medium)).monospacedDigit()
          .foregroundStyle(palette.light)
          .shadow(color: .ink, radius: 2, y: 1).lineLimit(1).minimumScaleFactor(0.65).frame(
            width: w * 0.244
          ).position(
            x: min(w * 0.875, max(w * 0.125, x)), y: w * 0.028)
      }.environment(\.layoutDirection, .leftToRight).contentShape(Rectangle()).gesture(
        DragGesture(minimumDistance: 0).onChanged {
          seek(($0.location.x / w - 0.0809) * 23 / 0.8382)
        }
      )
      .accessibilityElement(children: .ignore).accessibilityIdentifier("scale").accessibilityLabel(
        String(localized: "Forecast time")
      ).accessibilityValue("\(label), \(sample.label(frame.moment)), \(spoken)")
      .accessibilityAdjustableAction { seek(Double(selected) + ($0 == .increment ? 1 : -1)) }
    }
  }
}
