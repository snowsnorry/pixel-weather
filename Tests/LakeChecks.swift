import Foundation

private extension LakePose {
  var events: [LakeActivity] {
    [action.map { LakeActivity(action: $0, seed: seed, age: age) }, sky, crossing, detail].compactMap { $0 }
  }
}

private func ignoreFinePixel(_: Int, _: Int, _: Int, _: Double) {}

private func checkRoofVisits() {
  // Few eligible events on the ice make back-to-back roof visits especially likely.
  let winter = DebugScene.Preset.ice.scene.makeDay().frame(at: 12)
  var delays = Set<Int>()
  var returns = 0
  for seed in 1...16 {
    let session = LakeSession()
    var controls = LakeControls(seed: seed, speed: 0)
    var previous: RoofBird?
    var allowedAfter = 0.0
    for tick in 0...3000 {
      controls.steps = tick * 3
      let pose = session.sample(frame: winter, time: 1, debug: controls)
      guard let event = pose.detail, event.action == .roof, event.age == 0 else { continue }
      let bird = RoofBird(seed: event.seed)
      let now = Double(tick) / 10
      precondition((20...35).contains(bird.cooldown))
      precondition(now >= allowedAfter && bird.behavior != previous?.behavior)
      if previous != nil { returns += 1 }
      allowedAfter = now + bird.duration + bird.cooldown
      previous = bird
      delays.insert(Int(bird.cooldown))
    }
  }
  precondition(returns > 16 && delays.count >= 10)
}

private func checkFirewood() {
  // Cold, overcast and breezy leaves few alternatives to another wood run.
  var scene = DebugScene()
  scene.conditions = .init(kind: .cloud, temperature: 12, cloud: 100, speed: 6)
  let frame = scene.makeDay().frame(at: 12)
  let plan = LakePlan(frame)
  let grid = SceneGrid()
  var delays = Set<Int>(), lengths = Set<Int>()
  var returns = 0
  for seed in 1...24 {
    let session = LakeSession()
    var controls = LakeControls(seed: seed, speed: 0)
    var allowedAfter = 0.0
    for tick in 0...4000 {
      controls.steps = tick * 3
      let pose = session.sample(frame: frame, time: 1, debug: controls)
      guard pose.action == .wood && pose.age == 0 else { continue }
      let visit = Woodcutting(seed: pose.seed)
      let now = Double(tick) / 10
      precondition((60...120).contains(visit.cooldown) && now >= allowedAfter)
      if allowedAfter > 0 { returns += 1 }
      allowedAfter = now + pose.remaining + visit.cooldown
      delays.insert(Int(visit.cooldown))
      lengths.insert(Int(visit.leave - Woodcutting.arrival))
    }
  }
  precondition(returns > 12 && delays.count > 10 && lengths.count > 10)

  var counts = Set<Int>(), blows = Set<Int>()
  for seed in 0..<128 {
    let visit = Woodcutting(seed: seed)
    counts.insert(visit.count)
    precondition((21.6...49.5).contains(visit.leave - Woodcutting.arrival))
    var hits = [Double]()
    for i in 0..<visit.count {
      let log = visit[i]
      let pause = log.first - 1.25 - (log.start + 0.8)
      precondition((0.1...0.4).contains(pause))
      blows.insert(log.blows)
      hits += (0..<log.blows).map(log.hit)
      precondition(visit.log(at: log.split).start == log.start)
    }
    precondition(hits.contains { abs($0 + 0.2 - visit.alarm) < 0.001 })
    precondition(zip(hits, hits.dropFirst()).allSatisfy { $1 - $0 >= 1.6 })
    func sample(_ time: Double) -> (sprite: [String], chip: Bool, blade: Int?, wood: Set<Int>) {
      let pose = LakePose(plan: plan, action: .wood, seed: seed, age: time)
      var rows = [String](), chip = false
      var blade: Int?
      var wood = Set<Int>()
      pose.drawFisher(grid: grid, dark: false, boat: nil,
        fine: { x, y, color, _ in
          precondition((400..<480).contains(x) && y < grid.shore * 2)
          if color == 0xf5c384 { chip = true }
          if color == 0xb7d2cb { blade = max(blade ?? y, y) }
          if color == 0xffdc92 { wood.insert(x) }
        },
        figure: { sprite, _, _, _ in rows = sprite.rows },
        pixel: { _, _, color, _ in
          precondition(color != 0xf5c384 && color != 0xb7d2cb)
        })
      precondition(!pose.stokingFire)
      return (rows, chip, blade, wood)
    }
    for time in hits {
      let raised = sample(time - 0.45), struck = sample(time + 0.1)
      precondition(sample(time - 0.9).sprite == FisherSprite.axeLift.rows)
      precondition(raised.sprite == FisherSprite.chop.rows && !raised.chip)
      precondition(struck.sprite == FisherSprite.reach.rows && struck.chip)
      precondition(raised.blade! < struck.blade!)
      precondition(struck.blade == 2 * (grid.shore - 3) + 1 - 7)
      precondition(raised.wood.contains(455) && raised.wood.contains(456))
    }
    precondition(sample(visit.leave - 0.5).sprite == FisherSprite.low.rows)
    precondition(sample(visit.leave + 1).wood.count == 2)
    let fire = LakePose(plan: plan, action: .wood, seed: seed, age: visit.home + 0.5)
    precondition(fire.stokingFire && !fire.fisherOutside)
  }
  precondition(counts == Set(3...6) && blows == [2, 3])
}

