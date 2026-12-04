package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Key-press vibration in four feels, chosen in Settings:
 * light (short and soft), click (short, medium), rich (a full hit with a softer tail) and
 * crisp (very short at full strength, the closest to an iPhone's key tap), or custom:
 * a pulse whose strength (1–100 %) and length (5–40 ms) are set with two sliders.
 */
object Haptics {
    const val DEFAULT = "rich"
    const val DEFAULT_STRENGTH = 100
    const val DEFAULT_LENGTH = 15

    private fun vibrator(context: Context): Vibrator =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

    private val cache = HashMap<String, VibrationEffect>()

    /**
     * Each feel is drawn here rather than taken from the phone's built-in click effects:
     * on many phones those all play as the same buzz, so picking one changed nothing.
     */
    private fun effect(v: Vibrator, style: String): VibrationEffect = cache.getOrPut(style) {
        when (style) {
            "light" -> pulse(v, 6, 110)
            "click" -> pulse(v, 10, 180)
            "crisp" -> pulse(v, 12, 255)
            // Rich: a full-strength hit with a softer tail, so it feels fuller, not just longer.
            else -> if (v.hasAmplitudeControl()) {
                VibrationEffect.createWaveform(longArrayOf(16, 12), intArrayOf(255, 120), -1)
            } else {
                VibrationEffect.createOneShot(24, VibrationEffect.DEFAULT_AMPLITUDE)
            }
        }
    }

    private fun pulse(v: Vibrator, ms: Long, amp: Int): VibrationEffect =
        VibrationEffect.createOneShot(ms, if (v.hasAmplitudeControl()) amp else VibrationEffect.DEFAULT_AMPLITUDE)

    /**
     * Sent as hardware feedback on Android 13+: as touch feedback Android drops it whenever the
     * phone's system-wide "Touch feedback" is off, even with the keyboard's own switch on.
     */
    fun play(context: Context, style: String, strength: Int = DEFAULT_STRENGTH, length: Int = DEFAULT_LENGTH) {
        val v = vibrator(context)
        if (!v.hasVibrator()) return
        val e = if (style == "custom") {
            pulse(v, length.coerceIn(5, 40).toLong(), (strength.coerceIn(1, 100) * 255 + 50) / 100)
        } else effect(v, style)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            v.vibrate(e, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_HARDWARE_FEEDBACK))
        } else {
            v.vibrate(e)
        }
    }
}
