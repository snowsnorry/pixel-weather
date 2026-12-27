import Foundation

// Anchors in the original 276 x 216 terrain. The forest follows the far
// shore when the sky grows, while the reeds stay on the near bank.
struct Vegetation {
  private struct Pine {
    let x: Int
    let reach: Double
    let rows: [Range<Int>]
  }

  private struct Reed {
    let x: Int
    let reach: Double
    let rows: [[Int]]
  }

  private let pines: [Pine]
  private let reeds: [Reed]

  init(grid: SceneGrid, materials: [UInt8], bank: inout [UInt8]) {
    // Follow each crown down from its tip until the branches merge with
    // the surrounding forest. Only material 4 belongs to a tree.
    let crowns = [
      (2, 124, 10), (52, 128, 8), (60, 122, 13), (70, 126, 10),
      (160, 126, 9), (168, 116, 16), (218, 116, 6), (226, 102, 20),
      (238, 92, 26), (252, 98, 18), (264, 84, 26), (274, 96, 11),
    ]
    pines = crowns.map { x, top, length in
      var rows = [Range<Int>]()
      for y in top..<(top + length) {
        let start = (y + grid.extraSky) * 276
        var left = x, right = x
        while left > 0 && materials[start + left - 1] == 4 { left -= 1 }
        while right < 275 && materials[start + right + 1] == 4 { right += 1 }
        guard materials[start + x] == 4, right - left < 16 else { break }
        rows.append((start + left)..<(start + right + 1))
      }
      let reach = min(Double(140 - top) * 0.07, Double(min(x, 275 - x)))
      return Pine(x: x, reach: reach, rows: rows)
    }

    // Lift the seven bulrushes out of the bank mask once. Each slice
    // carries the original silhouette, including one-pixel stems.
    let rushes = [
      (7, 164, 193, 0..<15), (22, 160, 195, 15..<25), (34, 150, 196, 25..<35),
      (36, 168, 196, 35..<46), (58, 182, 203, 54..<62),
      (252, 177, 203, 248..<260), (270, 180, 203, 264..<276),
    ]
    var plants = [Reed]()
    for (x, top, root, columns) in rushes {
      var rows = [[Int]]()
      for y in top..<root {
        let start = (grid.height - 216 + y) * 276
        // The narrow seed heads can extend beyond the stem's columns.
        let span = y < top + 13 ? (x - 2)..<(x + 3) : columns
        let stalk = span.map { start + $0 }.filter { bank[$0] > 0 }
        for i in stalk { bank[i] = 0 }
        rows.append(stalk)
      }
      plants.append(Reed(x: x, reach: Double(root - top) * 0.18, rows: rows))
    }
    reeds = plants
  }

  // Keep the original texture coordinates of moving branches. Newly
  // uncovered pixels borrow the sky or hillside on the same scanline.
  func canopy(_ gust: Gust, materials: inout [UInt8]) -> [Int8] {
    var offsets = [Int8]()
    for pine in pines {
      let bend = gust.sway(x: pine.x, near: false) * pine.reach
      guard abs(bend) >= 0.5 else { continue }
      for (j, range) in pine.rows.enumerated() {
        let delta = Int((bend * sq(1 - Double(j) / Double(pine.rows.count))).rounded())
        if delta == 0 { break }
        let start = range.lowerBound / 276 * 276
        let left = max(start, range.lowerBound + min(0, delta))
        let right = min(start + 276, range.upperBound + max(0, delta))
        let fill = delta > 0 ? range.lowerBound - 1 : range.upperBound
        guard fill >= start, fill < start + 276, materials[fill] < 4 else { continue }
        if offsets.isEmpty { offsets = Array(repeating: 0, count: materials.count) }
        for i in left..<right where materials[i] < 4 || range.contains(i) {
          let source = range.contains(i - delta) ? i - delta : fill
          offsets[i] = Int8(source - i)
          materials[i] = source == fill ? materials[fill] : 4
        }
      }
    }
    return offsets
  }

  func drawReeds(_ gust: Gust, ink: UInt32, pixels: inout [UInt32]) {
    reedPixels(gust) { pixels[$0] = ink }
  }

  func reedPixels(_ gust: Gust, plot: (Int) -> Void) {
    for reed in reeds {
      let bend = gust.sway(x: reed.x, near: true) * reed.reach
      var previous = 0
      for (j, stalk) in reed.rows.enumerated() {
        let flex = ease(1, 0, Double(j) / Double(reed.rows.count))
        let delta = Int((bend * flex).rounded())
        for i in stalk where (0..<276).contains(i % 276 + delta) {
          plot(i + delta)
          // A one-pixel diagonal in the original stem can otherwise
          // become a two-pixel jump at a bend.
          if j > 0 && delta != previous && (0..<276).contains(i % 276 + previous) {
            let neighbor = i - 276 + (previous > delta ? 1 : -1)
            if reed.rows[j - 1].contains(neighbor) { plot(i + previous) }
          }
        }
        previous = delta
      }
    }
  }
}