func checkLakeLife() {
  let day = DebugScene.Preset.summer.scene.makeDay()
  let noon = day.frame(at: 12)
  checkWeatherChanges(day)
  checkReedsAndMallards(noon)
  checkMallardFlock(noon)
  checkQuietReeds()
  checkAutomaticCrossing(noon)
  checkRoofVisits()
  checkFirewood()
  checkStartOrder(LakePlan(noon, showHeron: true))
  let night = day.frame(at: 0)
  let plan = LakePlan(noon)
  let extra = FishingTrip(seed: 21).extra
  let grid = SceneGrid()
  precondition(plan.catX != nil && plan.fishing && plan.warm)
  precondition(LakePlan(night).catX == nil)
  precondition(day.frame(at: 24).lakeTime?.instant == day.samples.last?.time)
  var samples = Array(day.samples.prefix(2))
  samples[0].time += 1800
  let short = Day(day.data, samples: samples)
  precondition(short.frame(at: 0.5).lakeTime?.instant == samples[0].time + 900)
  let single = Day(day.data, samples: [samples[1]])
  precondition(single.frame(at: 8).lakeTime?.instant == samples[1].time)

  var controls = LakeControls(action: .jetty, seed: 21, speed: 0)
  let session = LakeSession()
  func draw(_ t: Double, _ frame: Frame = noon, seeking: Bool = false, paused: Bool = false)
    -> LakePose
  {
    session.sample(frame: frame, time: t, seeking: seeking, paused: paused, debug: controls)
  }
  let first = draw(1)
  precondition(first.pounce && first.age == 0)
  precondition(draw(1) == first && draw(999) == first)
  controls.steps += 1
  precondition(draw(999).age == 1.0 / 30)
  for stop in first.stops {
    controls.skips += 1
    let frame = draw(999)
    precondition(abs(frame.age - stop) < 0.0001 && frame == draw(999))
  }
  controls.restart += 1
  precondition(draw(999) == first)
  controls.speed = 1
  precondition(draw(999.05).age > 0)
  let cover = draw(999.1, paused: true)
  precondition(draw(999.2, paused: true) == cover && draw(1400) == cover)
  precondition(draw(1400.1, night, seeking: true) == LakePose(plan: LakePlan(night)))
  precondition(draw(1400.2, seeking: true) == LakePose(plan: plan))
  precondition(draw(1400.3) == first)
  precondition(draw(0) == LakePose(plan: plan))
  controls.action = .fish
  var ice = noon
  ice.frozen = true
  precondition(draw(2, ice).blocked && !draw(2, ice).plan.heron)
  precondition(!LakeAction.jetty.available(LakePlan(ice), ice))
  precondition(LakeAction.greeting.available(LakePlan(ice), ice))
  let unavailable = draw(2, night)
  precondition(unavailable.blocked)
  controls.skips += 1
  precondition(draw(2, night) == unavailable)
  precondition(draw(2).plan.heron)
  controls.action = .dragonfly
  let fly = draw(2)
  let pass = LakePose.flyPass(fly.seed)
  for stop in fly.stops {
    controls.skips += 1
    let pose = draw(2)
    precondition(pose.heronStrikes == (stop >= pass + 0.9))
    precondition((pose.jumpAge == nil) == (stop < pass))
  }
  precondition(draw(2, ice).blocked)
  var storm = noon
  storm.weather = Blend(storm: 1, drops: 1)
  precondition(LakeAction.allCases.filter { $0.available(LakePlan(storm), storm) } == [.thunder])

  // A fresh run through the same hour is independent of the forecast cursor.
  controls = LakeControls(seed: 21, speed: 1)
  let liveStart = draw(100)
  var visible = liveStart
  for i in 1...100 {
    visible = draw(100 + Double(i) / 30)
    if !visible.events.isEmpty { break }
  }
  precondition(visible.events.first?.seed == 21)
  precondition(draw(200) == visible)
  _ = draw(201, night, seeking: true)
  controls.seed = 22
  let revisit = draw(202)
  precondition(revisit.plan == liveStart.plan && revisit.remaining != liveStart.remaining)
  controls.speed = 60
  precondition(!draw(202.07).events.isEmpty)
  controls.seed = 21
  controls.speed = 1
  precondition(draw(203) == liveStart)
  controls.action = .meteor
  precondition(draw(204, night).action == .meteor)
  precondition(draw(204, noon).blocked)

  let shower = LakeSession()
  // Keep the sparrow bath from refreshing the eaves during the drip check.
  let showerVisit = LakeControls(seed: 1)
  _ = shower.sample(frame: storm, time: 1, debug: showerVisit)
  let drying = shower.sample(frame: noon, time: 1.05, debug: showerVisit)
  precondition(abs(drying.wetSeconds - 5.95) < 0.0001)
  for tick in 1...65 {
    _ = shower.sample(frame: noon, time: 1.05 + Double(tick) / 10, debug: showerVisit)
  }
  precondition(shower.sample(frame: noon, time: 8, debug: showerVisit).wetSeconds == 0)
  _ = shower.sample(frame: storm, time: 9, debug: showerVisit)
  precondition(shower.sample(frame: noon, time: 10, seeking: true, debug: showerVisit).wetSeconds == 0)

  let pecks = (1...80).map { LakePose(plan: plan, action: .jetty, seed: $0, age: 5.3) }
  precondition(pecks.contains { $0.pecking } && pecks.contains { $0.beetle && !$0.pecking })
  precondition(!LakePose(plan: LakePlan(ice), action: .jetty, seed: 21, age: 5.3).beetle)

  var rainy = noon
  rainy.weather = Blend(rain: 1, drops: 1)
  let tucked = LakePlan(rainy)
  precondition(tucked.sill && tucked.catX == nil && LakeAction.window.available(tucked, rainy))
  checkCatDrawing(noon, rainy, day.frame(at: 20))
  checkWitchDrawing()

  precondition(Set(pecks.map { $0.pecks.count }) == Set(0...2))
  precondition(Set(pecks.map { $0.washing.count }) == Set(0...3))
  precondition(Set(pecks.map { $0.baths.count }) == Set(1...3))
  precondition(Set(pecks.map { $0.sniffs.count }) == Set(0...2))
  precondition(Set(pecks.map { $0.drinks.count }) == Set(1...3))
  precondition(Set(pecks.map { $0.blinks.count }) == Set(0...3))
  for pose in pecks {
    precondition(pose.pecks.count == 0 || pose.pecks[pose.pecks.count - 1] + 0.22 < 7.05)
    precondition(pose.drinks[pose.drinks.count - 1] < pose.deerAlert)
    var bath = LakePose(plan: plan, action: .bath, seed: pose.seed)
    bath.age = bath.dropTime + 0.3
    if hashCell(bath.seed, 83) <= 0.75 {
      precondition(bath.cabinCat(191, step: .walk)?.pose == .leap)
    }
  }

  var autumn = DebugScene.Preset.summer.scene
  autumn.season = .autumn
  let pairPlan = LakePlan(autumn.makeDay().frame(at: 12))
  let pair = LakePose(plan: pairPlan, action: .ducks, seed: 21, age: 35)
  precondition(!pair.straggler && !pair.meetsBrood && pair.duckTravel == 134)
  precondition(LakeAction.ducks.duration(seed: 21, plan: pairPlan) == 81)

  let reeds = LakePlan(noon, showHeron: true)
  checkHeronTrip(reeds)
  checkStartledHeron(reeds)

  for action in [LakeAction.pierFishing, .wood, .greeting, .feeder] {
    for tick in 0..<Int(action.duration(seed: 21) * 30) {
      let pose = LakePose(plan: plan, action: action, seed: 21, age: Double(tick) / 30)
      var cap = Set<Int>()
      pose.drawShore(grid: grid, frame: noon, fine: { x, _, color, _ in
        if color == 0xc9332d { cap.insert(x) }
      }, plot: ignoreFinePixel)
      precondition(pose.fisherOutside == !cap.isEmpty && cap.count <= 8)
    }
  }
  precondition(Set((1...128).map { LakePose(plan: plan, seed: $0).caught }).count == 2)

  precondition(Set((0..<128).map { RoofBird(seed: $0).hops }) == Set(0...2))
  precondition(Set((0..<128).map { LakePose(plan: plan, seed: $0).feederBirds }) == Set(1...3))

  // An interrupted trip retraces its outward course with the same passenger.
  controls = LakeControls(action: .rowing, seed: 21, speed: 0)
  _ = draw(100)
  for _ in 0..<4 {
    controls.skips += 1
    _ = draw(100)
  }
  let outbound = draw(100)
  precondition(outbound.age == 10 && outbound.fisherOutside)
  controls.rainAhead = true
  let returning = draw(100)
  precondition(returning.earlyReturn && returning.age == 26 + extra && returning.route == outbound.route)
  precondition(draw(100, storm).fisherOutside)
  precondition(draw(100, ice).action == nil)
  var tripCount = 0
  for tick in 0..<120 {
    let frame = day.frame(at: 7 + Double(tick) / 60)
    let still = LakePose.resting(frame)
    if still.action == .rowing {
      tripCount += 1
      if tripCount == 8 { checkReturnDuringDetail(frame) }
      let fresh = LakeSession().sample(frame: frame, time: 100)
      precondition(fresh.route == still.route && fresh.fisherOutside == still.fisherOutside)
    }
  }
  precondition(tripCount == 30)
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 110)] {
    let landscape = Landscape(grid: grid)
    var lastX = 151
    for tick in 0..<Int(LakeAction.rowing.duration(seed: 21) * 30) {
      let pose = LakePose(plan: plan, action: .rowing, seed: 21, age: Double(tick) / 30)
      var frame = noon
      frame.route = pose.route
      frame.wave = pose.age * 0.5
      frame.gust = Gust(cycles: pose.age, wind: 4)
      let hull = BoatPose(frame: frame, grid: grid, wind: min(1, hypot(frame.wind, frame.towardViewer) / 14))
      precondition(abs(hull.x - lastX) <= 1)
      lastX = hull.x
      if tick.isMultiple(of: 90) {
        let surface = landscape.render(frame)
        precondition(surface.boat?.x == hull.x)
      }
      var cap = [Int]()
      pose.drawShore(grid: grid, frame: frame, boat: hull, fine: { x, y, color, _ in
        if color == 0xc9332d { cap.append(x / 2) }
        precondition((0..<552).contains(x) && (0..<2 * grid.height).contains(y))
      }) { x, y, _, _ in
        precondition((0..<276).contains(x) && (0..<grid.height).contains(y))
      }
      precondition(pose.fisherOutside == !cap.isEmpty)
      if pose.doorTime >= 6.4 { precondition(cap.allSatisfy { abs($0 - hull.x - 13) <= 3 }) }
    }
    precondition(lastX == 151 && landscape.render(ice).boat == nil)
  }

  for action in [LakeAction.ducks, .mallards, .frog] {
    precondition(!action.available(LakePlan(ice), ice) && !action.available(LakePlan(storm), storm))
    precondition(action.available(plan, noon))
  }
  precondition(LakePose(plan: plan, action: .ducks, age: 33).lag == 13)
  precondition(LakePose(plan: plan, action: .ducks, age: 39).lag == 0)
  precondition(LakePose(plan: plan, action: .frog, age: 3.6 + LakePose.frogDelay(0)).startle == 1)
  precondition(LakePose(plan: plan, action: .frog, age: 6).startle == 0)

  let winter = DebugScene.Preset.ice.scene.makeDay().frame(at: 12)
  checkFishing(noon, winter)
  checkIceHole(winter)
  precondition(LakeAction.iceFishing.available(LakePlan(winter), winter))
  precondition(!LakeAction.iceFishing.available(plan, noon))
  controls = LakeControls(action: .iceFishing, seed: 21, speed: 0)
  let initialWinter = draw(500, winter)
  for _ in 0...initialWinter.stops.count {
    controls.skips += 1
    _ = draw(500, winter)
  }
  let after = draw(500, winter)
  precondition(after.action == nil && after.tracks?.action == .iceFishing)
  controls.speed = 60
  var snowfall = winter
  snowfall.weather = Blend(snow: 1, flakes: 1)
  _ = draw(500.05, snowfall)
  precondition(draw(500.15, snowfall).tracks == nil)
  precondition(draw(501, noon).tracks == nil)

  for action in LakeAction.allCases where action.visitor {
    let target: Frame
    switch action {
    case .owl, .fox: target = night
    case .deer: target = day.frame(at: 7)
    default: target = noon
    }
    controls = LakeControls(action: action, seed: 21, speed: 0)
    precondition(draw(100, target).action == action)
    precondition(draw(100, storm).blocked)
  }

  let quietNight = DebugScene.Preset.moon.scene.makeDay().frame(at: 0)
  controls = LakeControls(seed: 21, speed: 0)
  _ = draw(100, quietNight)
  var previousStart = 0
  var seen = Set<LakeAction>()
  var lastMeteor = -100.0
  var lastVisitor = -100.0
  for tick in 1...6000 {
    controls.steps += 3
    let seconds = Double(tick) / 10
    for event in draw(100, quietNight).events where event.age == 0 {
      precondition(tick - previousStart <= 180)
      previousStart = tick
      seen.insert(event.action)
      if event.action == .meteor {
        precondition(seconds >= lastMeteor + 45.99)
        lastMeteor = seconds
      }
      if event.action.visitor {
        precondition(seconds >= lastVisitor + 64.99)
        lastVisitor = seconds + event.action.duration(seed: event.seed)
      }
    }
  }
  precondition(lastMeteor > 0 && lastVisitor > 0 && previousStart > 5820)
  precondition(seen.isSuperset(of: [.ripples, .nightWatch, .window]))
  let watch = LakePose(plan: LakePlan(quietNight), action: .nightWatch, age: 2.8)
  var room = quietNight
  room.passingShadow = watch.passingShadow
  room.roomLight = watch.roomLight
  let cabin = Cabin(frame: room)!
  precondition(cabin.light(x: 187, row: 133) < cabin.light(x: 184, row: 133))
  let visits = (0..<128).map { LakePose(plan: tucked, action: .window, seed: $0) }
  precondition(Set(visits.map { $0.windowGesture }) == Set(0...2))
  precondition(Set(visits.map { $0.surfacing.count }) == Set(1...3))
  precondition(Set(visits.map { $0.mothVisits.count }) == Set(1...3))
  precondition(Set(visits.map { $0.startledBirds }) == Set(0...4))
  precondition(visits.contains { $0.windowPause == 0 } && visits.contains { $0.windowPause > 1 })
  for visit in visits {
    if let swat = visit.swatTime {
      precondition((0..<visit.mothVisits.count).contains { visit.mothVisits[$0] == swat })
    }
  }
  var shaded = rainy
  shaded.roomLight = 1
  shaded.curtain = LakePose(plan: tucked, action: .curtains, age: 3).curtain
  let closed = Cabin(frame: shaded)!
  precondition(closed.light(x: 187, row: 133) < 0.2)
  shaded.curtain = 0
  let open = Cabin(frame: shaded)!
  var bright = [UInt32](repeating: 0, count: grid.height * 276)
  var dim = bright
  open.lightSnow(grid: grid, pixels: &bright)
  closed.lightSnow(grid: grid, pixels: &dim)
  precondition(bright != dim)
  let palette = [UInt32](repeating: 0, count: 12)
  open.lightIce(&bright, indices: [187, 215], start: 0, palette: palette)
  closed.lightIce(&dim, indices: [187, 215], start: 0, palette: palette)
  precondition(bright[187] != dim[187] && bright[215] == dim[215])
  precondition(LakePose(plan: tucked, action: .hearth, age: 4).stokingFire)
  let sill = LakePose(plan: watch.plan, action: .window, age: 2)
  precondition(sill.catLocation == .sill && sill.sillLight > 0.5)
  let frozenNight = DebugScene.Preset.ice.scene.makeDay().frame(at: 0)
  precondition(!LakeAction.ripples.available(LakePlan(frozenNight), frozenNight))
  precondition(!LakeAction.ripples.available(plan, noon))

  // Neither ice fishing nor a quiet winter night should stall the visit.
  var fishingOverlap = false
  for source in [winter, frozenNight] {
    for seed in 1...12 {
      controls = LakeControls(seed: seed, speed: 0)
      _ = draw(100, source)
      var latest = 0
      var flockDeadline = 0
      for tick in 1...360 {
        controls.steps += 10
        let live = draw(100, source)
        if live.events.contains(where: { $0.age == 0 }) { latest = tick }
        // While the roof is quiet, the flock can be the only company during
        // either long winter chore. Allow one retry after its last bird leaves.
        if live.action == .iceFishing || live.action == .wood,
          let sky = live.sky, sky.action == .flock
        {
          let left = Flock.duration(seed: sky.seed) - sky.age
          flockDeadline = tick + Int(ceil(left * 3)) + 9
        }
        precondition(tick - latest <= 66 || tick <= flockDeadline)
        precondition(live.events.count <= 3)
        if live.action == .iceFishing && live.events.count > 1 { fishingOverlap = true }
        if source.moment.night {
          precondition(live.events.allSatisfy {
            [.nightWatch, .hearth, .window, .meteor, .witch, .owl, .fox].contains($0.action)
          })
        }
      }
    }
  }
  precondition(fishingOverlap)

  for month in 1...12 {
    precondition(
      LakeSeason(month: month, latitude: 50)
        == LakeSeason(month: month + 6, latitude: -50))
  }
  var spring = DebugScene()
  spring.season = .spring
  let march = spring.makeDay().frame(at: 12)
  precondition(LakePlan(march).season == .spring)
  precondition(LakeAction.nest.available(LakePlan(march), march))
  precondition(!LakeAction.nest.available(plan, noon))
  for seed in 1...12 {
    var count = 0
    Flock(age: 10, frame: march, seed: seed, migration: true)?.draw(grid: grid, sun: nil) {
      _, y, _ in
      precondition(y > 4 && y < Double(grid.shore - 80) * 688 / 276)
      count += 1
    }
    precondition((7...11).contains(count))
  }

  let bucket = LakePose(plan: plan, action: .pierFishing, seed: 21, age: extra + 23.45)
  precondition(bucket.tipped && bucket.caught && !bucket.fisherOutside)
  var upright = false
  for seed in 1...150 {
    let pose = LakePose(plan: plan, action: .pierFishing, seed: seed, age: FishingTrip(seed: seed).extra + 23.45)
    if pose.bucket && !pose.tipped { upright = true }
    if !pose.caught { precondition(!pose.bucket) }
  }
  precondition(upright)
  var splash = 0
  LakePose(plan: plan, action: .pierFishing, seed: 21, age: extra + 24.2).drawShore(
    grid: grid, frame: noon, fine: ignoreFinePixel
  ) { x, y, color, _ in
    if color == 0xf2f9e3 && y > grid.shore && x < 151 { splash += 1 }
  }
  precondition(splash > 0)

  precondition(LakeAction.feeder.available(LakePlan(winter), winter))
  precondition(!LakeAction.feeder.available(plan, noon))
  let feeding = LakePose(plan: LakePlan(winter), action: .feeder, age: 11)
  precondition(!feeding.fisherOutside)
  var sparrows = Set<Int>()
  var tray = Set<Int>()
  feeding.drawShore(grid: grid, frame: winter, fine: { x, y, color, _ in
    if color == 0xe7a15c && y == 2 * (grid.shore - 5) { tray.insert(x) }
  }) { x, y, color, _ in
    if color == 0xba8960 && (228...236).contains(x) && y != grid.shore - 5 {
      sparrows.insert(y)
    }
  }
  precondition(sparrows == [grid.shore - 6, grid.shore - 2])
  precondition(tray == Set(456...465))

  let lightning = Lightning(time: 0.85, storm: 1)!
  let thunder = LakeSession()
  var stormControls = LakeControls(seed: 21, speed: 0)
  func observe(_ flash: Lightning? = nil) -> LakePose {
    thunder.sample(frame: storm, time: 1, debug: stormControls, flash: flash)
  }
  precondition(observe().action == nil)
  precondition(observe(lightning).action == nil)
  stormControls.steps += 1
  let strike = observe(lightning)
  precondition(strike.action == .thunder && strike.alarm == nil && !strike.stagedFlash)
  stormControls.steps += 36
  precondition(observe().alarm != nil)
  stormControls.steps += 110
  precondition(observe().action == nil && observe(lightning).action == nil)
  stormControls.steps += 500
  precondition(observe().action == nil)
  stormControls.steps += 1
  precondition(observe(lightning).action == .thunder)
  stormControls.action = .thunder
  precondition(observe().stagedFlash)
  stormControls.steps += 26
  precondition(observe().alarm == nil)
  stormControls.steps += 35
  precondition(observe().alarm != nil)
  precondition(thunder.sample(frame: noon, time: 2, debug: stormControls).blocked)

  precondition(!LakeAction.bath.available(plan, noon))
  var showerSamples = day.samples
  showerSamples[11].code = 61
  let clearing = Day(day.data, samples: showerSamples).frame(at: 12)
  precondition(LakeAction.bath.available(LakePlan(clearing), clearing))
  showerSamples[11].code = 75
  let snowBefore = Day(day.data, samples: showerSamples).frame(at: 12)
  precondition(!snowBefore.recentRain && !LakeAction.bath.available(plan, snowBefore))
  precondition(!LakeAction.lantern.available(plan, noon) && !LakeAction.glow.available(plan, noon))
  let moth = LakePose(plan: plan, action: .lantern, seed: 21, age: 10)
  precondition(moth.catLocation == .sill && moth.fisherOutside)
  precondition(LakePose(plan: plan, action: .chores, age: 2).stokingFire)

  let brood = LakePose(plan: plan, action: .ducks, seed: 21, age: 33.6)
  precondition(brood.defendsBrood && brood.lag > 10)
  let wetCat = LakePose(plan: plan, action: .jetty, seed: 21, age: 8)
  precondition(wetCat.wetPaw && wetCat.pounce)
  for seed in 1...60 {
    let p = LakePose(plan: plan, action: .jetty, seed: seed)
    precondition(!p.wetPaw || p.pounce)
  }

  let hunt = LakePlan(noon, showHeron: true)
  let angler = LakePose(plan: hunt, action: .fish, seed: 53, age: 6)
  precondition(angler.relocates && angler.fisherOutside)
  precondition(LakeAction.fish.duration(seed: 21) < 4)
  precondition(LakePose(plan: hunt, action: .wood, seed: 21, age: 6).flushedHeron)

  let landing = LakePose(plan: plan, action: .rowing, seed: 21, age: extra + 32)
  precondition(landing.offering)
  var hurried = landing
  hurried.earlyReturn = true
  precondition(!hurried.offering && hurried.roomLight > 0)
  // A forecast warning after the return has begun cannot move the fisher or the cat.
  for phase in [22.0, 26, 30.6, 31.8, 32, 34] {
    let returning = LakeSession()
    var c = LakeControls(action: .rowing, seed: 21, speed: 0)
    _ = returning.sample(frame: noon, time: 1, debug: c)
    c.steps = Int(((extra + phase) * 30).rounded())
    let before = returning.sample(frame: noon, time: 1, debug: c)
    c.rainAhead = true
    let after = returning.sample(frame: noon, time: 1, debug: c)
    precondition(before == after && after.action == .rowing && !after.earlyReturn)
    if phase == 32 { precondition(after.offering) }
  }
  let reeling = LakeSession()
  var boatControls = LakeControls(action: .rowing, seed: 21, speed: 0)
  _ = reeling.sample(frame: noon, time: 1, debug: boatControls)
  boatControls.steps = 16 * 30
  let casting = reeling.sample(frame: noon, time: 1, debug: boatControls)
  boatControls.rainAhead = true
  let alarmed = reeling.sample(frame: noon, time: 1, debug: boatControls)
  precondition(alarmed.age == extra + 21 && alarmed.route == casting.route)
  boatControls.steps += 15
  precondition(reeling.sample(frame: noon, time: 1, debug: boatControls).age == extra + 21.5)

  let frost = LakeAction.iceFishing.rehearsal.makeDay().frame(at: 12)
  let edgeCat = LakePose(plan: LakePlan(frost), action: .iceFishing, seed: 21, age: extra + 20.1)
  precondition(edgeCat.slip && edgeCat.winterCat(182, step: .walk)!.lift > 0)
  precondition(!LakePose(plan: LakePlan(winter), action: .iceFishing, seed: 21, age: extra + 20).slip)
  for age in stride(from: 3.0, to: extra + 22.7, by: 0.03) {
    var cat = edgeCat
    cat.age = age
    precondition(cat.winterCat(182, step: .walk)!.x >= 174)
  }
  precondition(LakePose(plan: plan, action: .deer, age: 7.6).fisherOutside)
  precondition(LakePose(plan: LakePlan(winter), action: .fox, age: 14.5).fisherOutside)

  checkFisherDrawing(noon, winter)
  checkFisherGear(noon, winter)

  let alarmOnIce = LakePose(plan: LakePlan(ice), action: .thunder, age: 1.4)
  alarmOnIce.drawWaterEdge(
    grid: grid, stamp: { _, _, _, _ in preconditionFailure("Ducks on ice") },
    pixel: { _, _, _, _ in preconditionFailure("Wake on ice") })
  // The owl keeps its feet on the ridge as it turns, blinks and crouches.
  let owl = LakePose(plan: LakePlan(night), action: .owl, seed: 21)
  var eyeCounts = Set<Int>()
  for tick in 0..<330 {
    var bird = owl
    bird.age = Double(tick) / 30
    var columns = Set<Int>(), rows = Set<Int>(), toes = Set<Int>()
    var eyes = 0
    bird.drawOwl(roof: 116) { sprite, x, bottom, _ in
      for (j, row) in sprite.enumerated() {
        precondition(row.count == sprite[0].count)
        for (i, mark) in row.enumerated() where mark != "." {
          let column = x + i - row.count / 2
          let y = bottom - sprite.count + 1 + j
          columns.insert(column)
          rows.insert(y)
          if y == 116 { toes.insert(column) }
          if mark == "Y" { eyes += 1 }
        }
      }
    }
    precondition(rows.max()! <= 116)
    if (87...215).contains(tick) {
      precondition(toes == [192, 194])
      if (90...210).contains(tick) {
        precondition(columns.count == 4 && rows.count == 5)
        eyeCounts.insert(eyes)
      }
    } else {
      precondition(columns.max()! - columns.min()! + 1 == 6)
      if tick == 0 { precondition(columns.min()! >= 276) }
      if tick == 329 { precondition(columns.max()! < 0) }
    }
  }
  precondition(eyeCounts == [0, 1, 2])

  let passes = (1...80).map { LakePose(plan: plan, action: .osprey, seed: $0, age: 6.25) }
  precondition(Set(passes.map { $0.dives }).count == 2)
  for dive in [false, true] {
    var bird = passes.first { $0.dives == dive }!
    for layout in [grid, SceneGrid(height: 422, header: 110)] {
      let water = layout.shore + Int(Double(layout.lake) * 0.47)
      var contact = false
      var previousX: Int?
      for tick in 0..<330 {
        bird.age = Double(tick) / 30
        var left = Int.max, right = Int.min
        bird.drawOsprey(shore: layout.shore, surface: water) { rows, x, bottom, _ in
          precondition(bottom <= water && (dive || bottom < layout.shore))
          for row in rows { precondition(row.count == rows[0].count) }
          left = min(left, x - rows[0].count / 2)
          right = max(right, x + (rows[0].count - 1) / 2)
          if bottom == water && tick == 174 {
            contact = x == 92 && rows.last == "##.#"
          }
        }
        let center = (left + right) / 2
        if let previousX { precondition(abs(center - previousX) <= 5) }
        previousX = center
        if tick == 0 { precondition(right < 0) }
        if tick == 329 { precondition(left >= 276) }
      }
      precondition(contact == dive)
    }
  }
  for bird in passes {
    var ringPixels = 0
    bird.drawVisitor(
      grid: grid, frame: noon, stamp: { _, _, _, _ in },
      pixel: { _, y, color, _ in
        if color == 0xf2f9e3 && y > grid.shore { ringPixels += 1 }
      })
    precondition(bird.dives == (ringPixels > 0))
  }

  // Test conflicts in both orders, including the branch that needs the fisher.
  let trip = LakePose(plan: plan, action: .rowing, age: 12)
  precondition(trip.admits(.fish, seed: 21) && trip.admits(.cat, seed: 21))
  precondition(!trip.admits(.fish, seed: 53) && !trip.admits(.ducks, seed: 21))
  precondition(trip.admits(.roof, seed: 21))
  let nearHome = LakePose(plan: plan, action: .rowing, seed: 21, age: extra + 22)
  precondition(!nearHome.admits(.roof, seed: 21))
  let perched = LakePose(plan: plan, detail: LakeActivity(action: .roof, seed: 21))
  precondition(perched.admits(.rowing, seed: 21) && !perched.admits(.jetty, seed: 21))
  let flock = LakePose(plan: plan, sky: LakeActivity(action: .flock, seed: 21))
  precondition(!flock.admits(.migration, seed: 21) && !flock.admits(.osprey, seed: 21))
  let busy = LakePose(plan: plan, sky: flock.sky, detail: perched.detail)
  precondition(!busy.admits(.ducks, seed: 21) && busy.admits(.pierFishing, seed: 21))

  // Distinct live openings, repeatable Debug visits, jittered quiet intervals.
  var openings = Set<LakeAction>()
  var gaps = Set<Int>()
  var reactions = Set<Bool>()
  var shared = Set<LakeAction>()
  var boatFirst = false
  var flockFirst = false
  for seed in 1...96 {
    controls = LakeControls(seed: seed, speed: 0)
    var last = draw(1)
    precondition(last.events.isEmpty && (1.6...3.0).contains(last.remaining))
    var previous = 0
    var lastFull = 0
    var quietUntil = [Int: Int]()
    for tick in 1...1200 {
      controls.steps += 3
      let running = draw(1)
      let events = running.events
      // A flock can occupy the last place for almost 30 seconds. Once it
      // clears, the scheduler has one three-second retry to use the vacancy.
      if events.count == 3 { lastFull = tick }
      precondition(tick - previous <= 250 || (tick - lastFull <= 31 && tick - previous <= 330))
      precondition(events.count - (running.action == nil ? 0 : 1) <= 2)
      if let main = running.action, let detail = running.detail {
        shared.insert(main)
        if main == .rowing || main == .pierFishing {
          if detail.action == .fish || detail.action == .dragonfly {
            precondition(SceneEvent.byReeds(detail.seed) && !LakePose.changesSpot(detail.seed))
          }
          if detail.action == .cat {
            let reserved = main == .rowing ? 26.0..<34.0 : 4.0..<(running.bucket ? 27.5 : 18.0)
            precondition(!reserved.contains(running.routeAge))
          }
          if main == .rowing && detail.action == .roof {
            precondition(!(24..<32).contains(running.routeAge))
          }
        }
      }
      precondition(events.count <= 3 && Set(events.map(\.action)).count == events.count)
      for event in last.events where !events.contains(where: { $0.seed == event.seed }) {
        let end = event.action == .mallards
          ? last.mallardRoute.duration : event.action.duration(seed: event.seed, plan: last.plan)
        precondition(event.age + 0.10001 >= end)
        if event.pose(plan).jumpAge != nil {
          quietUntil[SceneEvent.landing(event.seed) / 40] = tick + 150
        }
      }
      for event in events where event.age == 0 {
        if previous == 0 {
          openings.insert(event.action)
        } else {
          precondition(tick - previous >= 70)
          gaps.insert((tick - previous) / 10)
        }
        previous = tick
        if event.action == .jetty { reactions.insert(running.pounce) }
        if event.action == .fish || event.action == .dragonfly {
          precondition(tick >= quietUntil[SceneEvent.landing(event.seed) / 40, default: 0])
        }
        if running.action == .rowing && running.sky?.action == .flock {
          if event.action == .rowing { flockFirst = true }
          if event.action == .flock { boatFirst = true }
        }
      }
      last = running
    }
  }
  precondition(boatFirst && flockFirst)
  precondition(shared.contains(.rowing) && shared.contains(.pierFishing))
  let expected = LakeAction.allCases.filter { $0.available(plan, noon) }
  precondition(openings == Set(expected))
  precondition(gaps.count >= 5 && reactions.count == 2)

  for action in LakeAction.allCases {
    let setup = action.rehearsal
    let source = setup.makeDay().frame(at: setup.hour)
    let session = LakeSession()
    let controls = LakeControls(action: action, seed: 21, speed: 0)
    let initial = session.sample(frame: source, time: 100, debug: controls)
    precondition(!initial.blocked && initial.action == action, action.rawValue)
    // Every key pose is reachable from the real controls and replayable.
    var buttons = controls
    for stop in initial.stops {
      buttons.skips += 1
      let held = session.sample(frame: source, time: 100, debug: buttons)
      if action == .osprey {
        precondition(held.sky == nil && held.detail == nil)
        precondition(held.crossing?.action == (stop < 7 ? .mallards : nil))
      } else {
        precondition(held.events.count == 1)
      }
      precondition(held.action == action && abs(held.age - stop) < 0.0001, action.rawValue)
      precondition(session.sample(frame: source, time: 100, debug: buttons) == held)
    }
    buttons.skips += 1
    let finished = session.sample(frame: source, time: 100, debug: buttons)
    precondition(finished.action == nil && !finished.fisherOutside, action.rawValue)
    buttons.restart += 1
    precondition(session.sample(frame: source, time: 100, debug: buttons) == initial)
    let stable = initial.plan
    for seed in 0..<128 {
      let stops = LakePose(plan: stable, action: action, seed: seed).stops
      precondition(stops.first! > 0 && stops.last! < action.duration(seed: seed, plan: stable))
      precondition(zip(stops, stops.dropFirst()).allSatisfy { $1 - $0 > 0.0001 }, action.rawValue)
    }
    for seed in [21, 22, 23] {
      for tick in 0..<Int(action.duration(seed: seed, plan: stable) * 30) {
        let age = Double(tick) / 30
        let pose = LakePose(plan: stable, action: action, seed: seed, age: age)
        var frame = source
        frame.route = pose.route
        func pixels(_ grid: SceneGrid) -> (shore: [Int: Int], cat: [Int: Int], fisher: [Int: Int]) {
          var fisher = [Int: Int]()
          var result = [Int: Int]()
          let boat = frame.frozen ? nil : BoatPose(frame: frame, grid: grid, wind: 0)
          pose.drawShore(grid: grid, frame: frame, boat: boat, fine: { x, y, color, alpha in
            precondition((0..<552).contains(x) && (grid.header * 2..<grid.height * 2).contains(y))
            precondition(alpha == 1)
            fisher[(y - grid.extraSky * 2) * 552 + x] = color
          }) { x, y, color, alpha in
            precondition((0..<276).contains(x) && (grid.header..<grid.height).contains(y))
            precondition((0...1).contains(alpha))
            if y < grid.shore { result[(y - grid.extraSky) * 276 + x] = color }
          }
          var cat = [Int: Int]()
          pose.drawCat(grid: grid, dark: frame.lamp > 0.5) { x, y, color, alpha in
            precondition((0..<552).contains(x) && (grid.header * 2..<grid.height * 2).contains(y))
            precondition((0...1).contains(alpha))
            cat[(y - grid.extraSky * 2) * 552 + x] = color
          }
          return (result, cat, fisher)
        }
        let small = pixels(grid)
        let tall = pixels(SceneGrid(height: 422, header: 110))
        // The moving heron's height follows the water between the two banks.
        let inFlight = action == .perch && ((pose.heronTrip.launch..<pose.heronTrip.arrival).contains(age)
          || (pose.heronTrip.leave..<pose.heronTrip.home).contains(age))
        if action != .dragonfly && action != .osprey && !inFlight {
          precondition(small.shore == tall.shore, "Layout drift in \(action), seed \(seed), tick \(tick)")
        }
        precondition(small.fisher == tall.fisher, "Fisher layout drift in \(action), seed \(seed), tick \(tick)")
        // The bucket and feeder can stay in view when the fisher is indoors.
        precondition(pose.fisherOutside == small.fisher.values.contains(frame.lamp > 0.5 ? 0xc93530 : 0xc9332d))
        precondition(small.cat == tall.cat)
        let bib = small.cat.filter { $0.value == 0xfff5dc || $0.value == 0xd4dbdd }
        let outside: Bool
        if case .path = pose.catLocation { outside = true } else { outside = false }
        let windowBib = small.cat.values.filter { $0 == 0xc9d2cd }.count
        precondition(windowBib == (pose.catLocation == .sill ? 1 : 0))
        precondition(
          bib.count == (outside ? 1 : 0),
          "Chest count \(bib.count) in \(action), \(seed), tick \(tick)")
        if let chest = bib.first?.key {
          let head = chest - 552
          let betweenEars = small.cat[head - 1] == 0x101523 && small.cat[head + 1] == 0x101523
          precondition(
            small.cat[head] == 0x101523 || betweenEars,
            "Chest placement in \(action), seed \(seed), tick \(tick)")
          precondition((156...210).contains(chest % 552 / 2))
        }
      }
    }
  }
  print(
    "Verified lake clocks, pacing, pause, replay, weather gates, encounters, fisher and cat silhouettes")
}

