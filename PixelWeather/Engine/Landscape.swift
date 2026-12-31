// Swift port of Pixel Weather, © 2026 Aaditya Chowdhury. See Notices.txt.
// Terrain.bin contains the original material, normal and base-tone maps.
import Foundation

/// The artwork has 142 rows above the lake and 74 below. Only the sky
/// and the water grow. All coordinates here refer to square source pixels.
struct SceneGrid: Equatable {
  let height, shore, header: Int
  var extraSky: Int { shore - 142 }
  var lake: Int { height - shore }

  init(height: Int = 216, header: Int = 0) {
    self.height = max(216, height)
    shore = 142 + ((self.height - 216) * 3 + 2) / 4
    // Reserve room for the mountain (78 rows) and the sky disk above it.
    self.header = min(max(header, 0), max(0, shore - 118))
  }
}

struct Landscape {
  let grid: SceneGrid
  private let art = Artwork.shared
  private let vegetation: Vegetation
  private let crystals: [SnowGlints.Site]
  private let iceWindows: [Int]
  private let mat, bank, snow: [UInt8], base, turn, grain, edge, dust: [Double]
  private static let terrain = Artwork.data("Terrain", "bin")
  init(grid: SceneGrid = SceneGrid()) {
    self.grid = grid
    let data = Self.terrain
    let n = 276 * 216
    precondition(data.count == 11 * n)
    // Shift the original land and pier together. Newly exposed sky is
    // empty, and all rows past the bottom of the map are open water.
    let above = grid.extraSky * 276
    let below = (grid.lake - 74) * 276
    func expand<T>(_ values: some Collection<T>, sky: T, lake: T) -> [T] {
      Array(repeating: sky, count: above) + values + Array(repeating: lake, count: below)
    }
    let m = expand(data.prefix(n), sky: 0, lake: 12)
    mat = m
    var foreground = Array(repeating: 0, count: above + below) + data[n..<2 * n]
    vegetation = Vegetation(grid: grid, materials: m, bank: &foreground)
    bank = foreground
    // Sample the hand-drawn frozen lake independently of the mountain.
    var winter = Array(repeating: UInt8(0), count: above)
    winter.reserveCapacity(m.count)
    winter.append(contentsOf: data[2 * n..<2 * n + 142 * 276])
    for row in 0..<grid.lake {
      let start = 2 * n + (142 + row * 74 / grid.lake) * 276
      winter.append(contentsOf: data[start..<start + 276])
    }
    snow = winter
    func floats(_ start: Int) -> [Double] {
      let values = data[(start * n)..<((start + 4) * n)].withUnsafeBytes {
        $0.bindMemory(to: Float.self).map(Double.init)
      }
      return expand(values, sky: 0, lake: 0)
    }
    base = floats(3)
    turn = floats(7)
    // Sample snow on the mountain, roof and near banks. The blue ice
    // starts at shade 6 and should never twinkle like fresh powder.
    var sites = [SnowGlints.Site]()
    var windows = [Int]()
    for i in (grid.extraSky * 276)..<winter.count {
      let x = i % 276, y = i / 276
      if winter[i] == 11 { windows.append(i) }
      let mountain = m[i] == 1 && (3...4).contains(winter[i])
      let roof = m[i] == 8 && base[i] > 0.25
      let bank = y >= grid.shore && y < grid.height - 12 && (3...4).contains(winter[i])
        && (2...273).contains(x)
      if mountain || roof || bank {
        sites.append(.init(x: x, y: y, slope: mountain ? turn[i] : 0))
      }
    }
    crystals = sites
    iceWindows = windows
    grain = (0..<m.count).map { Double(Float(hashCell($0, 41) - 0.5)) }
    edge = (0..<276).map { x in
      var y = 0
      while y < grid.shore && m[y * 276 + x] == 0 { y += 1 }
      return Double(y) / 2
    }
    dust = (0..<(276 * grid.shore)).map { i in
      let x = unit(i % 276)
      let y = unit(i / 276) - Double(grid.extraSky) * 0.24
      return fbm(x / 7, y / 5) - 0.28
    }
  }
  // Cards share the scene tables. City rows skip terrain shading and reflections.
  static let card = Landscape()
  static let cardRows = 84

  func skyline(at x: Int) -> Int { Int(edge[x] * 2) }

  private func nightLevel(_ h: Double) -> Double {
    1 - ease(4.6, 6.4, h) * (1 - ease(19.4, 21, h))
  }

  // Only redraw the frozen lake at particle speed. Keep the two ramps
  // (snowbanks and blue ice) separate, including their brightest pixels.
  func driftingIce(_ drift: DriftingSnow, frame: Frame) -> Pixels {
    let colors = art.palette(
      moment: frame.moment, weather: frame.weather, night: nightLevel(frame.moment.scene), ice: true
    ).colors
    let start = grid.shore * 276
    var lake = snow[start...].map { colors[3 + Int($0)] }
    drift.draw(grid: grid) { x, y, steps in
      let i = y * 276 + x
      let shade = Int(snow[i])
      guard shade < 10 else { return }
      lake[i - start] = colors[3 + min(shade <= 5 ? 5 : 10, shade + steps)]
    }
    Cabin(frame: frame)?.lightIce(&lake, indices: iceWindows, start: start, palette: colors)
    return Pixels(rgba: lake, sky: [])
  }

