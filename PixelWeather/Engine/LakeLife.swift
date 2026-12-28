import Foundation

/// The forecast clock. A selected hour stays fixed, even during a long visit.
struct LakeTime: Equatable {
  let season: LakeSeason
  let place: Int
  let instant: Double
  let offset: Int
  let liveUntil: Double?

  init(place: Place, instant: Double, offset: Int, liveUntil: Double?, month: Int) {
    season = LakeSeason(month: month, latitude: place.latitude)
    self.place =
      Int((place.latitude * 1000).rounded()) &* 360_001
      &+ Int((place.longitude * 1000).rounded())
    self.instant = instant
    self.offset = offset
    self.liveUntil = liveUntil
  }

  func localTime(now: Double?) -> Double {
    var time = instant
    if let now, let liveUntil { time = min(liveUntil, max(instant, now)) }
    return time + Double(offset)
  }
}

/// One lookup for a whole time window. No replay of earlier hours.
struct LakePlan: Equatable {
  let season: LakeSeason
  let catX: Int?
  let sill: Bool
  let heron: Bool
  let daylight, sheltered, warm, fishing, frozen: Bool

  init(_ frame: Frame, now: Double? = nil, showHeron: Bool = false) {
    frozen = frame.frozen
    season = frame.lakeTime?.season ?? .summer
    let local =
      frame.lakeTime?.localTime(now: now) ?? (frame.localHour ?? frame.moment.scene) * 3600
    let day = Int(floor(local / 86400))
    let hour = wrap(local / 3600, 24)
    let window = Int(hour / 3)
    let key = (frame.lakeTime?.place ?? 0) &+ day &* 31
    let speed = hypot(frame.wind, frame.towardViewer)
    let dry = frame.weather.clear + frame.weather.cloud
    daylight = frame.moment.solar != nil && (6..<20.5).contains(frame.moment.scene)
    sheltered = dry <= 0.85 || speed >= 7
    warm = frame.temperature >= 14 && !frame.frozen
    fishing = daylight && !sheltered && !frame.frozen && speed < 5
    let hunting = hour < 10 || hour >= 16
    heron = fishing && (showHeron || hashCell(key, window) < (hunting ? 0.72 : 0.23))
    sill = (5..<22).contains(hour) && (sheltered || frame.temperature < -3 || !daylight)
    if sill || hour < 5 || hour >= 22 {
      catX = nil
    } else {
      catX = frame.temperature > 28 ? 185 : hashCell(key, window + 8) < 0.55 ? 191 : 182
    }
  }
}

enum LakeAction: String, CaseIterable {
  case jetty = "Sparrow & cat"
  case greeting = "Fisher at the door"
  case cat = "Cat stretches"
  case fish = "Fish & heron"
  case dragonfly = "Dragonfly & fish"
  case roof = "Roof sparrow"
  case flock = "Distant flock"
  case window = "Cat at the window"
  case perch = "Whose jetty?"
  case pierFishing = "Jetty fishing"
  case wood = "Firewood"
  case rowing = "Boat trip"
  case ducks = "Mallard family"
  case frog = "Frog in the reeds"
  case iceFishing = "Ice fishing"
  case snowSlide = "Snow from the roof"
  case fox = "Fox at the bank"
  case deer = "Deer in the mist"
  case owl = "Owl on the roof"
  case osprey = "Osprey dive"
  case migration = "Migrating birds"
  case nest = "Nest under the eaves"
  case watering = "Water the flowers"
  case feeder = "Fill the feeder"
  case thunder = "After the flash"
  case lantern = "Lantern and moth"
  case glow = "Chasing fireflies"
  case chores = "First chores"
  case bath = "After rain"
  case meteor = "Meteor"
  case nightWatch = "Passing the window"
  case ripples = "Night ripples"

  var inSky: Bool { self == .flock || self == .migration || self == .meteor }
  var visitor: Bool { self == .fox || self == .deer || self == .owl || self == .osprey }

  // The fish that sends the fisher to a new spot needs the main scene.
  func isDetail(seed: Int) -> Bool {
    switch self {
    case .cat, .roof, .frog, .dragonfly, .ripples: true
    case .fish: !LakePose.changesSpot(seed)
    default: false
    }
  }