private func checkWitchDrawing() {
  let night = DebugScene.Preset.moon.scene.makeDay().frame(at: 0)
  let plan = LakePlan(night)
  precondition(LakeAction.witch.available(plan, night))
  var hidden = night
  hidden.phase = 0
  precondition(!LakeAction.witch.available(plan, hidden))
  hidden = night
  hidden.moment.moon = nil
  precondition(!LakeAction.witch.available(plan, hidden))
  hidden = night
  hidden.weather = Blend(cloud: 1)
  precondition(!LakeAction.witch.available(plan, hidden))
  hidden = night
  hidden.moment.night = false
  precondition(!LakeAction.witch.available(plan, hidden))

  let landscape = Landscape()
  let moon = landscape.moonDisk(for: night)
  let center = Int(4 * moon.x) + 2
  let height = Int(4 * moon.y) + 2
  let rehearsal = LakePose(plan: plan, action: .witch, seed: 21)
  var handle = [Int]()
  WitchSprite.fly(age: rehearsal.stops[3], seed: 21, frame: night, landscape: landscape) {
    x, y, _, alpha in
    if y == height + 3 && alpha == 1 { handle.append(x) }
  }
  precondition(handle.sorted() == Array((center - 16)...(center + 16)))
  func pixels(_ x: Int, right: Bool = true, frame: Frame = night) -> [Int: Int] {
    var result = [Int: Int]()
    WitchSprite.draw(x: x, y: height, right: right, moon: moon, phase: MoonPhase(frame)) {
      px, py, color, alpha in
      precondition(alpha > 0 && alpha <= 1)
      let column = 16 + (right ? px - x : x - px)
      result[(py - height + 11) * 33 + column] = color
    }
    return result
  }
  let before = pixels(center - 60), after = pixels(center + 59)
  let disk = pixels(center), rim = pixels(center - 28)
  precondition(before == pixels(center + 59, right: false) && before != after)
  precondition(before.keys == rim.keys && rim.keys == disk.keys)
  precondition(Set(disk.values) == [0x080e21])
  precondition(rim[14 * 33 + 32] == 0x080e21 && rim[14 * 33] != 0x080e21)
  var quarter = night
  quarter.phase = 2
  let half = pixels(center, frame: quarter)
  precondition(half[14 * 33 + 32] == 0x080e21 && half[14 * 33] != 0x080e21)
  for seed in 1...4 {
    var crossed = false
    for tick in 0...Int(WitchSprite.duration * 30) {
      let age = Double(tick) / 30
      WitchSprite.fly(age: age, seed: seed, frame: night, landscape: landscape) { x, y, color, _ in
        precondition((0..<552).contains(x) && y >= 2 * landscape.grid.header)
        precondition(abs(y - height) <= 11 && age > 0 && age < WitchSprite.duration)
        if x == center && y == height + 3 && color == 0x080e21 { crossed = true }
      }
    }
    precondition(crossed)
  }

  // With a low moon the entire rider crosses the mountain in both directions.
  // The tall pines on the right still occlude the flight.
  var low = night
  low.moment.moon = Arc(p: 0.83, alt: 45)
  let terrain = Artwork.data("Terrain", "bin")
  for seed in [1, 3] {
    var crossedPeak = false
    for tick in 0...Int(WitchSprite.duration * 30) {
      var onMountain = 0
      WitchSprite.fly(age: Double(tick) / 30, seed: seed, frame: low, landscape: landscape) {
        x, y, _, _ in
        let material = terrain[y / 2 * 276 + x / 2]
        precondition(material == 0 || material == 1)
        if material == 1 { onMountain += 1 }
      }
      if onMountain == disk.count { crossedPeak = true }
    }
    precondition(crossedPeak)
  }

  var spring = DebugScene()
  spring.date = DebugScene.calendar.date(from: DateComponents(year: 2026, month: 4, day: 30))!
  let day = spring.makeDay()
  func fire(_ frame: Frame) -> Int {
    var count = 0
    landscape.summitFire(frame: frame, motion: SceneMotion()) { x, y, _, alpha in
      if count == 0 {
        precondition(y == landscape.skyline(at: x) - 1 && alpha > 0.8)
      } else {
        precondition(alpha < 0.25)
      }
      count += 1
    }
    return count
  }
  precondition(fire(day.frame(at: 0)) == 0 && fire(day.frame(at: 15)) == 0)
  precondition(fire(day.frame(at: 23)) == 9 && fire(day.frame(at: 24)) == 9)
  for wind in [-6.0, 0, 6] {
    var frame = day.frame(at: 23)
    frame.wind = wind
    var motion = SceneMotion()
    for tick in 0...120 {
      motion.advance(to: Double(tick) / 15, frame: frame)
      var column = [Int]()
      landscape.summitFire(frame: frame, motion: motion) { x, _, _, alpha in
        if !column.isEmpty { precondition(alpha < 0.25) }
        column.append(x)
      }
      precondition(column.count == 9 && column[0] == column[1])
      let offsets = column.map { $0 - column[0] }
      if wind == 0 {
        precondition(offsets.allSatisfy { abs($0) <= 1 })
      } else {
        precondition(offsets.allSatisfy { Double($0) * motion.smokeLean >= 0 })
        precondition(Double(offsets[8]) * wind > 0)
      }
    }
  }
  // Hold the moon position and weather fixed across identical visit seeds.
  func openings(_ frame: Frame) -> Int {
    let session = LakeSession()
    var count = 0
    for seed in 1...1500 {
      var controls = LakeControls(seed: seed, speed: 0)
      _ = session.sample(frame: frame, time: 100, debug: controls)
      controls.skips += 1
      let first = session.sample(frame: frame, time: 100, debug: controls)
      if first.sky?.action == .witch { count += 1 }
    }
    return count
  }
  var special = night
  special.lakeTime = day.frame(at: 23).lakeTime
  let ordinary = openings(quarter), full = openings(night), festival = openings(special)
  precondition(ordinary > 0 && ordinary < full && full < festival)
  print("Witch openings in 1500 visits: quarter \(ordinary), full \(full), Walpurgis \(festival)")

  var wet = day.frame(at: 23)
  wet.weather = Blend(rain: 1)
  precondition(fire(wet) == 0)
  wet.weather = Blend(storm: 1)
  precondition(fire(wet) == 0)
  wet.weather = Blend(clear: 1, drops: 0.1)
  precondition(fire(wet) == 0 && fire(night) == 0)
}