  private func disk(_ arc: Arc?, moon: Bool, skyOnly: Bool) -> SkyDisk {
    var body = SkyDisk(arc, moon: moon, edge: edge, grid: grid)
    if skyOnly {
      // Keep the arc between the name and temperature on narrow cards.
      body.x = 53 + body.x * 0.38
      body.y = min(40, body.y)
    }
    return body
  }

  func moonDisk(for frame: Frame, skyOnly: Bool = false) -> SkyDisk {
    disk(frame.phase == 0 ? nil : frame.moment.moon, moon: true, skyOnly: skyOnly)
  }

  func starField(for frame: Frame, skyOnly: Bool = false) -> StarField? {
    let moon = moonDisk(for: frame, skyOnly: skyOnly)
    return StarField(grid: grid, frame: frame, moon: moon, skyOnly: skyOnly)
  }

  func foregroundReeds(_ gust: Gust) -> Set<Int> {
    var indices = Set<Int>()
    vegetation.reedPixels(gust) { indices.insert($0) }
    return indices
  }

  func onBank(_ index: Int) -> Bool { bank[index] > 0 }

  func render(
    _ f: Frame, skyOnly: Bool = false, lightning: Lightning? = nil, stars: StarField? = nil
  ) -> Pixels {
    let rows = skyOnly ? Self.cardRows : grid.shore
    let h = f.moment.scene
    let w = f.weather
    let ice = f.frozen
    let sun = disk(f.moment.solar, moon: false, skyOnly: skyOnly)
    let moon = moonDisk(for: f, skyOnly: skyOnly)
    let night = nightLevel(h)
    let (rgb, l, alpenglow) = art.palette(moment: f.moment, weather: w, night: night, ice: ice)
    let sto = sat(1 - w.clear - w.fog)
    let sky = w.clear + w.fog * 0.15
    let mist = max(w.fog, 0.15 * (h > 8.4 ? ease(8.4, 24, h) : 1 - ease(4.6, 6.4, h)))
    let murk = f.daytimeFog
    let cabin = skyOnly ? nil : Cabin(frame: f)
    let lit = (1 - night) * (1 - sto * 0.85) * (1 - murk * 0.7)
    // Bring in the eastern light before the disk clears the horizon.
    // The scene clock reaches 6 at sunrise regardless of day length.
    let lx = h < 6 ? -ease(4.6, 6, h) : max(-1, min(1, (sun.x - 66) / 40))
    let sunlight = sky * ease(6, 6.15, h)
    // At either horizon the lunar arc disappears. Fade the halo and the
    // light reaching the mountain before losing the disk's direction.
    let arcHeight = f.moment.moon.map { min($0.p, 1 - $0.p) } ?? 0
    let glow = (1 - cos(Double(f.phase) * .pi / 4)) * 0.5
    let halo = glow * moon.alpha * night * sky * ease(0, 0.06, arcHeight)
    let direction = max(-1, min(1, (moon.x - 66) / 40))
    let lunar = direction * moon.alpha * sky * night * min(1, 2 * glow)
    let grazing = max(0, glow - 0.5) * ease(0.35, 0.12, arcHeight)
    let low = 1 - night * 0.62
    let dim = max(night, ease(18.3, 19, h))
    let white = ice ? 1 - night * 0.45 : 0
    var mat = self.mat
    let offsets = skyOnly ? [] : vegetation.canopy(f.gust, materials: &mat)
    var tone = [Double](repeating: 0, count: skyOnly ? 276 * rows : mat.count)
    // Reserve warm accents before quantizing the rest of the landscape.
    var pixels = [UInt32](repeating: 0, count: tone.count)
    var open =
      skyOnly ? Array(repeating: true, count: tone.count) : mat.prefix(276 * rows).map { $0 == 0 }
    for y in 0..<rows {
      let worldY = unit(y)
      let v = worldY * 142 / Double(grid.shore)
      let terrainY = unit(y - grid.extraSky)
      // The summit keeps its cool highlights longer than the lower slopes.
      let descent = ease(31, 65, terrainY)
      let moonlight = lunar * ease(0.026 * descent, 0.06 + 0.025 * descent, arcHeight)
      let rim = grazing * ease(48, 31, terrainY)
      let q = sat((v - 21) / 45)
      let skyTone = mix(l[0], l[1], pow(q, l[2] * 0.82)) + 0.055 * w.clear
      for x in 0..<276 {
        let u = unit(x)
        let i = y * 276 + x
        let m = skyOnly ? 0 : mat[i]
        let source = offsets.isEmpty ? i : i + Int(offsets[i])
        let b = base[source]
        let n = turn[source]
        var o = skyTone
        if m <= 1 && sun.alpha > 0 && sky > 0 {
          let d = hypot(u - sun.x, worldY - sun.y)
          if d >= sun.r {
            o +=
              exp(-(d - sun.r) / l[7]) * l[6] * sunlight * sat(2.22 - o)
              * ease(4, 26, v + (u < 48 ? 0 : 14))
          }
        }
        switch m {
        case 0:
          if night > 0.02 {
            if let stars {
              if !stars.band.isEmpty { o += Double(stars.band[i]) * dust[i] }
            } else {
              // Standalone artwork without a projected star field uses the original sky.
              let band = (u * 0.62 + (worldY - Double(grid.extraSky) * 0.24) * 1.1 - 78) / 13
              o += exp(-sq(band)) * dust[i] * 1.15 * night * (1 - q * 0.6)
            }
            if halo > 0 {
              let d = hypot(u - moon.x, worldY - moon.y)
              if d >= moon.r { o += exp(-(d - moon.r) / 8) * halo }
            }
          }
        case 1:
          if let alpenglow {
            pixels[i] = alpenglow.color(
              x: x, row: y - grid.extraSky, base: b, slope: n, snow: ice && snow[source] > 0)
          }
          let behind = min(o, 2.4)
          o = (b + n * lx * 0.62 * lit + n * moonlight * 0.35) * l[3] + l[4]
          o = b > 2.2 ? mix(o, 1.5 * l[3], ice ? 0 : sto * 0.8) : min(o, behind - 0.42 - sto * 0.25)
          if ice { o = min(o + white * (0.24 - n * 0.42), 1.95 - n * 0.62 + grain[i] * 0.32) }
          o += rim * max(0, n * moonlight)
          o = mix(o, mix(skyTone, l[1], 0.4), l[5] * (0.45 + 0.55 * ease(34, 68, terrainY)))
        case 2:
          o = (b + n * lx * 0.5 * lit) * l[3] * low + l[4] * 0.7
          o = mix(o, l[1] * 0.8, l[5] * 0.34) + white * (0.15 + n * 0.42)
        case 3:
          o =
            (b + n * lx * 0.45 * lit + lit * 0.12) * l[3] * low + l[4] * 0.35 + white
            * (0.52 + n * 0.35)
        case 4:
          o =
            b + n * lx * 0.55 * lit + (lit - 0.6) * 0.12 + white
            * (b > 0.4 ? 2.1 : b > 0.27 ? 0.65 : 0)
        case 6: o = mix(b - max(0, lx) * 0.6 * lit - sto * 0.35, 1, dim)
        case 7: o = mix(b + max(0, lx) * 0.5 * lit - sto * 0.35, 0.8, dim)
        case 9:
          let row = y - grid.extraSky
          let light = cabin?.light(x: x, row: row) ?? f.lamp
          o = mix(0.3, 3.2, light)
          if cabin != nil && light > 0 {
            let warm = row < 132 ? (255.0, 237.0, 171.0) : (255.0, 186.0, 87.0)
            pixels[i] = tint(rgb[0], warm, light)
          }
        default: o = ice && m == 8 && b > 0.25 ? (b < 0.36 ? 2.1 : 2.9) : b * mix(1, 0.6, night)
        }
        if murk > 0 {
          let deep = m == 0 ? 0.62 : m == 1 ? 0.86 : m == 2 ? 0.66 : 0.3
          let drift = 0.72 + 0.5 * fbm((u + h * 5) / 16, v / 5)
          o = mix(o, l[9], min(0.92, murk * deep * drift * ease(18, 46, v)))
        }
        tone[i] = Double(Float(o))
      }
    }
    let breaks = ease(0.42, 0.65, sto) * ease(0, 0.05, w.clear)
    let shadows = clouds(
      f, &tone, &open, mat, l[8], lx, sto, night, murk, sun: sun, moon: moon, halo: halo,
      breaks: breaks, skyOnly: skyOnly)
    if let shadows {
      for y in 0..<rows {
        let row = shadows.row(at: unit(y))
        guard row.strength > 0 else { continue }
        for x in 0..<276 {
          let i = y * 276 + x
          let m = mat[i]
          guard (1...4).contains(m) || (6...8).contains(m) else { continue }
          tone[i] -= min(0.48, tone[i] * 0.42) * shadows.sample(x: x, row: row)
        }
      }
    }
    if !skyOnly && mist > 0.02 {
      for y in (grid.shore - 38)..<grid.shore {
        let v = unit(y - grid.extraSky)
        let shore = exp(-sq((v - 67) / 3.2)) * 0.85
        for x in 0..<276 where mat[y * 276 + x] <= 4 {
          let i = y * 276 + x
          let u = unit(x)
          let above = exp(-sq((v - 60 - sin(u / 17) * 1.5) / 2)) * 0.5
          let n = 0.55 + 0.6 * fbm((u + h * 5) / 12, v / 2.5)
          tone[i] = Double(
            Float(mix(tone[i], l[9], min(0.9, (shore + above * ease(90, 40, u)) * n * mist))))
        }
      }
    }
    var shine = 0.0
    var lightX = 0.0
    var snowGlints: SnowGlints?
    // Let the water sample the sky behind each disk. The light path below
    // already accounts for the visible part of the sun or moon.
    let phase = MoonPhase(f)
    var disks = [(index: Int, tone: Double)]()
    for (body, lunar) in [(moon, true), (sun, false)] where body.alpha * sky > 0 {
      let r = body.r
      let a = body.alpha * sky
      var count = 0.0
      for y in max(0, Int((body.y - r) * 2))...min(rows - 1, Int((body.y + r + 1) * 2)) {
        for x in max(0, Int((body.x - r) * 2))...min(275, Int((body.x + r + 1) * 2)) {
          let i = y * 276 + x
          let dx = unit(x) - body.x
          let dy = unit(y) - body.y
          if !open[i] || dx * dx + dy * dy > r * r { continue }
          open[i] = false
          var bright = 3.2
          var visible = 1.0
          if lunar {
            visible = phase.light(dx: dx, dy: dy, radius: r)
            let crater =
              sq(dx + 2.2) + sq(dy + 1.8) < 5 || sq(dx - 0.2) + sq(dy + 3) < 2.2
              || sq(dx - 2.6) + sq(dy - 1.6) < 3 || sq(dx + 1.6) + sq(dy - 3.6) < 1
            bright = crater ? 0.52 + 1.56 * visible : 0.95 + 2.25 * visible
          }
          count += visible
          disks.append((i, Double(Float(mix(tone[i], bright, a)))))
        }
      }
      let amount = count * a / (4 * .pi * r * r)
      if !lunar && ice && !skyOnly {
        // Only the visible part of the solar disk supplies direct light.
        let direct = ease(0.18, 0.9, amount) * ease(6, 7.5, h) * ease(20.5, 18.5, h)
        if direct > 0.1 {
          snowGlints = SnowGlints(
            sites: crystals, grid: grid, sunlight: direct, direction: lx, shadows: shadows)
        }
      }
      if amount > shine {
        shine = amount
        lightX = body.x
      }
    }
    if !skyOnly {
      lightning?.illuminate(&tone, materials: mat, grid: grid)
    }
    var boat: BoatPose?
    if !skyOnly && !ice {
      boat = water(f, &tone, l[1], l[0], night, lightX, shine * l[10], shadows, &pixels)
      morningMist(f, &tone, materials: mat, light: l[9])
    }
    for disk in disks { tone[disk.index] = disk.tone }
    // Keep a patch of open sky blue even when the terrain is under a grey cloud deck.
    let skyColors = breaks > 0
      ? art.palette(moment: f.moment, weather: Blend(clear: 1), night: night, ice: false).colors
      : rgb
    for i in tone.indices {
      let m = mat[i]
      let source = offsets.isEmpty ? i : i + Int(offsets[i])
      if pixels[i] != 0 { continue }
      if !skyOnly && ice && (i >= 276 * grid.shore || (m == 1 && snow[source] > 0)) {
        pixels[i] = rgb[3 + Int(snow[source])]
        continue
      }
      if !skyOnly && !ice && bank[i] > 0 {
        pixels[i] = rgb[0]
        continue
      }
      // Reserve a cold highlight above the four palette tones for the
      // channel and the brightest fragments of its reflection.
      if lightning?.kind == .fork && (m == 0 || m == 12) && tone[i] > 3.45 {
        pixels[i] = Lightning.highlight
        continue
      }
      let texture = m == 4 ? source : i
      let v = max(0, min(3, tone[i] + grain[texture] * 0.18))
      let k = Int(v)
      let threshold = art.screen(texture % 276, texture / 276)
      if !skyOnly && ice && ((1...4).contains(m) || m == 8) {
        pixels[i] = rgb[4 + min(4, Int(v * 1.4 + threshold))]
      } else {
        let index = min(3, k + ((v - Double(k) - 0.06) / 0.88 > threshold ? 1 : 0))
        let gap = breaks > 0 && i < open.count && open[i] && threshold < breaks
        pixels[i] = (gap ? skyColors : rgb)[index]
      }
    }
    cabin?.lightPorch(grid: grid, pixels: &pixels)
    if ice, let cabin {
      cabin.lightSnow(grid: grid, pixels: &pixels)
      cabin.lightIce(&pixels, indices: iceWindows, start: 0, palette: rgb)
    }
    if let boat {
      boat.draw(frame: f, night: night, palette: rgb, pixels: &pixels)
      vegetation.drawReeds(f.gust, ink: rgb[0], pixels: &pixels)
    }
    return Pixels(rgba: pixels, sky: open, snowGlints: snowGlints, sun: sun, boat: boat, cabin: cabin)
  }
}

