import SwiftUI

extension Color {
  init(hex: Int) {
    self.init(
      red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
      blue: Double(hex & 255) / 255)
  }
  static let ink = Color(hex: 0x122a42), paper = Color(hex: 0xffedcd)
}
struct Palette {
  private static let themes: [String: [Int]] = [
    "dawn": [0xf5caaa, 0x263149, 0xffb76a, 0xc05756, 0xfff0d3],
    "early": [0xf7d8ac, 0x203344, 0xffce91, 0x529789, 0xfff2d6],
    "morning": [0xf6dcaf, 0x1d3244, 0x8dcecc, 0x218790, 0xfff1d2],
    "midmorning": [0xf3dbb2, 0x1d3344, 0x8dcecc, 0x168895, 0xfff1d2],
    "late": [0xffdaaf, 0x233149, 0x83d2d7, 0x197ea3, 0xfff4d8],
    "noon": [0xffd5aa, 0x243148, 0x80cdd5, 0x17799b, 0xfff4d8],
    "afternoon": [0xf2dabe, 0x22324a, 0x8ccdd4, 0x347ba0, 0xfff3d4],
    "gold": [0xf6ce8f, 0x132b34, 0xffd284, 0x397d74, 0xffeabf],
    "sunset": [0xfab579, 0x131e29, 0xffa04b, 0xb03525, 0xffe3a3],
    "dusk": [0xd99582, 0x101c2a, 0xff9471, 0x42607b, 0xffe3ad],
    "moonrise": [0x6b7384, 0x101c2a, 0xffa77a, 0x42607b, 0xffe6b4],
    "night": [0x203c55, 0x101d28, 0x85b6c8, 0x396680, 0xffe8b1],
    "cloud": [0xb2cdd8, 0x23334a, 0xabd7dd, 0x447595, 0xfff3d3],
    "rain": [0x8caaa8, 0x12242b, 0x9db8b7, 0x39606a, 0xf7eed0],
    "snow": [0xc5d6e3, 0x23334a, 0xd7ecf2, 0x7194b8, 0xfffae8],
    "fog": [0xbbcacc, 0x23334a, 0xbdd9d9, 0x658698, 0xfff8e6],
  ]
  private static let skies = [
    "night", "night", "night", "night", "night", "moonrise", "dusk", "dawn",
    "early", "morning", "midmorning", "late", "noon", "afternoon", "afternoon",
    "afternoon", "afternoon", "gold", "gold", "sunset", "dusk", "moonrise", "night", "night",
  ]
  let back, base, accent, bar, light, ink: Color
  init(_ frame: Frame, _ kind: Kind) {
    let hour = Int(frame.moment.scene.rounded()) % 24
    let dark = hour < 6 || hour >= 21
    let key = dark && kind != .clear ? "night" : kind.rawValue
    let colors = (Self.themes[key] ?? Self.themes[Self.skies[hour]]!).map(Color.init(hex:))
    back = colors[0]
    base = colors[1]
    accent = colors[2]
    bar = colors[3]
    light = colors[4]
    ink = dark ? .paper : .ink
  }
}
struct WeatherMark: View {
  let kind: Kind, night: Bool, phase: Int, color: Color
  var body: some View {
    Canvas { ctx, size in
      ctx.scaleBy(x: size.width / 28, y: size.height / 28)
      var light = Path()
      var dark = Path()
      var shadow = Path()
      var blue = Path()
      for i in 0..<28 {
        for j in 0..<28 {
          let x = Double(i)
          let y = Double(j)
          let a = x - 13.5
          let b = y - 13.5
          var on = a * a + b * b < 173
          let rect = CGRect(x: x, y: y, width: 1, height: 1)
          switch kind {
          case .rain, .storm:
            on = (y > 15 && a * a + sq(y - 16) < 116) || (y <= 16 && abs(a) < 0.73 * y)
          case .snow:
            on =
              hypot(a, b) < 14
              && min(abs(a), abs(a * 0.5 + b * 0.866), abs(a * 0.5 - b * 0.866)) < 1.6
          case .cloud, .fog:
            on =
              sq(x - 7) + sq(y - 16) < 41 || a * a + sq(y - 12) < 65 || sq(x - 20) + sq(y - 16) < 46
              || (y > 14 && y < 23 && x > 6 && x < 22)
          case .clear:
            if night && on {
              let crater =
                sq(a + 4) + sq(b + 4) < 14 || sq(a - 5) + sq(b - 3) < 8 || sq(a + 2) + sq(b - 6) < 3
              let visible =
                phase == 4
                || (phase != 0
                  && (phase < 4 ? a : -a) >= cos(Double(phase) * .pi / 4)
                    * sqrt(max(0, 13.2 * 13.2 - b * b)))
              if !visible {
                if crater { shadow.addRect(rect) } else { dark.addRect(rect) }
                continue
              }
              if crater {
                blue.addRect(rect)
                continue
              }
            }
          }
          if on { light.addRect(rect) }
        }
      }
      let style = FillStyle(antialiased: false)
      ctx.fill(light, with: .color(color), style: style)
      ctx.fill(blue, with: .color(Color(hex: 0x85a4ab)), style: style)
      ctx.fill(dark, with: .color(Color(hex: 0x276073)), style: style)
      ctx.fill(shadow, with: .color(Color(hex: 0x173e53)), style: style)
    }.accessibilityHidden(true)
  }
}
struct Temperature: View {
  let spoken: String
  let value: Int, color: Color
  @Environment(\.accessibilityReduceMotion) private var reduced
  private static let points: [[[Int]]] = [
    [[3, 0], [12, 0], [15, 3], [15, 27], [12, 30], [3, 30], [0, 27], [0, 3], [3, 0]],
    [[5, 3], [8, 0], [8, 30], [2, 30], [14, 30]],
    [[0, 3], [3, 0], [12, 0], [15, 3], [15, 10], [0, 26], [0, 30], [15, 30]],
    [
      [0, 0], [15, 0], [15, 5], [7, 14], [12, 14], [15, 17], [15, 27], [12, 30], [3, 30], [0, 27],
    ],
    [[10, 0], [0, 19], [15, 19], [12, 19], [12, 12], [12, 30]],
    [
      [15, 0], [0, 0], [0, 14], [3, 11], [12, 11], [15, 14], [15, 27], [12, 30], [3, 30], [0, 27],
    ],
    [
      [15, 3], [12, 0], [3, 0], [0, 3], [0, 27], [3, 30], [12, 30], [15, 27], [15, 16], [12, 13],
      [0, 13],
    ],
    [[0, 3], [0, 0], [15, 0], [15, 6], [4, 30]],
    [
      [3, 0], [12, 0], [15, 3], [15, 11], [12, 14], [3, 14], [0, 17], [0, 27], [3, 30], [12, 30],
      [15, 27], [15, 17], [12, 14], [3, 14], [0, 11], [0, 3], [3, 0],
    ],
    [
      [0, 27], [3, 30], [12, 30], [15, 27], [15, 3], [12, 0], [3, 0], [0, 3], [0, 14], [3, 17],
      [15, 17],
    ],
  ]
  private static func glyph(_ ch: Character) -> Path {
    var path = Path()
    let minus = ch == "-"
    let data =
      ch == "°"
      ? [[3, 0], [7, 0], [10, 3], [10, 6], [7, 9], [3, 9], [0, 6], [0, 3], [3, 0]]
      : minus ? [[1, 15], [15, 15]] : points[ch.wholeNumberValue!]
    func stroke(_ line: [[Int]], _ weight: Double) {
      for (a, b) in zip(line, line.dropFirst()) {
        let dx = b[0] - a[0]
        let dy = b[1] - a[1]
        let steps = max(abs(dx), abs(dy))
        for i in 0...steps {
          let p = Double(i) / Double(steps)
          let x = (Double(a[0]) + Double(dx) * p).rounded() * 4 + 10
          let y = ((Double(a[1]) + Double(dy) * p).rounded() * 4.5).rounded() + 12
          path.addRect(
            CGRect(x: x - weight / 2 + 4, y: y - weight / 2, width: weight - 8, height: weight))
          path.addRect(
            CGRect(x: x - weight / 2, y: y - weight / 2 + 4, width: weight, height: weight - 8))
        }
      }
    }
    stroke(data, ch == "°" ? 14 : minus ? 18 : 20)
    if ch == "0" { stroke([[8, 14], [8, 16]], 16) }
    return path
  }
  private static let paths = Dictionary(
    uniqueKeysWithValues: "-0123456789°".map { ($0, glyph($0)) })
  var body: some View {
    GeometryReader { geo in
      let s = geo.size.width / 322
      let chars = Array(String(value).reversed())
      let column = min(85, 248 / Double(chars.count)) * s
      HStack(
        spacing: min(
          14 * s, (248 * s - column * CGFloat(chars.count)) / CGFloat(max(1, chars.count - 1)))
      ) {
        ForEach([3, 2, 1, 0], id: \.self) { pos in
          if pos < chars.count {
            let ch = chars[pos]
            Canvas { ctx, _ in
              ctx.scaleBy(x: column / 85, y: s)
              let path = Self.paths[ch]!
              var shadow = ctx
              shadow.translateBy(x: 5, y: 5)
              shadow.fill(
                path, with: .color(Color(hex: 0x142437)), style: FillStyle(antialiased: false))
              ctx.fill(path, with: .color(color), style: FillStyle(antialiased: false))
            }
            .frame(width: column, height: 166 * s)
            .id(ch)
            .transition(
              reduced
                ? .identity
                : .asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
          }
        }
      }.frame(width: 248 * s, alignment: .trailing).clipped()
        .animation(reduced ? nil : .easeInOut(duration: 0.27), value: value)
      Canvas { ctx, _ in
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 259, y: -2)
        var shadow = ctx
        shadow.translateBy(x: 5, y: 5)
        let degree = Self.paths["°"]!
        shadow.fill(
          degree, with: .color(Color(hex: 0x142437)), style: FillStyle(antialiased: false))
        ctx.fill(degree, with: .color(color), style: FillStyle(antialiased: false))
      }
    }
    .aspectRatio(322 / 166.0, contentMode: .fit)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
  }
}
