import SwiftUI

#if WIDGET
  import AppIntents
#endif

/// The host supplies the bounds and clips the outer corners.
struct WeatherWidget: View {
  enum Size: String {
    case small, medium, large, extraLargePortrait

    var hasFooter: Bool { self == .large || self == .extraLargePortrait }

    func selectionKey(location: String) -> String {
      "\(rawValue)WidgetHour.\(location)"
    }

    var hourCount: Int {
      switch self {
      case .small: 0
      case .medium: 4
      case .large, .extraLargePortrait: 6
      }
    }
  }
  let day: Day
  let size: Size
  var selectedIndex = 0
  var motion: WidgetMotion?
  var locationStale = false

  var body: some View {
    let index = (0...size.hourCount).contains(selectedIndex) && selectedIndex < day.samples.count
      ? selectedIndex : 0
    let frame = day.frame(at: Double(index))
    let sample = day.samples[index]
    let palette = Palette(frame, sample.kind)
    GeometryReader { geometry in
      let layout = WidgetSceneLayout(size: geometry.size, family: size)
      let scale = layout.scale
      let landscape = WidgetLandscape(
        day: day, sample: sample, frame: frame, palette: palette, layout: layout,
        motion: size == .small ? nil : motion, locationStale: locationStale)
      switch size {
      case .small:
        landscape
      case .medium:
        HStack(spacing: 0) {
          landscape.frame(width: layout.canvasSize.width)
          HourlyOutlook(
            day: day, palette: palette, scale: scale, size: size, selectedTime: sample.time
          )
          .padding(.horizontal, 6 * scale)
          .padding(.vertical, 7 * scale)
        }
      case .large, .extraLargePortrait:
        ZStack(alignment: .bottom) {
          landscape
          VStack(spacing: 10 * scale) {
            HourlyOutlook(
              day: day, palette: palette, scale: scale, size: size, selectedTime: sample.time
            )
            .frame(height: 60 * scale)
            Rectangle().fill(palette.accent.opacity(0.28)).frame(height: 1)
            Daylight(day: day, sample: sample, palette: palette)
              .font(.system(size: 13 * scale, weight: .medium))
          }
          .padding(.horizontal, 18 * scale).padding(.bottom, 15 * scale)
        }
      }
    }
    .background(palette.base)
    .foregroundStyle(palette.light)
    .monospacedDigit()
  }
}

// The motion bitmaps and the resting canvas must share the same crop and pixel grid.
struct WidgetSceneLayout {
  let family: WeatherWidget.Size
  let scale: CGFloat, visibleHeight: CGFloat, headerHeight: CGFloat, canvasSize: CGSize
  let temperatureWidth: CGFloat

  init(size: CGSize, family: WeatherWidget.Size) {
    self.family = family
    scale = size.width / (family == .small ? 158 : 338)
    visibleHeight = family.hasFooter ? size.height - 110 * scale : size.height
    if family == .extraLargePortrait {
      // Reserve the same space for the pixel digits as the portrait app.
      temperatureWidth = size.width * 0.44
      headerHeight = 19 * scale + temperatureWidth * 166 / 322
    } else {
      temperatureWidth = (family == .large ? 113 : 67) * scale
      headerHeight = (family == .large ? 30 : 49) * scale
    }
    canvasSize = CGSize(
      width: family == .medium ? size.height : size.width,
      height: visibleHeight + (family.hasFooter ? 22 : 12) * scale)
  }
}

private struct WidgetLandscape: View {
  let day: Day, sample: Sample, frame: Frame, palette: Palette, layout: WidgetSceneLayout
  private var large: Bool { layout.family.hasFooter }
  private var scale: CGFloat { layout.scale }
  var motion: WidgetMotion?
  var locationStale = false
  @Environment(\.locale) private var locale

  @Environment(\.accessibilityReduceMotion) private var reduced

  private func still(_ state: SceneMotion? = nil) -> WeatherScene {
    WeatherScene(
      frame: frame, base: palette.base, headerHeight: layout.headerHeight,
      still: true, stillMotion: state)
  }