  func available(_ plan: LakePlan, _ frame: Frame) -> Bool {
    switch self {
    case .jetty: plan.catX != nil && plan.daylight && !frame.frozen
    case .greeting: plan.catX != nil && plan.daylight
    case .cat: plan.catX != nil
    case .fish: plan.fishing
    case .dragonfly: plan.warm && plan.fishing
    case .roof: plan.daylight && !plan.sheltered
    case .flock: Flock(age: 0, frame: frame, seed: 0) != nil
    case .window: (plan.sill || (frame.moment.night && plan.catX == nil)) && frame.weather.storm < 0.5
    case .nightWatch: frame.moment.night && frame.weather.storm < 0.5
    case .ripples:
      frame.moment.night && !frame.frozen && !plan.sheltered && frame.temperature > 4
        && hypot(frame.wind, frame.towardViewer) < 5
    case .perch: plan.heron && plan.catX != nil
    case .pierFishing: plan.fishing
    case .wood: plan.daylight && !plan.sheltered && frame.temperature < 16
    case .rowing: plan.fishing && !frame.incomingWeather
    case .ducks: plan.daylight && !plan.sheltered && !frame.frozen && frame.temperature > 4
    case .frog:
      plan.warm && frame.weather.storm < 0.1 && frame.weather.drops < 0.45
        && hypot(frame.wind, frame.towardViewer) < 5
    case .iceFishing: frame.frozen && plan.daylight && !plan.sheltered && frame.temperature < 1
    case .snowSlide: frame.frozen && plan.daylight && !plan.sheltered
    case .fox:
      (frame.moment.night || frame.moment.scene < 8 || frame.frozen) && frame.weather.storm < 0.1
        && frame.weather.drops < 0.2
    case .deer:
      !frame.moment.night
        && (frame.weather.fog > 0.35 || frame.moment.scene < 9 || frame.moment.scene > 17)
        && frame.weather.storm < 0.1
    case .owl: frame.moment.night && !plan.sheltered
    case .osprey: plan.fishing
    case .migration: plan.season.migration && LakeAction.flock.available(plan, frame)
    case .nest: plan.season == .spring && plan.daylight && !plan.sheltered && !frame.frozen
    case .watering: plan.season == .summer && plan.warm && plan.daylight && !plan.sheltered
    case .feeder: plan.season == .winter && plan.daylight && !plan.sheltered
    case .thunder: frame.weather.storm > 0.55
    case .lantern: !plan.sheltered && plan.warm && (17.5...21.5).contains(frame.moment.scene)
    case .glow:
      !plan.sheltered && plan.warm && frame.temperature > 16 && frame.moment.night
        && hypot(frame.wind, frame.towardViewer) < 4
    case .chores: !plan.sheltered && (5...9).contains(frame.moment.scene)
    case .bath: plan.daylight && plan.catX != nil && !frame.frozen && frame.recentRain
    case .meteor: frame.moment.night && frame.weather.clear > 0.55
    }
  }

  // Key poses for the Debug frame advance. Always fall through to the exit.
  var stops: [Double] {
    switch self {
    case .jetty: [3.2, 5, 6.8, 7.45, 8.5, 11]
    case .greeting: [0.6, 2.5, 5, 7.5, 9.3]
    case .cat: [0.4, 1.2, 2.5]
    case .fish: [0.99, 1.33, 1.85, 2.5, 3.15]
    case .dragonfly: [2.4, 3.34, 3.68, 4.2, 4.85]
    case .roof: [4, 7.5, 8.4, 9.59, 11, 14]
    case .flock: [5, 10, 15]
    case .window: [0.4, 1.6, 3, 4.2]
    case .perch: [2, 4, 6, 7.6, 10.4]
    case .pierFishing: [0.6, 4, 8]
    case .wood: [2, 4.4, 6, 8.5, 10.5]
    case .rowing: [3, 5.5, 6.1, 10, 14.4]
    case .ducks: [4, 15.8, 28, 32, 33.5, 34, 36, 39, 50, 61.8, 69, 78, 84]
    case .frog: [1.2, 2.8, 3.35, 4.1, 5.2, 6.5, 7.4]
    case .iceFishing: [2, 5, 7.6, 9.2]
    case .snowSlide: [0.6, 1.45, 1.7, 2.1, 3.2]
    case .fox: [2, 4.5, 6, 8, 10.2, 12.5, 14.6, 16]
    case .deer: [2, 4.5, 6.4, 7.6, 8.5, 10]
    case .owl: [1.2, 3.2, 5, 7.5, 9.5]
    case .osprey: [1.6, 3.9, 5.2, 5.85, 6.3, 8.5]
    case .migration: [4, 9, 14, 18]
    case .nest: [2, 4.7, 5.7, 6.5, 8.5]
    case .watering: [1.5, 3.9, 5, 7, 9]
    case .feeder: [2, 4.5, 6, 8, 9.5, 11, 13.5]
    case .thunder: [0.85, 1.4, 1.85, 2.45, 3.25, 4.15]
    case .lantern: [2, 4, 5.9, 7.8, 10, 13]
    case .glow: [1, 3, 5, 5.7, 6.3, 9.3]
    case .chores: [1, 2.4, 4.6, 6, 8.5, 10]
    case .bath: [1.9, 3, 4.9, 5.2, 5.6, 7.4]
    case .meteor: [0.4, 0.7]
    case .nightWatch: [1, 2.4, 3.5, 5]
    case .ripples: [0.8, 1.5, 2.7, 3.5]
    }
  }

