package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.util.Log
import android.view.KeyEvent

/**
 * Stops music and videos while the microphone listens, and lets them go on afterwards; otherwise
 * the recognizer hears the song instead of the voice. Asks the way Android intends (audio focus);
 * where Android refuses that to a keyboard, presses the player's pause and play keys instead.
 */
class MusicPause(context: Context) {
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANT)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
        )
        .setOnAudioFocusChangeListener { }
        .build()
    private var focused = false
    private var keyed = false

    /** Returns whether something was playing. */
    fun pause(): Boolean {
        // Never during a call: taking its sound away could put it on hold.
        if (audio.mode != AudioManager.MODE_NORMAL) return false
        val playing = audio.isMusicActive
        focused = runCatching { audio.requestAudioFocus(request) }.getOrNull() == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        if (!focused && playing) {
            press(KeyEvent.KEYCODE_MEDIA_PAUSE)
            keyed = true
        }
        Log.i("QuietKeysVoice", "music playing=$playing, focus=$focused")
        return playing
    }

    fun resume() {
        if (focused) runCatching { audio.abandonAudioFocusRequest(request) }
        focused = false
        if (keyed) press(KeyEvent.KEYCODE_MEDIA_PLAY)
        keyed = false
    }

    private fun press(key: Int) {
        runCatching {
            audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, key))
            audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, key))
        }
    }
}
