import SwiftUI

struct DebugPanel: View {
  @Binding var scene: DebugScene
  @Binding var life: LakeControls
  @Binding var editingTime: Bool
  let close: () -> Void
  @State private var tab = Tab.weather
  @Environment(\.locale) private var locale

  private enum Tab: String, CaseIterable {
    case weather = "Weather"
    case wind = "Wind"
    case time = "Time & lake"
    case life = "Life"
  }

  private let accent = Color(hex: 0x8ddcd8)
  private let background = Color(hex: 0x101d28)

  var body: some View {
    VStack(spacing: 0) {
      header
      Picker(selection: $tab) {
        ForEach(Tab.allCases, id: \.self) { item in
          Text(verbatim: item.rawValue).tag(item)
        }
      } label: {
        Text(verbatim: "Scene controls")
      }
      .pickerStyle(.segmented)
      ScrollView {
        VStack(spacing: 0) {
          switch tab {
          case .weather: weather
          case .wind: wind
          case .time: time
          case .life: lifeControls
          }
        }
        .padding(.vertical, 4)
      }
      .scrollBounceBehavior(.basedOnSize)
      .id(tab)
    }
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .font(.subheadline)
    .foregroundStyle(Color.paper)
    .tint(accent)
    .background(background)
    .accessibilityAction(.escape, close)
  }

  private var header: some View {
    HStack(spacing: 14) {
      Button(action: close) {
        HStack(spacing: 8) {
          Image(systemName: "chevron.down")
          Text(verbatim: "Scene").font(.headline)
          Spacer(minLength: 0)
        }.frame(minHeight: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(verbatim: "Close scene controls"))
      .accessibilityIdentifier("scene.close")
      .simultaneousGesture(
        DragGesture().onEnded {
          if $0.translation.height > 20 { close() }
        })
      Menu {
        ForEach(DebugScene.Preset.allCases, id: \.self) { preset in
          Button {
            life = LakeControls()
            scene = preset.scene
          } label: {
            Text(verbatim: preset.rawValue)
          }
        }
      } label: {
        HStack(spacing: 5) {
          Text(verbatim: "Presets")
          Image(systemName: "chevron.up.chevron.down").font(.caption2.bold())
        }.frame(minHeight: 44)
      }.accessibilityIdentifier("scene.presets")
      Button {
        life = LakeControls()
        scene = DebugScene()
      } label: {
        Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44)
      }
      .accessibilityLabel(Text(verbatim: "Reset scene"))
      .accessibilityIdentifier("scene.reset")
    }.fontWeight(.semibold)
  }

  private func actionButtons(_ group: LakeAction.Group) -> some View {
    ForEach(LakeAction.allCases.filter { $0.group == group }, id: \.self) { action in
      Button {
        life.seed = 21
        life.action = action
        life.restart += 1
        life.inspect = true
      } label: {
        Text(verbatim: action.rawValue)
      }
    }
  }

  private var lifeControls: some View {
    VStack(spacing: 0) {
      HStack {
        Menu {
          Button {
            life.action = nil
          } label: {
            Text(verbatim: "Automatic")
          }
          actionButtons(.common)
          ForEach(LakeAction.Group.allCases.dropFirst(), id: \.self) { group in
            Menu { actionButtons(group) } label: { Text(verbatim: group.rawValue) }
          }
        } label: {
          HStack(spacing: 5) {
            Text(verbatim: life.action?.rawValue ?? "Automatic")
            Image(systemName: "chevron.up.chevron.down").font(.caption2.bold())
          }.frame(minHeight: 44)
        }.accessibilityIdentifier("life.action")
        Spacer()
        Button {
          life.restart += 1
        } label: {
          Text(verbatim: "Replay")
        }
        .accessibilityIdentifier("life.replay")
        Button {
          life.seed = Int.random(in: 1...9999)
          life.restart += 1
        } label: {
          Text(verbatim: "New visit")
        }
        .accessibilityIdentifier("life.visit")
      }
      HStack {
        Picker(selection: $life.speed) {
          Text(verbatim: "Ⅱ").tag(0).accessibilityLabel(Text(verbatim: "Pause life"))
          ForEach([1, 5, 10, 60], id: \.self) { speed in
            Text(verbatim: "\(speed)×").tag(speed)
          }
        } label: {
          Text(verbatim: "Observation speed")
        }
        .pickerStyle(.segmented)
        Button {
          life.speed = 0
          life.steps += 1
        } label: {
          Text(verbatim: "Step")
        }
        .accessibilityIdentifier("life.step")
        Button {
          life.speed = 0
          life.skips += 1
        } label: {
          Text(verbatim: "Next")
        }
        .accessibilityIdentifier("life.next")
      }.frame(minHeight: 44)
      HStack {
        Toggle(isOn: $life.inspect) { Text(verbatim: "Inspector") }
        Toggle(isOn: $life.guides) { Text(verbatim: "Guides") }
      }.frame(minHeight: 44)
      if let action = life.action {
        Button {
          life.rainAhead = false
          life.restart += 1
          scene = action.rehearsal
        } label: {
          Text(verbatim: "Set matching weather and time").frame(minHeight: 44)
        }
        .accessibilityIdentifier("life.match")
      }
      Toggle(isOn: $life.rainAhead) { Text(verbatim: "Rain in next hour") }
        .frame(minHeight: 44).accessibilityIdentifier("life.rainAhead")
      Stepper(value: $life.seed, in: 1...9999) {
        Text(verbatim: "Visit seed  \(life.seed)").monospacedDigit()
      }.frame(minHeight: 44)
    }
  }

