package org.pocketlabel.app

import android.content.Context
import android.graphics.*
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import java.io.*
import kotlin.math.*

data class Source(val uri: Uri, val name: String, val image: Bitmap? = null, val body: String = "")

data class Preview(val bitmap: Bitmap, val bytes: ByteArray, val pages: Int, val shrunk: Int)

private fun InputStream.limited(max: Int): ByteArray {
    val out = ByteArrayOutputStream()
    val buf = ByteArray(16384)
    while (true) {
        val n = read(buf)
        if (n < 0) break
        require(out.size() + n <= max) { "文件或正文过大" }
        out.write(buf, 0, n)
    }
    return out.toByteArray()
}

fun readFile(context: Context, uri: Uri, mode: Mode): Source {
    val resolver = context.contentResolver
    val name =
        resolver.query(uri, arrayOf("_display_name"), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        } ?: mode.title
    if (mode == Mode.PDF) return Source(uri, name)
    val bytes = resolver.openInputStream(uri)!!.use { it.limited(25 shl 20) }
    if (mode == Mode.WORD) return Source(uri, name, body = word(bytes, context.cacheDir))
    val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
    require(opts.outWidth > 0 && opts.outHeight > 0) { "图片无法解码" }
    while (
        opts.outWidth / opts.inSampleSize > 4096 ||
            opts.outHeight / opts.inSampleSize > 4096 ||
            opts.outWidth.toLong() * opts.outHeight / opts.inSampleSize / opts.inSampleSize >
                4000000
    ) opts.inSampleSize *= 2
    opts.inJustDecodeBounds = false
    val image = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts) ?: error("图片无法解码")
    val exif = ExifInterface(bytes.inputStream())
    val matrix =
        Matrix().apply {
            if (exif.isFlipped) postScale(-1f, 1f)
            postRotate(exif.rotationDegrees.toFloat())
        }
    return Source(
        uri,
        name,
        Bitmap.createBitmap(image, 0, 0, image.width, image.height, matrix, true),
    )
}

private fun paper(h: Int) =
    Bitmap.createBitmap(384, h, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.WHITE) }

private fun Bitmap.bits(level: Int, dots: Boolean? = null): ByteArray {
    val data = IntArray(width * height)
    getPixels(data, 0, width, 0, 0, width, height)
    return raster(data, width, level, dots)
}

private fun Canvas.label(cell: Cell, x: Float, w: Float, h: Float, borders: Boolean): Boolean {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    clipRect(x, 0f, x + w, h)
    translate(x, 0f)
    if (borders)
        with(paint) {
            strokeWidth = if (cell.border == 2) 3f else 1f
            style = Paint.Style.STROKE
            when (cell.border) {
                0 -> {
                    style = Paint.Style.FILL
                    for (j in 0 until h.toInt() step 10) drawRect(
                        -1f,
                        j.toFloat(),
                        2f,
                        j + 4f,
                        this,
                    )
                    for (j in 0 until w.toInt() step 10) drawRect(
                        j.toFloat(),
                        -1f,
                        j + 4f,
                        2f,
                        this,
                    )
                }
                5 -> drawRoundRect(2f, 2f, w - 2, h - 2, 8f, 8f, this)
                6 -> {
                    strokeWidth = 2f
                    for (i in listOf(1, -1)) for (j in listOf(1, -1)) {
                        val a = if (i == 1) 3f else w - 3
                        val b = if (j == 1) 3f else h - 3
                        drawLine(a, b, a + 12 * i, b, this)
                        drawLine(a, b, a, b + 12 * j, this)
                    }
                }
                7 -> Unit
                else -> {
                    drawRect(2f, 2f, w - 2, h - 2, this)
                    if (cell.border == 3) drawRect(6f, 6f, w - 6, h - 6, this)
                    if (cell.border == 4) {
                        pathEffect = DashPathEffect(floatArrayOf(2f, 3f), 0f)
                        strokeWidth = 2f
                        drawRect(2f, 2f, w - 2, h - 2, this)
                    }
                }
            }
        }
    val text = cell.text.trim().replace(Regex("\\s+"), " ")
    if (text.isEmpty()) return false
    val glyphs = glyphs(text)
    val p =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = if (cell.bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            textAlign = Paint.Align.CENTER
        }
    val pad = floor(w * .08f).coerceIn(3f, 6f) * 2
    val maxW = (if (cell.rotation % 2 == 0) w else h) - pad
    val maxH = (if (cell.rotation % 2 == 0) h else w) - pad
    translate(w / 2, h / 2)
    rotate(cell.rotation * 90f)
    var size = cell.size
    while (true) {
        p.textSize = size.toFloat()
        val widths = glyphs.map { p.measureText(it) }
        val gap =
            min(
                cell.gap * size.toFloat() / cell.size,
                min(maxW, maxH) * .4f / max(1, glyphs.size - 1),
            )
        val length = widths.sum() + gap * (widths.size - 1)
        val bounds = Rect()
        p.getTextBounds(text, 0, text.length, bounds)
        val scale =
            min(
                1f,
                if (cell.vertical) min(maxW / widths.max(), maxH / length)
                else min(maxW / length, maxH / max(1, bounds.height())),
            )
        if (scale < 1 && size == cell.size && size > 8) {
            size = max(8, (size * scale).toInt())
            continue
        }
        scale(scale, scale)
        var pos =
            if (cell.vertical || cell.align == 1) -length / 2
            else if (cell.align == 0) -maxW / 2 else maxW / 2 - length
        glyphs.forEachIndexed { i, g ->
            val center = pos + widths[i] / 2
            drawText(
                g,
                if (cell.vertical) 0f else center,
                (if (cell.vertical) center else 0f) - bounds.exactCenterY(),
                p,
            )
            pos += widths[i] + gap
        }
        return size < cell.size || scale < 1
    }
}

