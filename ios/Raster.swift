import Foundation

enum Mode: String, CaseIterable {
  case pdf = "PDF"
  case word = "Word"
  case photo = "照片"
  case text = "自定义文本"
  case grid = "分格打印"
}
let sample = ["M3×6", "M3×8"]
let kit =
  [[4, 6, 8, 10], [3, 4, 5, 6, 8, 10, 12], [6, 8, 10, 12, 14, 16, 18, 20, 22], [8]].enumerated()
  .flatMap { i, row in row.map { "M\(i+2)×\($0)" } } + ["M2螺母", "M3螺母", "M4螺母"]

struct Cell: Equatable {
  var text = ""
  var size = 64, gap = 4, align = 1, density = 0
  var bold = true, border = 0, vertical = false, rotation = 0
  var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
  func active(_ borders: Bool) -> Bool {
    !trimmed.isEmpty || (borders && (1...6).contains(border))
  }
  var height: Int {
    if !trimmed.isEmpty && (vertical || rotation % 2 != 0) {
      return min(600, Int(ceil(Double(size * trimmed.unicodeScalars.count) * 0.95 + 24)))
    }
    return size + 24
  }
}

struct Draft: Equatable {
  var mode = Mode.text
  var text = ""
  var size = 26, align = 0, cols = 2
  var cells = (0..<10).map { Cell(text: $0 < 2 ? sample[$0] : "") }
  var borders = true, border = 0, density = 0, dots = true
  var top = 0, bottom = 10, page = 1
}

enum PrintError: Error { case length, file, empty, large }
func packet(_ bits: [UInt8]) throws -> Data {
  guard (48...4096 * 48).contains(bits.count), bits.count % 48 == 0 else { throw PrintError.length }
  var data = Data()
  for i in stride(from: 0, to: bits.count, by: 240 * 48) {
    let n = min(bits.count - i, 240 * 48)
    data.append(contentsOf: [29, 118, 48, 0, 48, 0, UInt8(n / 48), 0])
    data.append(contentsOf: bits[i..<i + n])
  }
  return data
}

private let bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
func raster(_ rgba: [UInt8], level: Int, dots: Bool? = nil) -> [UInt8] {
  var bits = [UInt8](repeating: 0, count: rgba.count / 32)
  func black(_ i: Int) -> Bool { i >= 0 && i < rgba.count / 4 && rgba[i * 4] < 145 }
  for i in 0..<rgba.count / 4 {
    var ink = black(i)
    if let dots = dots {
      let gray =
        0.299 * Double(rgba[i * 4]) + 0.587 * Double(rgba[i * 4 + 1]) + 0.114
        * Double(rgba[i * 4 + 2])
      let threshold = dots ? bayer[(i / 384 % 4) * 4 + i % 4] * 16 + 8 : 166
      ink = gray < Double(min(254, max(1, threshold + level * 24)))
    } else if level != 0 {
      for y in -1...1 {
        for x in -1...1 {
          let neighbor = black(i + 384 * y + x)
          ink = level > 0 ? ink || neighbor : ink && neighbor
        }
      }
    }
    if ink { bits[i / 8] |= 128 >> (i % 8) }
  }
  return bits
}
