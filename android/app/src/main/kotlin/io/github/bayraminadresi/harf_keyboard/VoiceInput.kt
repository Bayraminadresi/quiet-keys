package io.github.bayraminadresi.harf_keyboard

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.annotation.RequiresApi

/**
 * Voice typing with Android's on-device speech recognizer (Android 12+).
 * Audio is processed on the phone; Harf itself has no internet permission.
 *
 * Dictation keeps listening until [stop] or [cancel]: each time the recognizer ends an
 * utterance it is started again, and the finished parts are joined.
 */
class VoiceInput(private val context: Context, private val events: Events) {
    interface Events {
        fun onLevel(level: Float)
        fun onText(finalText: String, partial: String)
        fun onDone(text: String)
        fun onError(code: String)
    }

    private var recognizer: SpeechRecognizer? = null
    private var language = "tr-TR"
    private var running = false
    private var stopping = false
    private val finished = StringBuilder()
    private var partial = ""

    val active get() = running

    fun start(languageTag: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return events.onError("android")
        if (!hasPermission(context)) return events.onError("permission")
        if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) return events.onError("unavailable")
        cancel()
        language = languageTag
        finished.clear()
        partial = ""
        running = true
        stopping = false
        listen()
    }

    /** Stops listening; the text so far is delivered with onDone once the recognizer finishes. */
    fun stop() {
        if (!running) return
        stopping = true
        if (partial.isEmpty()) {
            // Nothing pending: finish at once instead of waiting for the recognizer.
            finish()
        } else {
            recognizer?.stopListening()
        }
    }

    fun cancel() {
        running = false
        stopping = false
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun listen() {
        val r = recognizer ?: SpeechRecognizer.createOnDeviceSpeechRecognizer(context).also {
            it.setRecognitionListener(listener)
            recognizer = it
        }
        r.startListening(intent(language))
    }

    private fun finish() {
        val text = joined()
        cancel()
        events.onDone(text)
    }

    private fun joined(): String = listOf(finished.toString(), partial).filter { it.isNotBlank() }.joinToString(" ").trim()

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {
            // rmsdB is roughly -2 (silence) … 10 (loud).
            events.onLevel(((rmsdB + 2f) / 12f).coerceIn(0f, 1f))
        }

        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}

        override fun onPartialResults(partialResults: Bundle?) {
            partial = best(partialResults) ?: partial
            events.onText(finished.toString(), partial)
        }

        override fun onResults(results: Bundle?) {
            val text = best(results) ?: partial
            partial = ""
            if (text.isNotBlank()) {
                if (finished.isNotEmpty()) finished.append(' ')
                finished.append(text.trim())
            }
            events.onText(finished.toString(), "")
            if (!running) return
            if (stopping) finish() else listen()
        }

        override fun onError(error: Int) {
            if (!running) return
            when (error) {
                // Silence or nothing understood: keep listening, or finish if asked to.
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                    if (stopping) finish() else listen()
                SpeechRecognizer.ERROR_CLIENT -> if (stopping) finish()
                else -> {
                    val code = when (error) {
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "language"
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "languagePack"
                        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
                        SpeechRecognizer.ERROR_AUDIO -> "audio"
                        else -> "error$error"
                    }
                    val text = joined()
                    cancel()
                    if (text.isNotEmpty()) events.onDone(text)
                    events.onError(code)
                }
            }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    private fun best(b: Bundle?): String? =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

    companion object {
        fun hasPermission(context: Context) =
            context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

        fun intent(language: String): Intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                // Punctuation and capitals, where the on-device model supports it.
                putExtra(RecognizerIntent.EXTRA_ENABLE_FORMATTING, RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY)
            }
        }

        /**
         * What the settings screen shows: whether voice typing can work, and whether the
         * on-device language pack is installed. Calls back on the main thread.
         */
        fun status(context: Context, language: String, done: (Map<String, Any?>) -> Unit) {
            val base = mutableMapOf<String, Any?>(
                "android" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S),
                "permission" to hasPermission(context),
                "onDevice" to false,
                "pack" to "unknown",
            )
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return done(base)
            base["onDevice"] = SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
            if (base["onDevice"] != true || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return done(base)
            checkPack(context, language, base, done)
        }

        @RequiresApi(Build.VERSION_CODES.TIRAMISU)
        private fun checkPack(context: Context, language: String, base: MutableMap<String, Any?>, done: (Map<String, Any?>) -> Unit) {
            val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
            var answered = false
            fun answer(pack: String) {
                if (answered) return
                answered = true
                base["pack"] = pack
                r.destroy()
                done(base)
            }
            val lang = language.substringBefore('-')
            fun List<String>.has() = any { it.equals(language, true) || it.substringBefore('-').equals(lang, true) }
            try {
                r.checkRecognitionSupport(intent(language), context.mainExecutor, object : RecognitionSupportCallback {
                    override fun onSupportResult(s: RecognitionSupport) {
                        answer(
                            when {
                                s.installedOnDeviceLanguages.has() -> "installed"
                                s.pendingOnDeviceLanguages.has() -> "downloading"
                                s.supportedOnDeviceLanguages.has() -> "available"
                                else -> "unsupported"
                            }
                        )
                    }

                    override fun onError(error: Int) = answer("unknown")
                })
            } catch (e: Exception) {
                answer("unknown")
            }
        }

        /** Asks the system to download the on-device language pack (Android 13+). */
        fun downloadPack(context: Context, language: String): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false
            val r = SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
            return try {
                r.triggerModelDownload(intent(language))
                true
            } catch (e: Exception) {
                false
            } finally {
                // Give the request time to reach the recognition service before unbinding.
                android.os.Handler(context.mainLooper).postDelayed({ r.destroy() }, 5000)
            }
        }
    }
}
