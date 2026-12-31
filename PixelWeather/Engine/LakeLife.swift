import Foundation

/// The forecast clock. A selected hour stays fixed, even during a long visit.
struct LakeTime: Equatable {
  let season: LakeSeason
  let place: Int
  let automatic: Bool
  let instant: Double
  let offset: Int
  let liveUntil: Double?
  let walpurgis: Bool

  init(place: Place, instant: Double, offset: Int, liveUntil: Double?, month: Int, walpurgis: Bool) {
    season = LakeSeason(month: month, latitude: place.latitude)
    automatic = place.automatic
    self.walpurgis = walpurgis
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

  func sameView(as other: LakeTime) -> Bool {
    self == other || (liveUntil != nil && other.liveUntil != nil
      && (place == other.place || (automatic && other.automatic)))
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
    } else if frame.lamp > 0.5 {
      catX = 189
    } else {
      catX = frame.temperature > 28 || hashCell(key, window + 8) >= 0.55 ? 185 : 193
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
  case mallards = "Mallard flock"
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
  case witch = "Witch on a broom"
  case hearth = "Tend the hearth"
  case curtains = "Draw the curtains"
  case nightWatch = "Passing the window"
  case ripples = "Night ripples"

  var isCrossing: Bool { self == .ducks || self == .mallards }
  var inSky: Bool { self == .flock || self == .migration || self == .meteor || self == .witch }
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
    case .nightWatch: (frame.moment.night || plan.sheltered) && frame.weather.storm < 0.5
    case .curtains: plan.sheltered && frame.weather.storm < 0.5
    case .hearth:
      (plan.sheltered || frame.moment.night) && frame.temperature < 16 && frame.weather.storm < 0.5
    case .ripples:
      frame.moment.night && !frame.frozen && !plan.sheltered && frame.temperature > 4
        && hypot(frame.wind, frame.towardViewer) < 5
    case .perch: plan.heron && plan.catX != nil
    case .pierFishing: plan.fishing
    case .wood: plan.daylight && !plan.sheltered && frame.temperature < 16
    case .rowing: plan.fishing && !frame.incomingWeather
    case .ducks, .mallards: plan.daylight && !plan.sheltered && !frame.frozen && frame.temperature > 4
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
    case .witch:
      frame.moment.night && frame.phase != 0 && frame.weather.clear > 0.55
        && frame.moment.moon.map { ($0.opacity ?? 1) > 0.5 } == true
    }
  }

  func jumpStart(_ seed: Int) -> Double? {
    switch self {
    case .fish: 0.65
    case .dragonfly where hashCell(seed, 52) < 0.78: LakePose.flyPass(seed)
    default: nil
    }
  }