private func checkWeatherChanges(_ day: Day) {
  var clear = day.frame(at: 12)
  clear.weather = Blend(clear: 1)
  clear.wind = 2
  clear.towardViewer = 0
  clear.incomingWeather = false
  var storm = clear
  storm.weather = Blend(storm: 1, drops: 1, haze: 0.8)
  storm.wind = -8
  storm.temperature -= 10
  var change = WeatherTransition()
  change.update(clear, at: 1, animated: true)
  precondition(change.displayed(at: 1) == clear && !change.moving(at: 1))
  change.update(storm, at: 2, animated: true)
  precondition(change.displayed(at: 2) == clear)
  change.update(storm, at: 2.5, animated: true)
  let halfway = change.displayed(at: 2.75)!
  precondition(halfway.weather == Blend(clear: 0.5, storm: 0.5, drops: 0.5, haze: 0.4))
  precondition(halfway.wind == -3 && halfway.temperature == clear.temperature - 5)
  precondition(change.displayed(at: 3.5) == storm && !change.moving(at: 3.5))
  // A second correction starts at the visible frame, even when it reverses the first.
  change.update(clear, at: 2.75, animated: true)
  precondition(change.displayed(at: 2.75) == halfway)
  precondition(change.displayed(at: 3.5)?.weather.drops == 0.25)
  let later = day.frame(at: 13)
  change.update(later, at: 3.6, animated: true)
  precondition(change.displayed(at: 3.6) == later && !change.moving(at: 3.6))
  change.update(clear, at: 4, animated: false)
  precondition(change.displayed(at: 4) == nil)

  func live(_ place: Place, at time: Double) -> LakeTime {
    LakeTime(place: place, instant: time, offset: 0, liveUntil: time + 3600, month: 6, walpurgis: false)
  }
  let gps = Place(name: "Current", latitude: 52.01, longitude: 4.5, automatic: true)
  let refined = Place(name: "Current", latitude: 52.012, longitude: 4.5, automatic: true)
  let other = Place(name: "Prague", latitude: 50, longitude: 14)
  clear.lakeTime = live(gps, at: 43200)
  storm.lakeTime = live(refined, at: 43260)
  change.update(clear, at: 5, animated: true)
  change.update(storm, at: 6, animated: true)
  precondition(change.moving(at: 6) && change.displayed(at: 6.75)?.weather.drops == 0.5)
  var different = clear
  different.lakeTime = live(other, at: 43260)
  change.update(different, at: 7, animated: true)
  precondition(change.displayed(at: 7) == different && !change.moving(at: 7))

  // Use real automatic visits, with only the clock and random seed controlled.
  var expected: Set<LakeAction> = [.rowing, .pierFishing, .roof, .cat, .flock, .ducks, .mallards]
  for seed in 1...400 where !expected.isEmpty {
    let session = LakeSession()
    var controls = LakeControls(seed: seed, speed: 0)
    func advance(_ frame: Frame, _ steps: Int, transitioning: Bool = false) -> LakePose {
      controls.steps += steps
      return session.sample(frame: frame, time: 100, debug: controls, transitioning: transitioning)
    }
    _ = advance(clear, 0)
    guard let first = advance(clear, 90).events.first, expected.remove(first.action) != nil else {
      continue
    }
    let fishing = first.action == .pierFishing || first.action == .rowing
    let before = advance(clear, fishing ? 300 : 30)
    let during = advance(storm, 0, transitioning: true)
    precondition(during.plan == before.plan)
    precondition(during.events.contains { $0.action == first.action && $0.seed == first.seed })
    if fishing {
      precondition(during.fisherOutside && during.earlyReturn)
      if first.action == .rowing { precondition(during.route == before.route) }
      if first.action == .pierFishing { precondition(during.routeAge == before.routeAge) }
    } else {
      precondition(during.events.first?.age == 1)
      if first.action == .mallards { precondition(during.crossing?.takeoff != nil) }
      if first.action == .flock { precondition(during.skyPose?.initialFrame == clear) }
    }
    let next = advance(storm, 1)
    precondition(next.events.contains { $0.seed == first.seed && $0.age > 1 })
    let finished = advance(storm, 45 * 30)
    precondition(!finished.occupied)
    let walking = advance(storm, 30)
    precondition(walking.relocation?.walking == true)
    precondition(walking.catLocation != finished.catLocation)
    let home = advance(storm, 6 * 30)
    precondition(home.plan == LakePlan(storm) && home.catLocation == .sill)
  }
  precondition(expected.isEmpty)
}

