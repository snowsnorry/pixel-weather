import Foundation

/// A repeatable day at 50° N on the prime meridian, independent of the device clock.
struct DebugScene: Codable, Equatable {
  enum Terrain: String, Codable, CaseIterable {
    case auto = "Auto"
    case water = "Water"
    case ice = "Ice"

    var frozen: Bool? {
      switch self {
      case .auto: nil
      case .water: false
      case .ice: true
      }
    }
  }

  enum Season: String, CaseIterable {
    case spring = "Spring"
    case summer = "Summer"
    case autumn = "Autumn"
    case winter = "Winter"

    var month: Int {
      switch self {
      case .spring: 3
      case .summer: 6
      case .autumn: 9
      case .winter: 12
      }
    }
  }

  struct Conditions: Codable, Equatable {
    var kind = Kind.clear
    var temperature = 24.0
    var intensity = 1.0
    var cloud = 60.0
    var speed = 3.0
    var direction = 270.0

    var wet: Bool { [.rain, .snow, .storm].contains(kind) }

    func sample(at time: Double) -> Sample {
      let code: Int
      switch kind {
      case .clear: code = 0
      case .cloud: code = cloud <= 30 ? 1 : cloud <= 76 ? 2 : 3
      case .fog: code = 45
      case .rain: code = intensity < 0.5 ? 61 : intensity >= 2 ? 65 : 63
      case .snow: code = intensity < 0.5 ? 71 : intensity >= 2 ? 75 : 73
      case .storm: code = 95
      }
      return Sample(
        time: time, temperature: temperature, code: code, speed: speed, direction: direction,
        precipitation: wet ? intensity : 0,
        cloud: kind == .cloud ? cloud : kind == .clear ? 0 : 100,
        interval: 3600)
    }
  }

  static let calendar: Calendar = {
    var value = Calendar(identifier: .gregorian)
    value.timeZone = .gmt
    return value
  }()

  var date = calendar.date(from: DateComponents(year: 2026, month: 6, day: 21))!
  var hour = 12.0
  var conditions = Conditions()
  var terrain = Terrain.auto

  var season: Season {
    get {
      switch Self.calendar.component(.month, from: date) {
      case 3...5: .spring
      case 6...8: .summer
      case 9...11: .autumn
      default: .winter
      }
    }
    set {
      let year = Self.calendar.component(.year, from: date)
      date = Self.calendar.date(from: DateComponents(year: year, month: newValue.month, day: 21))!
    }
  }

  func makeDay() -> Day {
    let start = Self.calendar.startOfDay(for: date).timeIntervalSince1970
    // Include the closing midnight so the entire last hour can be scrubbed.
    // A forecast editor can supply different conditions per hour at this boundary.
    let hours = (0...24).map { conditions.sample(at: start + Double($0) * 3600) }
    let data = Forecast(
      place: .debug, timezone: "GMT", updated: start, fetched: start, current: hours[0],
      hours: hours)
    return Day(data, samples: hours, frozen: terrain.frozen)
  }

  enum Preset: String, CaseIterable {
    case summer = "Summer Day"
    case sunbreaks = "Sunbreaks & Gusts"
    case golden = "Golden Hour"
    case moon = "Moonlight"
    case milkyWay = "Milky Way"
    case planets = "Morning Planets"
    case morning = "Winter Morning"
    case snow = "Snowstorm"
    case driftingSnow = "Drifting Snow"
    case storm = "Thunderstorm"
    case fog = "Misty Lake"
    case ice = "Frozen Lake"

    var scene: DebugScene {
      var scene = DebugScene()
      switch self {
      case .summer: break
      case .sunbreaks:
        scene.conditions = Conditions(kind: .cloud, cloud: 45, speed: 7)
      case .golden:
        scene.hour = 19.75
        scene.conditions.temperature = 20
      case .moon:
        scene.date = calendar.date(from: DateComponents(year: 2026, month: 9, day: 26))!
        scene.hour = 0
        scene.conditions.temperature = 11
      case .milkyWay:
        scene.date = calendar.date(from: DateComponents(year: 2026, month: 8, day: 12))!
        scene.hour = 0
        scene.conditions = Conditions(temperature: 18, speed: 0.6)
      case .planets:
        scene.date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))!
        scene.hour = 5
        scene.conditions = Conditions(temperature: -5, speed: 1)
      case .morning:
        scene.season = .winter
        scene.hour = 8.25
        scene.conditions.temperature = -12
      case .snow:
        scene.season = .winter
        scene.hour = 14
        scene.conditions = Conditions(kind: .snow, temperature: -8, intensity: 3, speed: 12)
      case .driftingSnow:
        scene.season = .winter
        scene.conditions = Conditions(temperature: -12, speed: 11)
      case .storm:
        scene.hour = 22
        scene.conditions = Conditions(kind: .storm, temperature: 16, intensity: 3, speed: 9)
      case .fog:
        scene.season = .autumn
        scene.hour = 6
        scene.conditions = Conditions(kind: .fog, temperature: 5, speed: 1)
      case .ice:
        scene.season = .winter
        scene.terrain = .ice
        scene.conditions = Conditions(temperature: -18, speed: 0)
      }
      return scene
    }
  }
}

// Rehearsal settings stay separate from the persisted weather model.
// Selecting a scenario alone never changes the forecast.
extension LakeAction {
  enum Group: String, CaseIterable {
    case common = "Favorites"
    case cabin = "Cabin and jetty"
    case water = "Water and reeds"
    case sky = "Sky and roof"
    case guests = "Rare visitors"
    case seasons = "Seasonal scenes"
  }

  var group: Group {
    switch self {
    case .jetty, .greeting, .fish, .rowing: .common
    case .curtains, .hearth, .nightWatch, .lantern, .glow, .chores, .bath, .cat, .window, .wood, .perch, .pierFishing: .cabin
    case .ducks, .mallards, .frog, .dragonfly, .ripples: .water
    case .roof, .flock, .thunder, .meteor, .witch: .sky
    case .deer, .fox, .owl, .osprey: .guests
    case .feeder, .watering, .nest, .migration, .snowSlide, .iceFishing: .seasons
    }
  }

  var rehearsal: DebugScene {
    var scene = DebugScene()
    switch self {
    case .lantern: scene.hour = 20.5
    case .glow: scene = DebugScene.Preset.milkyWay.scene
    case .chores: scene.hour = 3.75
    case .thunder: scene.conditions.kind = .storm
    case .window, .curtains: scene.conditions.kind = .rain
    case .hearth:
      scene.conditions.kind = .snow
      scene.conditions.temperature = -3
    case .feeder: scene = DebugScene.Preset.ice.scene
    case .fox:
      scene = DebugScene.Preset.ice.scene
      scene.hour = 17.5
    case .iceFishing, .snowSlide:
      scene = DebugScene.Preset.ice.scene
      scene.conditions.temperature = -2
    case .owl, .meteor, .witch, .nightWatch, .ripples: scene = DebugScene.Preset.moon.scene
    case .wood: scene.conditions.temperature = 7
    case .deer: scene.hour = 7
    case .nest: scene.season = .spring
    case .migration: scene.season = .autumn
    default: break
    }
    return scene
  }
}
