package io.github.bayraminadresi.harf_keyboard

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.annotation.RequiresApi
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.io.InputStream
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * Voice typing with Android's on-device speech recognizer (Android 12+).
 * Audio is processed on the phone; the app itself has no internet permission.
 *
 * On Android 13+ the keyboard records the microphone itself and streams it into one
 * continuous recognition session ("segmented session" fed by EXTRA_AUDIO_SOURCE):
 * no gaps between sentences where words get lost, no start beep on every pause, and the
 * loudness for the animation comes straight from the audio. Where the recognizer does not
 * accept that, it falls back to letting the recognizer use the microphone, restarting it
 * after each sentence.
 */
class VoiceInput(private val context: Context, private val events: Events) {
    interface Events {
        fun onLevel(level: Float)
        fun onText(finalText: String, partial: String)
        fun onDone(text: String)
        fun onError(code: String)
    }

    private val main = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var language = "tr-TR"
    private var running = false
    private var stopping = false
    private val finished = StringBuilder()
    private var partial = ""

    // Streaming mode.
    private var streaming = false
    private var gotResult = false
    private var recorder: Thread? = null
    @Volatile private var recording = false
    private var pipeWrite: ParcelFileDescriptor.AutoCloseOutputStream? = null
    private var pipeRead: ParcelFileDescriptor? = null
    private var testFile: File? = null

    val active get() = running

    fun start(languageTag: String) = begin(languageTag, null)

    /** Diagnostics: recognizes a raw 16 kHz mono PCM file instead of the microphone. */
    fun startFromFile(languageTag: String, pcm: File) = begin(languageTag, pcm)

