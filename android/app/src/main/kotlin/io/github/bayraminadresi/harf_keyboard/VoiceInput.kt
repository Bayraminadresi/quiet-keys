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
import java.util.concurrent.atomic.AtomicBoolean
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
    /** Tells the current recorder thread to stop; each thread has its own, so an old one cannot keep running. */
    private var recorderAlive: AtomicBoolean? = null
    /** The last recorder thread; the next one waits for it to let go of the microphone. */
    private var lastRecorder: Thread? = null
    /** Bumped for every new recognizer and on cancel: callbacks from an older one are ignored. */
    private var gen = 0
    /** When the recognizer was restarted lately, to stop a restart loop that hears nothing. */
    private val restarts = ArrayDeque<Long>()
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
        restarts.clear()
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
        if (partial.isEmpty()) return finish()
        recognizer?.stopListening()
        // Should the last result never come, still end with the text so far.
        main.postDelayed({ if (running && stopping) finish() }, 2500)
    }

    fun cancel() {
        running = false
        stopping = false
        gen++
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
            it.setRecognitionListener(listener(gen))
            recognizer = it
        }

    /** Drops the recognizer; the next recognizer() call makes a new one, whose callbacks count. */
    private fun dropRecognizer() {
        gen++
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
    }

    /** Ends with the text so far and an error for the panel. */
    private fun fail(code: String) {
        val text = joined()
        cancel()
        if (text.isNotEmpty()) events.onDone(text)
        events.onError(code)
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
        runCatching { pipeRead?.close() }
        pipeRead = pipe[0]
        recognizer().startListening(intent)
        startRecording()
    }

    @SuppressLint("MissingPermission")
    private fun startRecording() {
        val out = pipeWrite ?: return
        val file = testFile
        val alive = AtomicBoolean(true)
        recorderAlive = alive
        val previous = lastRecorder
        recorder = Thread {
            // The previous session's thread must let go of the microphone first; two recordings
            // at once can leave the new one silent.
            runCatching { previous?.join(600) }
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
                    if (record.state != AudioRecord.STATE_INITIALIZED) throw MicError("microphone not available")
                    record.startRecording()
                    if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) throw MicError("microphone busy")
                }
                var sent = 0
                while (alive.get()) {
                    val n: Int
                    if (input != null) {
                        val got = input.read(bytes)
                        if (got <= 0) break
                        n = got / 2
                        for (i in 0 until n) frame[i] = ((bytes[2 * i + 1].toInt() shl 8) or (bytes[2 * i].toInt() and 0xff)).toShort()
                        Thread.sleep(20) // real time, as from a microphone
                    } else {
                        n = record!!.read(frame, 0, frame.size)
                        // A negative count is an error (microphone taken away): stop, do not spin.
                        if (n < 0) throw MicError("read error $n")
                        if (n == 0) continue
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
                // The microphone failed (not the pipe closing at the end): say so instead of hanging.
                if (e is MicError && alive.get()) main.post { if (running && alive.get()) fail("audio") }
            } finally {
                runCatching { record?.stop() }
                runCatching { record?.release() }
                runCatching { input?.close() }
                runCatching { out.close() }
                if (file != null) main.post { if (running) stop() }
            }
        }.apply { name = "voice-recorder"; start() }
        lastRecorder = recorder
    }

    /** Ends the audio; the recorder thread closes the stream, which ends the recognition session. */
    private fun stopRecording() {
        recorderAlive?.set(false)
        recorderAlive = null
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

    private fun listener(g: Int) = object : RecognitionListener {
        /** False for a recognizer that was replaced or cancelled: its late callbacks do nothing. */
        private fun live() = g == gen && running

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {
            // Only in microphone mode; streaming measures the audio itself.
            if (live() && !streaming) events.onLevel(((rmsdB + 2f) / 12f).coerceIn(0f, 1f))
        }

        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}

        override fun onPartialResults(partialResults: Bundle?) {
            if (!live()) return
            partial = best(partialResults)?.trim() ?: partial
            if (partial.isNotEmpty()) restarts.clear()
            events.onText(finished.toString(), partial)
        }

        override fun onSegmentResults(segmentResults: Bundle) {
            if (!live()) return
            gotResult = true
            restarts.clear()
            addFinal(best(segmentResults))
        }

        override fun onEndOfSegmentedSession() {
            if (!live()) return
            if (partial.isNotBlank()) addFinal(partial)
            if (stopping || testFile != null) finish() else restart()
        }

        override fun onResults(results: Bundle?) {
            if (!live()) return
            addFinal(best(results) ?: partial)
            if (stopping) finish() else restart()
        }

        override fun onError(error: Int) {
            if (!live()) return
            Log.i(TAG, "recognizer error $error (streaming=$streaming)")
            if (streaming && !gotResult && partial.isEmpty() &&
                error in listOf(SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_SERVER, SpeechRecognizer.ERROR_CANNOT_LISTEN_TO_DOWNLOAD_EVENTS, ERROR_NOT_SUPPORTED)
            ) {
                // This recognizer does not take our audio: use its own microphone from now on.
                streamingRefused = true
                stopRecording()
                dropRecognizer()
                if (stopping) finish() else listen()
                return
            }
            when (error) {
                // Silence or nothing understood: keep listening, or finish if asked to.
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                    if (stopping) finish() else restart()
                // The recognizer tripped over itself (a start right after a stop, a lost connection
                // to the recognition service): start over with a new one instead of going quiet.
                SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_RECOGNIZER_BUSY, ERROR_SERVER_DISCONNECTED ->
                    if (stopping) finish() else restart(fresh = true)
                else -> {
                    val code = when (error) {
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "language"
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "languagePack"
                        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
                        SpeechRecognizer.ERROR_AUDIO -> "audio"
                        else -> "error$error"
                    }
                    fail(code)
                }
            }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    /**
     * The session ended (a pause, silence, a hiccup) while the person still wants to talk: listen
     * again. A recognizer that keeps failing without hearing anything would loop forever, so after
     * a few quick restarts it ends with an error instead. A streaming session, and with [fresh] a
     * busy or confused recognizer, gets a new recognizer a moment later so the old one can let go.
     */
    private fun restart(fresh: Boolean = false) {
        val now = android.os.SystemClock.elapsedRealtime()
        restarts.addLast(now)
        while (restarts.isNotEmpty() && now - restarts.first() > 4000) restarts.removeFirst()
        if (restarts.size > 5) return fail("busy")
        // Words heard but not yet final would be lost to the new session: keep them.
        if (partial.isNotBlank()) addFinal(partial)
        val stream = streaming
        if (stream) stopRecording()
        if (stream || fresh) dropRecognizer()
        val g = gen
        main.postDelayed({
            if (!running || g != gen) return@postDelayed
            if (stopping) return@postDelayed finish()
            if (stream && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) startStreaming() else listen()
        }, if (stream || fresh) 150L else 0L)
    }

    private fun best(b: Bundle?): String? =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

    companion object {
        private const val TAG = "QuietKeysVoice"
        private const val RATE = 16000
        private const val ERROR_NOT_SUPPORTED = 14 // SpeechRecognizer.ERROR_CANNOT_CHECK_SUPPORT
        private const val ERROR_SERVER_DISCONNECTED = 11 // SpeechRecognizer.ERROR_SERVER_DISCONNECTED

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

/** The microphone could not be opened or stopped giving audio. */
private class MicError(message: String) : IOException(message)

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