extension Landscape {
  // Shallow mist straddles the far waterline. Shade it after reflections
  // so the wisps stay continuous across the shore instead of rippling twice.
  private func morningMist(
    _ f: Frame, _ tone: inout [Double], materials: [UInt8], light: Double
  ) {
    guard let minutes = f.moment.minutesFromSunrise, (-55..<110).contains(minutes) else { return }
    // A passing gust moves the mist, but only sustained wind clears it.
    let speed = hypot(f.wind, f.towardViewer) / f.gust.boost
    let dry = f.weather.clear + f.weather.cloud
    let dawn = ease(-55, -10, minutes) * ease(110, 5, minutes)
      * ease(3.5, 5, f.moment.scene) * ease(11, 9, f.moment.scene)
    let strength = dawn * ease(5, 1.5, speed) * dry
    guard strength > 0 else { return }

    // Sample the shape once per column. Layers travel at different speeds
    // and slowly curl in place even when there is no horizontal wind.
    for near in [false, true] {
      let flow = f.drift * (near ? 2.4 : 1.35)
      let phase = f.wave * 0.10 + f.depthDrift * 0.04 + (near ? 18 : 3)
      for x in 0..<276 {
        let u = Double(x) - flow
        let bank = noise(u / 36, phase)
        let curl = noise(u / 13, phase * 1.4)
        let density = ease(0.14, 0.77, bank * 0.7 + curl * 0.3)
        guard density > 0 else { continue }
        let center = (near ? 3.5 : -3) + (curl - 0.5) * 3 - density * 1.5
        let radius = (near ? 1.6 : 3.5) + density * 2.5
        let opacity = strength * density * (near ? 0.68 : 0.6)
        for dy in Int(ceil(center - radius))...Int(floor(center + radius)) {
          let i = (grid.shore + dy) * 276 + x
          guard materials[i] <= 4 || materials[i] == 12 else { continue }
          let profile = sq(1 - sq((Double(dy) - center) / radius))
          tone[i] = mix(tone[i], light, opacity * profile)
        }
      }
    }
  }

