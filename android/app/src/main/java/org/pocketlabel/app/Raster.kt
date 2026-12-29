package org.pocketlabel.app

import java.io.ByteArrayOutputStream
import kotlin.math.*

data class Cell(
    val text: String = "",
    val size: Int = 64,
    val gap: Int = 4,
    val align: Int = 1,
    val density: Int = 0,
    val bold: Boolean = true,
    val border: Int = 0,
    val vertical: Boolean = false,
    val rotation: Int = 0,
) {
    fun active(borders: Boolean) = text.isNotBlank() || borders && border in 1..6

    fun height(): Int {
        val s = text.trim()
        return if (s.isNotEmpty() && (vertical || rotation % 2 != 0))
            min(600, ceil(size * s.codePointCount(0, s.length) * .95 + 24).toInt())
        else size + 24
    }
}

val kit =
    listOf("4 6 8 10", "3 4 5 6 8 10 12", "6 8 10 12 14 16 18 20 22", "8").flatMapIndexed { i, row
        ->
        row.split(" ").map { "M${i+2}×$it" }
    } + listOf("M2螺母", "M3螺母", "M4螺母")
val sample = listOf("M3×6", "M3×8")

enum class Mode(val title: String) {
    PDF("PDF"),
    WORD("Word"),
    PHOTO("照片"),
    TEXT("自定义文本"),
    GRID("分格打印"),
}

data class Draft(
    val mode: Mode = Mode.TEXT,
    val text: String = "",
    val size: Int = 26,
    val align: Int = 0,
    val cols: Int = 2,
    val cells: List<Cell> = List(10) { Cell(sample.getOrNull(it).orEmpty()) },
    val borders: Boolean = true,
    val border: Int = 0,
    val density: Int = 0,
    val dots: Boolean = true,
    val top: Int = 0,
    val bottom: Int = 10,
    val page: Int = 1,
)

fun packet(bits: ByteArray): ByteArray {
    require(bits.size in 48..4096 * 48 && bits.size % 48 == 0)
    val stream = ByteArrayOutputStream()
    for (i in bits.indices step 240 * 48) {
        val n = min(bits.size - i, 240 * 48)
        stream.write(byteArrayOf(29, 118, 48, 0, 48, 0, (n / 48).toByte(), 0))
        stream.write(bits, i, n)
    }
    return stream.toByteArray()
}

private val bayer = intArrayOf(0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5)

fun raster(pixels: IntArray, width: Int, level: Int, dots: Boolean? = null): ByteArray {
    val bits = ByteArray(pixels.size / 8)
    fun black(i: Int) = i in pixels.indices && (pixels[i] ushr 16 and 255) < 145
    for (i in pixels.indices) {
        var ink = black(i)
        if (dots != null) {
            val p = pixels[i]
            val gray = .299 * (p ushr 16 and 255) + .587 * (p ushr 8 and 255) + .114 * (p and 255)
            val t = if (dots) bayer[(i / width % 4) * 4 + i % 4] * 16 + 8 else 166
            ink = gray < (t + 24 * level).coerceIn(1, 254)
        } else if (level != 0) {
            for (y in -1..1) for (x in -1..1) {
                val neighbor = black(i + y * width + x)
                ink = if (level > 0) ink || neighbor else ink && neighbor
            }
        }
        if (ink) bits[i / 8] = (bits[i / 8].toInt() or (128 shr (i % 8))).toByte()
    }
    return bits
}