  func duration(seed: Int) -> Double {
    switch self {
    case .jetty: 13
    case .greeting: 10
    case .cat: 3.8
    case .fish: LakePose.changesSpot(seed) ? 13 : 3.85
    case .dragonfly: 6.2
    case .roof: 15.2 + 1.6 * hashCell(seed, 93)
    case .flock: Flock.duration(seed: seed)
    case .window: 5
    case .perch: 13
    case .pierFishing: (LakePose.leavesBucket(seed) ? 39 : 21) + FishingTrip(seed: seed).extra
    case .wood: 14
    case .rowing: 36 + FishingTrip(seed: seed).extra
    case .ducks: 87
    case .frog: 9
    case .iceFishing: 23 + FishingTrip(seed: seed).extra
    case .snowSlide: 5
    case .fox: 18
    case .deer: 12
    case .owl: 11
    case .osprey: 11
    case .migration: Flock.duration(seed: seed, migration: true)
    case .nest: 10
    case .watering: 11
    case .feeder: 15
    case .thunder: 4.4
    case .lantern: 15.2
    case .glow: 12
    case .chores: 12
    case .bath: 10
    case .meteor: 1
    case .nightWatch: 6
    case .ripples: 4.5
    }
  }
}

/// Transient controls owned by the Debug dashboard. None are saved with the weather.
struct LakeControls: Equatable {
  var action: LakeAction?
  var seed = Int.random(in: 1...9999)
  var restart = 0
  var speed = 1
  var steps = 0
  var skips = 0
  var inspect = false
  var guides = false
  var rainAhead = false
}

/// Supporting events share the observation delta and never own a timer.
struct LakeActivity: Equatable {
  let action: LakeAction
  let seed: Int
  var age = 0.0

  func pose(_ plan: LakePlan) -> LakePose {
    LakePose(plan: plan, action: action, seed: seed, age: age)
  }

  mutating func advance(_ dt: Double, plan: LakePlan, frame: Frame) -> Bool {
    age += dt
    return age < action.duration(seed: seed) && action.available(plan, frame)
  }
}

struct LakePose: Equatable {
  var plan: LakePlan
  var action: LakeAction?
  var seed = 0
  var age = 0.0
  var remaining = 0.0
  var blocked = false
  var stagedFlash = false
  var earlyReturn = false
  var wetSeconds = 0.0
  var holeSeconds = 0.0
  var tracks: SnowTrace?
  var crossing: LakeActivity?
  var sky: LakeActivity?
  var detail: LakeActivity?

  var duckPose: LakePose? { action == .ducks ? self : crossing?.pose(plan) }
  var skyPose: LakePose? { action?.inSky == true ? self : sky?.pose(plan) }

  var waterPose: LakePose {
    guard let detail, detail.action != .cat, detail.action != .roof else { return self }
    var water = detail.pose(plan)
    water.crossing = crossing
    return water
  }