  private func clouds(
    _ f: Frame, _ t: inout [Double], _ open: inout [Bool], _ mat: [UInt8], _ cloud: Double, _ lx: Double,
    _ sto: Double, _ night: Double, _ murk: Double, sun: SkyDisk, moon: SkyDisk, halo: Double,
    breaks: Double, skyOnly: Bool
  ) -> CloudShadow? {
    let rows = open.count / 276
    let h = f.moment.scene
    let times: [Double] = [0, 6, 8, 10, 12, 14, 17, 19.5, 21, 24]
    let weights: [Double] = [0, 0.2, 0.4, 0.85, 1, 1, 0.9, 0.75, 0.12, 0]
    let j = times.dropFirst().firstIndex(where: { $0 >= h }) ?? 9
    let daylight = mix(weights[j - 1], weights[j], ease(times[j - 1], times[j], h))
    // At night only forecast clouds catch moonlight. The halo already
    // accounts for lunar phase, altitude near the horizon and sky clarity.
    let moonlight = halo * ease(0, 0.32, f.weather.cloud)
    let fair = max(daylight, 0.92 * moonlight) * (1 - ease(0.55, 1, sto)) * (1 - murk)
    let direct = f.moment.observer.map {
      ease(0, 3, $0.sunAltitude) * (1 - 0.45 * ease(8, 48, $0.sunAltitude))
    } ?? 0
    let solar = direct * sun.alpha * ease(0, 0.55, f.weather.clear)
    let light = solar >= moonlight ? sun : moon
    let strength = max(solar, moonlight)
    let rimTone = solar >= moonlight ? 3.1 : 2.15
    var shadows = skyOnly ? nil : CloudShadow(sun: sun, weather: f.weather, grid: grid, fair: fair)
    if fair > 0.01 {
      var slices = [(x: Double, dy: Double, radius: Double)]()
      for c in art.clouds {
        let ox = wrap(c.x + (h - 13) * c.drift + f.drift * 0.25 + 40, 218) - 40
        let x0 = max(0, Int(floor((ox - 25 * c.s) * 2)))
        let x1 = min(275, Int(ceil((ox + 25 * c.s) * 2)))
        guard x0 <= x1 else { continue }
        shadows?.add(c, at: ox)
        // Keep fair-weather clouds near the mountain as the sky grows,
        // leaving the upper part of the arc clear at solar noon.
        // Wind along the viewing axis moves cloud detail in depth without
        // inventing sideways drift. Keep each cloud near its original layer.
        let depth = f.depthDrift * 0.035
        let rise = 2 * (sin(c.seed + depth) - sin(c.seed))
        let center = c.y + Double(grid.extraSky) * (0.46 + (c.y - 45) * 0.006) - rise
        let dx = light.x - ox, dy = light.y - (center - 6 * c.s)
        let distance = max(1, hypot(dx, dy))
        let lightX = dx / distance, lightY = dy / distance
        let backlight = ease(30 * c.s, 8 * c.s, distance)
        let top = max(0, Int((center - 18 * c.s) * 2))
        guard top < rows else { continue }
        for y in top...min(rows - 1, Int(center * 2)) {
          let ly = unit(y) - center
          // Only intersecting puffs can shade this scanline. Reuse their
          // normalized vertical coordinates across the entire row.
          slices.removeAll(keepingCapacity: true)
          for puff in c.puffs {
            let dy = (ly - puff[1]) / puff[2]
            if abs(dy) < 1 { slices.append((puff[0], dy, puff[2])) }
          }
          if slices.isEmpty { continue }
          let underside = ease(-1.1, -0.2, ly) * max(0, lightY)
          for x in x0...x1 where skyOnly || mat[y * 276 + x] == 0 {
            let i = y * 276 + x
            let px = unit(x) - ox
            var best = 0.0
            var shade = 0.0
            var facing = 0.0, radius = 0.0
            for p in slices {
              let dx = (px - p.x) / p.radius
              let dy = p.dy
              let q = 1 - dx * dx - dy * dy
              if q > best {
                best = q
                shade = -dy * 0.62 + dx * lx * 0.55
                facing = dx * lightX + dy * lightY
                radius = p.radius
              }
            }
            if best <= 0 || fair * (0.35 + min(1, best * 2.2)) < art.screen(x + 5, y + 3) {
              continue
            }
            let under = ease(-5 * c.s, 0.5, ly) * mix(0.95, 0.35, sto)
            let wisp = (fbm(px / 2.6 + c.seed, ly / 1.5 + depth) - 0.5) * 0.7
            open[i] = false
            var tone = cloud - 0.9 * sto + shade * 0.75 + wisp - under
            // Near a puff's outline, radius * (1 - r²) approximates the
            // inset in source pixels. Use only the outer union of the puffs.
            if strength > 0 {
              let edge = ease(2.1, 0.65, best * radius)
              let lit = mix(ease(-0.32, 0.65, facing), 1, backlight)
              let rim = max(edge * lit, underside * sat(0.82 + wisp * 2)) * strength
              tone -= 0.36 * solar * (1 - edge)
              tone = mix(tone, rimTone, rim)
            }
            t[i] = Double(Float(min(3.1, max(0, tone))))
          }
        }
      }
    }
    shadows?.softenEdges()
    guard sto > 0.01 else { return shadows }
    // Let clear sky reach up from the horizon. Lift the lower deck at its
    // thinnest points and the middle deck half as far, keeping the top intact.
    let maxLift = 17 * breaks * ease(0, 0.12, f.weather.clear)
    var lift = [Double](repeating: 0, count: 276)
    for layer in 0..<3 {
      let k = Double(layer)
      let bot = mix(-18 - k * 4, [45, 32, 18][layer] * Double(grid.shore) / 142, sto)
      let dark = [1.0, 0.62, 0.22][layer] + f.weather.snow * 0.35 * (1 - night)
      let offset = h * (3 + k * 3) - f.drift * (0.25 + k * 0.1)
      let depth = f.depthDrift * (0.08 + k * 0.025)
      // Move the shading at the same slow pace as the broad contours.
      let contourDepth = depth * 0.25
      for x in 0..<276 {
        let u = unit(x) + offset
        let q = u / [7.2, 10.5, 14][layer] + k * 1.7
        let belly = sqrt(abs(sin(q + sin(q * 0.37) * 1.2))) * (3 + k * 1.2)
        let profile = noise(u / 20, 2 + k + contourDepth)
        if layer == 0 { lift[x] = maxLift * ease(0.6, 0.05, profile) }
        let bottom =
          bot - lift[x] * (1 - 0.5 * k) + belly + (profile - 0.5) * 12
          + (noise(u / 1.8, 8 + k + depth) - 0.5) * 1.6
        for y in 0..<min(rows, max(0, Int(ceil(bottom * 2)))) where skyOnly || mat[y * 276 + x] == 0
        {
          let i = y * 276 + x
          let v = unit(y)
          let o = dark + (fbm(u / 10, v / 4 + k * 5 + contourDepth) - 0.45) * 0.75
            + ease(9, 0, bottom - v) * 0.62
          open[i] = false
          t[i] = Double(Float(mix(t[i], o, ease(0, 0.3, sto) * (1 - 0.7 * night))))
        }
      }
    }
    if !skyOnly && f.weather.drops > 0.02 {
      for y in (grid.shore - 58)..<grid.shore {
        for x in 0..<276 where mat[y * 276 + x] == 0 {
          let i = y * 276 + x
          let q = sin((unit(x) + unit(y) * 0.5 + h * 9) / 8.5)
          if q > 0.1 {
            t[i] = Double(Float(t[i] + min(1.95 - t[i], (q - 0.1) * 0.6) * f.weather.drops))
          }
        }
      }
    }
    return shadows
  }

