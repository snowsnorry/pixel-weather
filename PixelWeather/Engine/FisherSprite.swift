import Foundation

/// Left-facing artwork on the same half-pixel grid as the cat. The center
/// and last occupied row stay in landscape coordinates, including on a boat.
struct FisherSprite {
  let rows: [String]
  private static let head = ["...ccrr.", "..crrrrd", "rrrrrrrd", "..s#shh.", "..ssshh."]
  private static let bib = ["..voov..", "..p#ojv.", "..ppojv.", "..ppss..", "..pnp#.."]
  private static let boots = ["..nnpp..", "..p.pp..", "..p..p..", ".##.##.."]

  static let standing = FisherSprite(rows: head + bib + boots)
  static let door = FisherSprite(rows: [
    "..ccrr", ".rrrrd", "rrrrrh", ".s#shh", ".sssh.", ".vvoj.",
    ".p#ojv", ".ppss.", ".pnpn.", ".pp.p.", ".p..p.", "##.##.",
  ])
  static let greeting = FisherSprite(rows: [
    "....ccrr..", "...crrrrd.", "s.rrrrrrh.", "ss..s#shoj", ".so.sshojv", "..oj..ojnp",
    "...ooojpnn", ".....nnpp.", ".....p..p.", "....np..p.", "....p...p.", "...##..##.",
  ])

  // Swing the near sleeve opposite the leading boot. At each passing
  // position one foot clears the ground while the other supports the body.
  private static let steps = [
    FisherSprite(rows: head + [
      "..voov..", "..p#ojv.", ".jpnn.jv", ".sppp..s", "..pnp#..",
      "..nnpp..", ".pn..p..", ".p....p.", "##...##.",
    ]),
    FisherSprite(rows: head + bib + ["..nnpp..", "...np...", "...p##..", "..##...."]),
    FisherSprite(rows: head + [
      "..voov..", "..pojv..", ".oojp.v.", ".sspp.s.", "..pnp#..",
      "..ppnn..", ".pp..n..", ".p....n.", "##...##.",
    ]),
    FisherSprite(rows: head + [
      "..voov..", "..p#ojv.", "..pooj..", "..pssv..", "..pnp#..",
      "..ppnn..", "...pn...", "..##n...", "...##...",
    ]),
  ]

  // Loaded hands keep their grip through all four footfalls.
  private static let holding = ["..voov..", "..p#ojv.", ".jpnojv.", "sjppss..", "..pnp#.."]
  static let lantern = FisherSprite(rows: head + holding + boots)
  static let reach = FisherSprite(rows: head + [
    "..voov..", "..p#ojv.", "ssoojjv.", "..pppj..", "..pnp#..",
  ] + boots)
  static let low = FisherSprite(rows: [
    "...ccrr...", "..crrrrd..", ".rrrrrrho.", "...s#shhoj", "...sshpooj", ".....nojnp",
    "....oojppn", "...ojnnpp.", "..oj.p..p.", ".ss.np..p.", "....p...p.", "...##..##.",
  ])
  static let chop = FisherSprite(rows: head + [
    "s.voov..", "sjp#ojv.", ".ojjojv.", "..pppp..", "..pnp#..",
  ] + boots)
  static let pier = FisherSprite(rows: head + [
    "..voojv.", ".sp#ojv.", ".ssojjv.", "..npppn.", ".pp..pp.", ".p...p..", "##..##..",
  ])
  static let pull = FisherSprite(rows: [
    "....ccrr", "...crrrd", ".rrrrrrd", "...s#shh", "..ssshh.", ".s.voojv",
    ".soojjjv", "..pnpnp.", "..npppp.", ".pp..pp.", ".p...p..", "##..##..",
  ])