  // Check both start orders. Reserve the cat and sparrow before the boat returns.
  fileprivate func allowsDetail(_ event: LakeActivity) -> Bool {
    guard let action else { return true }
    let end = routeTime(age + event.action.duration(seed: event.seed) - event.age)
    let age = routeAge
    switch event.action {
    case .cat:
      switch action {
      case .rowing: return !earlyReturn && (end <= 26 || age >= 34)
      case .pierFishing: return end <= 4 || age >= (bucket ? 27.5 : 18)
      case .wood, .watering, .fish, .nest: return true
      default: return false
      }
    case .roof:
      switch action {
      case .rowing: return end <= 24 || age >= 32
      case .jetty, .nest, .bath, .feeder, .owl, .osprey, .chores, .snowSlide: return false
      default: return true
      }
    default:
      switch action {
      case .fish, .wood, .perch, .osprey, .glow: return false
      case .rowing, .pierFishing, .jetty:
        return !earlyReturn && (event.action == .frog || SceneEvent.byReeds(event.seed))
      default: return true
      }
    }
  }

  func admits(_ candidate: LakeAction, seed: Int) -> Bool {
    if action == .thunder || candidate == .thunder { return false }
    if duckPose?.canShareLake(with: candidate, seed: seed) == false { return false }
    // A crossing, a sky event and a small detail share two supporting places.
    if candidate.inSky { return sky == nil && action != .osprey && (crossing == nil || detail == nil) }
    if candidate.isDetail(seed: seed) {
      return detail == nil && (crossing == nil || sky == nil)
        && allowsDetail(LakeActivity(action: candidate, seed: seed))
    }
    guard action == nil else { return false }
    if candidate == .ducks { return sky == nil || detail == nil }
    if candidate == .osprey && sky != nil { return false }
    guard let detail else { return true }
    return LakePose(plan: plan, action: candidate, seed: seed).allowsDetail(detail)
  }

  // The encounter seed keeps reactions stable across dropped frames.
  var beetle: Bool { action == .jetty && plan.warm && hashCell(seed, 50) < 0.8 }
  var pecking: Bool { beetle && (5.1..<5.55).contains(age) && hashCell(seed, 55) < 0.75 }
  var pounce: Bool { action == .jetty && hashCell(seed, 51) < 0.72 }
  var follows: Bool { action == .greeting && hashCell(seed, 53) < 0.8 }
  var jumpAge: Double? {
    if action == .fish && age >= 0.65 { return age - 0.65 }
    if action == .dragonfly && age >= 3 && hashCell(seed, 52) < 0.78 { return age - 3 }
    return nil
  }
  var catYields: Bool { hashCell(seed, 58) < 0.6 }
  var perchProgress: Double {
    guard action == .perch else { return 0 }
    let leave = catYields ? 9.5 : 6.3
    return ease(0.35, 3.35, age) * ease(leave + 3, leave, age)
  }
  static func changesSpot(_ seed: Int) -> Bool {
    SceneEvent.landing(seed) >= 195 && hashCell(seed, 54) < 0.5 && hashCell(seed, 88) < 0.55
  }
  var relocates: Bool { action == .fish && Self.changesSpot(seed) }
  var heronNearSplash: Bool { plan.heron && SceneEvent.byReeds(seed) }
  var heronWatching: Bool {
    guard plan.heron, let jumpAge else { return false }
    return heronNearSplash && (0.9..<2.9).contains(jumpAge)
  }
  var heronStrikes: Bool { heronWatching && hashCell(seed, 54) < 0.5 }
  var stokingFire: Bool {
    action == .wood && age >= 11.6 || action == .chores && (1..<10).contains(age)
  }
  var sillLight: Double {
    guard action == .window && !plan.sill else { return 0 }
    return 0.78 * ease(0, 0.75, age) * ease(5, 4.25, age)
  }

  var passingShadow: Double? {
    guard action == .nightWatch else { return nil }
    let progress = ease(1, 2.6, age) * 0.5 + ease(3.1, 4.7, age) * 0.5
    return 187 + (hashCell(seed, 92) < 0.5 ? 1 : -1) * (10 * progress - 5)
  }

  var roomLight: Double {
    switch action {
    case .nightWatch: 0.82 * ease(0, 1.5, age) * ease(6, 4.3, age)
    case .deer: ease(5.7, 6.1, age) * ease(11, 9, age)
    case .fox: ease(10, 11, age) * ease(18, 16, age)
    case .rowing where earlyReturn: ease(30.8, 33, routeAge) * ease(36, 35, routeAge)
    case .thunder: alarm.map { ease(0.3, 0.6, $0) * ease(2.4, 1.9, $0) } ?? 0
    case .chores: ease(0, 0.7, age) * ease(12, 10, age)
    case .lantern: ease(7, 9, age) * ease(15, 13, age)
    default: 0
    }
  }
  var fisherOutside: Bool {
    switch action {
    case .fox, .deer: doorTime >= 0.4
    case .fish: relocates && doorTime >= 0.4
    case .lantern, .greeting, .wood, .pierFishing, .rowing, .iceFishing, .watering, .feeder:
      doorTime >= 0.4
    default: false
    }
  }

