import SwiftUI
import WidgetKit

private extension WeatherWidget.Size {
  init(_ family: WidgetFamily) {
    switch family {
    case .systemMedium: self = .medium
    case .systemLarge: self = .large
    default: self = .small
    }
  }
}

private struct WeatherEntry: TimelineEntry {
  let date: Date
  let day: Day?
  let place: Place?
  var selectedIndex = 0
  var motion: WidgetMotion?
}

private struct WeatherProvider: TimelineProvider {
  // The extension keeps its own last successful fetch. It cannot overwrite
  // the app's selection or its more recent foreground forecast.
  private let cache = URL.cachesDirectory.appending(path: "LatestWeather.json")

  func placeholder(in context: Context) -> WeatherEntry {
    WeatherEntry(date: .now, day: WidgetExample.day.forecast, place: nil)
  }

  func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
    let source = WidgetForecast.shared
    let now = Date.now
    let day = source?.latest(in: cache).flatMap { Day($0, at: now.timeIntervalSince1970) }
    if context.isPreview && day == nil {
      completion(placeholder(in: context))
    } else {
      completion(WeatherEntry(date: now, day: day, place: source?.place))
    }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
    Task {
      let size = WeatherWidget.Size(context.family)
      let source = WidgetForecast.shared
      let start = Date.now.timeIntervalSince1970
      let cached = source?.latest(in: cache)
      let fetched: Forecast?
      if SelectForecastHour.selection(for: size)?.isRecent(for: cached, at: start) == true {
        fetched = cached
      } else {
        fetched = await source?.refreshed(at: start, cache: cache, load: WeatherAPI.load)
      }
      // A city change can arrive while a network request is in flight.
      let current = WidgetForecast.shared
      let data =
        current?.place == fetched?.place
          && (fetched?.fetched ?? 0) >= (current?.forecast?.fetched ?? 0)
        ? fetched : current?.latest(in: cache)
      let now = Date.now.timeIntervalSince1970
      let selection = SelectForecastHour.selection(for: size)
      var entries = WidgetForecast.entries(for: data, at: now).map {
        entry in
        WeatherEntry(
          date: Date(timeIntervalSince1970: entry.time), day: entry.day, place: current?.place,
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
      let next = max(now + 900, (data?.fetched ?? now) + WidgetForecast.refreshInterval)
      completion(Timeline(entries: entries, policy: .after(Date(timeIntervalSince1970: next))))
    }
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
          day: day, size: size, selectedIndex: entry.selectedIndex, motion: entry.motion)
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
          Image(systemName: entry.place == nil ? "location.magnifyingglass" : "cloud.slash")
            .font(.title2)
          Text(entry.place?.name ?? "Pixel Weather").font(.headline)
          Text(
            entry.place == nil
              ? String(localized: "Choose a city") : String(localized: "Forecast unavailable")
          )
          .font(.caption)
        }
        .multilineTextAlignment(.center).foregroundStyle(Color.paper).padding()
      }
    }
    .containerBackground(Color.ink, for: .widget)
  }
}

@main
struct PixelWeatherWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: WidgetForecast.kind, provider: WeatherProvider()) { entry in
      WeatherEntryView(entry: entry)
    }
    .configurationDisplayName("Pixel Weather")
    .description(Text("Weather for the location selected in Pixel Weather.", tableName: "Widget"))
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    .contentMarginsDisabled()
  }
}
