import Foundation
import zlib

// Read only the DOCX main part. Use central-directory sizes for streamed ZIP entries.
private func documentXML(_ data: Data) throws -> Data {
  let bytes = [UInt8](data)
  func u16(_ n: Int) -> Int { Int(bytes[n]) | Int(bytes[n + 1]) << 8 }
  func u32(_ n: Int) -> Int { u16(n) | u16(n + 2) << 16 }
  guard bytes.count >= 22,
    let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 65557), by: -1)
      .first(where: { u32($0) == 0x0605_4b50 && $0 + 22 + u16($0 + 20) == bytes.count })
  else { throw PrintError.file }
  var pos = u32(end + 16)
  for _ in 0..<u16(end + 10) {
    guard pos + 46 <= end, u32(pos) == 0x0201_4b50 else { throw PrintError.file }
    let nameEnd = pos + 46 + u16(pos + 28)
    guard nameEnd <= end else { throw PrintError.file }
    if bytes[pos + 46..<nameEnd].elementsEqual("word/document.xml".utf8) {
      let size = u32(pos + 24)
      let compressed = u32(pos + 20)
      let local = u32(pos + 42)
      guard size > 0, size <= 8 << 20, compressed > 0, local + 30 <= pos, u32(local) == 0x0403_4b50,
        u16(pos + 8) & 1 == 0
      else { throw PrintError.file }
      let start = local + 30 + u16(local + 26) + u16(local + 28)
      guard start + compressed <= pos else { throw PrintError.file }
      var input = Array(bytes[start..<start + compressed])
      var output = [UInt8](repeating: 0, count: size)
      switch u16(pos + 10) {
      case 0:
        guard compressed == size else { throw PrintError.file }
        output = input
      case 8:
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
        else { throw PrintError.file }
        defer { inflateEnd(&stream) }
        let result = input.withUnsafeMutableBufferPointer { src in
          output.withUnsafeMutableBufferPointer { dst in
            stream.next_in = src.baseAddress
            stream.avail_in = UInt32(compressed)
            stream.next_out = dst.baseAddress
            stream.avail_out = UInt32(size)
            return inflate(&stream, Z_FINISH)
          }
        }
        guard result == Z_STREAM_END, stream.total_out == size else { throw PrintError.file }
      default: throw PrintError.file
      }
      guard crc32(0, output, UInt32(size)) == u32(pos + 16) else { throw PrintError.file }
      return Data(output)
    }
    pos = nameEnd + u16(pos + 30) + u16(pos + 32)
  }
  throw PrintError.file
}

private final class BodyParser: NSObject, XMLParserDelegate {
  var body = false, writing = false
  var text = ""
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes: [String: String]
  ) {
    if name == "body" { body = true }
    guard body else { return }
    switch name {
    case "t": writing = true
    case "tab": text += "  "
    case "br", "cr", "p": text += "\n"
    default: break
    }
    if text.utf8.count > 240000 { parser.abortParsing() }
  }
  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if writing { text += string }
    if text.utf8.count > 240000 { parser.abortParsing() }
  }
  func parser(
    _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
  ) {
    if name == "body" { body = false }
    if name == "t" { writing = false }
  }
}

func word(_ data: Data) throws -> String {
  let xml = try documentXML(data)
  guard let string = String(data: xml, encoding: .utf8), !string.contains("\0"),
    !string.localizedCaseInsensitiveContains("<!DOCTYPE")
  else { throw PrintError.file }
  let parser = XMLParser(data: xml)
  parser.shouldProcessNamespaces = true
  parser.shouldResolveExternalEntities = false
  let delegate = BodyParser()
  parser.delegate = delegate
  guard parser.parse(), delegate.text.utf16.count <= 60000 else { throw PrintError.file }
  let value = delegate.text.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !value.isEmpty else { throw PrintError.empty }
  return value
}
