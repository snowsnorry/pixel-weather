import CoreGraphics
import Foundation

func unit(_ i: Int) -> Double { (Double(i) - 0.5) / 2 }
func sat(_ x: Double) -> Double { min(1, max(0, x)) }
func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
func ease(_ a: Double, _ b: Double, _ x: Double) -> Double {
  let k = sat((x - a) / (b - a))
  return k * k * (3 - 2 * k)
}
func sq(_ x: Double) -> Double { x * x }
func tint(_ base: UInt32, _ rgb: (Double, Double, Double), _ weight: Double) -> UInt32 {
  func channel(_ shift: Int, _ value: Double) -> UInt32 {
    UInt32(mix(Double((base >> shift) & 255), value, weight).rounded()) << shift
  }
  return channel(0, rgb.0) | channel(8, rgb.1) | channel(16, rgb.2) | 0xff00_0000
}
func wrap(_ x: Double, _ n: Double) -> Double { x - floor(x / n) * n }
func hashCell(_ x: Int, _ y: Int) -> Double {
  var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
  h = (h ^ (h >> 13)) &* 1_274_126_177
  return Double(h ^ (h >> 16)) / 4_294_967_296
}
func noise(_ x: Double, _ y: Double) -> Double {
  let i = Int(floor(x))
  let j = Int(floor(y))
  let u = ease(0, 1, x - Double(i))
  let v = ease(0, 1, y - Double(j))
  return mix(
    mix(hashCell(i, j), hashCell(i + 1, j), u), mix(hashCell(i, j + 1), hashCell(i + 1, j + 1), u),
    v)
}
func fbm(_ x: Double, _ y: Double) -> Double {
  noise(x, y) * 0.55 + noise(x * 2.1, y * 2.1) * 0.3 + noise(x * 4.3, y * 4.3) * 0.15
}

struct Artwork: Decodable {
  struct Cloud: Decodable {
    let x, y, drift, s, seed: Double
    let puffs: [[Double]]
  }
  let clouds: [Cloud], boat: [String], dither: [Double], colors: [[Double]], stops: [Double],
    winter: [String: [[Double]]], tables: [[Double]]
  static func data(_ name: String, _ ext: String) -> Data {
    #if CHECKS
      let url = URL(fileURLWithPath: "PixelWeather/" + name + "." + ext)
    #else
      guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
        fatalError("Missing artwork: " + name)
      }
    #endif
    return try! Data(contentsOf: url)
  }
  static let shared = try! JSONDecoder().decode(Artwork.self, from: data("Artwork", "json"))
  func screen(_ x: Int, _ y: Int) -> Double { dither[(y & 7) * 8 + (x & 7)] }
  func palette(moment: Moment, weather w: Blend, night: Double, ice: Bool)
    -> (colors: [UInt32], lighting: [Double], alpenglow: Alpenglow?)
  {
    let h = moment.scene
    let j = stops.dropFirst().firstIndex(where: { $0 >= h }) ?? stops.count - 1
    let p = ease(stops[j - 1], stops[j], h)
    let n = stops.count
    var values = [Double]()
    for k in 0..<23 {
      let clear = mix(colors[j - 1][k], colors[j][k], p)
      let grey = colors[n][k] * w.cloud + colors[n + 1][k] * (w.rain + w.storm)
      let over = grey + colors[n + 2][k] * w.snow + colors[n + 3][k] * w.fog
      let v = clear * (night + (1 - night) * w.clear) + (1 - night) * over
      values.append(k < 12 ? (v * (1 - 0.2 * w.storm)).rounded() : v)
    }
    var channels = Array(values.prefix(12))
    if ice {
      let frost = (1 - night) * w.clear
      for k in 0..<3 {
        channels[3 + k] = mix(channels[3 + k], [57, 123, 153][k], frost * 0.52).rounded()
        channels[6 + k] = mix(channels[6 + k], [156, 196, 209][k], frost * 0.62).rounded()
      }
      let times: [Double] = [0, 5, 6, 7, 8, 17, 19, 20.5, 21.5, 24]
      let keys = ["night", "night", "dusk", "rose", "day", "day", "rose", "dusk", "night", "night"]
      let b = times.dropFirst().firstIndex(where: { $0 >= h }) ?? 9
      let u = ease(times[b - 1], times[b], h)
      let s = keys[b - 1]
      let e = keys[b]
      func weight(_ key: String) -> Double { (s == key ? 1 - u : 0) + (e == key ? u : 0) }
      let overcast = (1 - w.clear) * weight("day")
      let glow = (weight("night") + weight("dusk")) * 0.36
      for i in 0..<10 {
        for k in 0..<3 {
          let v = mix(winter[s]![i][k], winter[e]![i][k], u)
          channels.append(
            (v + overcast * (winter["cloud"]![i][k] - winter["day"]![i][k])).rounded())
        }
      }
      for k in 0..<3 { channels.append(mix(channels[30 + k], [255, 223, 153][k], glow).rounded()) }
    }
    #if CHECKS
      precondition(channels.count % 3 == 0 && channels.allSatisfy { (0...255).contains($0) })
    #endif
    var rgb = stride(from: 0, to: channels.count, by: 3).map { i -> UInt32 in
      let r = UInt32(channels[i])
      let g = UInt32(channels[i + 1])
      let b = UInt32(channels[i + 2])
      return r | (g << 8) | (b << 16) | 0xff00_0000
    }
    let alpenglow = Alpenglow(moment: moment, clear: w.clear)
    if let alpenglow { rgb.append(contentsOf: alpenglow.colors) }
    return (rgb, Array(values.dropFirst(12)), alpenglow)
  }
}