  var status: String {
    if blocked { return "Unavailable · Set matching weather and time" }
    if relocates && age > 3.6 { return age < 6 ? "No bites" : "Find quieter water" }
    if heronWatching { return heronStrikes && (jumpAge ?? 0) >= 1.8 ? "Strike → fish scatter" : "Stalking fish" }
    switch action {
    case .lantern:
      return age < 5 ? "Light lantern" : age < 9 ? "Moth at the door" : "Cat on the sill"
    case .glow: return age < 5 ? "Following fireflies" : age < 7 ? "Frog dives" : "Lights return"
    case .bath: return age < 5.3 ? "Sparrow bathes" : "Drop from the eaves"
    case .chores:
      return age < 2 ? "Light the hearth" : age < 5 ? "Chimney to jetty" : "Open the door"
    case .osprey where !dives: return "Osprey glides past"
    case .fox where age > 11: return plan.frozen ? "Inspect the tracks" : "Look along the bank"
    case .deer where fisherOutside: return "Pause at the door"
    case .iceFishing where slip && routeAge > 19: return "Slippery bank"
    case .thunder: return alarm == nil ? "Storm over the lake" : "Thunder → birds lift"
    case .feeder:
      return age < 5 ? "Fill the tray" : age < 9 ? "Sparrows arrive" : "Seeds on the snow"
    case .iceFishing:
      if doorTime < 7.6 { return "Walk on ice" }
      if doorTime < Self.drillingTime { return age < 10 ? "Open the hole" : "Pack up" }
      return lineStatus(since: Self.drillingTime)
    case .ducks where guarding: return "Mother spreads wings"
    case .ducks where !plan.season.brood: return "Mallard pair"
    case .ducks: return lag > 3 ? "Waiting for duckling" : "Family swims on"
    case .frog where plan.heron && age > 6.7: return "Frog dives → fish scatter"
    case .frog: return age < 3 ? "Frog watches" : age < 4 ? "Leap into reeds" : "Eyes above water"
    case .rowing: return boatStatus
    case .pierFishing: return fishingStatus
    case .wood: return age < 4 ? "Walk to woodpile" : age < 8 ? "Split logs" : "Bring wood home"
    case .perch where age > 6: return catYields ? "Cat backs away" : "Heron gives way"
    case .jetty where age >= 3:
      if !pounce { return "Landing → ignored" }
      if age < 7.05 { return "Landing → stalking" }
      return age < 9.3 ? "Escape → missed pounce" : "Cat returns"
    case .greeting where age >= 1: return follows ? "Door → greeting" : "Door → watching"
    case .dragonfly where age >= 3: return jumpAge == nil ? "Fly → ignored" : "Fly → jump"
    default:
      if let action { return action.rawValue }
      return sky == nil && detail == nil && crossing == nil ? "Rest" : "Background"
    }
  }
}

/// One admission clock for the whole scene. A suspended view never builds up a backlog.
final class LakeSession {
  private var last: Double?
  private var wetSeconds = 0.0
  private var holeSeconds = 0.0
  private var tracks: SnowTrace?
  private var previous: LakeTime?
  private var controls: LakeControls?
  private var pose: LakePose?
  private var visit = 0
  private var index = 0
  private var lastAction: LakeAction?
  private var quietUntil = [Int: Double]()
  private var visitorAfter = 0.0
  private var meteorAfter = 0.0
  private var nextStart = 0.0
  private var elapsed = 0.0