private func checkFisherGear(_ day: Frame, _ winter: Frame) {
  let grid = SceneGrid()
  let trip = FishingTrip(seed: 21)
  func gear(_ action: LakeAction, _ time: Double, held: Bool = true) -> Set<Int> {
    var frame = action == .iceFishing || action == .feeder ? winter : day
    let pose = LakePose(plan: LakePlan(frame), action: action, seed: 21, age: time)
    frame.route = pose.route
    let hull = BoatPose(frame: frame, grid: grid, wind: 0)
    var props = Set<Int>(), skin = Set<Int>(), colors = Set<Int>()
    pose.drawFisher(
      grid: grid, dark: false, boat: hull,
      fine: { x, y, color, _ in
        props.insert(y * 552 + x)
        colors.insert(color)
      },
      figure: { sprite, x, feet, right in
        sprite.draw(x: x, feet: feet, right: right, dark: false, winter: frame.frozen) { x, y, color, _ in
          if color == 0xffc184 { skin.insert(y * 552 + x) }
        }
      }, pixel: ignoreFinePixel)
    if held {
      let touches = skin.contains { point in
        [0, -1, 1, -552, 552].contains { props.contains(point + $0) }
      }
      precondition(touches, "Detached gear in \(action) at \(time)")
    }
    return colors
  }
  for step in 0..<4 {
    let time = 2 + Double(step) / 7.5
    precondition(gear(.pierFishing, time).contains(0xd5e5dd))
    precondition(!gear(.watering, time).contains(0x93e2ee))
    precondition(!gear(.lantern, time).contains(0xfffbc3))
    precondition(gear(.iceFishing, time).contains(0xe7a15c))
  }
  precondition(gear(.pierFishing, 8).isSuperset(of: [0x402e31, 0xc5d5cd, 0xff5530]))
  precondition(gear(.pierFishing, trip.extra + 23.45, held: false).isSuperset(of: [0xd5e5dd, 0x8be4dd]))
  precondition(gear(.watering, 4.5).contains(0x93e2ee))
  precondition(gear(.lantern, 4.5).contains(0xfffbc3))
  precondition(gear(.iceFishing, 8).contains(0x43596b))
  precondition(gear(.iceFishing, 10).contains(0xfff0d7))
  precondition(gear(.feeder, 4.5, held: false).contains(0xf2bd50))
  for time in [8.0, 8.3, 8.6, trip.extra + 26] {
    precondition(gear(.rowing, time).contains(0x76432d))
  }
  precondition(gear(.rowing, 16).contains(0xff5530))
  precondition(gear(.rowing, trip.extra + 30.9).contains(0xba8d55))
}

