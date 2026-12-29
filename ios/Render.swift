import ImageIO
import UIKit

struct Source {
  let name: String
  var body = ""
  var image: UIImage?
  var pdf: CGPDFDocument?

  static func load(_ url: URL, mode: Mode) throws -> Source {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    if mode == .pdf {
      let data = try Data(contentsOf: url, options: .mappedIfSafe)
      guard let provider = CGDataProvider(data: data as CFData), let doc = CGPDFDocument(provider),
        doc.isUnlocked, doc.numberOfPages > 0
      else { throw PrintError.file }
      return Source(name: url.lastPathComponent, pdf: doc)
    }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard let data = try handle.read(upToCount: (25 << 20) + 1), data.count <= 25 << 20 else {
      throw PrintError.large
    }
    if mode == .word { return Source(name: url.lastPathComponent, body: try word(data)) }
    return try photo(data, name: url.lastPathComponent)
  }

  static func photo(_ data: Data, name: String) throws -> Source {
    guard data.count <= 25 << 20 else { throw PrintError.large }
    let opts: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 3600,
    ]
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    else { throw PrintError.file }
    return Source(name: name, image: UIImage(cgImage: image))
  }
}

struct Preview {
  let image: UIImage
  let bytes: Data
  let pages: Int
  let shrunk: Int
}

private func draw(_ height: Int, level: Int, dots: Bool? = nil, paint: (CGContext) -> Void)
  -> [UInt8]
{
  var rgba = [UInt8](repeating: 255, count: 384 * height * 4)
  rgba.withUnsafeMutableBytes { buffer in
    let cg = CGContext(
      data: buffer.baseAddress, width: 384, height: height, bitsPerComponent: 8, bytesPerRow: 1536,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    cg.translateBy(x: 0, y: CGFloat(height))
    cg.scaleBy(x: 1, y: -1)
    UIGraphicsPushContext(cg)
    paint(cg)
    UIGraphicsPopContext()
    cg.flush()
  }
  return raster(rgba, level: level, dots: dots)
}

private func label(
  _ cell: Cell, in cg: CGContext, x: CGFloat, w: CGFloat, h: CGFloat, borders: Bool
) -> Bool {
  cg.translateBy(x: x, y: 0)
  let rect = CGRect(x: 0, y: 0, width: w, height: h)
  cg.clip(to: rect)
  cg.setFillColor(UIColor.black.cgColor)
  cg.setStrokeColor(UIColor.black.cgColor)
  if borders {
    let box = rect.insetBy(dx: 2, dy: 2)
    cg.setLineWidth(cell.border == 2 ? 3 : 1)
    switch cell.border {
    case 0:
      for j in stride(from: 0, to: Int(h), by: 10) {
        cg.fill(CGRect(x: -1, y: j, width: 3, height: 4))
      }
      for j in stride(from: 0, to: Int(w), by: 10) {
        cg.fill(CGRect(x: j, y: -1, width: 4, height: 3))
      }
    case 5: UIBezierPath(roundedRect: box, cornerRadius: 8).stroke()
    case 6:
      cg.setLineWidth(2)
      for i: CGFloat in [1, -1] {
        for j: CGFloat in [1, -1] {
          let a: CGFloat = i == 1 ? 3 : w - 3
          let b: CGFloat = j == 1 ? 3 : h - 3
          cg.move(to: CGPoint(x: a + 12 * i, y: b))
          cg.addLine(to: CGPoint(x: a, y: b))
          cg.addLine(to: CGPoint(x: a, y: b + 12 * j))
          cg.strokePath()
        }
      }
    case 7: break
    default:
      cg.stroke(box)
      if cell.border == 3 { cg.stroke(rect.insetBy(dx: 6, dy: 6)) }
      if cell.border == 4 {
        cg.setLineWidth(2)
        cg.setLineDash(phase: 0, lengths: [2, 3])
        cg.stroke(box)
      }
    }
  }
  let glyphs = cell.text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").map {
    String($0) as NSString
  }
  guard !glyphs.isEmpty else { return false }
  let pad = 2 * max(3, min(6, floor(w * 0.08)))
  let maxW = (cell.rotation % 2 == 0 ? w : h) - pad
  let maxH = (cell.rotation % 2 == 0 ? h : w) - pad
  cg.translateBy(x: w / 2, y: h / 2)
  cg.rotate(by: CGFloat(cell.rotation) * CGFloat.pi / 2)
  var size = CGFloat(cell.size)
  while true {
    let font = UIFont.systemFont(ofSize: size, weight: cell.bold ? .bold : .regular)
    let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
    let widths = glyphs.map { $0.size(withAttributes: attr).width }
    let gap = min(
      CGFloat(cell.gap) * size / CGFloat(cell.size),
      min(maxW, maxH) * 0.4 / CGFloat(max(1, glyphs.count - 1)))
    let length = widths.reduce(0, +) + gap * CGFloat(widths.count - 1)
    let scale = min(
      1,
      cell.vertical
        ? min(maxW / (widths.max() ?? size), maxH / length)
        : min(maxW / length, maxH / font.lineHeight))
    if scale < 1 && size == CGFloat(cell.size) && size > 8 {
      size = max(8, floor(size * scale))
      continue
    }
    cg.scaleBy(x: scale, y: scale)
    var pos =
      cell.vertical || cell.align == 1
      ? -length / 2 : (cell.align == 0 ? -maxW / 2 : maxW / 2 - length)
    for (i, g) in glyphs.enumerated() {
      let x = cell.vertical ? -widths[i] / 2 : pos
      let y = (cell.vertical ? pos + widths[i] / 2 : 0) - font.lineHeight / 2
      g.draw(at: CGPoint(x: x, y: y), withAttributes: attr)
      pos += widths[i] + gap
    }
    return size < CGFloat(cell.size) || scale < 1
  }
}

