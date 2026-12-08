package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.ColorDrawable
import android.view.Choreographer
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.CursorAnchorInfo
import android.widget.PopupWindow
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * Deleted text crumbling to dust right where it was in the app: the letters reappear over
 * the text field and, swept from left to right, break into grains that drift up and to the
 * right and fade. The keyboard window ends at the top of the keys, so the dust is drawn in a
 * see-through popup above it that never takes a touch.
 *
 * Where the text is comes from the app (CursorAnchorInfo). Apps that do not tell return
 * null from [rectBefore]; the keyboard then shows the dust above its own keys instead.
 */
class DustOverlay(private val context: Context) {
    private var popup: PopupWindow? = null
    private var view: DustView? = null

    /** The app's latest word on where its text is. */
    private var anchor: CursorAnchorInfo? = null

    /** The last cursor line the app reported, in screen pixels (NaN when none yet). */
    private var markerX = Float.NaN
    private var markerTop = Float.NaN
    private var markerBottom = Float.NaN

    fun update(info: CursorAnchorInfo?) {
        anchor = info
        if (info == null) {
            markerX = Float.NaN
            return
        }
        val x = info.insertionMarkerHorizontal
        val top = info.insertionMarkerTop
        val bottom = info.insertionMarkerBottom
        if (x.isNaN() || top.isNaN() || bottom.isNaN() || bottom <= top) return
        val pts = floatArrayOf(x, top, x, bottom)
        info.matrix.mapPoints(pts)
        markerX = pts[0]
        markerTop = pts[1]
        markerBottom = pts[3]
    }

    /**
     * Screen rectangle of the [count] characters just before text index [cursor], or null when
     * the app never said where its text is. Letters before the cursor do not move when the
     * ones after them go, so a report a frame old still points the right way.
     */
    fun rectBefore(cursor: Int, count: Int): RectF? {
        anchor?.let { info ->
            var out: RectF? = null
            for (i in max(0, cursor - count) until cursor) {
                val b = info.getCharacterBounds(i) ?: continue
                val r = RectF(b)
                info.matrix.mapRect(r)
                if (r.width() <= 0 || r.height() <= 0) continue
                if (out == null) out = r else out.union(r)
            }
            if (out != null) return out
        }
        // Most apps only tell where the cursor line is: the letters sat just left of it.
        if (markerX.isNaN()) return null
        val h = markerBottom - markerTop
        val w = h * 0.5f * min(count, 40)
        return RectF(markerX - w, markerTop, markerX, markerBottom)
    }

    /** Lets [text] crumble from where it was on screen; [parent] is any view of the keyboard window. */
    fun burst(parent: View, text: String, where: RectF) {
        if (parent.windowToken == null || text.isBlank()) return
        val v = view ?: DustView(context).also { view = it }
        val p = popup ?: PopupWindow(v, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT).apply {
            isTouchable = false
            isFocusable = false
            isClippingEnabled = false
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            animationStyle = 0
            popup = this
        }
        val dm = context.resources.displayMetrics
        if (!p.isShowing) {
            p.width = dm.widthPixels
            p.height = dm.heightPixels + 400
            runCatching { p.showAtLocation(parent, Gravity.TOP or Gravity.START, 0, 0) }
        }
        v.spawn(text, where, night())
    }

    /** The field is gone: forget its position and take the dust away. */
    fun hide() {
        view?.clear()
        markerX = Float.NaN
        anchor = null
        runCatching { popup?.dismiss() }
    }