  private func water(
    _ f: Frame, _ tone: inout [Double], _ horizon: Double, _ top: Double, _ night: Double,
    _ lightX: Double, _ light: Double, _ shadows: CloudShadow?,
    _ accents: inout [UInt32]
  ) -> BoatPose {
    let wind = min(1, hypot(f.wind, f.towardViewer) / 14)
    let t = f.wave
    let rain = f.weather.drops
    let waves = (0..<grid.lake).map { row in
      let n = Double(row)
      let d = n / 2
      return sin(d * 1.15 + t * 5.235) * 0.6 + sin(d * 0.47 - t * 2.618 + 1) * 0.9
        + sin(n * 1.9 + t * 5.235) * 0.45
    }
    let path = LightPath(
      center: lightX * 2 + 0.5, strength: light, night: night, wind: wind, time: t, waves: waves)
    for y in grid.shore..<grid.height {
      let row = y - grid.shore
      let n = Double(row)
      let d = n / 2
      let u = n / Double(grid.lake)
      let amp = (0.4 + d * 0.085) * (1 + wind * 0.9)
      // Move continuously through the noise field so glints never switch
      // to a new texture across the whole lake on the same frame.
      let ripple = n * 3.7 + t * 0.75
      let wob = waves[row]
      let projected = shadows?.row(at: unit(grid.shore) + u * 14)
      let sy = grid.shore - 1 - Int((n * 1.55).rounded())
      for x in 0..<276 {
        let i = y * 276 + x
        let ux = unit(x)
        if mat[i] != 12 {
          tone[i] = Double(Float(base[i] * mix(1, 0.6, night)))
          continue
        }
        let chop =
          sin(ux * 0.33 + d * 0.9 + t * 2.618) * 0.5 + sin(ux * 0.17 - d * 0.6 - t * 5.235) * 0.5
        let gust = f.gust.at(x: Double(x) / 276, row: u)
        let offset = (wob + chop * (0.9 + 1.15 * gust)) * amp * 2
        let sx = min(275, max(0, Int((Double(x) + offset).rounded())))
        let source = sy * 276 + sx
        var o = mix(tone[source], mix(horizon, top, u), 0.16 + u * 0.14) - 0.22 - u * 0.2
        let glint =
          noise(ux / (5 + u * 4) + ripple, n * (0.8 - u * 0.35)) + sin(
            d * 2.1 + ux * 0.05 + t * 2.618) * 0.12
        if glint > 0.76 - wind * 0.1 {
          o += 0.42 * (1 - rain * 0.7)
        } else if glint < 0.2 {
          o -= 0.27 * (1 - rain * 0.7)
        }
        if let path { o = path.illuminate(o, x: x, row: row, ripple: glint) }
        if let shadows, let projected {
          o -= 0.29 * shadows.sample(x: x, row: projected)
        }
        // The ridge and the windows follow the same displaced water sample.
        if accents[source] != 0 && glint > 0.55 && bank[i] == 0 {
          accents[i] = mat[source] == 9
            ? tint(accents[source], (38, 45, 59), 0.42) : accents[source]
        }
        o += gust * (glint - 0.56) * 1.55
        tone[i] = Double(Float(o))
      }
    }
    let boat = BoatPose(frame: f, grid: grid, wind: wind)
    for j in 0..<3 {
      for k in (4 + j)..<(22 - j) where j < 2 || k % 3 != 0 {
        let sway = Int((sin(t * 5.235 + Double(k) * 0.5 + Double(j)) * 1.2).rounded())
        let i = (boat.top(k) + 6 + j) * 276 + boat.x + k + sway
        tone[i] = min(tone[i], Double(Float(0.5 + Double(j) * 0.3)))
      }
    }
    // Two short, broken crests spread out from the hull as a gust passes.
    if boat.lift > 0.25 {
      for side in [-1, 1] {
        let k = side < 0 ? 2 : 23
        for d in 1...7 where d != 5 {
          let i = (boat.top(k) + 5 + d / 5) * 276 + boat.x + k + side * d
          tone[i] += (boat.lift - 0.25) * (1.3 - Double(d) * 0.12)
        }
      }
    }
    return boat
  }
}

