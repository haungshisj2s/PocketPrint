package org.pocketlabel.app

import java.io.File
import org.junit.Assert.*
import org.junit.Test

class NativeTest {
    private fun fixture(name: String) = File("../../tests/fixtures", name).readBytes()

    @Test
    fun baseline() {
        fun channel(i: Int) = (i * 37 + (i shr 4) * 19) % 256
        val pixels =
            IntArray(384 * 7) { i ->
                (channel(i * 4) shl 16) or (channel(i * 4 + 1) shl 8) or channel(i * 4 + 2)
            }
        for (level in -1..1) for (mode in listOf("text", "ink", "dots")) {
            val dots = if (mode == "text") null else mode == "dots"
            assertArrayEquals(fixture("$mode$level.bin"), packet(raster(pixels, 384, level, dots)))
        }
    }

    @Test
    fun blocks() {
        for (rows in listOf(1, 168, 240, 241, 481, 4096)) {
            val data = packet(ByteArray(48 * rows) { 85 })
            assertEquals(48 * rows + 8 * ((rows + 239) / 240), data.size)
            assertEquals(
                (rows - 1) % 240 + 1,
                data[data.size - ((rows - 1) % 240 + 1) * 48 - 2].toInt() and 255,
            )
        }
        for (n in listOf(0, 47, 4097 * 48)) assertThrows(IllegalArgumentException::class.java) {
            packet(ByteArray(n))
        }
    }

    @Test
    fun grid() {
        val d = Draft()
        assertEquals(24, kit.size)
        assertEquals(2, d.cells.count { it.active(true) })
        assertEquals(88, d.cells.first().height())
        assertTrue(Cell(border = 1).active(true))
        assertFalse(Cell(border = 1).active(false))
        assertEquals(207, Cell("ABC", vertical = true).height())
    }

    @Test
    fun documents() {
        val cache = File(System.getProperty("java.io.tmpdir")!!)
        assertEquals("口袋打印  A&B\nM3×6", word(fixture("sample.docx"), cache))
        assertThrows(IllegalArgumentException::class.java) { word(fixture("invalid.docx"), cache) }
    }
}
