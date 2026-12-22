package io.github.bayraminadresi.harf_keyboard

import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * What the microphone heard since voice typing was opened (raw 16-bit mono PCM). The recording
 * goes on here even while the recognizer has to be started over, so no word falls into the gap,
 * and what a failed recognizer did not get through can be given to the next one.
 */
class VoiceTake {
    private val lock = ReentrantLock()
    private val more = lock.newCondition()
    private var data = ShortArray(START)
    private var base = 0L // position of data[0]
    private var size = 0
    private var ended = false

    /** Loudness of the speech so far and of the background. */
    val meter = VoiceMeter()

    val end: Long get() = lock.withLock { base + size }

    fun append(frame: ShortArray, n: Int) = lock.withLock {
        meter.add(frame, n)
        if (size + n > data.size) {
            if (data.size < MAX) {
                data = data.copyOf(min(MAX, data.size * 2))
            } else {
                // Over a minute: the oldest half was recognized long ago.
                val drop = size / 2
                data.copyInto(data, 0, drop, size)
                base += drop
                size -= drop
            }
        }
        frame.copyInto(data, size, 0, n)
        size += n
        more.signalAll()
    }

    /** The recording is over: readers get what is left, then the end. */
    fun finish() = lock.withLock {
        ended = true
        more.signalAll()
    }

    /** Copies audio from [pos] into [into]; returns how much, 0 when none came yet, -1 at the end. */
    fun read(pos: Long, into: ShortArray): Int = lock.withLock {
        if (pos >= base + size && !ended) more.await(100, TimeUnit.MILLISECONDS)
        val from = (max(pos, base) - base).toInt()
        val n = min(into.size, size - from)
        if (n <= 0) return if (ended) -1 else 0
        data.copyInto(into, 0, from, from + n)
        n
    }

    /** Where reading at [pos] really starts (audio that old may be gone). */
    fun clamp(pos: Long): Long = lock.withLock { max(pos, base) }

    private companion object {
        const val START = 16000 * 15
        const val MAX = 16000 * 120
    }
}

/** Follows how loud the voice and the background are, in dBFS. */
class VoiceMeter {
    @Volatile var floor = -60.0
        private set
    /** The background is loud: a street, a crowd, music. */
    val noisy get() = floor > -48
    @Volatile var speech = DEFAULT_SPEECH
        private set
    /** How much of the sound so far stood out from the background, in 20 ms frames. */
    @Volatile var speechFrames = 0
        private set
    private var frames = 0
    /** Any sound at all came, even just the hiss of a quiet room. */
    val alive get() = frames > 0

    fun add(frame: ShortArray, n: Int) {
        if (n <= 0) return
        val db = dbOf(frame, n)
        if (db <= SILENT) return // no sound at all: the microphone is not giving any yet
        // The background: down to a quieter frame at once, up only slowly (about 3 dB a second).
        floor = if (frames++ == 0) db else if (db < floor) floor + (db - floor) * 0.3 else min(floor + 0.06, db)
        // A soft voice, or one in noise, stands out only a little.
        if (db > floor + 5) speechFrames++
        if (db > floor + 8) {
            speech += (db - speech) * if (db > speech) 0.25 else 0.06
        }
    }

    companion object {
        const val DEFAULT_SPEECH = -38.0
        const val SILENT = -119.0

        fun dbOf(frame: ShortArray, n: Int): Double {
            var sum = 0.0
            for (i in 0 until n) sum += frame[i].toDouble() * frame[i]
            return 20 * log10((sqrt(sum / n) / 32768.0).coerceAtLeast(1e-6))
        }
    }
}

/**
 * Makes the recording easier to understand before the recognizer gets it: a quiet voice in a
 * quiet room is brought up to a normal loudness. In a noisy place only a steady gain is used, as
 * changing the sound under way throws the recognizer off (tested, as was turning the noise down).
 */
class VoiceClear(private val meter: VoiceMeter) {
    private var gain = BASE

    fun process(frame: ShortArray, n: Int) {
        val target = if (meter.noisy) BASE else 10.0.pow((TARGET - meter.speech).coerceIn(0.0, MAX_GAIN) / 20).coerceAtLeast(BASE)
        val step = (target - gain) * 0.0002
        for (i in 0 until n) {
            gain += step
            frame[i] = (limit(frame[i] / 32768.0 * gain) * 32767).toInt().toShort()
        }
    }

    /** Bends peaks softly instead of cutting them off. */
    private fun limit(v: Double): Double {
        val a = abs(v)
        if (a <= KNEE) return v
        val over = (a - KNEE) / (TOP - KNEE)
        return (KNEE + (TOP - KNEE) * over / (1 + over)) * if (v < 0) -1 else 1
    }

    private companion object {
        const val BASE = 1.5
        const val TARGET = -20.0
        const val MAX_GAIN = 26.0
        const val KNEE = 0.6
        const val TOP = 0.98
    }
}