// A moored boat follows the slower swell. Shift whole columns so the gunwale
// and its reflection tilt together without resampling the pixel art.
struct BoatPose {
  let x: Int
  let lift: Double
  private let y: Double
  private let pitch: Double

  init(frame: Frame, grid: SceneGrid, wind: Double) {
    let t = frame.wave
    let route = frame.route
    let progress = route?.progress ?? 1
    let row = mix(4, 16, progress)
    let column = mix(151, 102, progress)
    let pressure = frame.gust.at(x: route == nil ? 0.41 : (column + 12) / 276,
                                 row: (row + 4) / Double(grid.lake))
    lift = pressure * mix(0.3, 1, progress)
    let chop = max(frame.weather.drops, wind)
    let drift = (1.2 + wind) * sin(t * 0.63) + 0.6 * tanh(frame.wind / 5) * lift
    x = Int((column + drift * progress).rounded())
    let swell = (0.56 + 0.4 * chop) * sin(t * 2.618)
    let freedom = mix(0.35, 1, progress)
    y = Double(grid.shore) + row + swell * freedom - 1.2 * lift + (route?.dip ?? 0)
    pitch = (0.68 + 0.36 * chop + 0.26 * lift) * sin(t * 1.86) * freedom
  }

  func top(_ column: Int) -> Int {
    Int((y + pitch * (Double(column) - 12.5) / 12.5).rounded())
  }

