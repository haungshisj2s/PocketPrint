package org.pocketlabel.app

import android.os.Looper
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class SmokeTest {
    @Test
    fun smoke() {
        val controller = Robolectric.buildActivity(MainActivity::class.java).setup()
        val a = controller.get()
        shadowOf(Looper.getMainLooper()).idle()
        val p = render(a, Draft(mode = Mode.GRID), null)!!
        Assert.assertEquals(168, p.bitmap.height)
        Assert.assertTrue(p.bytes.drop(8).any { it.toInt() != 0 })
        for (i in 0..7) {
            val cells =
                listOf(Cell("打印", border = i, rotation = i % 4, vertical = i % 2 == 0), Cell())
            Assert.assertNotNull(render(a, Draft(mode = Mode.GRID, cells = cells), null))
        }
        val text = List(21) { "打印" }.joinToString("\n")
        val last = render(a, Draft(text = text, page = 2), null)!!
        Assert.assertEquals(2, last.pages)
        Assert.assertEquals(129, last.bitmap.height)
        val photo =
            android.graphics.Bitmap.createBitmap(384, 100, android.graphics.Bitmap.Config.ARGB_8888)
        photo.eraseColor(android.graphics.Color.BLACK)
        val input = Source(android.net.Uri.EMPTY, "photo", image = photo)
        val image = render(a, Draft(mode = Mode.PHOTO), input)!!
        Assert.assertEquals(180, image.bitmap.height)
        Assert.assertTrue(image.bytes.slice(8 until 8 + 4800).all { it.toInt() == -1 })
        Assert.assertTrue(image.bytes.takeLast(80 * 48).all { it.toInt() == 0 })
        controller.pause().stop().destroy()
    }
}