  var body: some View {
    let selected = sample.time != day.samples[0].time
    let reading = DisplayPreferences.temperature(sample.temperature, locale: locale)
    let inset = (large ? 19 : 13) * scale
    GeometryReader { _ in
      let key = selected ? sample.time : 0
      ZStack(alignment: .top) {
        // Crop the foreground, keeping the skyline clear of the header.
        ZStack {
          if layout.family != .small && !reduced {
            if let motion {
              Image(decorative: motion.images[0], scale: 1).resizable().interpolation(.none)
                .id(key)
                .transition(.identity)
            }
            // Keep these scopes stable across entries, including the first tap.
            ForEach(1..<WidgetMotion.count, id: \.self) { i in
              if i == WidgetMotion.firstOverlay {
                ZStack {
                  still().id(key)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                .animation(.linear(duration: 0.05).delay(WidgetMotion.travel), value: key)
              }
              ZStack {
                Group {
                  if let motion {
                    Image(decorative: motion.images[i], scale: 1).resizable().interpolation(.none)
                  } else {
                    Color.clear
                  }
                }
                .id(key)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
              }
              .animation(
                .linear(duration: 0.035).delay(Double(i) * WidgetMotion.step - 0.035), value: key)
            }
          }
          // WidgetKit keeps a native canvas with the last overlay's motion state.
          // The backing canvas under the transparent frames stays at time zero.
          ZStack {
            still(reduced ? nil : motion?.finalMotion).id(key)
              .transition(.asymmetric(insertion: .opacity, removal: .identity))
          }
          .animation(
            motion == nil || reduced
              ? nil : .linear(duration: 0.06).delay(WidgetMotion.duration - 0.08),
            value: key)
        }
        .frame(height: layout.canvasSize.height)
        .frame(height: layout.visibleHeight, alignment: .top)
        .clipped()
        .accessibilityHidden(true)
        .overlay(alignment: .bottom) {
          if large {
            LinearGradient(
              colors: [palette.base.opacity(0), palette.base],
              startPoint: .top, endPoint: .bottom
            )
            .frame(height: 52 * scale)
          }
        }
        LinearGradient(
          colors: [Color.ink.opacity(0.42), Color.ink.opacity(0)],
          startPoint: .top, endPoint: .bottom
        )
        .frame(height: (large ? 96 : 59) * scale)
        HStack(alignment: .top, spacing: 2 * scale) {
          VStack(alignment: .leading, spacing: 1 * scale) {
            HStack(spacing: 7 * scale) {
              Text(day.data.place.name).font(
                .system(size: (large ? 21 : 15) * scale, weight: .semibold))
              if selected && layout.family == .large {
                Text(day.data.clock(sample.time, locale: locale))
                  .font(.system(size: 15 * scale, weight: .semibold))
                  .layoutPriority(1)
              }
            }
            if locationStale {
              Label {
                Text("Last location", tableName: "Widget")
              } icon: {
                Image(systemName: "location.slash")
              }
              .font(.system(size: (large ? 14 : 11) * scale, weight: .semibold))
            } else {
              Text(sample.label(frame.moment)).font(
                .system(size: (large ? 15 : 12) * scale, weight: .medium))
            }
            if selected && layout.family == .extraLargePortrait {
              Text(day.data.clock(sample.time, locale: locale))
                .font(.system(size: 15 * scale, weight: .semibold))
            }
          }
          .lineLimit(1).minimumScaleFactor(0.72)
          .shadow(color: .ink.opacity(0.85), radius: 1, y: 1)
          .frame(maxWidth: .infinity, alignment: .leading)
          Temperature(
            spoken: DisplayPreferences.spoken(reading, locale: locale),
            value: Int(reading.value), color: palette.light
          )
          .frame(width: layout.temperatureWidth)
        }
        .padding(inset)
        .accessibilityElement(children: .combine)
      }
    }
    .clipped()
  }
}

private struct HourlyOutlook: View {
  let day: Day, palette: Palette, scale: CGFloat, size: WeatherWidget.Size, selectedTime: Double
  private var vertical: Bool { size == .medium }
  @Environment(\.locale) private var locale