  func sample(
    frame: Frame, time: Double, seeking: Bool = false, paused: Bool = false,
    debug: LakeControls? = nil, flash: Lightning? = nil
  ) -> LakePose {
    var frame = frame
    if debug?.rainAhead == true { frame.incomingWeather = true }
    let forced = debug?.action
    let now = time + Date.timeIntervalBetween1970AndReferenceDate
    let plan = LakePlan(
      frame, now: now,
      showHeron: forced == .fish || forced == .dragonfly || forced == .perch || forced == .frog
        || forced == .wood || forced == .ducks)
    guard time > 0, !seeking else {
      wetSeconds = 0
      holeSeconds = 0
      tracks = nil
      last = nil
      pose = nil
      return LakePose.resting(frame, plan: plan, now: now)
    }
    let previousTime = last
    last = paused ? nil : time
    let change = time - (previousTime ?? time)
    let delta = paused || change < 0 || change > 0.5 ? 0 : min(change, 0.1)
    let old = controls
    controls = debug
    let moved =
      frame.lakeTime != previous
      && !(frame.lakeTime?.liveUntil != nil && previous?.liveUntil != nil
        && frame.lakeTime?.place == previous?.place)
    previous = frame.lakeTime
    let reset =
      moved || old?.restart != debug?.restart || old?.seed != debug?.seed
      || old?.action != forced
    if !frame.frozen || reset {
      tracks = nil
      holeSeconds = 0
    }
    if frame.frozen || reset { wetSeconds = 0 }
    if frame.weather.drops > 0.12 && !frame.frozen { wetSeconds = 6 }
    if forced == .bath || wetSeconds > 0 || pose?.action == .bath && !reset {
      frame.recentRain = true
    }
    let blocked = forced.map { !$0.available(plan, frame) } ?? false
    // A turn retraces the same route. Ice, a seek and a new city invalidate it.
    if var trip = pose, trip.action == .rowing, !reset, !frame.frozen {
      trip.plan = plan
      if !LakeAction.rowing.available(plan, frame), !trip.earlyReturn {
        trip.earlyReturn = true
        // At the fishing spot leave time to reel in before taking up the oar.
        let duration = LakeAction.rowing.duration(seed: trip.seed)
        trip.age = max(trip.age, duration - 15, duration - trip.age)
        trip.remaining = duration - trip.age
        if let detail = trip.detail, !trip.allowsDetail(detail) { trip.detail = nil }
      }
      pose = trip
    }
    if pose == nil || reset || (frame.frozen && pose?.action == .rowing) || pose?.plan != plan
      || (pose?.blocked != blocked && pose?.action != .rowing)
    {
      visit = debug?.seed ?? Int.random(in: 1...1_000_000)
      index = 0
      elapsed = 0
      nextStart = 1.6 + 1.4 * hashCell(visit, 2)
      quietUntil.removeAll(keepingCapacity: true)
      meteorAfter = 0
      visitorAfter = 0
      lastAction = nil
      if forced == nil, let trip = LakePose.outing(frame, plan: plan, now: now, seed: visit) {
        index = 1
        return store(trip)
      }
      if let forced, !blocked {
        index = 1
        return store(
          LakePose(
            plan: plan, action: forced, seed: visit,
            remaining: forced.duration(seed: visit),
            stagedFlash: forced == .thunder))
      }
      return store(
        LakePose(
          plan: plan, remaining: blocked ? 0 : nextStart, blocked: blocked))
    }
    guard var current = pose else { return LakePose(plan: plan) }
    var dt = delta * Double(debug?.speed ?? 1)
    if let debug, let old, !current.blocked {
      dt += Double(debug.steps - old.steps) / 30
      if debug.skips != old.skips {
        let next = current.stops.first { $0 > current.age + 0.0001 }
        dt = next.map { $0 - current.age } ?? current.remaining
        if forced == nil && nextStart > elapsed { dt = min(dt, nextStart - elapsed) }
      }
    }
    if frame.weather.drops <= 0.12 { wetSeconds = max(0, wetSeconds - dt) }
    elapsed += dt
    current.remaining -= dt
    current.age += dt
    if current.crossing?.advance(dt, plan: plan, frame: frame) == false {
      current.crossing = nil
    }
    if current.sky?.advance(dt, plan: plan, frame: frame) == false {
      if current.sky?.action == .meteor { meteorAfter = elapsed + 45 }
      current.sky = nil
    }
    if current.detail?.advance(dt, plan: plan, frame: frame) == false, let detail = current.detail {
      rememberSplash(detail.pose(plan))
      current.detail = nil
    }
    if frame.frozen {
      // The hole outlasts the walk home, even if a new trail replaces the footprints.
      holeSeconds = current.drilledHole ? 15 : max(0, holeSeconds - dt)
      if current.action == .iceFishing || current.action == .snowSlide || current.action == .fox {
        tracks = SnowTrace(action: current.action, time: current.age)
      } else if var trace = tracks {
        trace.fade -= dt * (1 + 6 * frame.weather.flakes + abs(frame.wind) * 0.1) / 14
        tracks = trace.fade <= 0 ? nil : trace
      }
    }
    if current.blocked {
      current.remaining = 0
      return store(current)
    }
    if let action = current.action, action != .rowing, !action.available(plan, frame) {
      current.remaining = 0
    }
    // Only an observed flash can start a storm reaction. Wait through the
    // normal quiet interval before listening for the next one.
    if forced == nil && current.action == nil && LakeAction.thunder.available(plan, frame) {
      if dt > 0 && flash != nil && (index == 0 || current.remaining <= 0) {
        index += 1
        let seed = visit + index * 7919
        return store(
          LakePose(
            plan: plan, action: .thunder, seed: seed,
            remaining: LakeAction.thunder.duration(seed: seed)))
      }
      current.remaining = max(0, current.remaining)
      return store(current)
    }
    if let ended = current.action, current.remaining <= 0.000001 {
      // A background gesture should not lead straight into a second fishing trip.
      lastAction = ended
      if ended.visitor { visitorAfter = elapsed + 65 }
      rememberSplash(current)
      if forced != nil || ended == .thunder {
        return store(LakePose(plan: plan, remaining: 7 + 6 * hashCell(current.seed, 7)))
      }
      current = LakePose(
        plan: plan, crossing: current.crossing, sky: current.sky, detail: current.detail)
    }
    if forced != nil {
      guard current.remaining <= 0.000001 else { return store(current) }
    } else {
      if current.action == nil { current.remaining = max(0, nextStart - elapsed) }
      guard dt > 0, elapsed + 0.000001 >= nextStart else { return store(current) }
    }

    let seed = visit + index * 7919
    index += 1
    let action: LakeAction
    if let forced {
      action = forced
    } else {
      let guest = elapsed >= visitorAfter && hashCell(seed, 81) < 0.08
      func candidates(visitors: Bool) -> [LakeAction] {
        LakeAction.allCases.filter {
          $0.visitor == visitors && $0.available(plan, frame)
            && current.admits($0, seed: seed)
        }
      }
      var options = candidates(visitors: guest)
      if guest && options.isEmpty { options = candidates(visitors: false) }
      if elapsed < meteorAfter { options.removeAll { $0 == .meteor } }
      if elapsed < quietUntil[SceneEvent.landing(seed) / 40, default: 0] {
        options.removeAll { $0 == .fish || $0 == .dragonfly || $0 == .ripples }
      }
      if options.count > 1 { options.removeAll { $0 == lastAction } }
      if options.isEmpty {
        nextStart = elapsed + 3
        if current.action == nil { current.remaining = 3 }
        return store(current)
      }
      action = options[Int(hashCell(seed, 4) * Double(options.count))]
      lastAction = action
      nextStart = elapsed + 7 + 6 * hashCell(seed, 7)
      if current.action == nil { current.remaining = nextStart - elapsed }
      if action.isDetail(seed: seed) {
        current.detail = LakeActivity(action: action, seed: seed)
        return store(current)
      }
      if action.inSky {
        current.sky = LakeActivity(action: action, seed: seed)
        return store(current)
      }
      if action == .ducks {
        current.crossing = LakeActivity(action: action, seed: seed)
        return store(current)
      }
    }
    return store(
      LakePose(
        plan: plan, action: action, seed: seed, remaining: action.duration(seed: seed),
        stagedFlash: forced == .thunder, crossing: current.crossing,
        sky: current.sky, detail: current.detail))
  }

  private func rememberSplash(_ event: LakePose) {
    let x: Int
    switch event.action {
    case .jetty where event.wetPaw: x = 162
    case .frog where event.plan.heron: x = Heron.target
    case .osprey where event.dives: x = 91
    case .ripples: x = SceneEvent.landing(event.seed)
    case _ where event.jumpAge != nil: x = SceneEvent.landing(event.seed)
    default: return
    }
    quietUntil[x / 40] = elapsed + 15
  }

  private func store(_ value: LakePose) -> LakePose {
    var value = value
    value.wetSeconds = value.action == .bath ? max(0, 6 - value.age) : wetSeconds
    value.holeSeconds = holeSeconds
    value.tracks = tracks
    pose = value
    return value
  }
}
