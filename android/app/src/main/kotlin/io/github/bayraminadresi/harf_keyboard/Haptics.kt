package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Key-press vibration in four feels, chosen in Settings:
 * light (the phone's tick), click (its click), rich (its heavy click) and crisp
 * (a very short pulse at full strength, the closest to an iPhone's key tap), or custom:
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

    private fun effect(v: Vibrator, style: String): VibrationEffect = cache.getOrPut(style) {
        fun predefined(id: Int, fallbackMs: Long, amp: Int): VibrationEffect =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                v.areAllEffectsSupported(id) == Vibrator.VIBRATION_EFFECT_SUPPORT_YES
            ) VibrationEffect.createPredefined(id) else pulse(v, fallbackMs, amp)
        when (style) {
            "light" -> predefined(VibrationEffect.EFFECT_TICK, 8, 120)
            "click" -> predefined(VibrationEffect.EFFECT_CLICK, 15, VibrationEffect.DEFAULT_AMPLITUDE)
            "crisp" -> pulse(v, 12, 255)
            else -> predefined(VibrationEffect.EFFECT_HEAVY_CLICK, 25, 255)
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