  var body: some View {
    let hours = day.samples.dropFirst().prefix(size.hourCount)
    let temperatures = hours.map(\.temperature)
    let low = temperatures.min() ?? 0
    let range = max(1, (temperatures.max() ?? 0) - low)
    let layout =
      vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
    layout {
      ForEach(hours) { sample in
        let moment = day.sky.at(sample.time)
        let reading = DisplayPreferences.temperature(sample.temperature, locale: locale)
        let time = day.data.clock(sample.time, locale: locale)
        let date = Date(timeIntervalSince1970: sample.time)
        let wholeHour = day.data.calendar.component(.minute, from: date) == 0
        let compactTime =
          time.count > 5 && wholeHour
          ? date.formatted(Date.FormatStyle(locale: locale, timeZone: day.data.zone).hour())
          : time
        let cell =
          vertical
          ? AnyLayout(HStackLayout(spacing: 8 * scale))
          : AnyLayout(VStackLayout(spacing: 4 * scale))
        let selected = sample.time == selectedTime
        let label = [
          time, sample.label(moment), DisplayPreferences.spoken(reading, locale: locale),
        ]
        .joined(separator: ", ")
        let column = cell {
          Text(compactTime).foregroundStyle(palette.accent)
            .font(.system(size: 12 * scale, weight: .medium))
            .frame(width: vertical ? 40 * scale : nil, alignment: .leading)
          ForecastSymbol(sample: sample, night: moment.solar == nil, phase: day.sky.phase)
            .frame(width: 20 * scale, height: 20 * scale)
          if vertical {
            let count = 2 + Int((5 * (sample.temperature - low) / range).rounded())
            HStack(spacing: 2 * scale) {
              ForEach(0..<7, id: \.self) { i in
                Rectangle().fill(palette.accent.opacity(i < count ? 1 : 0.18))
              }
            }.frame(height: 5 * scale)
          }
          Text(verbatim: "\(Int(reading.value))°")
            .font(.system(size: 15 * scale, weight: .semibold))
            .frame(width: vertical ? 33 * scale : nil, alignment: .trailing)
        }
        .padding(.horizontal, vertical ? 9 * scale : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
          if selected {
            RoundedRectangle(cornerRadius: 9 * scale)
              .fill(palette.accent.opacity(0.18))
              .strokeBorder(palette.accent, lineWidth: 1)
              .padding(.horizontal, vertical ? 0 : 2 * scale)
              .padding(.vertical, (vertical ? 1 : -5) * scale)
          }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        #if WIDGET
          Button(intent: SelectForecastHour(
            time: selected ? 0 : sample.time, previousTime: selectedTime, size: size,
            locationKey: WidgetLocation(city: day.data.place).key)
          ) {
            column
          }
          .buttonStyle(.plain)
          .accessibilityLabel(label)
          .accessibilityAddTraits(selected ? .isSelected : [])
          .accessibilityHint(selected ? String(localized: "Now") : "")
        #else
          column
        #endif
      }
    }
    .lineLimit(1).minimumScaleFactor(0.68)
  }
}

private struct Daylight: View {
  let day: Day, sample: Sample, palette: Palette
  @Environment(\.locale) private var locale

  var body: some View {
    HStack(spacing: 4) {
      ForEach(day.daylight) { event in
        Image(systemName: event.kind == .rise ? "sunrise.fill" : "sunset.fill")
          .foregroundStyle(palette.accent).accessibilityLabel(event.kind.title)
        Text(day.data.clock(event.time, locale: locale))
        Spacer(minLength: 4)
      }
      Image(systemName: "wind").foregroundStyle(palette.accent).accessibilityHidden(true)
      Text(sample.windLabel(locale: locale))
    }.lineLimit(1).minimumScaleFactor(0.7)
  }
}

/// Tiny silhouettes on a 16-pixel grid keep the next hours distinct at a glance.
private struct ForecastSymbol: View {
  let sample: Sample, night: Bool, phase: Int
  var body: some View {
    if night && sample.kind == .clear {
      WeatherMark(kind: .clear, night: true, phase: phase, color: .paper)
    } else {
      Canvas { context, size in
        context.scaleBy(x: size.width / 16, y: size.height / 16)
        func block(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ hex: Int) {
          context.fill(
            Path(CGRect(x: x, y: y, width: width, height: height)),
            with: .color(Color(hex: hex)), style: FillStyle(antialiased: false))
        }
        let sun = 0xffc15b
        let light = 0xffedac
        let cloud = 0xfff5dc
        let shade = 0x9fc8d7
        let water = 0x6acfff
        let breaks = !night && (sample.sky == .partlyCloudy || sample.sky == .mostlyCloudy)
        if sample.kind == .clear || breaks {
          let offset = breaks ? -1 : 0
          let center = 8 + offset
          for i in [-1, 1] {
            block(center - 1, center + i * 7 - 1, 2, 2, sun)
            block(center + i * 7 - 1, center - 1, 2, 2, sun)
            for j in [-1, 1] {
              block(center + i * 5 - 1, center + j * 5 - 1, 2, 2, sun)
            }
          }
          block(center - 4, center - 2, 8, 4, sun)
          block(center - 2, center - 4, 4, 8, sun)
          block(center - 3, center - 3, 6, 6, light)
        }
        guard sample.kind != .clear else { return }
        let y = sample.kind == .cloud ? (breaks && sample.sky == .partlyCloudy ? 6 : 4) : 2
        block(2, y + 4, 12, 5, shade)
        block(1, y + 5, 14, 3, shade)
        block(1, y + 4, 13, 3, cloud)
        block(2, y + 3, 11, 4, cloud)
        block(5, y + 1, 6, 5, cloud)
        block(6, y, 4, 5, cloud)
        switch sample.kind {
        case .rain:
          for x in [3, 7, 11] {
            block(x, 12, 2, 2, water)
            block(x - 1, 14, 2, 1, water)
          }
        case .storm:
          block(7, 8, 4, 3, sun)
          block(6, 11, 4, 2, sun)
          block(7, 13, 2, 2, sun)
          block(6, 15, 2, 1, sun)
        case .snow:
          for x in [3, 8, 13] {
            block(x, 12, 1, 3, cloud)
            block(x - 1, 13, 3, 1, cloud)
          }
        case .fog:
          block(1, 12, 12, 1, shade)
          block(4, 14, 11, 1, shade)
        default: break
        }
      }
    }
  }
}
