package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

/**
 * The keyboard's own key clicks, bundled with the app. Android's touch sounds are silent
 * whenever the phone's system-wide "Touch sounds" is off, even with the keyboard's Sound
 * switch on; these follow only the switch, at the phone's system volume, and stay quiet
 * in silent and vibrate mode.
 */
object KeySounds {
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()

    fun load(context: Context) {
        if (pool != null) return
        val p = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        ids["key"] = p.load(context, R.raw.key_click, 1)
        ids["space"] = p.load(context, R.raw.key_space, 1)
        ids["delete"] = p.load(context, R.raw.key_delete, 1)
        ids["enter"] = p.load(context, R.raw.key_enter, 1)
        pool = p
    }

    fun play(kind: String) {
        val p = pool ?: return
        val id = ids[kind] ?: ids["key"] ?: return
        p.play(id, 0.55f, 0.55f, 1, 0, 1f)
    }

    fun release() {
        pool?.release()
        pool = null
        ids.clear()
    }
}
