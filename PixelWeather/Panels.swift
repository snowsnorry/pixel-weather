import SwiftUI

struct Places: View {
  let store: WeatherStore
  @State private var adding = false
  @State private var query = ""
  @FocusState private var focused: Bool
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduced

  private var searching: Bool { focused || !query.isEmpty }
  private let background = Color(hex: 0x141a22)
  var body: some View {
    Group {
      if searching {
        CityResults(query: query) { place in
          store.select(place)
        }
      } else {
        List {
          CityRow(card: store.current, store: store, visible: !adding)
            .cardInsets().moveDisabled(true).deleteDisabled(true)
          ForEach(store.saved) { card in
            CityRow(card: card, store: store, visible: !adding)
              .cardInsets()
              .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(String(localized: "Delete"), systemImage: "trash", role: .destructive) {
                  withAnimation(reduced ? nil : .default) { store.delete(card) }
                }
              }
          }
          .onMove { store.move($0, to: $1) }
        }
      }
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .scrollDismissesKeyboard(.interactively)
    .cityHeader {
      HStack(spacing: 10) {
        Text(String(localized: "Forecast location"))
          .font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.7)
          .accessibilityAddTraits(.isHeader)
          .frame(maxWidth: .infinity, alignment: .leading)
        Button {
          focused = false
          query = ""
          adding = true
        } label: {
          Image(systemName: "plus").font(.title2.weight(.medium))
            .frame(width: 44, height: 44).cityGlass(Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Add city"))
        .accessibilityIdentifier("addCity")
      }
      .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 12)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      HStack(spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass").font(.body.weight(.medium))
            .accessibilityHidden(true)
          TextField(String(localized: "Search for a city"), text: $query)
            .focused($focused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .accessibilityIdentifier("citySearch")
          if !query.isEmpty {
            Button {
              query = ""
              focused = true
            } label: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .accessibilityLabel(String(localized: "Clear search"))
          }
        }
        .padding(.horizontal, 16).frame(minHeight: 48)
        .contentShape(Capsule())
        .onTapGesture { focused = true }
        .cityGlass(Capsule())
        if searching {
          Button {
            query = ""
            focused = false
          } label: {
            Image(systemName: "xmark").font(.body.weight(.semibold))
              .frame(width: 46, height: 46).cityGlass(Circle(), interactive: true)
          }
          .accessibilityLabel(String(localized: "Cancel"))
        }
      }
      .buttonStyle(.plain)
      .padding(.horizontal, searching ? 16 : 26).padding(.vertical, 10)
      .background(
        LinearGradient(
          colors: [background.opacity(0), background.opacity(0.9)],
          startPoint: .top, endPoint: .bottom
        ).ignoresSafeArea())
    }
    .background(background.ignoresSafeArea())
    .preferredColorScheme(.dark)
    .presentationDragIndicator(.visible)
    .accessibilityAction(.escape) { dismiss() }
    .sheet(isPresented: $adding) { AddCity(store: store) }
  }
}

extension View {
  @ViewBuilder fileprivate func cityHeader(@ViewBuilder content: () -> some View) -> some View {
    if #available(iOS 26, *) {
      safeAreaBar(edge: .top, spacing: 0, content: content)
        .scrollEdgeEffectStyle(.soft, for: .top)
    } else {
      safeAreaInset(edge: .top, spacing: 0) {
        content().background {
          Rectangle().fill(.ultraThinMaterial)
            .mask(
              LinearGradient(
                colors: [.black, .black, .clear],
                startPoint: .center, endPoint: .bottom))
        }
      }
    }
  }

  fileprivate func cardInsets() -> some View {
    listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
      .listRowSeparator(.hidden).listRowBackground(Color.clear)
  }

  @ViewBuilder fileprivate func cityGlass(_ shape: some Shape, interactive: Bool = false)
    -> some View
  {
    if #available(iOS 26, *) {
      glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
    } else {
      background(.regularMaterial, in: shape)
    }
  }
}

private struct AddCity: View {
  let store: WeatherStore
  @State private var query = ""
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      CityResults(query: query, saved: store.saved) { place in
        store.add(place)
        dismiss()
      }
      .navigationTitle(String(localized: "Add city"))
      .navigationBarTitleDisplayMode(.inline)
      .searchable(
        text: $query, placement: .navigationBarDrawer(displayMode: .always),
        prompt: String(localized: "Search for a city")
      )
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(String(localized: "Cancel")) { dismiss() }
        }
      }
    }
  }
}

private struct CityResults: View {
  let query: String
  var saved: [CityCard] = []
  let choose: (Place) -> Void
  @State private var results = [Place]()
  @State private var message: String?
  @State private var loading = false
  private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    List {
      if loading { ProgressView() }
      if let message { Text(message).foregroundStyle(.secondary) }
      ForEach(results) { place in
        let added = saved.contains { $0.id == place.id }
        Button {
          choose(place)
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 4) {
              Text(place.name)
              Text(place.region).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if added { Image(systemName: "checkmark") }
          }
        }
        .disabled(added)
        .accessibilityIdentifier("result." + place.id)
      }
    }
    .task(id: term) {
      results = []
      message = nil
      loading = term.count >= 2
      guard loading else { return }
      do {
        try await Task.sleep(for: .milliseconds(350))
        let matches = try await WeatherAPI.search(term)
        try Task.checkCancellation()
        results = matches
        if matches.isEmpty { message = String(localized: "City not found") }
      } catch {
        guard !Task.isCancelled else { return }
        message = String(localized: "Search unavailable. Try again.")
      }
      loading = false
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
        Section {
          LabeledContent(
            String(localized: "Data as of"), value: day.data.clock(day.data.updated, day: true))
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
      .navigationTitle(day.data.place.name).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button(String(localized: "Done")) { dismiss() }
        }
      }
    }.presentationDetents([.medium, .large])
  }
}
