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
        // A more precise GPS fix in the same city must not replace the live scene.
        Dashboard(store: store, day: day).id(day.data.place.automatic ? "current" : day.data.place.id)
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
              Button(String(localized: "Retry"), systemImage: "arrow.clockwise") { store.refresh(forceMETAR: true) }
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
    .onOpenURL { url in
      guard let location = WidgetLocation(url: url) else { return }
      store.select(location.city)
    }
    .onChange(of: phase, initial: true) { store.setActive(phase == .active) }
    .task(id: store.day?.data.metarSchedule?.quickRetryAt) {
      guard let retry = store.day?.data.metarSchedule?.quickRetryAt else { return }
      let delay = max(0, retry - Date.now.timeIntervalSince1970)
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      store.tick()
    }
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
  @State private var editingScene = false
  private var debug: Bool { day.data.place == .debug }
  @State private var lake = LakeSession()
  @State private var life = LakeControls()
  @GestureState private var dragging = false
  @State private var editingTime = false
  private var seeking: Bool { dragging || editingTime || playing || glide != nil }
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
      let w = landscape ? min(400, max(280, geo.size.width * 0.48)) : geo.size.width
      let header =
        HStack(alignment: .top, spacing: 4) {
          Button {
            open(.places)
          } label: {
            VStack(alignment: .leading, spacing: w * 0.005) {
              HStack(spacing: 4) {
                Text(day.data.place.name).font(.system(size: w * 0.053))
                Image(systemName: "chevron.down").font(.system(size: w * 0.027, weight: .bold))
              }
              Text(sample.label(frame.moment)).font(.system(size: w * 0.038))
                .contentTransition(.opacity)
            }.lineLimit(1).minimumScaleFactor(0.65).frame(
              maxWidth: .infinity, minHeight: 44, alignment: .topLeading
            ).contentShape(Rectangle())
          }.accessibilityIdentifier("city").buttonStyle(.plain).shadow(
            color: .ink.opacity(0.75), radius: 2, y: 1)
          Temperature(spoken: spoken, value: Int(reading.value), color: palette.light).frame(
            width: w * 0.44)
        }
        .foregroundStyle(palette.light).padding(.horizontal, w * 0.054).padding(.top, 12)
      let forecast = VStack(spacing: 0) {
        HourScale(
          day: day, frame: frame, palette: palette, pos: pos, event: event,
          stale: store.cached, spoken: spoken, seek: seek, dragging: $dragging
        ).frame(height: w * 0.24)
        controls(sample, palette, width: w)
          .padding(.horizontal, 16)
          .padding(.bottom, 10)
      }.frame(width: w)
        .accessibilityHidden(editingScene)
        .allowsHitTesting(!editingScene)
        .overlay(alignment: .bottom) {
          if editingScene {
            DebugPanel(
              scene: sceneBinding, life: $life, editingTime: $editingTime,
              close: { showEditor(false) }
            )
            .transition(reduced ? .opacity : .move(edge: .bottom))
          }
        }
        .clipped()
      Group {
        if landscape {
          HStack(spacing: 0) {
            WeatherScene(
              frame: frame, base: palette.base, headerHeight: 0, paused: store.panel != nil,
              lake: lake, seeking: seeking, debug: debug ? life : nil
            )
            .ignoresSafeArea(.container, edges: [.leading, .vertical])
            VStack(spacing: 0) {
              header
              Spacer(minLength: 0)
              forecast
            }.frame(width: w)
          }
        } else {
          VStack(spacing: 0) {
            WeatherScene(
              frame: frame, base: palette.base,
              headerHeight: geo.safeAreaInsets.top + 12 + w * 0.44 * 166 / 322,
              paused: store.panel != nil,
              lake: lake, seeking: seeking, debug: debug ? life : nil
            )
            .ignoresSafeArea(.container, edges: .top)
            .overlay(alignment: .top) { header }
            forecast
          }
        }
      }
      .background(palette.base.ignoresSafeArea())
      .animation(
        reduced || debug || seeking ? nil : .easeInOut(duration: WeatherTransition.duration),
        value: day.samples.first)
      .preferredColorScheme(.dark)
    }
    .onChange(of: day.samples.first?.time, initial: true) {
      if debug {
        cursor = store.scene.hour
        return
      }
      if cursor > 0, let previous {
        let i = min(Int(cursor.rounded()), previous.samples.count - 1)
        seek(day.position(event?.time ?? previous.samples[max(0, i)].time))
      }
      previous = day
    }
    .onChange(of: phase) { if phase != .active { stop() } }
    .onChange(of: seeking) {
      if debug && !seeking && life.action == nil { life.seed = Int.random(in: 1...9999) }
    }
    .onChange(of: cursor) {
      if debug && !playing && glide == nil { saveHour() }
    }
    .onChange(of: playing) { if !playing { saveHour() } }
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
  private var sceneBinding: Binding<DebugScene> {
    Binding {
      var scene = store.scene
      scene.hour = pos
      return scene
    } set: { updated in
      seek(updated.hour)
      store.updateScene(updated)
    }
  }
  private func saveHour() {
    guard debug else { return }
    var scene = store.scene
    scene.hour = pos
    store.updateScene(scene)
  }
  private func showEditor(_ show: Bool) {
    stop()
    saveHour()
    withAnimation(reduced ? nil : .easeInOut(duration: 0.22)) { editingScene = show }
  }
  private func stop() {
    playing = false
    glide?.cancel()
    glide = nil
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
          glide = nil
          saveHour()
          return
        }
        do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
      }
    }
  }
  private func eventTime(_ kind: SkyEvent.EventKind) -> String {
    guard let item = day.daylight.first(where: { $0.kind == kind }) else { return "—" }
    return day.data.clock(item.time, locale: locale)
  }
  private func forecastSummary(_ sample: Sample, spacing: CGFloat) -> some View {
    HStack(spacing: spacing) {
      Image(systemName: "sunrise")
      Text(eventTime(.rise))
      Spacer(minLength: 2)
      Image(systemName: "sunset")
      Text(eventTime(.set))
      Spacer(minLength: 2)
      Text(sample.windLabel(locale: locale)).contentTransition(.opacity)
    }
  }
  private func controls(_ sample: Sample, _ p: Palette, width: CGFloat) -> some View {
    VStack(spacing: 12) {
      if !debug { source(p, metar: day.showsMETAR(at: pos), width: width) }
      HStack(spacing: 9) {
        Button {
          glide?.cancel()
          glide = nil
          event = nil
          playing.toggle()
        } label: {
          Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 20)).frame(
            width: 50, height: 50
          ).background(Color(hex: 0x25445e), in: Circle()).foregroundStyle(p.light)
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
                Text(sample.windLabel(locale: locale)).contentTransition(.opacity)
              }.font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity)
            }
            Image(systemName: "chevron.forward").font(.caption.bold())
          }.lineLimit(1).minimumScaleFactor(0.8).monospacedDigit()
            .padding(.horizontal, 14).frame(height: 50).foregroundStyle(Color.ink).background(
              Color.paper.opacity(0.92), in: Capsule())
        }.accessibilityIdentifier("events").accessibilityHint(
          String(localized: "Sun, Moon and wind"))
      }
      if debug {
        Button {
          showEditor(true)
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "slider.horizontal.3")
            Text(verbatim: "Debug · Scene").fontWeight(.semibold)
            Spacer()
            Text(day.data.clock(day.samples[0].time + pos * 3600, day: true)).monospacedDigit()
            Image(systemName: "chevron.up")
          }
          .font(.subheadline).foregroundStyle(p.light)
          .padding(.horizontal, 14).frame(minHeight: 44)
          .background(p.light.opacity(0.09), in: Capsule())
        }
        .accessibilityIdentifier("scene.open")
        .simultaneousGesture(
          DragGesture().onEnded {
            if $0.translation.height < -20 { showEditor(true) }
          })
      }
    }.buttonStyle(.plain)
  }
  private func source(_ p: Palette, metar: Bool, width: CGFloat) -> some View {
    let compact = metar && width < 350
    let time = day.data.clock(day.data.updated, day: store.cached)
    let status = statusTitle + " · " + time
    return HStack(spacing: metar ? 4 : 8) {
      Button {
        open(.places)
      } label: {
        HStack(spacing: 5) {
          if !metar || width >= 310 {
            Image(systemName: day.data.place.automatic ? "location.fill" : "mappin.and.ellipse")
          }
          ViewThatFits(in: .horizontal) {
            Text(status)
            VStack(alignment: .leading, spacing: 1) {
              Text(statusTitle)
              Text(time)
            }.lineLimit(1).minimumScaleFactor(0.7)
          }
        }.frame(minHeight: 44)
      }.accessibilityLabel(status).accessibilityIdentifier("source")
      Spacer(minLength: 0)
      HStack(spacing: 3) {
        Link(destination: URL(string: "https://open-meteo.com/")!) {
          Text(verbatim: "Open-Meteo").frame(minHeight: 44).contentShape(Rectangle())
        }
        if metar {
          Text(verbatim: "+").accessibilityHidden(true)
          Link(destination: URL(string: "https://aviationweather.gov/data/metar/")!) {
            Text(verbatim: "METAR").frame(minHeight: 44).contentShape(Rectangle())
          }
        }
      }.lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
      Button {
        store.refresh(forceMETAR: true)
      } label: {
        Group {
          if store.loading {
            ProgressView().tint(p.light.opacity(0.88))
          } else {
            Image(systemName: "arrow.clockwise")
          }
        }.frame(width: 44, height: 44).contentShape(Rectangle())
      }.disabled(store.loading).accessibilityLabel(String(localized: "Refresh"))
    }.padding(.leading, compact ? 0 : 8).foregroundStyle(p.light.opacity(0.88)).font(
      .system(size: compact ? 12 : 14, weight: .medium))
  }
  private var statusTitle: String {
    store.cached
      ? String(localized: "Saved")
      : store.notice
        ?? (day.data.place.automatic ? String(localized: "Location") : String(localized: "Updated"))
  }
}

