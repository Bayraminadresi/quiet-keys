package io.github.bayraminadresi.harf_keyboard

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.ln

/**
 * Glide typing: finds the words whose letters lie along the line a finger drew over the keys.
 * All lengths are in keys: 1 across is the width of a letter key, 1 down the height of a row.
 */
class Glide(
    /** Letter (lower case) → the middle of its key. */
    private val keys: Map<Char, Point>,
    path: List<Point>,
) {
    class Point(val x: Float, val y: Float)

    class Guess(val word: String, val cost: Float)

    private val length = lengthOf(path)
    private val line = resample(path)
    private val start = path.first()
    private val end = path.last()

    /** Unmarked letters a word may begin or end with, going by where the line does. */
    val firsts = near(start)
    val lasts = near(end)

    val usable = length > 0.8f && firsts.isNotEmpty() && lasts.isNotEmpty()

    private fun near(p: Point): Set<Char> =
        keys.filterValues { dist(it, p) < REACH }.keys.map { WordStore.fold(it.toString())[0] }.toSet()

    /** The key for a letter; on the English layout "ş" is drawn over "s". */
    private fun key(c: Char): Point? = keys[c] ?: keys[WordStore.fold(c.toString())[0]]

    /**
     * How badly [word] (lower case) fits the line, smaller is better; null when it cannot be it.
     * [rank] is its place among the most used words.
     */
    fun cost(word: String, rank: Float): Float? {
        val pts = ArrayList<Point>(word.length)
        for (c in word) {
            if (c == '\'' || c == '’') continue
            val k = key(c) ?: return null
            if (pts.isEmpty() || pts.last() !== k) pts += k
        }
        if (pts.size < 2) return null
        if (dist(pts.first(), start) > REACH || dist(pts.last(), end) > REACH) return null
        val ideal = lengthOf(pts)
        // A finger cuts corners, so its line is a little shorter than the word's.
        val ratio = abs(ln((length + 0.5f) / (ideal + 0.5f)))
        if (ratio > 0.55f) return null
        val shape = resample(pts)
        var apart = 0f
        for (i in 0 until N) apart += dist(line[i], shape[i])
        apart /= N
        if (apart > 1.3f) return null
        // Weights found by trying them on lines drawn by a simulated, unsteady finger. Where the
        // finger went down and up says the most.
        val from = dist(pts.first(), start)
        val to = dist(pts.last(), end)
        return pts.size * (5.5f * apart * apart + 0.8f * missed(pts) - 2f) + ratio + 15f * from * from + 10f * to * to + ln(rank + 6f)
    }

    /** How far the line stays from the word's letters, passed in their order: the mean squared distance. */
    private fun missed(pts: List<Point>): Float {
        // best[i]: least total distance for the letters so far, the last of them met at or before point i.
        var best = FloatArray(N)
        for ((n, p) in pts.withIndex()) {
            val now = FloatArray(N)
            var low = Float.MAX_VALUE
            for (i in 0 until N) {
                low = minOf(low, best[i] + dist(line[i], p).let { it * it })
                now[i] = low
            }
            best = now
            if (n > 0 && best[N - 1] / pts.size > 1f) return 1f
        }
        return best[N - 1] / pts.size
    }

    companion object {
        private const val N = 40
        private const val REACH = 1.25f

        private fun dist(a: Point, b: Point) = hypot(a.x - b.x, a.y - b.y)

        private fun lengthOf(p: List<Point>): Float {
            var s = 0f
            for (i in 1 until p.size) s += dist(p[i - 1], p[i])
            return s
        }

        /** [N] points evenly spread along the line. */
        private fun resample(p: List<Point>): List<Point> {
            val step = lengthOf(p) / (N - 1)
            val out = ArrayList<Point>(N)
            out += p.first()
            if (step <= 0f) return List(N) { p.first() }
            var walked = 0f
            for (i in 1 until p.size) {
                val d = dist(p[i - 1], p[i])
                while (out.size < N && walked + d >= out.size * step && d > 0f) {
                    val t = (out.size * step - walked) / d
                    out += Point(p[i - 1].x + (p[i].x - p[i - 1].x) * t, p[i - 1].y + (p[i].y - p[i - 1].y) * t)
                }
                walked += d
            }
            while (out.size < N) out += p.last()
            return out
        }
    }
}