private fun glyphs(text: String) =
    sequence {
            val iter = android.icu.text.BreakIterator.getCharacterInstance()
            iter.setText(text)
            var i = iter.first()
            while (true) {
                val end = iter.next()
                if (end < 0) break
                yield(text.substring(i, end))
                i = end
            }
        }
        .toList()

fun render(context: Context, d: Draft, src: Source?): Preview? {
    var pages = 1
    var shrunk = 0
    val top = d.top * 8
    val margins = top + d.bottom * 8
    val bits =
        when (d.mode) {
            Mode.GRID -> {
                val rows =
                    d.cells.chunked(d.cols).filter { row -> row.any { it.active(d.borders) } }
                if (rows.isEmpty()) return null
                val heights = rows.map { row -> (max(48, row.maxOf { it.height() }) + 7) / 8 * 8 }
                val height = heights.sum() + margins
                require(height <= 4096) { "超出 4096 点，请减少行数或字号" }
                val data = ByteArray(height * 48)
                var y = top
                fun edge(i: Int) = (i * 48.0 / d.cols).roundToInt()
                rows.forEachIndexed { r, row ->
                    val h = heights[r]
                    val bitmap = paper(h)
                    row.forEachIndexed { c, cell ->
                        if (cell.active(d.borders)) {
                            bitmap.eraseColor(Color.WHITE)
                            val start = edge(c)
                            val n = edge(c + 1) - start
                            if (
                                Canvas(bitmap)
                                    .label(cell, start * 8f, n * 8f, h.toFloat(), d.borders)
                            )
                                shrunk++
                            val raw = bitmap.bits(cell.density)
                            for (j in 0 until h) raw.copyInto(
                                data,
                                (j + y) * 48 + start,
                                j * 48 + start,
                                j * 48 + start + n,
                            )
                        }
                    }
                    y += h
                }
                data
            }
            Mode.TEXT,
            Mode.WORD -> {
                val text = if (d.mode == Mode.TEXT) d.text else src?.body.orEmpty()
                if (text.isBlank()) return null
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = d.size.toFloat() }
                val lines = mutableListOf<String>()
                val line = StringBuilder()
                var w = 0f
                for (g in glyphs(text)) {
                    val advance = p.measureText(g)
                    if (g == "\n" || w + advance > 364) {
                        lines += line.toString()
                        line.clear()
                        w = 0f
                    }
                    if (g != "\n") {
                        line.append(g)
                        w += advance
                    }
                }
                lines += line.toString()
                pages = (lines.size + 19) / 20
                val rows = lines.drop((d.page - 1) * 20).take(20)
                val lh = ceil(d.size * 1.4).toInt()
                val image = paper(margins + rows.size * lh + 12)
                val canvas = Canvas(image)
                val align = if (d.mode == Mode.TEXT) d.align else 0
                p.textAlign = Paint.Align.values()[align]
                rows.forEachIndexed { i, s ->
                    canvas.drawText(
                        s,
                        floatArrayOf(10f, 192f, 374f)[align],
                        top + 6 + (i + .5f) * lh - (p.ascent() + p.descent()) / 2,
                        p,
                    )
                }
                image.bits(d.density)
            }
            Mode.PDF -> {
                if (src == null) return null
                context.contentResolver.openFileDescriptor(src.uri, "r")!!.use { fd ->
                    PdfRenderer(fd).use { pdf ->
                        pages = pdf.pageCount
                        pdf.openPage(d.page - 1).use { page ->
                            val scale = min(384f / page.width, 3600f / page.height)
                            val image = paper(max(1, (scale * page.height).roundToInt()) + margins)
                            val m =
                                Matrix().apply {
                                    setScale(scale, scale)
                                    postTranslate((384 - scale * page.width) / 2, top.toFloat())
                                }
                            page.render(image, null, m, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                            image.bits(d.density, d.dots)
                        }
                    }
                }
            }
            Mode.PHOTO -> {
                val photo = src?.image ?: return null
                val ratio = photo.height.toFloat() / photo.width
                val h = (384 * ratio).roundToInt().coerceIn(1, 3600)
                val w = min(384f, h / ratio)
                val image = paper(h + margins)
                Canvas(image)
                    .drawBitmap(
                        photo,
                        null,
                        RectF(192 - w / 2, top.toFloat(), 192 + w / 2, top + h.toFloat()),
                        Paint(Paint.FILTER_BITMAP_FLAG),
                    )
                image.bits(d.density, d.dots)
            }
        }
    val pixels =
        IntArray(bits.size * 8) { i ->
            if (bits[i / 8].toInt() and (128 shr (i % 8)) != 0) Color.BLACK else Color.WHITE
        }
    return Preview(
        Bitmap.createBitmap(pixels, 384, bits.size / 48, Bitmap.Config.ARGB_8888),
        packet(bits),
        pages,
        shrunk,
    )
}