private struct HourScale: View {
  private struct Bar: Hashable {
    let temperature: Double
    let wet: Bool
  }

  let day: Day, frame: Frame, palette: Palette, pos: Double, event: SkyEvent?, stale: Bool,
    spoken: String,
    seek: (Double) -> Void
  let dragging: GestureState<Bool>
  private var selected: Int { Int(pos.rounded()) }
  private var label: String {
    if day.data.place == .debug { return day.data.clock(day.samples[0].time + pos * 3600) }
    if let event { return day.data.clock(event.time) }
    return selected == 0 && !stale
      ? String(localized: "Now") : day.data.clock(day.samples[selected].time)
  }
  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let span = max(23, day.last)
      let x = w * (0.0809 + 0.8382 * pos / span)
      let sample = day.samples[selected]
      ZStack(alignment: .topLeading) {
        Canvas { ctx, size in
          // Normalize before rounding so the chart is independent of the display unit.
          let values = day.samples.map(\.temperature)
          let low = values.min() ?? 0
          let high = values.max() ?? low
          let range = max(1, high - low)
          let flatScene = day.data.place == .debug && high == low
          for (i, s) in day.samples.enumerated() {
            let x = w * (0.0809 + 0.8382 * Double(i) / span)
            let v = flatScene ? 0.5 : (s.temperature - low) / range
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
                  .foregroundStyle(palette.accent),
                at: CGPoint(x: min(x + w * 0.024, w * 0.90), y: w * 0.196))
            }
          }
        }
        .id(day.samples.map { Bar(temperature: $0.temperature, wet: $0.wet) })
        .transition(.opacity)
        WeatherMark(
          kind: sample.kind, night: frame.moment.night, phase: day.sky.phase, color: palette.light
        )
        .id(sample.kind)
        .transition(.opacity)
        .frame(width: w * 0.07, height: w * 0.07).shadow(color: .ink, radius: 1, y: 1).position(
          x: x, y: w * 0.101)
        Text(label).font(.system(size: w * 0.035, weight: .medium)).monospacedDigit()
          .foregroundStyle(palette.light)
          .shadow(color: .ink, radius: 2, y: 1).lineLimit(1).minimumScaleFactor(0.65).frame(
            width: w * 0.244
          ).position(
            x: min(w * 0.875, max(w * 0.125, x)), y: w * 0.028)
      }.environment(\.layoutDirection, .leftToRight).contentShape(Rectangle()).gesture(
        DragGesture(minimumDistance: 0).updating(dragging) { _, state, _ in state = true }.onChanged
        {
          seek(($0.location.x / w - 0.0809) * span / 0.8382)
        }
      )
      .accessibilityElement(children: .ignore).accessibilityIdentifier("scale").accessibilityLabel(
        String(localized: "Forecast time")
      ).accessibilityValue("\(label), \(sample.label(frame.moment)), \(spoken)")
      .accessibilityAdjustableAction { seek(Double(selected) + ($0 == .increment ? 1 : -1)) }
    }
  }
}
