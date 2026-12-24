import SwiftUI

struct Places: View {
  let store: WeatherStore
  @State private var query = ""
  @State private var results = [Place]()
  @State private var message: String?
  @State private var loading = false
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      List {
        Section {
          Button(String(localized: "My location"), systemImage: "location.fill") {
            store.select(nil)
          }
          if let notice = store.notice { Text(notice).foregroundStyle(.secondary) }
          if let day = store.day {
            LabeledContent(day.data.place.name, value: day.data.timezone)
            LabeledContent(
              String(localized: "Data as of"), value: day.data.clock(day.data.updated, day: true))
          }
        }
        Section {
          if loading { ProgressView() }
          if let message { Text(message).foregroundStyle(.secondary) }
          ForEach(results) { place in
            Button {
              store.select(place)
            } label: {
              VStack(alignment: .leading, spacing: 4) {
                Text(place.name)
                Text(place.region).font(.subheadline).foregroundStyle(.secondary)
              }
            }
          }
        } footer: {
          Text(
            String(
              localized:
                "Open-Meteo uses coordinates rounded to 0.001° for forecasts. City search by Open-Meteo and GeoNames."
            )
          )
        }
        Section {
          Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
          Link("GeoNames", destination: URL(string: "https://www.geonames.org/")!)
          NavigationLink(String(localized: "Credits and licenses")) {
            ScrollView {
              Text(
                verbatim: (try? String(
                  contentsOf: Bundle.main.url(forResource: "Notices", withExtension: "txt")!,
                  encoding: .utf8)) ?? ""
              ).font(.footnote).padding()
            }.navigationTitle(String(localized: "Credits and licenses"))
          }
        }
      }
      .navigationTitle(String(localized: "Forecast location")).navigationBarTitleDisplayMode(
        .inline
      )
      .searchable(
        text: $query, placement: .navigationBarDrawer(displayMode: .always),
        prompt: String(localized: "Search for a city")
      )
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button(String(localized: "Done")) { dismiss() }
        }
      }
      .task(id: query) {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        message = nil
        results = []
        loading = false
        guard term.count >= 2 else { return }
        loading = true
        do {
          try await Task.sleep(for: .milliseconds(350))
          let matches = try await WeatherAPI.search(term)
          try Task.checkCancellation()
          results = matches
          if matches.isEmpty { message = String(localized: "City not found") }
        } catch {
          if Task.isCancelled { return }
          message = String(localized: "Search unavailable. Try again.")
        }
        loading = false
      }
    }
  }
}

struct Events: View {
  let day: Day, pick: (SkyEvent) -> Void
  @Environment(\.dismiss) private var dismiss
  private static let phases = [
    String(localized: "New moon"), String(localized: "Waxing crescent"),
    String(localized: "First quarter"), String(localized: "Waxing gibbous"),
    String(localized: "Full moon"),
    String(localized: "Waning gibbous"), String(localized: "Last quarter"),
    String(localized: "Waning crescent"),
  ]
  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack {
            WeatherMark(kind: .clear, night: true, phase: day.sky.phase, color: .paper).frame(
              width: 30, height: 30
            ).padding(6).background(Color.ink, in: Circle())
            Text(Self.phases[day.sky.phase])
          }
        } header: {
          Text(String(localized: "Local time") + " · " + day.data.timezone)
        }
        Section {
          if day.sky.events.isEmpty { Text(String(localized: "No events left in this forecast.")) }
          ForEach(day.sky.events) { event in
            Button {
              pick(event)
            } label: {
              HStack {
                Text(event.kind.title).foregroundStyle(.primary)
                Spacer()
                Text(day.data.clock(event.time, day: true)).monospacedDigit().fixedSize(
                  horizontal: true, vertical: false)
              }.font(.subheadline).frame(minHeight: 33)
            }.accessibilityIdentifier("event." + event.kind.rawValue)
          }
        } footer: {
          Text(String(localized: "Tap an event to see the forecast at that time."))
        }
      }
      .navigationTitle(day.data.place.name).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button(String(localized: "Done")) { dismiss() }
        }
      }
    }.presentationDetents([.medium, .large])
  }
}