func render(_ d: Draft, source: Source?) throws -> Preview {
  let top = d.top * 8
  let margins = top + d.bottom * 8
  var pages = 1
  var shrunk = 0
  var bits: [UInt8]
  switch d.mode {
  case .grid:
    var rows = [(Int, Int)]()
    var height = margins
    for i in stride(from: 0, to: d.cells.count, by: d.cols) {
      let row = d.cells[i..<i + d.cols]
      if !row.contains(where: { $0.active(d.borders) }) { continue }
      let h = (max(48, row.map { $0.height }.max() ?? 48) + 7) / 8 * 8
      rows.append((i, h))
      height += h
    }
    guard !rows.isEmpty else { throw PrintError.empty }
    guard height <= 4096 else { throw PrintError.length }
    bits = Array(repeating: 0, count: height * 48)
    var y = top
    func edge(_ i: Int) -> Int { Int((Double(i * 48) / Double(d.cols)).rounded()) }
    for (i, h) in rows {
      for col in 0..<d.cols {
        let cell = d.cells[i + col]
        if !cell.active(d.borders) { continue }
        let start = edge(col)
        let n = edge(col + 1) - start
        let raw = draw(h, level: cell.density) { cg in
          if label(
            cell, in: cg, x: CGFloat(start * 8), w: CGFloat(n * 8), h: CGFloat(h),
            borders: d.borders)
          {
            shrunk += 1
          }
        }
        for j in 0..<h {
          let dest = (j + y) * 48 + start
          let src = j * 48 + start
          bits.replaceSubrange(dest..<dest + n, with: raw[src..<src + n])
        }
      }
      y += h
    }
  case .word, .text:
    let text = d.mode == .text ? d.text : source?.body ?? ""
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw PrintError.empty
    }
    let attr: [NSAttributedString.Key: Any] = [
      .font: UIFont.systemFont(ofSize: CGFloat(d.size)), .foregroundColor: UIColor.black,
    ]
    var lines = [String]()
    var line = ""
    var width: CGFloat = 0
    var cache = [Character: CGFloat]()
    for g in text {
      let advance = cache[g] ?? (String(g) as NSString).size(withAttributes: attr).width
      cache[g] = advance
      if g.isNewline || width + advance > 364 {
        lines.append(line)
        line = ""
        width = 0
      }
      if !g.isNewline {
        line.append(g)
        width += advance
      }
    }
    lines.append(line)
    pages = (lines.count + 19) / 20
    let rows = lines.dropFirst((d.page - 1) * 20).prefix(20)
    let lh = Int(ceil(Double(d.size) * 1.4))
    bits = draw(margins + rows.count * lh + 12, level: d.density) { _ in
      for (i, row) in rows.enumerated() {
        let s = row as NSString
        let size = s.size(withAttributes: attr)
        let align = d.mode == .text ? d.align : 0
        let x: CGFloat = align == 0 ? 10 : (align == 1 ? 192 - size.width / 2 : 374 - size.width)
        s.draw(
          at: CGPoint(x: x, y: CGFloat(top + 6 + i * lh) + (CGFloat(lh) - size.height) / 2),
          withAttributes: attr)
      }
    }
  case .photo:
    guard let image = source?.image else { throw PrintError.empty }
    let ratio = image.size.height / image.size.width
    let h = max(1, min(3600, (384 * ratio).rounded()))
    let w = min(384, h / ratio)
    bits = draw(Int(h) + margins, level: d.density, dots: d.dots) { _ in
      image.draw(in: CGRect(x: 192 - w / 2, y: CGFloat(top), width: w, height: h))
    }
  case .pdf:
    guard let doc = source?.pdf else { throw PrintError.empty }
    pages = doc.numberOfPages
    guard let page = doc.page(at: d.page) else { throw PrintError.file }
    let size = page.getBoxRect(.cropBox).size
    let ratio = page.rotationAngle % 180 != 0 ? size.width / size.height : size.height / size.width
    guard ratio > 0, ratio.isFinite else { throw PrintError.file }
    let h = min(3600, max(1, (384 * ratio).rounded()))
    let rect = CGRect(x: 0, y: 0, width: 384, height: h)
    bits = draw(Int(h) + margins, level: d.density, dots: d.dots) { cg in
      cg.translateBy(x: 0, y: CGFloat(top) + h)
      cg.scaleBy(x: 1, y: -1)
      cg.concatenate(
        page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
      cg.drawPDFPage(page)
    }
  }
  let data = try packet(bits)
  let provider = CGDataProvider(data: Data(bits.map { ~$0 }) as CFData)!
  guard
    let image = CGImage(
      width: 384, height: bits.count / 48, bitsPerComponent: 1, bitsPerPixel: 1, bytesPerRow: 48,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
      shouldInterpolate: false, intent: .defaultIntent)
  else { throw PrintError.file }
  return Preview(image: UIImage(cgImage: image), bytes: data, pages: pages, shrunk: shrunk)
}
