import UIKit

@main struct NativeTests {
  static func main() throws {
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    func fixture(_ name: String) throws -> Data {
      try Data(contentsOf: dir.appendingPathComponent(name))
    }
    let pixels = (0..<384 * 7 * 4).map { UInt8(truncatingIfNeeded: $0 * 37 + ($0 >> 4) * 19) }
    for level in -1...1 {
      for mode in ["text", "ink", "dots"] {
        let dots: Bool? = mode == "text" ? nil : mode == "dots"
        let actual = try packet(raster(pixels, level: level, dots: dots))
        let expected = try fixture("\(mode)\(level).bin")
        precondition(actual == expected)
      }
    }
    for h in [1, 168, 240, 241, 481, 4096] {
      let bytes = try packet(Array(repeating: 85, count: h * 48))
      let last = (h - 1) % 240 + 1
      precondition(bytes.count == h * 48 + 8 * ((h + 239) / 240))
      precondition(bytes[bytes.count - last * 48 - 2] == last)
    }
    for n in [0, 47, 4097 * 48] {
      precondition((try? packet(Array(repeating: 0, count: n))) == nil)
    }
    let text = try word(fixture("sample.docx"))
    precondition(text == "口袋打印  A&B\nM3×6")
    precondition((try? word(fixture("invalid.docx"))) == nil)
    print("PASS: 9 JS vectors, packet limits, DOCX")
    var d = Draft(mode: .grid)
    let page = try render(d, source: nil)
    precondition(
      page.image.size.height == 168 && page.bytes.count == 8072
        && page.bytes.dropFirst(8).contains { $0 != 0 })
    precondition(page.bytes.suffix(80 * 48).allSatisfy { $0 == 0 })
    for i in 0..<8 {
      d.cells[0] = Cell(
        text: "打印 ABC", density: i % 3 - 1, border: i, vertical: i % 2 == 0, rotation: i % 4)
      let result = try render(d, source: nil)
      precondition(result.bytes.count > 8000)
    }
    d.cells = Array(repeating: Cell(text: "A"), count: 1000)
    precondition((try? render(d, source: nil)) == nil)
    d = Draft(mode: .text, text: Array(repeating: "测试", count: 21).joined(separator: "\n"))
    let first = try render(d, source: nil)
    d.page = 2
    let last = try render(d, source: nil)
    precondition(first.pages == 2 && last.image.size.height == 129)
    let box = CGRect(x: 0, y: 0, width: 384, height: 100)
    let pdf = UIGraphicsPDFRenderer(bounds: box).pdfData { c in
      c.beginPage()
      c.beginPage()
      c.cgContext.setFillColor(UIColor.black.cgColor)
      c.cgContext.fill(box)
    }
    let src = Source(name: "pdf", pdf: CGPDFDocument(CGDataProvider(data: pdf as CFData)!)!)
    let second = try render(Draft(mode: .pdf, page: 2), source: src)
    precondition(second.pages == 2 && second.bytes[8] == 255)
    let photo = UIGraphicsImageRenderer(size: box.size).image { c in
      UIColor.black.setFill()
      c.fill(box)
    }
    let image = try render(Draft(mode: .photo), source: Source(name: "photo", image: photo))
    precondition(image.bytes == second.bytes)
    print("PASS: grid, 8 borders, rotation, density, overflow, pagination, PDF, photo")
  }
}