private func checkFisherDrawing(_ day: Frame, _ winter: Frame) {
  let grid = SceneGrid()
  for loaded in [false, true] {
    let steps = (0..<8).map { FisherSprite.walk(Double($0) / 15, carrying: loaded).rows }
    precondition(Set(steps).count == 4)
    for step in steps {
      precondition(step.count == 14 && step.allSatisfy { $0.count == 8 })
      precondition(step.first == FisherSprite.standing.rows.first && step.last!.contains("#"))
    }
    if loaded { precondition(Set(steps.map { $0.prefix(10) }).count == 1) }
  }
  var left = [Int: Int](), right = [Int: Int]()
  let sprite = FisherSprite.standing
  sprite.draw(x: 200, feet: 139, right: false, dark: false, winter: false) { x, y, color, _ in
    precondition((396..<404).contains(x) && (266..<280).contains(y))
    left[y * 552 + x] = color
  }
  sprite.draw(x: 200, feet: 139, right: true, dark: false, winter: false) { x, y, color, _ in
    right[y * 552 + 799 - x] = color
  }
  precondition(left == right && left[269 * 552 + 399] == 0x101827)

  var lit = day
  lit.roomLight = 1
  lit.passingShadow = 187
  var panes = Set<Int>()
  Cabin(frame: lit)!.drawShadow(grid: grid) { x, y, _, alpha in
    precondition([185, 186, 188, 189].contains(x / 2) && [130, 131, 133, 134].contains(y / 2))
    precondition((0...1).contains(alpha))
    panes.insert(x / 2)
  }
  precondition(panes == [186, 188])
  lit.curtain = 1
  Cabin(frame: lit)!.drawShadow(grid: grid) { _, _, _, _ in preconditionFailure("Shadow on curtain") }

  func seated(_ action: LakeAction, _ time: Double) -> [String] {
    var frame = action == .rowing ? day : winter
    let pose = LakePose(plan: LakePlan(frame), action: action, seed: 23, age: time)
    frame.route = pose.route
    let hull = BoatPose(frame: frame, grid: grid, wind: 0)
    var rows = [String]()
    pose.drawFisher(
      grid: grid, dark: false, boat: hull, fine: ignoreFinePixel,
      figure: { sprite, x, feet, right in
        precondition(rows.isEmpty)
        rows = sprite.rows
        if action == .rowing {
          precondition(x == hull.x + 13 && feet == hull.top(13) + 1)
          precondition(right == (time < 14) && rows.count == 14)
        } else {
          precondition(x == LakePose.fishingSpot.x && feet == grid.shore + LakePose.fishingSpot.depth - 1)
          precondition(!right && rows.count == 12)
        }
        precondition(rows.allSatisfy { $0.count == rows[0].count })
      }, pixel: ignoreFinePixel)
    precondition(!rows.isEmpty)
    return rows
  }
  let trip = FishingTrip(seed: 23)
  for start in [8, trip.extra + 24] {
    let strokes = (0..<30).map { seated(.rowing, start + Double($0) / 20) }
    precondition(Set(strokes).count == 3 && Set(strokes.map { $0.suffix(4) }).count == 1)
  }
  precondition(seated(.rowing, 15) != seated(.rowing, 15 + trip[0].time))
  precondition(seated(.iceFishing, 7.85) != seated(.iceFishing, 8.04))
  precondition(seated(.iceFishing, 9.7) != seated(.iceFishing, 9.7 + trip[0].time))
  precondition(seated(.iceFishing, trip.extra + 15) == seated(.iceFishing, 9.7))
}

private func checkCatDrawing(_ day: Frame, _ rain: Frame, _ dusk: Frame) {
  for pose in LakePose.CatPose.allCases {
    let rows = pose.rows
    precondition(rows.count <= 5 && rows.allSatisfy { $0.count == 8 })
    precondition(rows.joined().filter { $0 == "W" }.count == 1)
  }
  let grid = SceneGrid()
  let plan = LakePlan(day)
  let home = plan.catX!
  precondition([185, 193].contains(home) && LakePlan(dusk).catX == 189)
  let seated = LakePose(plan: plan, action: .cat, age: 0.6, idleTime: 0)
  var columns = Set<Int>(), rows = Set<Int>()
  seated.drawCat(grid: grid, dark: false) { x, y, _, alpha in
    if alpha == 1 { columns.insert(x); rows.insert(y) }
  }
  precondition(columns == Set((2 * home - 4)..<(2 * home + 4)))
  precondition(rows == Set(271...275))

  // Keep the porch lit by the left room, even when the cat moves away.
  var lit = [UInt32](repeating: 0, count: grid.height * 276)
  Cabin(frame: dusk)!.lightPorch(grid: grid, pixels: &lit)
  precondition(lit[137 * 276 + 189] != 0 && lit[138 * 276 + 189] == 0)

  let sheltered = LakePlan(rain)
  var gestures = Set<Set<Int>>()
  for seed in 0..<32 {
    var window = LakePose(plan: sheltered, action: .window, seed: seed, idleTime: 0)
    window.age = window.windowStart + 0.1
    var bib = 0
    var cells = Set<Int>()
    window.drawCat(grid: grid, dark: true) { x, y, color, _ in
      precondition((213...217).contains(x / 2) && x / 2 != 215 && (133...134).contains(y / 2))
      cells.insert(y * 552 + x)
      if color == 0xc9d2cd {
        precondition((x / 2 > 215) == (window.windowGesture == 0))
        bib += 1
      }
    }
    precondition(bib == 1)
    gestures.insert(cells)
  }
  precondition(gestures.count == 3)
}

private func checkReturnDuringDetail(_ frame: Frame) {
  // Sample the forecast change at the very same instant, then follow the
  // supporting actor until its own exit even if the boat arrives first.
  var pending: Set<LakeAction> = [.cat, .roof, .frog, .fish, .dragonfly]
  for seed in 1...256 {
    let lake = LakeSession()
    var c = LakeControls(seed: seed)
    for tick in 0...180 {
      let time = 1 + Double(tick) / 30
      let p = lake.sample(frame: frame, time: time, debug: c)
      guard let event = p.detail, event.age > 0.6, pending.remove(event.action) != nil else { continue }
      let action = event.action
      precondition(p.action == .rowing && p.doorTime > 14)
      c.rainAhead = true
      let turn = lake.sample(frame: frame, time: time, debug: c)
      let finishingBite = FishingTrip(seed: p.seed).bite(at: p.age - 14) != nil
      precondition(turn.earlyReturn == !finishingBite && turn.detail == event && turn.route == p.route)
      var current = turn
      for step in 1...540 {
        current = lake.sample(frame: frame, time: time + Double(step) / 30, debug: c)
        let age = event.age + Double(step) / 30
        if step == 122 { precondition(current.earlyReturn) }
        if age >= action.duration(seed: event.seed) - 0.00001 {
          if step >= 122 { break }
          continue
        }
        precondition(current.detail?.seed == event.seed && abs(current.detail!.age - age) < 0.00001)
        if action == .cat { precondition(current.routeAge < 26 || current.skipWelcome) }
      }
      break
    }
    if pending.isEmpty { return }
  }
  preconditionFailure("Missing boat overlap with \(pending)")
}

private func checkQuietReeds() {
  var scene = DebugScene()
  scene.season = .autumn
  scene.conditions.temperature = 15
  scene.hour = 18
  scene.terrain = .water
  var frame = scene.makeDay().frame(at: scene.hour)
  frame.recentRain = true
  let lake = LakeSession()
  let controls = LakeControls(seed: 4)
  var quietUntil = 0
  var banks = Set<Bool>()
  var previous = lake.sample(frame: frame, time: 1, debug: controls).waterPose
  for tick in 1...3600 {
    let pose = lake.sample(frame: frame, time: 1 + Double(tick) / 30, debug: controls).waterPose
    if previous.seed != pose.seed {
      if previous.jumpAge != nil && SceneEvent.landing(previous.seed) / 40 == Heron.target / 40
        || previous.frogNearHeron && previous.leaps
      {
        quietUntil = tick + 450
      }
      if pose.leaps {
        precondition(pose.plan.heron && pose.frogOnRight == (tick < quietUntil))
        banks.insert(pose.frogOnRight)
      }
    } else if pose.leaps {
      precondition(pose.frogOnRight == previous.frogOnRight)
    }
    previous = pose
  }
  precondition(banks.count == 2)
}

// A translating bird can still have frozen wings. Measure its silhouette
// in source pixels, excluding reflections and rings, over each half second.
private func checkWingbeats(_ pose: LakePose, from start: Double, to end: Double) {
  var pose = pose
  let grid = SceneGrid()
  var heights = [Int]()
  for tick in 0..<Int((end - start) * 30) {
    pose.age = start + Double(tick) / 30
    var top = grid.height, bottom = 0
    pose.drawHeron(grid: grid) { _, y, _, alpha in
      guard alpha == 1 else { return }
      top = min(top, y)
      bottom = max(bottom, y)
    }
    heights.append(bottom - top)
    if heights.count == 15 {
      precondition(heights.max()! - heights.min()! >= 2, "Still wings at \(pose.age)")
      heights.removeFirst()
    }
  }
}

private func checkHeronTrip(_ plan: LakePlan) {
  for seed in [21, 22] {
    var pose = LakePose(plan: plan, action: .perch, seed: seed)
    let trip = pose.heronTrip
    checkWingbeats(pose, from: trip.launch, to: trip.arrival)
    checkWingbeats(pose, from: trip.leave, to: trip.home)
    precondition(trip.catYields == (seed == 22))
    precondition(trip.crossing >= 9 && trip.duration == LakeAction.perch.duration(seed: seed))
    pose.age = trip.warning
    precondition(pose.cat(at: 190).x == 169)
    pose.age += 3
    precondition(trip.catYields ? pose.cat(at: 190).x > 169 : pose.cat(at: 190).x == 158)

    for grid in [SceneGrid(), SceneGrid(height: 427, header: 113)] {
      let water = Heron.water(grid)
      var previous: (x: Int, y: Int)?
      for tick in 0...Int((trip.duration * 30).rounded()) {
        pose.age = Double(tick) / 30
        var bill: (x: Int, y: Int)?
        var top = grid.height, bottom = 0
        var ring = false
        pose.drawHeron(
          grid: grid, pixel: { x, y, color, alpha in
            if color == 0xf2f9e3 && alpha > 0 { ring = true }
            guard alpha == 1 else { return }
            if color == 0xffbf5b { bill = (x, y) }
            top = min(top, y)
            bottom = max(bottom, y)
          })
        let age = pose.age
        guard let bill else { preconditionFailure("Missing heron bill at \(age)") }
        // Track the bill independently of the changing wingspan. The two
        // turns foreshorten it while both feet stay on the same spot.
        if let previous {
          let turning = (trip.home + 0.7...trip.home + 1.4).contains(age)
            || (trip.leave - 0.9...trip.leave - 0.5).contains(age)
          precondition(abs(bill.y - previous.y) <= 3 && abs(bill.x - previous.x) <= (turning ? 6 : 2),
                       "Heron jump at \(age) from \(previous) to \(bill)")
        }
        previous = bill
        if age < 0.4 || age > trip.home + 1.4 {
          precondition(bottom == water - 1 && (18...19).contains(water - top))
        }
        if (trip.arrival + 0.5...trip.warning - 0.5).contains(age) {
          precondition(top == grid.shore - 6 && bottom == grid.shore - 1)
        }
        if abs(age - (trip.warning + 1.6)) < 0.01 {
          precondition((bottom == grid.shore - 1) == trip.catYields)
        }
        if abs(age - (trip.launch + 0.1)) < 0.01 || abs(age - (trip.home + 0.1)) < 0.01 {
          precondition(ring)
        }
      }
    }
  }
}