    private fun begin(languageTag: String, file: File?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return events.onError("android")
        if (file == null && !hasPermission(context)) return events.onError("permission")
        if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) return events.onError("unavailable")
        cancel()
        language = languageTag
        testFile = file
        finished.clear()
        partial = ""
        running = true
        stopping = false
        gotResult = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !streamingRefused) {
            startStreaming()
        } else {
            listen()
        }
    }

    /** Stops listening; the text so far is delivered with onDone once the recognizer finishes. */
    fun stop() {
        if (!running) return
        stopping = true
        if (streaming) {
            // Closing the audio ends the session; the last words arrive, then onEndOfSegmentedSession.
            stopRecording()
            main.postDelayed({ if (running && stopping) finish() }, 2500)
            return
        }
        if (partial.isEmpty()) finish() else recognizer?.stopListening()
    }

    fun cancel() {
        running = false
        stopping = false
        stopRecording()
        streaming = false
        main.removeCallbacksAndMessages(null)
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
        runCatching { pipeRead?.close() }
        pipeRead = null
    }

    private fun recognizer(): SpeechRecognizer =
        recognizer ?: SpeechRecognizer.createOnDeviceSpeechRecognizer(context).also {
            it.setRecognitionListener(listener)
            recognizer = it
        }

    // ------------------------------------------------------------ streaming (Android 13+)

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun startStreaming() {
        val pipe = try {
            ParcelFileDescriptor.createPipe()
        } catch (e: IOException) {
            streamingRefused = true
            return listen()
        }
        streaming = true
        pipeWrite = ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])
        val intent = intent(language).apply {
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
            putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
        }
        // Our copy of the read end stays open until the session is over: the recognizer may
        // receive the intent only once it is bound, after this call returns.
        pipeRead = pipe[0]
        recognizer().startListening(intent)
        startRecording()
    }

    @SuppressLint("MissingPermission")
    private fun startRecording() {
        val out = pipeWrite ?: return
        val file = testFile
        recording = true
        recorder = Thread {
            val frame = ShortArray(RATE / 50) // 20 ms
            val bytes = ByteArray(frame.size * 2)
            var record: AudioRecord? = null
            var input: InputStream? = null
            try {
                if (file != null) {
                    input = FileInputStream(file)
                } else {
                    val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
                    record = AudioRecord(
                        MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE,
                        AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(min, bytes.size * 8)
                    )
                    record.startRecording()
                }
                var sent = 0
                while (recording) {
                    val n: Int
                    if (input != null) {
                        val got = input.read(bytes)
                        if (got <= 0) break
                        n = got / 2
                        for (i in 0 until n) frame[i] = ((bytes[2 * i + 1].toInt() shl 8) or (bytes[2 * i].toInt() and 0xff)).toShort()
                        Thread.sleep(20) // real time, as from a microphone
                    } else {
                        n = record!!.read(frame, 0, frame.size)
                        if (n <= 0) continue
                        for (i in 0 until n) {
                            bytes[2 * i] = (frame[i].toInt() and 0xff).toByte()
                            bytes[2 * i + 1] = (frame[i].toInt() shr 8).toByte()
                        }
                    }
                    out.write(bytes, 0, n * 2)
                    // Loudness for the animation, about 25 times a second.
                    if (++sent % 2 == 0) {
                        val level = level(frame, n)
                        main.post { if (running) events.onLevel(level) }
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "recording ended: ${e.message}")
            } finally {
                runCatching { record?.stop() }
                runCatching { record?.release() }
                runCatching { input?.close() }
                runCatching { out.close() }
                if (file != null) main.post { if (running) stop() }
            }
        }.apply { name = "voice-recorder"; start() }
    }

    /** Ends the audio; the recorder thread closes the stream, which ends the recognition session. */
    private fun stopRecording() {
        recording = false
        if (recorder == null) runCatching { pipeWrite?.close() }
        recorder = null
        pipeWrite = null
    }

    /** 0..1 from the frame's loudness: about -50 dBFS (quiet room) to -10 dBFS (loud voice). */
    private fun level(frame: ShortArray, n: Int): Float {
        if (n <= 0) return 0f
        var sum = 0.0
        for (i in 0 until n) sum += frame[i].toDouble() * frame[i]
        val rms = sqrt(sum / n) / 32768.0
        val db = 20 * log10(rms.coerceAtLeast(1e-6))
        return ((db + 50) / 40).toFloat().coerceIn(0f, 1f)
    }

    // ------------------------------------------------------------ microphone mode (fallback)

    @RequiresApi(Build.VERSION_CODES.S)
    private fun listen() {
        streaming = false
        // The recognizer plays a short tone each time it starts listening; keep it quiet.
        Silencer.hush(context)
        recognizer().startListening(intent(language))
    }

    private fun finish() {
        val text = joined()
        cancel()
        events.onDone(text)
    }

    private fun joined(): String = listOf(finished.toString(), partial).filter { it.isNotBlank() }.joinToString(" ").trim()

    private fun addFinal(text: String?) {
        partial = ""
        if (!text.isNullOrBlank()) {
            if (finished.isNotEmpty()) finished.append(' ')
            finished.append(text.trim())
        }
        events.onText(finished.toString(), "")
    }

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {
            // Only in microphone mode; streaming measures the audio itself.
            if (!streaming) events.onLevel(((rmsdB + 2f) / 12f).coerceIn(0f, 1f))
        }

        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}

        override fun onPartialResults(partialResults: Bundle?) {
            partial = best(partialResults)?.trim() ?: partial
            events.onText(finished.toString(), partial)
        }

        override fun onSegmentResults(segmentResults: Bundle) {
            gotResult = true
            addFinal(best(segmentResults))
        }

        override fun onEndOfSegmentedSession() {
            if (!running) return
            if (partial.isNotBlank()) addFinal(partial)
            if (stopping || testFile != null) finish() else restartStreaming()
        }

        override fun onResults(results: Bundle?) {
            addFinal(best(results) ?: partial)
            if (!running) return
            if (streaming) {
                if (stopping) finish() else restartStreaming()
            } else {
                if (stopping) finish() else listen()
            }
        }

        override fun onError(error: Int) {
            if (!running) return
            Log.i(TAG, "recognizer error $error (streaming=$streaming)")
            if (streaming && !gotResult && partial.isEmpty() &&
                error in listOf(SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_SERVER, SpeechRecognizer.ERROR_CANNOT_LISTEN_TO_DOWNLOAD_EVENTS, ERROR_NOT_SUPPORTED)
            ) {
                // This recognizer does not take our audio: use its own microphone from now on.
                streamingRefused = true
                stopRecording()
                recognizer?.destroy()
                recognizer = null
                if (stopping) finish() else listen()
                return
            }
            when (error) {
                // Silence or nothing understood: keep listening, or finish if asked to.
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                    if (stopping) finish() else if (streaming) restartStreaming() else listen()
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

    /** The session ended on its own (it should not, while audio flows): start a new one. */
    private fun restartStreaming() {
        stopRecording()
        recognizer?.cancel()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) startStreaming() else listen()
    }

    private fun best(b: Bundle?): String? =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

    companion object {
        private const val TAG = "QuietKeysVoice"
        private const val RATE = 16000
        private const val ERROR_NOT_SUPPORTED = 14 // SpeechRecognizer.ERROR_CANNOT_CHECK_SUPPORT

        /** Set once the recognizer turns down our audio stream; this process then uses microphone mode. */
        @Volatile private var streamingRefused = false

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
                // Ask the recognizer to hide offensive words too; Blocklist.clean removes what it masks.
                putExtra(RecognizerIntent.EXTRA_MASK_OFFENSIVE_WORDS, Blocklist.enabled)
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

/**
 * Mutes the short tone some recognizers play when they start listening, for under a second.
 * Only streams that were not already muted are touched, and they are unmuted right after.
 */
object Silencer {
    private val streams = intArrayOf(AudioManager.STREAM_SYSTEM, AudioManager.STREAM_NOTIFICATION, AudioManager.STREAM_MUSIC)
    private var muted = emptyList<Int>()
    private val handler = Handler(Looper.getMainLooper())

    fun hush(context: Context) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        handler.removeCallbacksAndMessages(null)
        val now = streams.filter { s -> !am.isStreamMute(s) && runCatching { am.adjustStreamVolume(s, AudioManager.ADJUST_MUTE, 0) }.isSuccess }
        muted = (muted + now).distinct()
        handler.postDelayed({
            for (s in muted) runCatching { am.adjustStreamVolume(s, AudioManager.ADJUST_UNMUTE, 0) }
            muted = emptyList()
        }, 900)
    }
}