  func duration(seed: Int, plan: LakePlan? = nil) -> Double {
    switch self {
    case .jetty: 13
    case .greeting: 9.5 + 2.5 * hashCell(seed, 190)
    case .cat: 3.8
    case .fish: LakePose.changesSpot(seed) ? 13 : 3.85
    case .dragonfly: LakePose.flyPass(seed) + 3.2
    case .roof: RoofBird(seed: seed).duration
    case .flock: Flock.duration(seed: seed)
    case .window: 5 + 1.8 * hashCell(seed, 178)
    case .perch: HeronTrip(seed: seed).duration
    case .pierFishing: (LakePose.leavesBucket(seed) ? 39 : 21) + FishingTrip(seed: seed).extra
    case .wood: Woodcutting(seed: seed).duration(heron: plan?.heron ?? true)
    case .rowing: 36 + FishingTrip(seed: seed).extra
    case .mallards: MallardFlock(seed: seed).duration
    case .ducks: (plan?.season.brood ?? true) && LakePose.waitsForYoung(seed) ? 87 : 81
    case .frog: (LakePose.frogJumps(seed) ? 9 : 6) + LakePose.frogDelay(seed)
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
    case .witch: WitchSprite.duration
    case .hearth: 8
    case .curtains: 7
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
  var frogOnRight = false
  var initialFrame: Frame?
  var takeoff: Double?

  func pose(_ plan: LakePlan) -> LakePose {
    LakePose(plan: plan, action: action, seed: seed, age: age, frogOnRight: frogOnRight,
      initialFrame: initialFrame)
  }

  mutating func advance(_ dt: Double, plan: LakePlan, leaving: Bool = false) -> Bool {
    // Keep families together. Adult flocks can lift off once they have landed.
    if leaving && action == .mallards && takeoff == nil {
      takeoff = max(age, MallardFlock(seed: seed).fliesIn ? 5 : 0)
    }
    let hurry = leaving && action == .ducks && !LakePose.broodEncounter.contains(age)
    age += dt * (hurry ? 2.5 : 1)
    return age < action.duration(seed: seed, plan: plan)
  }
}

/// Between encounters the cat can walk to the cabin and the heron can
/// leave the reeds. Neither starts another encounter on the way home.
struct LakeRelocation: Equatable {
  let from, to: LakePlan
  var age = 0.0
  init?(from: LakePlan, to: LakePlan) {
    guard from.catX != to.catX || from.heron != to.heron else { return nil }
    self.from = from
    self.to = to
  }

  var duration: Double { from.heron != to.heron ? 5.2 : walk + 0.6 }
  private var walk: Double { Double(abs((from.catX ?? 208) - (to.catX ?? 208))) / 10 }
  var cat: LakePose.CatLocation {
    let t = age - (from.catX == nil ? 0.45 : 0)
    if t < 0 { return from.sill && age < 0.15 ? .sill : .inside }
    if t < walk {
      let x = mix(Double(from.catX ?? 208), Double(to.catX ?? 208), t / walk)
      return .path(Int(x.rounded()))
    }
    if let x = to.catX { return .path(x) }
    return to.sill && (from.sill || t >= walk + 0.4) ? .sill : .inside
  }

  var walking: Bool {
    let t = age - (from.catX == nil ? 0.45 : 0)
    return t >= 0 && t < walk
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
  var skipWelcome = false
  var frogOnRight = false
  var wetSeconds = 0.0
  var holeSeconds = 0.0
  // Idle movements continue across changes of the foreground actor.
  var idleTime: Double?
  var tracks: SnowTrace?
  var crossing: LakeActivity?
  var sky: LakeActivity?
  var detail: LakeActivity?
  var initialFrame: Frame?
  var relocation: LakeRelocation?

  var occupied: Bool { action != nil || crossing != nil || sky != nil || detail != nil }

  var duckPose: LakePose? { action?.isCrossing == true ? self : crossing?.pose(plan) }
  var skyPose: LakePose? { action?.inSky == true ? self : sky?.pose(plan) }

  var waterPose: LakePose {
    guard let detail, detail.action != .cat, detail.action != .roof else { return self }
    var water = detail.pose(plan)
    water.crossing = crossing
    water.idleTime = idleTime
    return water
  }

  // The cat watches the whole fishing wait and may follow the bucket afterwards.
  static func pierCatTime(_ seed: Int) -> Range<Double> {
    4..<((leavesBucket(seed) ? 27.5 : 18) + FishingTrip(seed: seed).extra)
  }

  // Check both start orders. Reserve the cat and sparrow before the boat returns.
  fileprivate func allowsDetail(_ event: LakeActivity) -> Bool {
    guard let action else { return true }
    let finish = age + (event.action.duration(seed: event.seed) - event.age)
    let end = routeTime(finish)
    let age = routeAge
    switch event.action {
    case .cat:
      switch action {
      case .rowing: return !earlyReturn && (end <= 26 || age >= 34)
      case .pierFishing: return !Self.pierCatTime(seed).overlaps(self.age..<finish)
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
    if candidate.isCrossing {
      guard sky == nil || detail == nil else { return false }
      let swim = LakePose(plan: plan, action: candidate, seed: seed)
      if let action, !swim.canShareLake(with: action, seed: self.seed, elapsed: age) { return false }
      guard let detail else { return true }
      return swim.canShareLake(with: detail.action, seed: detail.seed, elapsed: detail.age)
    }
    guard action == nil else { return false }
    if candidate == .osprey && sky != nil { return false }
    guard let detail else { return true }
    return LakePose(plan: plan, action: candidate, seed: seed).allowsDetail(detail)
  }

  // The encounter seed keeps reactions stable across dropped frames.
  var beetle: Bool { action == .jetty && plan.warm && hashCell(seed, 50) < 0.8 }
  var pecking: Bool { beetle && pecks.active(at: age, for: 0.22) }
  var pounce: Bool { action == .jetty && hashCell(seed, 51) < 0.72 }
  var follows: Bool { action == .greeting && hashCell(seed, 53) < 0.8 }
  var secondSplash: Double? {
    guard action == .fish, !relocates, !heronNearSplash, hashCell(seed, 159) < 0.26 else { return nil }
    return 2.1 + 0.65 * hashCell(seed, 160)
  }

  static func flyPass(_ seed: Int) -> Double {
    2.7 + 0.85 * hashCell(seed, 161) + (hashCell(seed, 162) < 0.4 ? 1.8 : 0)
  }

  var jumpAge: Double? {
    guard let start = action?.jumpStart(seed), age >= start else { return nil }
    return age - start
  }
  var flushedHeron: Bool { action == .wood && plan.heron && Woodcutting(seed: seed).startlesBirds }
  var heronTrip: HeronTrip { HeronTrip(seed: seed) }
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
    action == .wood && age >= Woodcutting(seed: seed).home - 0.4
      || action == .hearth && (2.4..<7.2).contains(age)
      || action == .chores && (1..<10).contains(age)
  }
  var sillLight: Double {
    if plan.sill { return 0.5 }
    guard action == .window else { return 0 }
    let end = LakeAction.window.duration(seed: seed)
    return 0.78 * ease(0, 0.75, age) * ease(end, end - 0.75, age)
  }

  var curtain: Double {
    guard action == .curtains else { return 0 }
    let open = 3.2 + 1.45 * hashCell(seed, 179)
    return ease(1, 2.4, age) * ease(open + 1.3, open, age)
  }

  var windowPause: Double {
    hashCell(seed, 180) < 0.33 ? 0 : 0.5 + 1.5 * hashCell(seed, 181)
  }

  var passingShadow: Double? {
    if action == .hearth { return 182 + 10 * ease(0.4, 2.4, age) }
    guard action == .nightWatch else { return nil }
    let start = 3 - windowPause / 2
    let progress = windowPause == 0 ? ease(1, 5, age)
      : 0.5 * (ease(0.65, start, age) + ease(6 - start, 5.35, age))
    return 187 + (hashCell(seed, 92) < 0.5 ? 1 : -1) * (10 * progress - 5)
  }

  var roomLight: Double {
    switch action {
    case .nightWatch: 0.82 * ease(0, 1.2, age) * ease(6, 4.8, age)
    case .curtains: 0.9 * ease(0, 1, age) * ease(7, 6, age)
    case .hearth: 0.78 * ease(0, 0.8, age) * ease(4, 2.4, age)
    case .deer: ease(deerAlert, deerAlert + 0.4, age) * ease(11, 9, age)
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
    case .glow where !chasing: return "Watching fireflies"
    case .glow: return age < 5 ? "Following fireflies" : age < 7 ? "Frog dives" : "Lights return"
    case .bath: return age < dropTime ? "Sparrow bathes" : "Drop from the eaves"
    case .chores:
      return age < 2 ? "Light the hearth" : age < 5 ? "Chimney to jetty" : "Open the door"
    case .osprey where !dives: return "Osprey glides past"
    case .fox where age > 11: return plan.frozen ? "Inspect the tracks" : "Look along the bank"
    case .deer where fisherOutside: return "Pause at the door"
    case .iceFishing where slip && routeAge > 19: return "Slippery bank"
    case .thunder:
      if alarm == nil { return "Storm over the lake" }
      return startledBirds > 0 ? "Thunder → birds lift" : "Watching the storm"
    case .feeder:
      if age < 5 { return "Fill the tray" }
      if feederBirds == 1 { return "Lone sparrow" }
      return age < spillTime ? "Sparrows arrive" : "Seeds on the snow"
    case .iceFishing:
      if doorTime < 7.6 { return "Walk on ice" }
      if doorTime < Self.drillingTime { return age < 10 ? "Open the hole" : "Pack up" }
      return lineStatus(since: Self.drillingTime)
    case .mallards:
      let flock = MallardFlock(seed: seed)
      if age >= flock.takeoff { return "Taking off" }
      if flock.fliesIn && age < 5 { return age < 3.6 ? "Flying in" : "Landing" }
      return "Swimming"
    case .ducks where guarding: return "Mother spreads wings"
    case .ducks where !plan.season.brood: return "Mallard pair"
    case .ducks: return lag > 3 ? "Waiting for duckling" : "Family swims on"
    case .frog where !leaps && frogTime >= 3: return "Insect escapes"
    case .frog where frogNearHeron && frogTime > 6.7: return "Frog dives → fish scatter"
    case .frog: return frogTime < 3 ? "Frog watches" : frogTime < 4 ? "Leap into reeds" : "Eyes above water"
    case .rowing: return boatStatus
    case .pierFishing: return fishingStatus
    case .wood:
      let logs = Woodcutting(seed: seed)
      if flushedHeron && age >= logs.home {
        return age < logs.heronLanding ? "Heron returns" : "Back in the shallows"
      }
      if age < Woodcutting.arrival { return "Walk to woodpile" }
      if age >= logs.leave { return age < logs.home ? "Bring wood home" : "Tend the fire" }
      let log = logs.log(at: age)
      if age < log.start + 0.8 { return "Set the log" }
      return age < log.split ? "Split logs" : "Gather firewood"
    case .perch: return heronTrip.status(at: age)
    case .jetty where age >= 3:
      if !pounce { return "Landing → ignored" }
      if age < 7.05 { return "Landing → stalking" }
      return age < 9.3 ? "Escape → missed pounce" : "Cat returns"
    case .greeting where age >= 1: return follows ? "Door → greeting" : "Door → watching"
    case .dragonfly where age >= Self.flyPass(seed): return jumpAge == nil ? "Fly → ignored" : "Fly → jump"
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
  private var woodAfter = 0.0
  private var roofAfter = 0.0
  private var lastRoofBehavior: RoofBird.Behavior?
  private var meteorAfter = 0.0
  private var witchAfter = 0.0
  private var nextStart = 0.0
  private var elapsed = 0.0

  func sample(
    frame: Frame, time: Double, seeking: Bool = false, paused: Bool = false,
    debug: LakeControls? = nil, flash: Lightning? = nil, transitioning: Bool = false
  ) -> LakePose {
    var frame = frame
    if debug?.rainAhead == true { frame.incomingWeather = true }
    let forced = debug?.action
    let now = time + Date.timeIntervalBetween1970AndReferenceDate
    let proposed = LakePlan(
      frame, now: now,
      showHeron: forced == .fish || forced == .dragonfly || forced == .perch || forced == .frog
        || forced == .wood || forced == .ducks)
    var plan = proposed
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
    let moved = frame.lakeTime != previous
      && !(previous.map { frame.lakeTime?.sameView(as: $0) == true } ?? false)
    previous = frame.lakeTime
    let reset =
      moved || old?.restart != debug?.restart || old?.seed != debug?.seed
      || old?.action != forced
    // Weather gates admissions. An actor already on screen owns its route
    // and supporting cast through the last step, even across a forecast update.
    if !reset, forced == nil, var current = pose {
      if !transitioning && !current.occupied && current.relocation == nil {
        current.relocation = LakeRelocation(from: current.plan, to: proposed)
        if current.relocation == nil { current.plan = proposed }
      }
      plan = current.plan
      pose = current
    }
    if !plan.frozen || reset {
      tracks = nil
      holeSeconds = 0
    }
    if plan.frozen || reset { wetSeconds = 0 }
    if frame.weather.drops > 0.12 && !plan.frozen { wetSeconds = 6 }
    if forced == .bath || wetSeconds > 0 || pose?.action == .bath && !reset {
      frame.recentRain = true
    }
    let blocked = forced.map { !$0.available(plan, frame) } ?? false
    // A turn retraces the same route. Keep the water open until the boat docks.
    if var trip = pose, trip.action == .rowing, !reset, !plan.frozen {
      trip.plan = plan
      // A late warning must not replace the homeward journey or the meeting on the jetty.
      if !LakeAction.rowing.available(proposed, frame), !trip.earlyReturn, trip.routeAge < 22,
        FishingTrip(seed: trip.seed).bite(at: trip.age - 14) == nil
      {
        trip.earlyReturn = true
        // At the fishing spot leave time to reel in before taking up the oar.
        let duration = LakeAction.rowing.duration(seed: trip.seed)
        trip.age = max(trip.age, duration - 15, duration - trip.age)
        trip.remaining = duration - trip.age
        // Keep active gestures on their own clocks. If there is no time for the cat
        // to finish and walk to the jetty, let it stay home for this landing.
        let busy = trip.detail.flatMap { event in
          event.action == .cat ? event.action.duration(seed: event.seed) - event.age : nil
        } ?? 0
        trip.skipWelcome = trip.routeAge + busy > 26
      }
      pose = trip
    }
    if pose == nil || reset || (plan.frozen && pose?.action == .rowing) || pose?.plan != plan
      || (pose?.blocked != blocked && pose?.action != .rowing)
    {
      visit = debug?.seed ?? Int.random(in: 1...1_000_000)
      index = 0
      elapsed = 0
      nextStart = 1.6 + 1.4 * hashCell(visit, 2)
      quietUntil.removeAll(keepingCapacity: true)
      meteorAfter = 0
      witchAfter = 0
      visitorAfter = 0
      woodAfter = 0
      roofAfter = 0
      lastRoofBehavior = nil
      lastAction = nil
      if forced == nil, let trip = LakePose.outing(frame, plan: plan, now: now, seed: visit) {
        index = 1
        return store(trip)
      }
      if let forced, !blocked {
        index = 1
        return store(rehearsal(forced, seed: visit, plan: plan))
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
    if var move = current.relocation {
      move.age += dt
      if move.age >= move.duration {
        current.plan = move.to
        current.relocation = nil
      } else {
        current.relocation = move
      }
      return store(current)
    }
    current.remaining -= dt
    current.age += dt
    if let action = current.action, action == .pierFishing || action == .iceFishing,
      !action.available(proposed, frame), !current.earlyReturn
    {
      // Skip only the stationary wait. Keep the cast, reeling and walk home.
      let hold = action == .pierFishing ? 9.0 : 10.0
      let cast = action == .pierFishing ? 6.7 : LakePose.drillingTime
      let trip = FishingTrip(seed: current.seed)
      let end = hold + trip.extra
      if current.age >= hold && current.age < end && trip.bite(at: current.age - cast) == nil {
        current.remaining -= end - current.age
        current.age = end
        current.earlyReturn = true
      }
    }
    let leaving = current.crossing.map { !$0.action.available(proposed, frame) } ?? false
    if current.crossing?.advance(dt, plan: plan, leaving: leaving) == false {
      current.crossing = nil
    } else if let flock = current.crossing, flock.action == .mallards,
      flock.age >= current.mallardRoute.duration
    {
      current.crossing = nil
    }
    if current.sky?.advance(dt, plan: plan) == false {
      if current.sky?.action == .meteor { meteorAfter = elapsed + 45 }
      if current.sky?.action == .witch {
        witchAfter = elapsed + (frame.lakeTime?.walpurgis == true ? 30 : 120)
      }
      current.sky = nil
    }
    if current.detail?.advance(dt, plan: plan) == false, let detail = current.detail {
      if detail.action == .roof {
        let bird = RoofBird(seed: detail.seed)
        roofAfter = elapsed + bird.cooldown
        lastRoofBehavior = bird.behavior
      }
      rememberSplash(detail.pose(plan))
      current.detail = nil
    }
    if plan.frozen {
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
    let settling = transitioning || plan != proposed
    // Only an observed flash can start a storm reaction. Wait through the
    // normal quiet interval before listening for the next one.
    if forced == nil && !settling && !current.occupied && LakeAction.thunder.available(plan, frame) {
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
      if ended == .wood { woodAfter = elapsed + Woodcutting(seed: current.seed).cooldown }
      rememberSplash(current)
      if forced != nil || ended == .thunder {
        return store(LakePose(plan: plan, remaining: 7 + 6 * hashCell(current.seed, 7)))
      }
      current = LakePose(
        plan: plan, crossing: current.crossing, sky: current.sky, detail: current.detail)
    }
    if settling {
      if current.action == nil { current.remaining = max(0, nextStart - elapsed) }
      return store(current)
    }
    if forced != nil {
      guard current.remaining <= 0.000001 else { return store(current) }
    } else {
      if current.action == nil { current.remaining = max(0, nextStart - elapsed) }
      guard dt > 0, elapsed + 0.000001 >= nextStart else { return store(current) }
    }

    let roll = visit + index * 7919
    index += 1
    let action: LakeAction
    let seed: Int
    if let forced {
      return store(rehearsal(forced, seed: roll, plan: plan))
    } else {
      let guest = elapsed >= visitorAfter && hashCell(roll, 81) < 0.08
      // Both kinds of swim share the original crossing probability.
      let crossing: LakeAction = hashCell(roll, 231) < 0.5 ? .mallards : .ducks
      func candidates(visitors: Bool) -> [LakeActivity] {
        LakeAction.allCases.compactMap { candidate in
          guard candidate.visitor == visitors, candidate.available(plan, frame) else { return nil }
          if candidate == .wood && elapsed < woodAfter { return nil }
          if candidate == .witch {
            let chance = frame.lakeTime?.walpurgis == true ? 1.0 : frame.phase == 4 ? 0.25 : 0.05
            if elapsed < witchAfter || hashCell(roll, 232) >= chance { return nil }
          }
          if candidate.isCrossing && candidate != crossing { return nil }
          // Try one alternate encounter before dropping a blocked jump. The same
          // seed drives the landing, the heron, the fisher and the quiet patch.
          var id = roll
          if candidate == .roof {
            guard elapsed >= roofAfter else { return nil }
            // Pick the behavior before checking whether the whole visit fits.
            while RoofBird(seed: id).behavior == lastRoofBehavior { id += 1 }
          }
          if let ducks = current.duckPose, !ducks.clearsJump(candidate, seed: id) { id += 1 }
          guard current.admits(candidate, seed: id) else { return nil }
          if candidate == .fish || candidate == .dragonfly || candidate == .ripples {
            if elapsed < quietUntil[SceneEvent.landing(id) / 40, default: 0] { return nil }
          }
          return LakeActivity(action: candidate, seed: id, initialFrame: frame)
        }
      }
      var options = candidates(visitors: guest)
      if guest && options.isEmpty { options = candidates(visitors: false) }
      if elapsed < meteorAfter { options.removeAll { $0.action == .meteor } }
      if options.count > 1 { options.removeAll { $0.action == lastAction } }
      if options.isEmpty {
        nextStart = elapsed + 3
        if current.action == nil { current.remaining = 3 }
        return store(current)
      }
      let selected = options[Int(hashCell(roll, 4) * Double(options.count))]
      action = selected.action
      seed = selected.seed
      lastAction = action
      nextStart = elapsed + 7 + 6 * hashCell(seed, 7)
      if current.action == nil { current.remaining = nextStart - elapsed }
      if action.isDetail(seed: seed) {
        current.detail = selected
        // Choose the bank once so the frog cannot switch sides mid-leap.
        if action == .frog && plan.heron && elapsed < quietUntil[Heron.target / 40, default: 0] {
          current.detail?.frogOnRight = true
        }
        return store(current)
      }
      if action.inSky {
        current.sky = selected
        return store(current)
      }
      if action.isCrossing {
        current.crossing = selected
        return store(current)
      }
    }
    return store(
      LakePose(
        plan: plan, action: action, seed: seed, remaining: action.duration(seed: seed, plan: plan),
        crossing: current.crossing,
        sky: current.sky, detail: current.detail, initialFrame: frame))
  }

  private func rehearsal(_ action: LakeAction, seed: Int, plan: LakePlan) -> LakePose {
    var pose = LakePose(
      plan: plan, action: action, seed: seed, remaining: action.duration(seed: seed, plan: plan),
      stagedFlash: action == .thunder)
    // Rehearse both the dive and the harmless high pass with ducks already afloat.
    if action == .osprey {
      let flock = MallardFlock(seed: seed)
      pose.crossing = LakeActivity(action: .mallards, seed: seed, age: flock.midLake)
    }
    return pose
  }

  private func rememberSplash(_ event: LakePose) {
    let x: Int
    switch event.action {
    case .jetty where event.wetPaw: x = 162
    case .frog where event.frogNearHeron && event.leaps: x = Heron.target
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
    value.idleTime = elapsed + 45 * hashCell(visit, 217)
    value.tracks = tracks
    pose = value
    return value
  }
}

extension LakePose {
  // Debug resolves key poses from the same visit as the renderer.
  var stops: [Double] {
    guard let action else { return [] }
    let outbound: [Double]
    let start: Double
    var home: [Double]
    switch action {
    case .flock: return [5, 10, 15]
    case .perch: return heronTrip.stops
    case .snowSlide: return [0.6, 1.45, 1.7, 2.1, 3.2]
    case .osprey:
      return dives ? [1.6, 2.38, 3.9, 4.5, 5.2, 5.72, 5.8, 5.96, 6.3, 8.5] : [1.6, 2.38, 3.9, 6.3, 8.5]
    case .migration: return [4, 9, 14, 18]
    case .feeder:
      return [2, 4.5, 6, 8] + (feederBirds > 1 ? [spillTime + 0.2] : []) + [11, 13.5]
    case .thunder: return [0.85, 1.4, 1.85, 2.45, 3.25, 4.15]
    case .glow: return [1, 3, 5, 5.7, 6.3, 9.3]
    case .meteor: return [0.4, 0.7]
    // The Moonlight rehearsal crosses the disk at 6.5 s or 8.5 s, depending on direction.
    case .witch: return [3, 5, 6.5, 8.5, 10, 12]
    case .hearth: return [1, 2.6, 4, 6.5]
    case .curtains: return [1, 2.2, 4, 5.8]
    case .nightWatch: return [1, 2.4, 3.5, 5]
    case .fish:
      let jump = [0.99, 1.33, 1.85, 2.5, 3.15]
      if relocates { return jump + [5, 7.5, 9, 11.5] }
      if let echo = secondSplash { return [0.99, 1.33, 1.85, echo + 0.25, 3.15] }
      return jump
    case .jetty:
      return [3.2, 5] + (beetle ? pecks.stops(after: 0.1) : []) + [6.8, 7.45, 8.5, 11]
    case .cat: return [0.4, 1.2] + washing.stops(after: 0.09) + [3.6]
    case .fox: return [2, 4.5] + sniffs.stops(after: 0.25) + [8, 10.2, 12.5, 14.6, 16]
    case .deer:
      return [2, 4.5] + (plan.frozen ? [] : drinks.stops(after: 0.1)) + [deerAlert, 7.6, 8.5, 10]
    case .owl:
      return [1.2, 2.75, 2.95, 3.1] + blinks.stops(after: 0.08) + [6.99, 7.1, 7.2, 7.5, 9.5]
    case .watering: return [1.5, 3.9, 4.6, canChange + 0.2, 6.6, 9]
    case .chores: return [1, 2.4, 4.6, catOut + 0.2, sparrowExit + 0.2, 10]
    case .greeting: return [0.6, greetingStart + 0.5, 5, greetingEnd + 1, greetingEnd + 3]
    case .bath:
      return baths.stops(after: 0.1) + [dropTime - 0.1, dropTime + 0.3, 7.4]
    case .nest: return [2, 4.7] + twigTaps.stops(after: 0.12) + [6.5, 8.5]
    case .window: return [0.4, windowStart + 0.2, windowEnd + 0.2, action.duration(seed: seed) - 0.3]
    case .ripples: return surfacing.stops(after: 0.35)
    case .lantern: return [2, 4] + mothVisits.stops(after: 0) + [7.8, 10, 13]
    case .mallards: return MallardFlock(seed: seed).stops
    case .ducks:
      let wait: [Double] = straggler ? [32, 33.5, 34, 36, 39, 84] : []
      let feed = (0..<meals).map { sipTime($0) + 0.75 }
      return ([4, 28, 69, 78] + wait + feed).sorted()
    case .dragonfly:
      let pass = Self.flyPass(seed)
      let hover: [Double] = pass > 4 ? [2.4, 3.1] : []
      return hover + [-0.6, 0.34, 0.68, 1.2, 1.85].map { $0 + pass }
    case .frog:
      let times = leaps ? [1.2, 2.8, 3.35, 4.1, 5.2, 6.5, 7.4] : [1.2, 2.8, 3.5, 4.7, 5.2]
      return times.map { $0 < 2.4 ? $0 : $0 + Self.frogDelay(seed) }
    case .wood:
      let logs = Woodcutting(seed: seed)
      var times = [2, Woodcutting.arrival + 0.4, logs[0].first - 0.45]
      for i in 0..<logs.count {
        let log = logs[i]
        times += (0..<log.blows).map { log.hit($0) + 0.12 }
      }
      times += [logs.leave - 0.5, logs.home - 2, logs.home + 0.5]
      if flushedHeron {
        times += [logs.alarm + 0.5, logs.heronLaunch + 0.4,
                  logs.heronLanding - 2, logs.heronLanding - 0.4, logs.heronLanding + 0.2]
      }
      return times.sorted()
    case .roof: return RoofBird(seed: seed).stops
    case .rowing:
      outbound = [3, 5.5, 6.1, 10, 14.4]
      start = 14
      home = [25, 27.5, 29.8, 31, 31.7, 32.3, 34]
    case .pierFishing:
      outbound = [0.6, 4, 8]
      start = 6.7
      home = [16, 20]
      if bucket { home += [21.7, 22.8, 23.45, 24.2, 26, 31, 35] }
    case .iceFishing:
      outbound = [2, 5, 7.6, 9.2]
      start = Self.drillingTime
      home = [14.5, 17.5, 19.5, 20.1, 21]
    }
    let trip = FishingTrip(seed: seed)
    let bites = (0..<trip.count).flatMap { index in
      let time = start + trip[index].time
      return [time + 0.2, time + 1.1]
    }
    return outbound + bites + home.map { $0 + trip.extra }
  }
}
