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
    .panelHeader {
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
  @ViewBuilder fileprivate func panelHeader(@ViewBuilder content: () -> some View) -> some View {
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
      if term.lowercased() == "debug" {
        loading = false
        results = [.debug]
        return
      }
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
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var detent = PresentationDetent.large
  private let muted = Color(hex: 0xb0cee4)
  private let background = Color(hex: 0x101d28)

  var body: some View {
    NavigationStack {
      GeometryReader { area in
        ScrollView {
          if typeSize.isAccessibilitySize { header }
          LazyVStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
              WeatherMark(kind: .clear, night: true, phase: day.sky.phase, color: .paper)
                .frame(width: 32, height: 32).accessibilityHidden(true)
              Text(Self.phases[day.sky.phase]).font(.headline)
            }
            if day.sky.events.isEmpty {
              Text(String(localized: "No events left in this forecast."))
            }
            ForEach(day.eventDays, id: \.date) { group in
              VStack(alignment: .leading, spacing: 10) {
                Text(heading(group.date)).font(.headline).foregroundStyle(muted)
                  .accessibilityAddTraits(.isHeader)
                cards(group.events, singleColumn: area.size.width < 350 || typeSize >= .xxLarge)
              }
            }
            footer
          }
          .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .panelHeader {
          if !typeSize.isAccessibilitySize { header }
        }
      }
      .background(background.ignoresSafeArea())
      .foregroundStyle(Color.paper)
      .toolbar(.hidden, for: .navigationBar)
      .accessibilityAction(.escape) { dismiss() }
    }
    .preferredColorScheme(.dark)
    .presentationDetents([.medium, .large], selection: $detent)
    .presentationDragIndicator(.visible)
  }

  private var header: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(day.data.place.name).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
        Text(String(localized: "Local time") + " · " + day.data.timezone)
          .font(.subheadline).foregroundStyle(muted)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Button {
        dismiss()
      } label: {
        Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
          .frame(width: 44, height: 44).cityGlass(Circle(), interactive: true)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(localized: "Done"))
      .accessibilityIdentifier("events.close")
    }
    .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 8)
  }

  private func heading(_ date: Date) -> String {
    let calendar = day.data.calendar
    let start = calendar.startOfDay(for: Date(timeIntervalSince1970: day.samples[0].time))
    let relative = RelativeDateTimeFormatter()
    relative.locale = locale
    relative.dateTimeStyle = .named
    relative.formattingContext = .beginningOfSentence
    let name = relative.localizedString(
      from: calendar.dateComponents([.day], from: start, to: date))
    let style = Date.FormatStyle(locale: locale, timeZone: day.data.zone).month(.abbreviated).day()
    return name + " · " + date.formatted(style)
  }

  @ViewBuilder private func cards(_ events: [SkyEvent], singleColumn: Bool) -> some View {
    if singleColumn {
      ForEach(events) { card($0) }
    } else {
      let featured = events.first?.id == day.sky.events.first?.id
      if featured, let first = events.first { card(first) }
      let rest = events.dropFirst(featured ? 1 : 0)
      let pairs = rest.prefix(rest.count / 2 * 2)
      if !pairs.isEmpty {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10
        ) {
          ForEach(pairs) { card($0) }
        }
      }
      if !rest.count.isMultiple(of: 2), let last = rest.last { card(last) }
    }
  }

  private func card(_ event: SkyEvent) -> some View {
    EventCard(
      event: event, time: day.data.clock(event.time, locale: locale),
      frame: day.frame(at: day.position(event.time)), pick: pick)
  }

  private var footer: some View {
    let stamp = day.data.clock(day.data.updated, day: true, locale: locale)
    let layout =
      typeSize > .large
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
      : AnyLayout(HStackLayout(spacing: 12))
    return VStack(alignment: .leading, spacing: 5) {
      if !day.sky.events.isEmpty {
        Text(String(localized: "Tap an event to see the forecast at that time."))
          .foregroundStyle(muted)
      }
      layout {
        if day.data.place != .debug {
          Text(String(localized: "Data as of") + " " + stamp)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        NavigationLink {
          EventSources()
        } label: {
          HStack(spacing: 4) {
            Text(String(localized: "Sources and licenses"))
            Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
          }
          .foregroundStyle(muted).frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityIdentifier("events.sources")
      }
    }
    .font(.footnote).padding(.horizontal, 4)
  }
}

private struct EventCard: View {
  let event: SkyEvent, time: String, frame: Frame, pick: (SkyEvent) -> Void
  @Environment(\.scenePhase) private var phase
  @ScaledMetric(relativeTo: .title) private var height = 102
  @State private var visible = false

  var body: some View {
    Button {
      pick(event)
    } label: {
      HStack(spacing: 4) {
        VStack(alignment: .leading, spacing: 3) {
          Text(event.kind.title).font(.body.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
          Text(time).font(.title.bold()).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Image(systemName: "chevron.forward").font(.subheadline.bold()).accessibilityHidden(true)
      }
      .foregroundStyle(.white).shadow(color: .ink.opacity(0.9), radius: 2, y: 1)
      .padding(.horizontal, 13).padding(.vertical, 10)
      .frame(minHeight: height)
      .background {
        CardScene(
          frame: frame, running: visible && phase == .active,
          framing: event.kind == .noon ? .solarNoon : .horizon)
        LinearGradient(
          colors: [.black.opacity(0.54), .black.opacity(0.1), .black.opacity(0.24)],
          startPoint: .leading, endPoint: .trailing)
      }
      .clipShape(.rect(cornerRadius: 16))
      .contentShape(.rect(cornerRadius: 16))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("event." + event.kind.rawValue)
    .onAppear { visible = true }
    .onDisappear { visible = false }
  }
}

private struct EventSources: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(
          String(
            localized:
              "Open-Meteo uses coordinates rounded to 0.001° for forecasts. City search by Open-Meteo and GeoNames."
          ))
        Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
        Link("GeoNames", destination: URL(string: "https://www.geonames.org/")!)
        Text(
          String(
            localized:
              "To refine current conditions, the app sends an approximate area to the Aviation Weather Center for nearby airport reports."
          ))
        Link("Aviation Weather Center", destination: URL(string: "https://aviationweather.gov/")!)
        Text(String(localized: "Credits and licenses")).font(.headline).accessibilityAddTraits(
          .isHeader)
        Text(
          verbatim: (try? String(
            contentsOf: Bundle.main.url(forResource: "Notices", withExtension: "txt")!,
            encoding: .utf8)) ?? ""
        ).font(.footnote)
      }.padding()
    }
    .navigationTitle(String(localized: "Sources and licenses"))
    .navigationBarTitleDisplayMode(.inline)
  }
}