    private fun night() =
        (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

    private class Grain(val x: Float, val y: Float, val vx: Float, val vy: Float, val delay: Float, val life: Float, val color: Int)

    private inner class DustView(context: Context) : View(context), Choreographer.FrameCallback {
        private val grains = ArrayList<Grain>()
        private val paint = Paint()
        private val loc = IntArray(2)
        private var startNs = 0L
        private var running = false
        private val size = context.resources.displayMetrics.density * 1.1f

        fun now() = (System.nanoTime() - startNs) / 1e9f

        fun clear() {
            grains.clear()
            running = false
            Choreographer.getInstance().removeFrameCallback(this)
        }

        fun spawn(raw: String, where: RectF, night: Boolean) {
            val text = raw.replace(Regex("\\s+"), " ").let { if (it.length > 40) it.takeLast(40) else it }
            if (!running) {
                startNs = System.nanoTime()
                running = true
                Choreographer.getInstance().postFrameCallback(this)
            }
            val t0 = now()
            // The letters drawn the size the app shows them, in a bitmap, then taken apart.
            val h = where.height()
            val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = h * 0.72f
                color = Color.WHITE
            }
            val w = max(1f, textPaint.measureText(text))
            val bw = w.toInt() + 2
            val bh = h.toInt() + 2
            if (bw <= 2 || bh <= 2 || bw * bh > 4_000_000) return
            val bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ALPHA_8)
            Canvas(bmp).drawText(text, 1f, 1 + h * 0.78f, textPaint)
            // Centered on where the text was (a guess at its width can be a little off).
            val left = where.centerX() - w / 2
            val top = where.top
            val step = max(1, (size * 1.5f).toInt())
            val ink = if (night) 0xE6E6E6 else 0x2B2B2B
            val pixels = ArrayList<Long>()
            var y = 0
            while (y < bh) {
                var x = 0
                while (x < bw) {
                    if ((bmp.getPixel(x, y) ushr 24) > 110) pixels += (x.toLong() shl 32) or y.toLong()
                    x += step
                }
                y += step
            }
            bmp.recycle()
            val room = MAX - grains.size
            if (room <= 0 || pixels.isEmpty()) return
            val keep = min(1f, room.toFloat() / pixels.size)
            val d = context.resources.displayMetrics.density
            for (p in pixels) {
                if (keep < 1 && Random.nextFloat() > keep) continue
                val px = (p ushr 32).toFloat()
                val py = (p and 0xffffffffL).toFloat()
                val delay = t0 + 0.03f + (px / bw) * 0.22f + Random.nextFloat() * 0.12f
                val angle = (-Math.PI / 6 + (Random.nextDouble() - 0.5) * 0.9).toFloat()
                val speed = (40 + Random.nextFloat() * 90) * d
                val shade = (0.75f + Random.nextFloat() * 0.25f)
                grains += Grain(left + px, top + py, cos(angle) * speed, sin(angle) * speed, delay,
                    0.55f + Random.nextFloat() * 0.5f, ink or ((shade * 255).toInt() shl 24))
            }
            invalidate()
        }

        override fun doFrame(frameTimeNanos: Long) {
            val t = now()
            grains.removeAll { t - it.delay > it.life }
            invalidate()
            if (grains.isEmpty()) {
                running = false
                runCatching { popup?.dismiss() }
            } else {
                Choreographer.getInstance().postFrameCallback(this)
            }
        }

        override fun onDraw(canvas: Canvas) {
            if (grains.isEmpty()) return
            // Grains are in screen pixels; this view may not start at the very top of the screen.
            getLocationOnScreen(loc)
            canvas.translate(-loc[0].toFloat(), -loc[1].toFloat())
            val t = now()
            for (g in grains) {
                val dt = t - g.delay
                var x = g.x
                var y = g.y
                var fade = 1f
                if (dt > 0) {
                    val k = dt / g.life
                    // Drift picks up speed and rises a little more as it goes, like ash in the wind.
                    x += g.vx * dt * (0.6f + k)
                    y += g.vy * dt * (0.6f + k) - 18 * dt * dt * size
                    fade = 1 - k
                }
                if (fade <= 0) continue
                paint.color = g.color
                paint.alpha = ((g.color ushr 24) * fade).toInt().coerceIn(0, 255)
                canvas.drawRect(x, y, x + size * 1.6f, y + size * 1.6f, paint)
            }
        }
    }

    private companion object {
        const val MAX = 3000
    }
}