private func checkStartledHeron(_ plan: LakePlan) {
  // A short visit, a long visit, and an axe blow the heron ignores.
  for seed in [3, 21, 22] {
    let logs = Woodcutting(seed: seed)
    var pose = LakePose(plan: plan, action: .wood, seed: seed)
    let end = LakeAction.wood.duration(seed: seed, plan: plan)
    precondition(logs.duration(heron: false) == logs.home + 2)
    precondition(pose.flushedHeron == (seed != 22))
    if pose.flushedHeron {
      precondition(logs.heronLanding >= logs.home + 4.5 && end >= logs.heronLanding + 1)
      checkWingbeats(pose, from: logs.heronLaunch, to: logs.heronLaunch + 1.7)
      checkWingbeats(pose, from: logs.heronLanding - 3.5, to: logs.heronLanding)
    } else {
      precondition(end == logs.home + 2)
    }
    for grid in [SceneGrid(), SceneGrid(height: 427, header: 113)] {
      let water = Heron.water(grid)
      var previous: (x: Int, y: Int)?
      var hidden = 0
      for tick in 0..<Int(end * 30) {
        let age = Double(tick) / 30
        pose.age = age
        var bill: (x: Int, y: Int)?
        var bottom = 0
        var ring = false
        pose.drawHeron(grid: grid) { x, y, color, alpha in
          if color == 0xf2f9e3 { ring = true }
          guard x >= 0 && alpha == 1 else { return }
          if color == 0xffbf5b { bill = (x, y) }
          bottom = max(bottom, y)
        }
        if bottom == 0 { hidden += 1 }
        let out = age - logs.heronLaunch
        let back = logs.heronLanding - age
        if !pose.flushedHeron || age < logs.alarm || back < -0.6 {
          precondition(bottom == water - 1 && (bill?.x ?? 0) > Heron.x)
        } else if out >= -0.55 && out < 1.35 {
          precondition((bill?.x ?? 276) < Heron.x)
        } else if (1.35..<1.7).contains(out) {
          precondition(bottom > 0)
        } else if (2.1..<3).contains(out) {
          precondition(bottom == 0)
        } else if back < 2 {
          precondition(bill != nil)
        }
        if pose.flushedHeron && ((0..<0.8).contains(out) || (0..<0.8).contains(-back)) {
          precondition(ring)
        }
        if let bill, let previous {
          let turning = (-1.3 ... -0.5).contains(out)
          precondition(abs(bill.x - previous.x) <= (turning ? 6 : 2) && abs(bill.y - previous.y) <= 3,
                       "Firewood heron jump at \(age) from \(previous) to \(bill)")
        }
        previous = bill
      }
      precondition(pose.flushedHeron ? hidden >= 30 : hidden == 0)
    }
  }
}

private func checkReedsAndMallards(_ noon: Frame) {
  let plan = LakePlan(noon, showHeron: true)
  // Previously the fish leapt through a duck on the final dragonfly pass.
  let crossing = LakePose(plan: plan, crossing: LakeActivity(action: .ducks, seed: 23834, age: 25.4 - 5.533333))
  precondition(!crossing.admits(.dragonfly, seed: 39672))
  let trailing = LakePose(plan: plan, crossing: LakeActivity(action: .ducks, seed: 7967, age: 30.2))
  precondition(!trailing.admits(.fish, seed: 31724))
  precondition(trailing.admits(.fish, seed: 21))
  let family = LakePose(plan: plan, crossing: LakeActivity(action: .ducks, seed: 21))
  precondition(family.duckPose!.defendsBrood && !family.admits(.ducks, seed: 21))
  for action in [LakeAction.watering, .wood, .greeting, .rowing, .osprey, .pierFishing] {
    let host = LakePose(plan: plan, action: action, seed: 21)
    let compatible = [.watering, .wood, .greeting].contains(action)
    precondition(host.admits(.ducks, seed: 21) == compatible)
    precondition(family.admits(action, seed: 21) == compatible)
  }
  for seed in [21, 22, 40, 67] {
    var pier = LakePose(plan: plan, action: .pierFishing, seed: seed)
    let release = FishingTrip(seed: seed).extra + (pier.bucket ? 27.5 : 18)
    pier.age = release - 30.7
    precondition(!pier.admits(.ducks, seed: 21))
    pier.age = release - 30.5
    precondition(pier.admits(.ducks, seed: 21))
  }
  let near = LakePose(plan: plan, action: .fish, seed: 21, age: 2.5)
  let far = LakePose(plan: plan, action: .fish, seed: 53, age: 2.5)
  precondition(near.heronStrikes && !near.relocates)
  precondition(!far.heronWatching && far.relocates)
  precondition(SceneEvent.landing(near.seed) == Heron.target)
  for grid in [SceneGrid(), SceneGrid(height: 427, header: 113)] {
    let water = Heron.water(grid)
    precondition(SceneEvent.surface(near.seed, grid: grid) == water)
    precondition(SceneEvent.surface(far.seed, grid: grid) == grid.shore + 24)
    // The bill must touch the same patch of water as the fish.
    for (time, height) in [(0.0, 19), (1.95, 16), (2.5, 11), (3.75, 18)] {
      var pose = near
      pose.age = time
      var top = grid.height
      var contact = false
      var reflection = false
      pose.drawHeron(
        grid: grid, pixel: { x, y, color, alpha in
          precondition((40...96).contains(x) && y > grid.shore && y < grid.height)
          top = min(top, y)
          if x == Heron.target && y == water && color == 0xffbf5b { contact = true }
          if y > water + 3 && alpha < 0.5 { reflection = true }
        })
      precondition(top == water - height && reflection && contact == (time == 2.5), "Heron at \(time)s, height \(water-top), reflected \(reflection), contact \(contact)")
    }
    let frog = LakePose(plan: plan, action: .frog, age: 6.66 + LakePose.frogDelay(0))
    var eyes = false
    frog.drawWaterEdge(
      grid: grid,
      stamp: { rows, x, y, _ in
        if rows.first == "P.P" { eyes = x == Heron.target && y == water }
      }, pixel: { _, _, _, _ in })
    precondition(eyes)
    var right = frog
    right.frogOnRight = true
    var rightEyes = false
    right.drawWaterEdge(
      grid: grid, stamp: { rows, x, _, _ in
        if rows.first == "P.P" { rightEyes = x > 200 }
      }, pixel: { _, _, _, _ in })
    precondition(rightEyes)
    func heron(_ pose: LakePose) -> [Int] {
      var body = [Int]()
      pose.drawHeron(
        grid: grid, pixel: { x, y, _, _ in body.append(y * 276 + x) })
      return body
    }
    precondition(heron(right) == heron(LakePose(plan: plan, age: frog.age)))
    precondition(heron(right) != heron(frog))
  }

  var meals = Set<Int>(), waits = Set<Bool>(), jumps = Set<Bool>(), echoes = Set<Bool>()
  for seed in 0..<128 {
    let ducks = LakePose(plan: plan, action: .ducks, seed: seed)
    meals.insert(ducks.meals)
    waits.insert(ducks.straggler)
    precondition(!ducks.defendsBrood || ducks.straggler)
    let frog = LakePose(plan: plan, action: .frog, seed: seed, age: 3.6 + LakePose.frogDelay(seed))
    jumps.insert(frog.leaps)
    precondition(frog.startle == (frog.leaps ? 1 : 0))
    let fish = LakePose(plan: plan, action: .fish, seed: seed)
    echoes.insert(fish.secondSplash != nil)
    if fish.secondSplash != nil { precondition(!fish.relocates && !fish.heronNearSplash) }
  }
  precondition(meals == Set(1...4) && waits.count == 2 && jumps.count == 2 && echoes.count == 2)
  var directions = Set<Bool>()
  for seed in 21...32 {
    var pose = LakePose(plan: plan, action: .ducks, seed: seed)
    let duration = Int(LakeAction.ducks.duration(seed: seed, plan: plan))
    directions.insert(pose.swimsRight)
    let sign = pose.swimsRight ? 1 : -1
    let start = pose.duckX
    for second in 1...duration {
      let x = pose.duckX
      let tail = x - sign * Int(pose.lag.rounded())
      pose.age = Double(second)
      let travel = sign * (pose.duckX - x)
      precondition((0...4).contains(travel))
      precondition((0...4).contains(sign * (pose.duckX - tail) - Int(pose.lag.rounded())))
      if (34...39).contains(second) { precondition(travel == (pose.straggler ? 0 : 4)) }
      if pose.guarding { precondition(pose.duckX == 149 && pose.lag > 10) }
    }
    precondition(sign * (pose.duckX - start) >= 320 && pose.lag == 0)
  }
  precondition(directions.count == 2)
  for action in [LakeAction.thunder, .rowing] {
    var pose = LakePose(plan: plan, action: action, seed: 21, earlyReturn: true)
    var positions = [Int]()
    for tick in 0..<Int(action.duration(seed: 21) * 30) {
      pose.age = Double(tick) / 30
      var current = [Int]()
      pose.shelteringDucks(
        shore: 142, stamp: { _, x, _, _ in current.append(x) }, pixel: { _, _, _, _ in })
      if current.count == 2 { positions.append(current[0]) }
    }
    precondition(positions.count > 30)
    for (x, next) in zip(positions, positions.dropFirst(30)) { precondition(abs(x - next) <= 4) }
  }
}

private func checkMallardFlock(_ noon: Frame) {
  let plan = LakePlan(noon)
  let family = LakePose(plan: plan, crossing: LakeActivity(action: .ducks, seed: 21, age: 12))
  let flock = LakePose(plan: plan, crossing: LakeActivity(action: .mallards, seed: 21, age: 7))
  precondition(!family.admits(.mallards, seed: 21) && !family.admits(.osprey, seed: 21))
  precondition(!flock.admits(.ducks, seed: 21) && flock.admits(.osprey, seed: 21))
  precondition(!flock.admits(.rowing, seed: 21))
  let visitor = LakePose(plan: plan, action: .osprey, seed: 21, age: 5)
  precondition(!visitor.admits(.ducks, seed: 21) && !visitor.admits(.mallards, seed: 21))

  var counts = Set<Int>(), routes = Set<Int>(), plumage = Set<Bool>()
  for seed in 1...96 {
    let path = MallardFlock(seed: seed)
    counts.insert(path.count)
    routes.insert((path.right ? 4 : 0) + (path.fliesIn ? 2 : 0) + (path.takeoff.isFinite ? 1 : 0))
    let sign = path.right ? 1 : -1
    for i in 0..<path.count {
      plumage.insert(path.drake(i))
      var previous = path.x(i, age: 0)
      precondition(path.right ? previous < -4 : previous > 279)
      for tick in 1...Int(path.duration * 30) {
        let age = Double(tick) / 30
        let x = path.x(i, age: age)
        precondition((0...2).contains(sign * (x - previous)))
        if i > 0 { precondition(sign * (path.x(i - 1, age: age) - x) >= 12) }
        previous = x
      }
      precondition(path.right ? previous > 279 : previous < -4)
    }
  }
  precondition(counts == [1, 2, 3] && routes == Set(0...7) && plumage == [false, true])

  // An automatic visitor interrupts the actual swim. A high pass leaves it untouched.
  for seed in [14, 177] {
    let session = LakeSession()
    var controls = LakeControls(seed: seed, speed: 0)
    func sample() -> LakePose { session.sample(frame: noon, time: 1, debug: controls) }
    var pose = sample()
    for _ in 1...90 {
      controls.steps += 15
      pose = sample()
      if pose.action == .osprey { break }
    }
    guard let swim = pose.crossing else { preconditionFailure("Missing flock") }
    precondition(pose.action == .osprey && swim.action == .mallards && pose.dives == (seed == 14))
    let original = MallardFlock(seed: swim.seed)
    let route = pose.mallardRoute
    for tick in 0..<330 {
      let t = Double(tick) / 30
      let age = swim.age + t
      let current = sample()
      if age < route.duration {
        precondition(current.crossing?.seed == swim.seed && abs(current.crossing!.age - age) < 0.0001)
        if t < 4 || !pose.dives {
          precondition(current.mallardRoute.x(0, age: age) == original.x(0, age: age))
        }
        if tick == 174 {
          var bodies = 0
          current.mallardRoute.draw(age: age, shore: 142, stamp: { rows, _, y, _ in
            if rows[0].count > 5 {
              bodies += 1
              precondition(pose.dives ? y < 142 : y > 142)
            }
          }, pixel: ignoreFinePixel)
          precondition(bodies == original.count)
        }
      } else {
        precondition(pose.dives && current.crossing == nil)
      }
      controls.steps += 1
    }
    precondition((sample().crossing == nil) == pose.dives)
  }
}