  private var weather: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        ForEach(Kind.allCases, id: \.self) { kind in
          let selected = scene.conditions.kind == kind
          Button {
            scene.conditions.kind = kind
          } label: {
            Image(systemName: kind.symbol).font(.title3)
              .foregroundStyle(selected ? background : Color.paper)
              .frame(maxWidth: .infinity, minHeight: 36)
              .background(
                selected ? accent : Color.white.opacity(0.08), in: .rect(cornerRadius: 10)
              )
              .frame(minHeight: 44).contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(verbatim: kind.rawValue.capitalized))
          .accessibilityAddTraits(selected ? .isSelected : [])
          .accessibilityIdentifier("scene." + kind.rawValue)
        }
      }
      if UnitTemperature(forLocale: locale, usage: .weather) == .fahrenheit {
        let fahrenheit = Binding<Double> {
          DisplayPreferences.temperature(scene.conditions.temperature, locale: locale).value
        } set: { value in
          scene.conditions.temperature = Measurement(value: value, unit: UnitTemperature.fahrenheit)
            .converted(to: .celsius).value
        }
        slider("Temperature", fahrenheit, -58...122, unit: "°F")
      } else {
        slider("Temperature", $scene.conditions.temperature, -50...50, unit: "°C")
      }
      if scene.conditions.wet {
        slider("Intensity", $scene.conditions.intensity, 0.1...3, step: 0.1, unit: " mm/h")
      } else if scene.conditions.kind == .cloud {
        slider("Cloud cover", $scene.conditions.cloud, 1...100, unit: "%")
      }
    }
  }

  private var wind: some View {
    VStack(spacing: 0) {
      slider("Speed", $scene.conditions.speed, 0...30, step: 0.5, unit: " m/s")
      slider("Direction", $scene.conditions.direction, 0...355, step: 5, unit: "°")
      Text(scene.conditions.sample(at: 0).windLabel(locale: locale))
        .fontWeight(.semibold).foregroundStyle(accent).frame(minHeight: 36)
    }
  }

  private var time: some View {
    VStack(spacing: 0) {
      HStack {
        Picker(selection: $scene.season) {
          ForEach(DebugScene.Season.allCases, id: \.self) { season in
            Text(verbatim: season.rawValue).tag(season)
          }
        } label: {
          Text(verbatim: "Season")
        }
        .pickerStyle(.menu)
        Spacer()
        DatePicker(selection: $scene.date, displayedComponents: .date) {
          Text(verbatim: "Date")
        }
        .labelsHidden()
        .environment(\.timeZone, .gmt)
      }.frame(minHeight: 44)
      let date = scene.date.addingTimeInterval(scene.hour * 3600)
      let clock = date.formatted(
        Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: .gmt))
      slider(
        "Time", $scene.hour, 0...24, step: 1.0 / 60, display: clock, editing: { editingTime = $0 })
      HStack {
        Text(verbatim: "Lake").frame(width: 90, alignment: .leading)
        Picker(selection: $scene.terrain) {
          ForEach(DebugScene.Terrain.allCases, id: \.self) { terrain in
            Text(verbatim: terrain.rawValue).tag(terrain)
          }
        } label: {
          Text(verbatim: "Lake")
        }
        .pickerStyle(.segmented)
      }.frame(minHeight: 44)
    }
  }

  private func slider(
    _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, step: Double = 1,
    unit: String = "", display: String? = nil, editing: @escaping (Bool) -> Void = { _ in }
  ) -> some View {
    let reading =
      display ?? value.wrappedValue.formatted(
        .number.precision(.fractionLength(0...1)).locale(locale)) + unit
    return HStack(spacing: 8) {
      Text(verbatim: title).frame(width: 90, alignment: .leading).accessibilityHidden(true)
      Slider(value: value, in: range, step: step) {
        Text(verbatim: title)
      } onEditingChanged: {
        editing($0)
      }
      .accessibilityValue(Text(verbatim: reading))
      .accessibilityIdentifier("scene." + title)
      Text(verbatim: reading).monospacedDigit().foregroundStyle(accent)
        .frame(width: 78, alignment: .trailing).accessibilityHidden(true)
    }
    .frame(minHeight: 44)
  }
}

extension Kind {
  fileprivate var symbol: String {
    switch self {
    case .clear: "sun.max.fill"
    case .cloud: "cloud.fill"
    case .fog: "cloud.fog.fill"
    case .rain: "cloud.rain.fill"
    case .storm: "cloud.bolt.rain.fill"
    case .snow: "snowflake"
    }
  }
}