  // Keep the wood out of the lake's four-tone quantizer, especially where
  // the boat crosses the sun path.
  func draw(frame: Frame, night: Double, palette: [UInt32], pixels: inout [UInt32]) {
    let h = frame.moment.scene
    let lamp = max(ease(6.6, 5.6, h), ease(19, 20.5, h))
    let daylight = (1 - night) * (0.65 + 0.35 * frame.weather.clear)
    // Keep the gunwale below the brightest water highlights even at noon.
    let rim = tint(palette[3], (100, 101, 104), 0.85 - 0.44 * daylight)
    let plank = tint(palette[0], (180, 95, 48), 0.32 + 0.4 * daylight)
    let edge = tint(palette[0], (65, 34, 30), 0.35 + 0.32 * daylight)
    let keel = tint(palette[0], (15, 17, 26), 0.34)
    let glow = tint(rim, (243, 145, 58), 0.65 * lamp)
    let lantern = 19
    for (row, line) in Artwork.shared.boat.enumerated() {
      for (k, part) in line.enumerated() {
        let color: UInt32
        switch part {
        case "L", "R": color = row == 0 ? rim : plank
        case "h" where row == 4: color = edge
        case "h": color = (lantern - 1...lantern + 2).contains(k) ? glow : rim
        case "m": color = plank
        case "s": color = edge
        case "k": color = keel
        default: continue
        }
        pixels[(top(k) + row) * 276 + x + k] = color
      }
    }

    guard lamp > 0 else { return }
    // Set the lantern just inside the bow. Anchor both columns to the
    // gunwale, even when it steps up a pixel on a passing wave.
    for k in lantern...lantern + 1 {
      let i = top(k) * 276 + x + k
      pixels[i] = tint(pixels[i], (255, 250, 182), lamp)
      pixels[i + 276] = tint(pixels[i + 276], (255, 179, 55), lamp)
    }
    // Break the reflected light into short strokes on the same swell as
    // the hull's shadow. Each stroke blends with the water underneath.
    for d in 0..<10 {
      let phase = frame.wave * 5.235 + Double(d) * 2.4
      let crest = 0.5 + 0.5 * sin(phase)
      let power = lamp * (0.92 - 0.065 * Double(d)) * crest
      guard power > 0.14 else { continue }
      let offset = Int((sin(phase * 0.5) * (0.7 + Double(d) * 0.12)).rounded())
      let start = (top(lantern) + 6 + d) * 276 + x + lantern + offset
      for i in start..<(start + (crest > 0.75 ? 3 : 2)) {
        pixels[i] = tint(pixels[i], (255, 179, 68), power)
      }
    }
  }
}