enum Kind: String, Codable, CaseIterable { case clear, cloud, fog, rain, storm, snow }
struct Blend: Equatable {
  var clear = 0.0, cloud = 0.0, fog = 0.0, rain = 0.0, storm = 0.0, snow = 0.0, drops = 0.0,
    flakes = 0.0, haze = 0.0
  mutating func add(_ kind: Kind, weight: Double, cover: Double? = nil, wet: Double = 0) {
    if let cover {
      cloud += cover * weight
      clear += (1 - cover) * weight
      return
    }
    switch kind {
    case .clear: clear += weight
    case .cloud: cloud += weight
    case .fog: fog += weight
    case .rain:
      rain += weight
      drops += wet * weight
    case .storm:
      storm += weight
      drops += wet * weight
    case .snow:
      snow += weight
      flakes += wet * weight
    }
  }
}
struct Arc: Decodable, Equatable {
  var p, alt: Double
  var opacity: Double? = nil
}
struct Moment: Decodable, Equatable {
  var scene: Double
  var solar, moon: Arc?
  var night: Bool
  var minutesFromSunrise, minutesFromSunset: Double?
  var observer: Observer?
  var brightLimb: Double?
}
struct SkyDisk {
  var x = 66.0, y = 80.0, r: Double, alpha = 0.0
  init(_ arc: Arc?, moon: Bool, edge: [Double], grid: SceneGrid) {
    r = moon ? 7 : 10
    guard let arc else { return }
    func horizon(_ x: Double, _ r: Double) -> Double {
      var h = 0.0
      for i in -Int(2 * r)...Int(2 * r) {
        let dx = Double(i) / 2
        h = max(h, edge[Int((x + dx) * 2)] + sqrt(r * r - dx * dx))
      }
      return h
    }
    let l = moon ? 17.0 : 11.5
    let p = arc.p
    let a = sin(.pi * p)
    let base = mix(horizon(l, r), horizon(91, r), p)
    x = ((mix(l, 91, p) + (moon ? 0 : 2.4) * a) * 2).rounded() / 2
    // Map the transit altitude into the sky between the header and the
    // summit. The edge map and disk radius use half-resolution coordinates.
    let apex: Double
    if grid.header > 0 {
      let high = Double(grid.header) / 2 + r + 4
      let low = max(high, (edge.min() ?? base) - r - 2)
      apex = mix(low, high, sat(arc.alt / 90))
    } else {
      apex = 25.8 - min(60, arc.alt) * 0.14 + Double(grid.extraSky) * 0.28
    }
    y = (mix(base, apex, a) * 2).rounded() / 2
    r += (moon ? 0.4 : -2) * a
    alpha = arc.opacity ?? 1
  }
}

/// The landscape and passing silhouettes share the same lunar terminator.
struct MoonPhase {
  private let full: Bool
  private let limbX, limbY, terminator: Double

  init(_ frame: Frame) {
    full = frame.phase == 4
    limbX = frame.moment.brightLimb.map(cos) ?? (frame.phase < 4 ? 1 : -1)
    limbY = frame.moment.brightLimb.map(sin) ?? 0
    terminator = cos(Double(frame.phase) * .pi / 4)
  }

  func light(dx: Double, dy: Double, radius: Double) -> Double {
    if full { return 1 }
    let along = dx * limbX + dy * limbY
    let across = dy * limbX - dx * limbY
    let edge = terminator * sqrt(max(0, radius * radius - across * across))
    return sat(0.5 + (along - edge) / 1.8)
  }
}

struct Frame: Equatable {
  var moment: Moment, phase: Int, weather: Blend, frozen: Bool
  var temperature = 0.0
  var localHour: Double?
  var elapsed = 0.0
  var drift = 0.0, wind = 0.0, wave = 0.0, towardViewer = 0.0, depthDrift = 0.0
  var gust = Gust()
  var lakeTime: LakeTime?
  var incomingWeather = false
  var recentRain = false
  var roomLight = 0.0
  var sillLight = 0.0
  var curtain = 0.0
  var passingShadow: Double?
  var cabinDimmer = 1.0
  var watchingStorm = false
  var route: BoatRoute?
  var fisherOutside = false
  var stokingFire = false

  var daytimeFog: Double {
    max(weather.fog, 0.7 * sat(weather.haze)) * ease(8.4, 9.6, moment.scene) * (1 - ease(18.4, 20, moment.scene))
  }
}
struct Pixels {
  let rgba: [UInt32], sky: [Bool]
  var snowGlints: SnowGlints?
  var sun: SkyDisk?
  var boat: BoatPose?
  var cabin: Cabin?
  var image: CGImage {
    let bytes = rgba.withUnsafeBytes { Data($0) }
    return CGImage(
      width: 276, height: rgba.count / 276, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: 1104,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: false,
      intent: .defaultIntent)!
  }
}