  // The hips stay over the thwart as the shoulders follow the oar.
  private static let seated = [
    "..nnppppn...", "..p...ppp...", "..p.........", ".##.........",
  ]
  static let rowReach = FisherSprite(rows: [
    "....ccrr....", "...crrrrd...", ".rrrrrrrd...", "...s#shh....", "...ssshh....",
    "....vooov...", "....p#oojv..", "...ooojjp...", "ssoojpppp...", "...nnppnp...",
  ] + seated)
  static let rowMiddle = FisherSprite(rows: [
    ".....ccrr...", "....crrrrd..", "..rrrrrrrd..", "....s#shh...", "....ssshh...",
    ".....voov...", ".....p#ojv..", "....poojjv..", "..ssoojpp...", "...nnppnp...",
  ] + seated)
  static let rowPull = FisherSprite(rows: [
    "......ccrr..", ".....crrrrd.", "...rrrrrrrd.", ".....s#shh..", ".....ssshh..",
    "......voov..", ".....pp#ojv.", ".....ppoojj.", "....ssoojv..", "...nnppnp...",
  ] + seated)
  static let reel = FisherSprite(rows: [
    "......ccrr..", ".....crrrrd.", "...rrrrrrrd.", ".....s#shh..", ".....ssshh..",
    "......voov..", "...ssop#ojv.", "...ssooojj..", ".....pppj...", "...nnppnp...",
  ] + seated)

  // Sit on the tackle box with the boots hanging down its left side.
  private static let tucked = ["..nnpppp..", "..p.......", ".##......."]
  static let iceWait = FisherSprite(rows: [
    "....ccrr..", "...crrrrd.", ".rrrrrrrd.", "...s#shh..", "...ssshh..",
    "....vvvo..", "...sp#ojv.", "..ssoojj..", "..nnpppp..",
  ] + tucked)
  static let icePull = FisherSprite(rows: [
    ".....ccrr.", "....crrrrd", "..rrrrrrrd", "....s#shh.", "..s.ssshh.",
    "..ssovvov.", "...jooojv.", "....pppj..", "..nnpppp..",
  ] + tucked)
  static let drill = FisherSprite(rows: [
    "...ccrr...", "..crrrrd..", "rrrrrrrd..", "..s#shh...", "..ssshh...",
    "....vvov..", "....poojv.", "...ooojp..", ".ssjpppp..",
  ] + tucked)

  private static let loads = steps.map { FisherSprite(rows: head + holding + $0.rows.suffix(4)) }

  static func walk(_ age: Double, carrying: Bool = false) -> FisherSprite {
    (carrying ? loads : steps)[(Int(age * 7.5) + 2) % steps.count]
  }

  func draw(x: Int, feet: Int, right: Bool, dark: Bool, winter: Bool, plot: LakePose.Plot) {
    let width = rows[0].utf8.count
    let left = 2 * x - width / 2
    let top = 2 * (feet + 1) - rows.count
    for (j, row) in rows.enumerated() {
      for (i, mark) in row.utf8.enumerated() where mark != UInt8(ascii: ".") {
        let color: Int
        switch mark {
        case UInt8(ascii: "c"): color = 0xff7048
        case UInt8(ascii: "r"): color = dark ? 0xc93530 : 0xc9332d
        case UInt8(ascii: "d"): color = 0x92293a
        case UInt8(ascii: "h"): color = dark ? 0x271e27 : 0x40252d
        case UInt8(ascii: "s"): color = dark ? 0xffd994 : 0xffc184
        case UInt8(ascii: "v"): color = winter ? 0x972934 : dark ? 0x932838 : 0x99392a
        case UInt8(ascii: "j"): color = dark ? 0xd8542d : 0xe75d29
        case UInt8(ascii: "o"): color = dark ? 0xffad48 : 0xff993a
        case UInt8(ascii: "p"): color = 0x1b2b3e
        case UInt8(ascii: "n"): color = dark ? 0x506075 : 0x345268
        default: color = 0x101827
        }
        plot(left + (right ? width - 1 - i : i), top + j, color, 1)
      }
    }
  }
}
