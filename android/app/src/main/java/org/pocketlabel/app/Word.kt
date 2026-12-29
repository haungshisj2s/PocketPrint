package org.pocketlabel.app

import java.io.File
import java.io.StringReader
import java.util.zip.ZipFile
import javax.xml.parsers.SAXParserFactory
import org.xml.sax.Attributes
import org.xml.sax.InputSource
import org.xml.sax.helpers.DefaultHandler

// Seek straight to the body rather than inflating unrelated media entries.
fun word(bytes: ByteArray, cache: File): String {
    val temp = File.createTempFile("document", ".docx", cache)
    val xml =
        try {
            temp.writeBytes(bytes)
            ZipFile(temp).use { zip ->
                val part = zip.getEntry("word/document.xml") ?: error("DOCX 缺少正文")
                require(part.size in 1L..(8L shl 20))
                zip.getInputStream(part).use { input ->
                    val data = ByteArray(part.size.toInt())
                    java.io.DataInputStream(input).readFully(data)
                    require(input.read() == -1)
                    data.toString(Charsets.UTF_8)
                }
            }
        } finally {
            temp.delete()
        }
    require(!xml.contains("<!DOCTYPE", true))
    val parser = SAXParserFactory.newInstance().apply { isNamespaceAware = true }.newSAXParser()
    val result = StringBuilder()
    parser.parse(
        InputSource(StringReader(xml)),
        object : DefaultHandler() {
            var body = false
            var writing = false

            override fun startElement(
                uri: String,
                name: String,
                qName: String,
                attributes: Attributes,
            ) {
                if (name == "body") body = true
                if (body)
                    when (name) {
                        "p",
                        "br",
                        "cr" -> result.append('\n')
                        "tab" -> result.append("  ")
                        "t" -> writing = true
                    }
                require(result.length <= 60000)
            }

            override fun characters(ch: CharArray, start: Int, length: Int) {
                if (writing) result.append(ch, start, length)
                require(result.length <= 60000)
            }

            override fun endElement(uri: String, name: String, qName: String) {
                if (name == "body") body = false
                if (name == "t") writing = false
            }
        },
    )
    require(result.isNotBlank())
    return result.toString().trim()
}
