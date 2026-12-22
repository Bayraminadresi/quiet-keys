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
import android.util.Log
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

    /** One line of deleted text and where it sat on screen (top-left, line height). */
    class Line(val text: String, val x: Float, val top: Float, val h: Float)

    private class Mark(val index: Int, val x: Float, val top: Float, val bottom: Float)

    /**
     * Where the plain cursor last stood (no selection), and where the app put its marker while
     * text was selected (most put it at the start of the selection). Together they give the
     * start and the end of what is deleted. [fieldLeft]: the leftmost cursor seen in the field,
     * where its lines begin.
     */
    private var caret: Mark? = null
    private var selMark: Mark? = null
    private var fieldLeft = Float.NaN

    fun update(info: CursorAnchorInfo?) {
        anchor = info
        if (info == null) {
            caret = null
            selMark = null
            fieldLeft = Float.NaN
            return
        }
        if (info.selectionStart < 0) return
        val x = info.insertionMarkerHorizontal
        val top = info.insertionMarkerTop
        val bottom = info.insertionMarkerBottom
        if (x.isNaN() || top.isNaN() || bottom.isNaN() || bottom <= top) return
        val pts = floatArrayOf(x, top, x, bottom)
        info.matrix.mapPoints(pts)
        val m = Mark(info.selectionStart, pts[0], pts[1], pts[3])
        if (info.selectionStart == info.selectionEnd) {
            caret = m
            if (fieldLeft.isNaN() || m.x < fieldLeft) fieldLeft = m.x
        } else {
            selMark = m
        }
    }

    /**
     * Where [text], the characters just before text index [cursor], sat on screen, line by
     * line, or null when the app never said (the dust then falls above the keys). Letters
     * before the cursor do not move when the ones after them go, so a report a frame old still
     * points the right way.
     */
    fun linesBefore(cursor: Int, text: String): List<Line>? {
        if (text.isBlank()) return null
        val start = cursor - text.length
        // Apps that tell where every character is: group them into the lines they were on.
        anchor?.let { info ->
            val out = ArrayList<Line>()
            val sb = StringBuilder()
            var box: RectF? = null
            fun flush() {
                val r = box ?: return
                if (sb.isNotBlank()) out += Line(sb.toString(), r.left, r.top, r.height())
                sb.setLength(0)
                box = null
            }
            var known = 0
            for (i in max(0, start) until cursor) {
                val ch = text[i - start]
                val b = info.getCharacterBounds(i)
                if (ch == '\n' || b == null) {
                    flush()
                    continue
                }
                val r = RectF(b)
                info.matrix.mapRect(r)
                if (r.height() <= 0) continue
                known++
                val cur = box
                if (cur != null && r.top >= cur.bottom - 1) flush()
                sb.append(ch)
                box = box?.apply { union(r) } ?: r
            }
            flush()
            if (known > 0 && out.isNotEmpty()) return out
        }
        // Most apps only tell where the cursor is: the text ended where the cursor stood before
        // it was selected, and began where the selection marker stood.
        val end = caret?.takeIf { it.index == cursor } ?: return null
        val begin = selMark?.takeIf { it.index == start && it.top <= end.top }
        val h = end.bottom - end.top
        val paint = inkPaint(h)
        val screen = context.resources.displayMetrics.widthPixels.toFloat()
        val left = listOf(fieldLeft, begin?.x ?: Float.NaN).filter { !it.isNaN() }.minOrNull() ?: 0f
        val right = max(left + h * 4, screen - left)
        // The app's own line breaks are kept; long lines are wrapped about where the app would.
        val rows = ArrayList<String>()
        var first = true
        for (para in text.split('\n')) {
            var row = StringBuilder()
            var room = right - (if (first && begin != null) begin.x else left)
            for (word in Regex("\\S+\\s*|\\s+").findAll(para).map { it.value }) {
                if (row.isNotEmpty() && paint.measureText(row.toString() + word.trimEnd()) > room) {
                    rows += row.toString()
                    row = StringBuilder()
                    room = right - left
                }
                row.append(word)
            }
            rows += row.toString()
            first = false
        }
        val n = rows.size
        val step = if (begin != null && n > 1 && end.top > begin.top) (end.top - begin.top) / (n - 1) else h * 1.2f
        val out = ArrayList<Line>()
        for ((i, row) in rows.withIndex()) {
            if (row.isBlank()) continue
            val top = end.top - (n - 1 - i) * step
            if (top + h < 0) continue
            val w = paint.measureText(row)
            val x = when {
                // The first line starts at the selection marker, the next ones at the left of
                // the field; a lone line with no marker ends at the cursor.
                i == 0 && begin != null -> begin.x
                i > 0 -> left
                else -> max(0f, end.x - w)
            }
            out += Line(row, x, top, h)
        }
        return out.takeLast(40).ifEmpty { null }
    }

    /** Lets [text] crumble from where it was on screen; [parent] is any view of the keyboard window. */
    fun burst(parent: View, lines: List<Line>): Boolean {
        if (parent.windowToken == null || lines.isEmpty()) {
            Log.w(TAG, "no window token")
            return false
        }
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
        // The popup is placed from the top of the keyboard window, not of the screen: move it up
        // by as much so it covers the app's text.
        val at = IntArray(2)
        parent.rootView.getLocationOnScreen(at)
        val w = dm.widthPixels
        val h = at[1] + parent.rootView.height
        if (!p.isShowing) {
            p.width = w
            p.height = h
            runCatching { p.showAtLocation(parent, Gravity.TOP or Gravity.START, 0, -at[1]) }
                .onFailure { Log.w(TAG, "popup failed", it) }
        } else {
            p.update(0, -at[1], w, h)
        }
        if (!p.isShowing) return false
        v.spawn(lines, night())
        return true
    }

    /** The field is gone: forget its position and take the dust away. */
    fun hide() {
        view?.clear()
        caret = null
        selMark = null
        fieldLeft = Float.NaN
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

        fun spawn(lines: List<Line>, night: Boolean) {
            if (!running) {
                startNs = System.nanoTime()
                running = true
                Choreographer.getInstance().postFrameCallback(this)
            }
            val t0 = now()
            val step = max(1, (size * 1.5f).toInt())
            val ink = if (night) 0xE6E6E6 else 0x2B2B2B
            val screen = context.resources.displayMetrics.widthPixels.toFloat()
            // Ink pixels of every line, drawn the size the app shows them, where they sat.
            val pixels = ArrayList<FloatArray>()
            for (line in lines) {
                val h = line.h
                val paint = inkPaint(h)
                val text = line.text.trimEnd()
                val w = max(1f, paint.measureText(text))
                val bw = w.toInt() + 2
                val bh = h.toInt() + 2
                if (bw <= 2 || bh <= 2 || bw * bh > 4_000_000) continue
                val bmp = Bitmap.createBitmap(bw, bh, Bitmap.Config.ALPHA_8)
                Canvas(bmp).drawText(text, 1f, 1 + h * 0.78f, paint)
                var y = 0
                while (y < bh) {
                    var x = 0
                    while (x < bw) {
                        if ((bmp.getPixel(x, y) ushr 24) > 110) pixels += floatArrayOf(line.x + x, line.top + y)
                        x += step
                    }
                    y += step
                }
                bmp.recycle()
            }
            val room = MAX - grains.size
            if (room <= 0 || pixels.isEmpty()) return
            val keep = min(1f, room.toFloat() / pixels.size)
            val d = context.resources.displayMetrics.density
            for (p in pixels) {
                if (keep < 1 && Random.nextFloat() > keep) continue
                // The text is already gone from the app: grains start blowing away at once,
                // swept from left to right so the letters crumble rather than reappear.
                val delay = t0 + (p[0] / screen) * 0.14f + Random.nextFloat() * 0.05f
                val angle = (-Math.PI / 6 + (Random.nextDouble() - 0.5) * 0.9).toFloat()
                val speed = (40 + Random.nextFloat() * 90) * d
                val shade = (0.75f + Random.nextFloat() * 0.25f)
                grains += Grain(p[0], p[1], cos(angle) * speed, sin(angle) * speed, delay,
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

    companion object {
        private const val MAX = 6000
        private const val TAG = "QuietKeysDust"

        /**
         * The text selected in Quiet Keys' own box and its lines on screen. Flutter fields do not
         * report where their text is, so the box tells it here (the keyboard runs in the same process).
         */
        var ownText: String? = null
        var ownLines: List<Line> = emptyList()

        /** Letters about the size the app shows them on a line [h] pixels tall. */
        private fun inkPaint(h: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = h * 0.72f
            color = Color.WHITE
        }
    }
}
