import SwiftUI
import WidgetKit

extension WeatherWidget.Size {
  fileprivate init(_ family: WidgetFamily) {
    if #available(iOS 27, *), family == .systemExtraLargePortrait {
      self = .extraLargePortrait
      return
    }
    switch family {
    case .systemMedium: self = .medium
    case .systemLarge: self = .large
    default: self = .small
    }
  }
}

private enum LocationStatus {
  case available, stale, denied
}

private struct WeatherEntry: TimelineEntry {
  let date: Date
  let day: Day?
  let location: WidgetLocation
  var status: LocationStatus = .available
  var selectedIndex = 0
  var motion: WidgetMotion?
}

private struct WeatherProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> WeatherEntry {
    WeatherEntry(date: .now, day: WidgetExample.day.forecast, location: .current)
  }

  func snapshot(for configuration: ForecastLocationIntent, in context: Context) async
    -> WeatherEntry
  {
    if context.isPreview { return placeholder(in: context) }
    let location = configuration.location.value
    if location.city == nil, await !Locator().widgetAuthorized {
      return WeatherEntry(date: .now, day: nil, location: location, status: .denied)
    }
    let data = WidgetForecast.matching(
      location, shared: WidgetForecast.shared?.forecast,
      cached: try? WidgetForecast.read(from: location.cache).forecast)
    let now = Date.now
    return WeatherEntry(
      date: now, day: data.flatMap { Day($0, at: now.timeIntervalSince1970) }, location: location)
  }

  func timeline(for configuration: ForecastLocationIntent, in context: Context) async
    -> Timeline<WeatherEntry>
  {
    let location = configuration.location.value
    let size = WeatherWidget.Size(context.family)
    let selection = SelectForecastHour.selection(for: size, location: location)
    let start = Date.now.timeIntervalSince1970
    let cache = location.cache
    let cached = try? WidgetForecast.read(from: cache).forecast
    let shared = WidgetForecast.shared?.forecast
    var data = WidgetForecast.matching(location, shared: shared, cached: cached)
    var status = LocationStatus.available
    let tapped = selection?.isRecent(for: data, at: start) == true
    var target = location.city

    if target == nil {
      let locator = await Locator()
      // Hour buttons reuse the previous fix and its warning without waiting for GPS.
      let defaults = UserDefaults.standard
      let staleKey = "lastWidgetLocationUnavailable"
      if await !locator.widgetAuthorized {
        status = .denied
        data = nil
      } else if tapped {
        if defaults.bool(forKey: staleKey) { status = .stale }
      } else if let fix = try? await locator.place() {
        target = fix
        defaults.set(false, forKey: staleKey)
        data = WidgetForecast.matching(location, fix: fix, shared: shared, cached: cached)
      } else if await locator.widgetAuthorized {
        defaults.set(true, forKey: staleKey)
        status = .stale
      } else {
        status = .denied
        data = nil
      }
    }

    // Keep a matching app forecast even after the app switches cities.
    if let previous = data, previous.revision > (cached?.revision ?? 0) {
      try? WidgetForecast(place: previous.place, forecast: previous).write(to: cache)
    }
    if !tapped, var place = target {
      if !place.automatic, place.language != DisplayPreferences.appLanguage,
        let translated = try? await WeatherAPI.localizedCity(place)
      {
        place = translated
      }
      let source = WidgetForecast(place: place, forecast: data)
      let previous = data
      data = await source.refreshed(at: start, cache: cache) { place in
        try await WeatherAPI.load(place, previous: previous, client: .widget)
      } ?? previous
    }

    let now = Date.now.timeIntervalSince1970
    var entries = WidgetForecast.entries(for: data, at: now).map { entry in
      WeatherEntry(
        date: Date(timeIntervalSince1970: entry.time), day: entry.day, location: location,
        status: status,
        selectedIndex: entry.day.flatMap { selection?.index(in: $0, limit: size.hourCount) } ?? 0)
    }
    if let selection, selection.isRecent(for: data, at: now),
      let entry = entries.first, let day = entry.day
    {
      let origin = day.samples.firstIndex { $0.time == selection.previousTime } ?? 0
      if origin != entry.selectedIndex {
        entries[0].motion = await WidgetMotion(
          day: day, from: origin, to: entry.selectedIndex, size: context.displaySize, family: size)
      }
    }
    let next = WidgetForecast.nextReload(for: data, at: now)
    return Timeline(entries: entries, policy: .after(Date(timeIntervalSince1970: next)))
  }
}

private struct WeatherEntryView: View {
  let entry: WeatherEntry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    let size = WeatherWidget.Size(family)
    Group {
      if let day = entry.day {
        let widget = WeatherWidget(
          day: day, size: size, selectedIndex: entry.selectedIndex, motion: entry.motion,
          locationStale: entry.status == .stale)
        #if targetEnvironment(simulator)
          // SpringBoard in the iOS 27 simulator can freeze the first animation
          // frame until the next tap. Keep the final state readable there.
          if #available(iOS 27, *), size != .small {
            widget.id(entry.selectedIndex).transition(.identity)
              .animation(nil, value: entry.selectedIndex)
          } else {
            widget
          }
        #else
          widget
        #endif
      } else {
        VStack(spacing: 8) {
          if entry.status == .denied {
            Image(systemName: "location.slash").font(.title2)
            Text(String(localized: "Enable location access")).font(.headline)
            Text("Or choose a city in Edit Widget", tableName: "Widget").font(.caption)
          } else {
            Image(systemName: entry.status == .stale ? "location.slash" : "cloud.slash")
              .font(.title2)
            Text(entry.location.city?.name ?? String(localized: "Current location")).font(.headline)
            Text(
              entry.status == .stale
                ? String(localized: "Location unavailable")
                : String(localized: "Forecast unavailable")
            )
            .font(.caption)
          }
        }
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.center).foregroundStyle(Color.paper).padding()
      }
    }
    .widgetURL(entry.location.url)
    .containerBackground(Color.ink, for: .widget)
  }
}

@main
struct PixelWeatherWidget: Widget {
  private var families: [WidgetFamily] {
    var sizes: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
    if #available(iOS 27, *) { sizes.append(.systemExtraLargePortrait) }
    return sizes
  }

  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: WidgetForecast.kind, intent: ForecastLocationIntent.self, provider: WeatherProvider()
    ) { entry in
      WeatherEntryView(entry: entry)
    }
    .configurationDisplayName("Pixel Weather")
    .description(
      Text("Weather for your current location or a city you choose.", tableName: "Widget")
    )
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}