private func checkFishing(_ noon: Frame, _ winter: Frame) {
  let grid = SceneGrid()
  var counts = Set<Int>()
  var outcomes = Set<Int>()
  var shortFirst = Set<Bool>()
  for seed in 1...256 {
    let trip = FishingTrip(seed: seed)
    counts.insert(trip.count)
    var landed = 0
    var last = 0.0
    for index in 0..<trip.count {
      let bite = trip[index]
      if index == 0 {
        precondition((15...28).contains(bite.time))
      } else {
        precondition((12...48).contains(bite.time - last))
      }
      precondition(trip.bite(at: bite.time - 1) == nil)
      precondition(trip.bite(at: bite.time + 1)?.landed == bite.landed)
      precondition(trip.hasFish(at: bite.time) == (landed > 0))
      if bite.landed { landed += 1 }
      precondition(trip.hasFish(at: bite.time + 2) == (landed > 0))
      last = bite.time
    }
    if trip.count == 3 {
      shortFirst.insert(trip[1].time - trip[0].time < trip[2].time - trip[1].time)
    }
    precondition(last + 3 <= trip.extra && trip.caught == (landed > 0))
    outcomes.insert(landed)
  }
  precondition(counts == Set(0...5) && outcomes == Set(0...5) && shortFirst.count == 2)

  for (action, start) in [(LakeAction.rowing, 14.0), (.pierFishing, 6.7), (.iceFishing, 8.6)] {
    let source = action == .iceFishing ? winter : noon
    let plan = LakePlan(source)
    for seed in [10, 21, 22, 23, 56] {
      let trip = FishingTrip(seed: seed)
      let duration = action.duration(seed: seed)
      let returnTime = action == .pierFishing && LakePose.leavesBucket(seed) ? 24.7 : start
      precondition(duration - start - returnTime >= 60)
      var pose = LakePose(plan: plan, action: action, seed: seed)
      // Check the rendered catches as well as the schedule. A lost bite still moves the rod.
      func showsFish(_ time: Double) -> Bool {
        pose.age = start + time
        var frame = source
        frame.route = pose.route
        let boat = BoatPose(frame: frame, grid: grid, wind: 0)
        var fish = false
        pose.drawFisher(
          grid: grid, dark: false, boat: boat,
          fine: { _, _, color, _ in
            if color == 0x8be4dd { fish = true }
          }, figure: { _, _, _, _ in }, pixel: ignoreFinePixel)
        return fish
      }
      if seed == 10 {
        precondition(trip.count == 0 && !pose.bucket)
        for second in 0...Int(trip.extra) {
          precondition(trip.bite(at: Double(second)) == nil && !showsFish(Double(second)))
          precondition(pose.fisherOutside)
        }
        pose.age = trip.extra + 32
        precondition(!pose.offering && !pose.slip)
      }
      if seed == 23 { precondition(trip.count == 5 && (0..<5).allSatisfy { trip[$0].landed }) }
      if seed == 56 { precondition(trip.count == 5 && !trip.caught) }
      let stops = pose.stops
      precondition(stops == stops.sorted() && stops.last! < duration)
      for index in 0..<trip.count {
        let (time, landed) = trip[index]
        precondition(stops.contains(start + time + 1.1))
        precondition(!showsFish(time - 1) && showsFish(time + 1.1) == landed)
        precondition(pose.fisherOutside && pose.doorTime >= start)
        precondition(!showsFish(time + 4))
      }
    }

    // Follow an entire automatic visit at normal speed while other actors keep moving.
    let controls = LakeControls(seed: action == .pierFishing ? 492 : 32)
    let session = LakeSession()
    var starts = Set<Int>()
    var seen = false
    for tick in 0...1600 {
      let live = session.sample(frame: source, time: 1 + Double(tick) / 10, debug: controls)
      if live.action != action {
        if seen { break }
        continue
      }
      seen = true
      if live.doorTime >= start {
        for event in live.events where event.age == 0 && event.action != action {
          starts.insert(event.seed)
        }
      }
    }
    precondition(starts.count >= 4, action.rawValue)
  }
}

private func checkIceHole(_ winter: Frame) {
  let grid = SceneGrid()
  func opacity(_ pose: LakePose) -> Double {
    var result = 0.0
    pose.drawShore(grid: grid, frame: winter, fine: ignoreFinePixel) { x, y, color, alpha in
      if x == 150 && y == grid.shore + 24 && color == 0x101523 { result = alpha }
    }
    return result
  }

  let session = LakeSession()
  var controls = LakeControls(seed: 32, speed: 0)
  func sample(_ frame: Frame = winter, seeking: Bool = false) -> LakePose {
    session.sample(frame: frame, time: 1, seeking: seeking, debug: controls)
  }
  _ = sample()
  controls.skips += 1
  precondition(sample().action == .iceFishing)
  var previous = 1.0
  var overlap = false
  let duration = Int(LakeAction.iceFishing.duration(seed: controls.seed))
  for second in 1...(duration + 16) {
    controls.steps += 30
    let pose = sample()
    let alpha = opacity(pose)
    switch second - duration {
    case ...5: precondition(alpha == (second <= 8 ? 0 : 1))
    case 6...14:
      precondition(alpha > 0 && alpha < previous)
      if second == duration + 10 { precondition(abs(alpha - 0.5) < 0.001) }
      if pose.action != nil { overlap = true }
      previous = alpha
      precondition(sample() == pose)
    default: precondition(alpha == 0)
    }
  }
  precondition(overlap)

  for seek in [false, true] {
    controls.restart += 1
    _ = sample()
    controls.skips += 1
    _ = sample()
    controls.steps += 18 * 30
    precondition(opacity(sample()) == 1)
    var frame = winter
    frame.frozen = seek
    if seek {
      precondition(opacity(sample(frame, seeking: true)) == 0)
    } else {
      let leaving = sample(frame)
      precondition(leaving.earlyReturn && leaving.plan.frozen && opacity(leaving) == 1)
      controls.steps += 14 * 30
      let ashore = sample(frame)
      precondition(ashore.action == nil && ashore.detail?.action == .roof)
      controls.steps += 6 * 30
      precondition(sample(frame).detail == nil)
      let thawed = sample(frame)
      precondition(!thawed.plan.frozen && opacity(thawed) == 0)
    }
    precondition(opacity(sample()) == 0)
  }
}

// At the same instant, the choice of which actor was considered first
// cannot change the result. Later starts use the remaining choreography.
private func checkStartOrder(_ plan: LakePlan) {
  func starting(_ action: LakeAction, seed: Int) -> LakePose {
    let event = LakeActivity(action: action, seed: seed)
    if action.inSky { return LakePose(plan: plan, sky: event) }
    if action.isCrossing { return LakePose(plan: plan, crossing: event) }
    if action.isDetail(seed: seed) { return LakePose(plan: plan, detail: event) }
    return event.pose(plan)
  }
  for seed in [21, 53] {
    for first in LakeAction.allCases {
      let pose = starting(first, seed: seed)
      precondition(!pose.admits(first, seed: seed))
      for second in LakeAction.allCases {
        let other = starting(second, seed: 21)
        precondition(
          pose.admits(second, seed: 21) == other.admits(first, seed: seed),
          "Start order changed compatibility of \(first) and \(second)")
      }
    }
  }
}

private func checkAutomaticCrossing(_ noon: Frame) {
  // Start with a family in Automatic, then use the same observation clock as
  // the dashboard. The independent swim must survive actions and quiet gaps.
  let session = LakeSession()
  var controls = LakeControls(seed: 67, speed: 0)
  func sample(_ frame: Frame = noon, seeking: Bool = false) -> LakePose {
    session.sample(frame: frame, time: 1, seeking: seeking, debug: controls)
  }
  _ = sample()
  controls.skips += 1
  let entry = sample()
  precondition(entry.action == nil && entry.duckPose?.defendsBrood == true)
  let duration = Int(LakeAction.ducks.duration(seed: controls.seed))
  var starts = Set<Int>()
  var witnessedMeeting = false
  for tick in 1..<(duration * 30) {
    controls.steps += 1
    let pose = sample()
    guard let family = pose.duckPose else { preconditionFailure("Interrupted swim") }
    precondition(family.seed == controls.seed && abs(family.age - Double(tick) / 30) < 0.0001)
    if let action = pose.action {
      precondition(action != .ducks && action != .rowing && action != .osprey)
      starts.insert(pose.seed)
    }
    for event in pose.events where event.action != .ducks { starts.insert(event.seed) }
    if tick == 420 { precondition(!starts.isEmpty) }
    if family.guarding {
      var bib = [Int]()
      var mallard = false
      pose.drawCat(grid: SceneGrid(), dark: false) { x, _, color, _ in
        if color == 0xfff5dc { bib.append(x / 2) }
      }
      pose.drawShore(grid: SceneGrid(), frame: noon, fine: ignoreFinePixel) { _, _, color, _ in
        if color == 0x126052 { mallard = true }
      }
      precondition(bib.count == 1 && (166...179).contains(bib[0]) && mallard)
      witnessedMeeting = true
      // Exercise a compatible shore task regardless of the random draw.
      let watering = LakePose(plan: pose.plan, action: .watering, age: 5, crossing: pose.crossing)
      var colors = Set<Int>()
      func collect(_: Int, _: Int, _ color: Int, _: Double) { colors.insert(color) }
      watering.drawShore(grid: SceneGrid(), frame: noon, fine: collect, plot: collect)
      watering.drawCat(grid: SceneGrid(), dark: false) { _, _, color, _ in colors.insert(color) }
      precondition(colors.isSuperset(of: [0xc9332d, 0x126052, 0xfff5dc]))
    }
    if tick == 900 {
      precondition(sample() == pose)
      controls.speed = 1
      let held = session.sample(frame: noon, time: 1.05, paused: true, debug: controls)
      precondition(held == pose && sample() == pose)
      controls.speed = 0
    }
  }
  precondition(starts.count >= 3 && witnessedMeeting)
  var family = entry.duckPose!
  family.age = 27
  precondition(!family.canShareLake(with: .greeting, seed: 21))
  precondition(family.canShareLake(with: .roof, seed: 21))
  family.age = 37
  precondition(family.canShareLake(with: .greeting, seed: 21))
  controls.steps += 2
  precondition(sample().crossing == nil)

  // Seeking clears a visit immediately. A weather update keeps the lake
  // open just long enough for the family to reach the bank.
  for freeze in [false, true] {
    controls.restart += 1
    precondition(sample().crossing == nil)
    controls.skips += 1
    precondition(sample() == entry)
    var frame = noon
    frame.frozen = freeze
    if freeze {
      controls.steps += 30
      let leaving = sample(frame)
      precondition(!leaving.plan.frozen && leaving.duckPose?.seed == entry.duckPose?.seed)
      precondition(leaving.duckPose?.age == 2.5)
      controls.steps += 40 * 30
      precondition(sample(frame).duckPose == nil)
      controls.steps += 6 * 30
      precondition(sample(frame).plan.frozen)
    } else {
      precondition(sample(frame, seeking: true).duckPose == nil)
    }
    precondition(sample().crossing == nil)
  }
}