// The diffuse path follows the lake's waves. Individual glints can extend
// beyond it, but share the same displacement and the existing four tones.
private struct LightPath {
  private struct Row {
    let center, width, core, glow, brightness: Double
  }

  private let rows: [Row]
  private let flecks: [Double]
  private let intensity, tint: Double

  init?(
    center: Double, strength: Double, night: Double, wind: Double, time: Double, waves: [Double]
  ) {
    guard strength > 0 else { return nil }
    intensity = sqrt(sat(strength)) * mix(0.98, 1.04, night)
    tint = mix(0.97, 0.6, night)
    let scale = mix(1.04, 0.9, night) * (0.82 + 0.5 * sqrt(wind))
    let phase = time * 2.618 / 3
    let height = Double(waves.count)
    rows = waves.enumerated().map { row, wave in
      let n = Double(row)
      let depth = 0.33 + 0.67 * sqrt(n / height)
      let curl = noise(n * 0.14 + sin(phase), 4 + cos(phase)) - 0.5
      let chop = noise(n * 0.52 + sin(2 * phase) * 0.46, 2 + cos(2 * phase) * 0.76) - 0.5
      let spread = noise(n * 0.73 + 1.6 * sin(phase), 6 + cos(2 * phase)) - 0.5
      let swell = noise(n * 0.21 - 0.45 * cos(2 * phase), sin(2 * phase))
      let crest = noise(n * 0.54 + 1.8 * cos(phase), 12 + 1.35 * sin(phase))
      return Row(
        center: center + 2.2 * wave + (14 * curl + 15 * chop) * depth,
        width: 30 * scale * depth * (1 + spread * 0.82 + swell * 0.34),
        core: 1.8 + 4.5 * depth, glow: 0.46 + 0.66 * crest, brightness: 0.58 + 0.39 * swell)
    }

    // Stable seeds keep glints in place while their lengths and brightness
    // change. Sample adjacent wave rows continuously as each fleck moves.
    var field = [Double](repeating: 0, count: waves.count * 276)
    for i in 0..<(waves.count * 5 / 2) {
      let u = hashCell(i, 531)
      let depth = 0.28 + 0.72 * sqrt(u)
      let seed = hashCell(i, 700) * 2 * .pi
      let angle = seed + (2 + floor(hashCell(i, 177) * 4)) * phase
      let pulse = ease(0.08, 0.96, 0.5 + 0.5 * cos(angle))
      guard pulse > 0 else { continue }
      let mid = u * height + sin(angle) * (0.4 + 1.05 * u)
      let y = min(height - 1, max(0, mid))
      let row = Int(y)
      let wave = mix(waves[row], waves[min(row + 1, waves.count - 1)], y - Double(row))
      let side = hashCell(i, 44) * 2 - 1
      let offset = side * (0.2 + 0.8 * abs(side))
      let sway = sin(seed + 2 * phase) * 3 + sin(y * 0.41 + phase) * 1.35
      let x = center + offset * 51 * depth * scale + wave * 1.65 + sway * depth
      let length =
        (15 - 6 * abs(offset)) * (0.28 + sq(hashCell(i, 36)) * 1.12)
        * depth * (0.55 + 0.52 * pulse)
      let radius = (0.58 + 0.6 * depth * hashCell(i, 38)) * 1.18
      let power =
        (0.42 + pulse * 0.68) * (1 - 0.42 * abs(offset)) * (0.67 + 0.55 * hashCell(i, 194))
      let peak = 2.36 * power * ease(0, 0.14, pulse)
      for j in max(0, Int(floor(mid - radius)))..<min(waves.count, Int(ceil(mid + radius))) {
        let dy = abs(Double(j) - mid) / radius
        guard dy < 1 else { continue }
        let span = length * (1 - 0.45 * dy)
        let value = peak * (1 - 0.49 * sq(dy)) * ease(1, 0.75, dy)
        let left = max(0, Int(floor(x - span)))
        let right = min(276, Int(ceil(x + span)))
        guard left < right else { continue }
        for k in left..<right {
          let dx = abs(Double(k) - x) / span
          let light = value * (1 - 0.7 * sq(sq(dx))) * ease(1, 0.83, dx)
          field[j * 276 + k] = max(field[j * 276 + k], light)
        }
      }
    }
    flecks = field
  }

  func illuminate(_ base: Double, x: Int, row: Int, ripple: Double) -> Double {
    let band = rows[row]
    let distance = abs(Double(x) - band.center)
    let fleck = flecks[row * 276 + x]
    if distance > band.width * 1.3 && fleck == 0 { return base }
    let body = sat(1.16 - distance / band.width * (1.16 + 0.42 * (ripple - 0.5)))
    let core = sat(1 - distance / band.core)
    let glow = body * (band.glow + 0.42 * ripple) + core * band.brightness
    let light = max(glow, fleck + min(0.9, glow * 0.54)) * intensity * (0.9 + 0.12 * ripple)
    return max(base, mix(base, tint + light, sat(light * 1.28)))
  }
}
