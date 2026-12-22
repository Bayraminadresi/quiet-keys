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
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.annotation.RequiresApi
import java.io.File
import java.io.IOException
import java.io.OutputStream
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * Voice typing with Android's on-device speech recognizer (Android 12+).
 * Audio is processed on the phone; the app itself has no internet permission.
 *
 * On Android 13+ the keyboard records the microphone itself and streams it into one
 * continuous recognition session ("segmented session" fed by EXTRA_AUDIO_SOURCE):
 * no gaps between sentences where words get lost, no start beep on every pause, and the
 * loudness for the animation comes straight from the audio. The recording ([VoiceTake]) runs on
 * its own: when the recognizer stops, hangs or loses its connection, a new one carries on where
 * the old one was, without missing a word. Where the recognizer does not accept our audio, it
 * falls back to letting the recognizer use the microphone, restarting it after each sentence.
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
    /** The recording of this press of voice typing. */
    private var take: VoiceTake? = null
    private var recorder: Recorder? = null
    private var feeder: Feeder? = null
    /** How far into the recording the recognizer is done; a new recognizer starts here. */
    private var heardTo = 0L
    /** Recognizers in a row that broke (an error or no answer) without hearing anything. */
    private var failures = 0
    /** When the recognizer first said it is busy (0: it is not). */
    private var busySince = 0L
    /** The whole recording was already tried a second time because nothing was understood. */
    private var triedAgain = false
    /** When the recognizer last showed it is alive, and how much speech there was by then. */
    private var lastSign = 0L
    private var speechAtSign = 0
    /** How often a silent recognizer was replaced since something was last understood. */
    private var nudges = 0
    /** The current recognizer said it is listening. */
    private var ready = false
    /** Bumped for every new recognizer and on cancel: callbacks from an older one are ignored. */
    private var gen = 0
    /** When the recognizer was restarted lately, to stop a restart loop that hears nothing. */
    private val restarts = ArrayDeque<Long>()
    private var pipeRead: ParcelFileDescriptor? = null
    private var testFile: File? = null
    private val music = MusicPause(context)
    /** Music was playing when the microphone opened; it takes a moment to fade out. */
    @Volatile private var musicFading = false

    val active get() = running

    fun start(languageTag: String) = begin(languageTag, null)

    /** Diagnostics: recognizes a raw 16 kHz mono PCM file instead of the microphone. */
    fun startFromFile(languageTag: String, pcm: File) = begin(languageTag, pcm)

    private fun begin(languageTag: String, file: File?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return events.onError("android")
        if (file == null && !hasPermission(context)) return events.onError("permission")
        if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) return events.onError("unavailable")
        cancel()
        if (file == null && !openMicrophone()) return events.onError("micMuted")
        language = languageTag
        testFile = file
        finished.clear()
        partial = ""
        running = true
        stopping = false
        failures = 0
        busySince = 0
        triedAgain = false
        nudges = 0
        heardTo = 0
        restarts.clear()
        musicFading = music.pause()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val t = VoiceTake()
            take = t
            recorder = Recorder(t, file, recorder).apply { start() }
            startStreaming()
            watch()
        } else {
            listen()
        }
    }

    /**
     * The microphone can be left muted for the whole phone by another app (a call muted and never
     * unmuted): every app then records pure silence. Pressing the mic key asks for it, so it is
     * turned on again, but never during a call, where the mute is meant. False if it stays muted.
     */
    private fun openMicrophone(): Boolean {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (!audio.isMicrophoneMute) return true
        if (audio.mode == AudioManager.MODE_NORMAL) runCatching { audio.isMicrophoneMute = false }
        Log.i(TAG, "microphone was muted for the whole phone, still muted=${audio.isMicrophoneMute}")
        return !audio.isMicrophoneMute
    }

    /** Recording for a while already, and not even the hiss of a room came. */
    private fun silent(): Boolean {
        val t = take ?: return false
        return testFile == null && t.end > RATE / 2 && !t.meter.alive
    }

    /** Stops listening; the text so far is delivered with onDone once the recognizer finishes. */
    fun stop() {
        if (!running) return
        stopping = true
        // Nothing to wait for: say so instead of closing without a word.
        if (streaming && silent()) return fail("silent")
        if (streaming) {
            // The end of the audio ends the session; the last words arrive, then
            // onEndOfSegmentedSession. A recognizer that has only just woken up gets more time.
            recorder?.alive = false
            endSoon()
            return
        }
        if (partial.isEmpty()) return finish()
        recognizer?.stopListening()
        // Should the last result never come, still end with the text so far.
        main.postDelayed({ if (running && stopping) finish() }, 2500)
    }

    /** Should the last result never come, still end with the text so far. */
    private fun endSoon() {
        val g = gen
        val wait = if (joined().isNotEmpty()) 2500L else 5000L
        main.postDelayed({ if (running && stopping && g == gen) finishOrRetry() }, wait)
    }

    fun cancel() {
        running = false
        stopping = false
        gen++
        recorder?.alive = false
        feeder?.alive = false
        feeder = null
        take = null
        streaming = false
        main.removeCallbacksAndMessages(null)
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
        runCatching { pipeRead?.close() }
        pipeRead = null
        music.resume()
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
        val take = take ?: return listen()
        val pipe = try {
            ParcelFileDescriptor.createPipe()
        } catch (e: IOException) {
            return fail("audio")
        }
        streaming = true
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
        sign()
        ready = false
        recognizer().startListening(intent)
        feeder = Feeder(take, heardTo, ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])).apply { start() }
        if (stopping) endSoon()
    }

    /** The recognizer is at work (or was just started). */
    private fun sign() {
        lastSign = SystemClock.elapsedRealtime()
        speechAtSign = take?.meter?.speechFrames ?: 0
    }

    /**
     * A recognizer that does not get ready, or says nothing although somebody is talking, has
     * lost its way (its service died without a word). What people do then is close voice typing
     * and open it again; this does it for them, and the new recognizer gets what was said so far.
     */
    private fun watch() {
        main.postDelayed({
            if (!running || !streaming) return@postDelayed
            val spoken = (take?.meter?.speechFrames ?: 0) - speechAtSign
            val quiet = SystemClock.elapsedRealtime() - lastSign
            // Ever more patiently until it understands something: the sound may not be speech.
            val patience = (if (ready) 2500L else 1500L) shl minOf(nudges, 4)
            if (quiet > patience && (!ready || spoken > 40 || quiet > patience * 3)) {
                Log.i(TAG, "recognizer silent for $quiet ms (ready=$ready), starting over")
                nudges++
                hang = false
                restart(fresh = true)
            }
            watch()
        }, 250)
    }

    /** The recognizer broke: a new one gets the audio the old one did not get through. */
    private fun broken() {
        failures++
        if (failures > 3) {
            return if (stopping) finish() else fail("busy")
        }
        restart(fresh = true)
    }

    /**
     * The recognizer still has another session (the one before, or another app's). It lets go in
     * a moment: wait, up to ten seconds. The recording goes on, so nothing said is lost.
     */
    private fun busy() {
        val now = SystemClock.elapsedRealtime()
        if (busySince == 0L) busySince = now
        if (now - busySince > 10_000) return if (stopping) finish() else fail("busy")
        feeder?.alive = false
        feeder = null
        dropRecognizer()
        val g = gen
        main.postDelayed({
            if (running && g == gen && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) startStreaming()
        }, 400)
    }

    /** Records the microphone into the take until told to stop. */
    private inner class Recorder(val take: VoiceTake, val file: File?, private var previous: Recorder?) : Thread("voice-recorder") {
        @Volatile var alive = true

        override fun run() {
            // The previous session's thread must let go of the microphone first; two recordings
            // at once can leave the new one silent.
            runCatching { previous?.join(600) }
            previous = null
            try {
                if (file != null) return play(file)
                try {
                    // In a noisy place it comes back early: then the way calls are recorded, where
                    // the phone picks the near voice out with its other microphones.
                    if (record(MediaRecorder.AudioSource.VOICE_RECOGNITION, true)) record(MediaRecorder.AudioSource.VOICE_COMMUNICATION)
                } catch (e: MicError) {
                    // Taken by another app for a moment, or kept silent: again, also another way.
                    Log.w(TAG, "microphone: ${e.message}")
                    for (source in listOf(MediaRecorder.AudioSource.VOICE_RECOGNITION, MediaRecorder.AudioSource.MIC)) {
                        if (!alive) return
                        sleep(300)
                        try {
                            record(source)
                            return
                        } catch (e: MicError) {
                            Log.w(TAG, "microphone: ${e.message}")
                        }
                    }
                    throw e
                }
            } catch (e: Exception) {
                Log.w(TAG, "recording ended: ${e.message}")
                // The microphone failed: say so instead of hanging.
                main.post { if (running && alive && recorder === this) fail(if (silent()) "silent" else "audio") }
            } finally {
                take.finish()
                if (file != null) main.post { if (running && recorder === this) this@VoiceInput.stop() }
            }
        }

        /** Records until told to stop; with [leaveNoise] only as long as the place is not noisy (true then). */
        @SuppressLint("MissingPermission")
        private fun record(source: Int, leaveNoise: Boolean = false): Boolean {
            val frame = ShortArray(FRAME)
            var record: AudioRecord? = null
            try {
                val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
                // Room for half a second, so nothing is lost when the phone is busy.
                record = AudioRecord(source, RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(min, RATE))
                if (record.state != AudioRecord.STATE_INITIALIZED) throw MicError("microphone not available")
                record.startRecording()
                if (record.recordingState != AudioRecord.RECORDSTATE_RECORDING) throw MicError("microphone busy")
                var count = 0
                var dead = 0
                while (alive) {
                    val n = record.read(frame, 0, frame.size)
                    // A negative count is an error (microphone taken away): stop, do not spin.
                    if (n < 0) throw MicError("read error $n")
                    if (n == 0) continue
                    heard(frame, n, ++count)
                    // Exact silence for a second and a half: another app or the system keeps the sound from us.
                    dead = if (VoiceMeter.dbOf(frame, n) <= VoiceMeter.SILENT) dead + 1 else 0
                    if (dead > 75) throw MicError("only silence")
                    // Decided in the first half second; changing it later would cut into words.
                    // Music that is just fading out is not a noisy place, so it gets longer.
                    if (leaveNoise && count == (if (musicFading) 50 else 25) && take.meter.noisy) {
                        Log.i(TAG, "noisy place (${take.meter.floor.toInt()} dBFS)")
                        return true
                    }
                }
                return false
            } finally {
                runCatching { record?.stop() }
                runCatching { record?.release() }
            }
        }

        /** Diagnostics: a file in place of the microphone, in real time. */
        private fun play(file: File) {
            val bytes = file.readBytes()
            val frame = ShortArray(FRAME)
            for (k in 0 until bytes.size / 2 / FRAME) {
                if (!alive) return
                for (i in 0 until FRAME) {
                    val at = 2 * (k * FRAME + i)
                    frame[i] = ((bytes[at + 1].toInt() shl 8) or (bytes[at].toInt() and 0xff)).toShort()
                }
                heard(frame, FRAME, k)
                sleep(20)
            }
        }

        private fun heard(frame: ShortArray, n: Int, count: Int) {
            take.append(frame, n)
            // Loudness for the animation, about 25 times a second.
            if (count % 2 == 0) {
                val level = level(frame, n)
                main.post { if (running) events.onLevel(level) }
            }
        }
    }

    /** Gives one recognizer the recording from [start] on, made clearer on the way. */
    private inner class Feeder(val take: VoiceTake, start: Long, val out: OutputStream) : Thread("voice-feeder") {
        @Volatile var alive = true
        @Volatile var pos = start

        override fun run() {
            val frame = ShortArray(FRAME)
            val clear = if (plain) null else VoiceClear(take.meter)
            try {
                while (alive) {
                    val at = take.clamp(pos)
                    val n = take.read(at, frame)
                    if (n < 0) break
                    if (n == 0) continue
                    clear?.process(frame, n)
                    send(frame, n)
                    pos = at + n
                }
            } catch (e: Exception) {
                // The recognizer closed its end; the next one gets the audio from its own feeder.
            } finally {
                runCatching { out.close() }
            }
        }

        private fun send(pcm: ShortArray, n: Int) {
            val bytes = ByteArray(n * 2)
            for (i in 0 until n) {
                bytes[2 * i] = (pcm[i].toInt() and 0xff).toByte()
                bytes[2 * i + 1] = (pcm[i].toInt() shr 8).toByte()
            }
            out.write(bytes)
        }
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

    /** The end; when somebody spoke and nothing was understood, the whole recording goes through once more. */
    private fun finishOrRetry() {
        val t = take
        if (!streaming || triedAgain || t == null || joined().isNotEmpty() || t.meter.speechFrames < 20) return finish()
        Log.i(TAG, "nothing understood, once more")
        triedAgain = true
        heardTo = 0
        restart(fresh = true)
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
        private fun live() = g == gen && running && !hang

        override fun onReadyForSpeech(params: Bundle?) {
            if (g != gen || !running) return
            Log.i(TAG, "ready after ${SystemClock.elapsedRealtime() - lastSign} ms")
            ready = true
            busySince = 0
            sign()
        }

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
            if (partial.isNotEmpty()) understood()
            events.onText(finished.toString(), partial)
        }

        override fun onSegmentResults(segmentResults: Bundle) {
            if (!live()) return
            understood()
            addFinal(best(segmentResults) ?: partial)
        }

        override fun onEndOfSegmentedSession() {
            if (!live()) return
            if (partial.isNotBlank()) addFinal(partial)
            // Only the audio's end should end it. Otherwise it gave up on a pause: go on.
            if (stopping && feeder?.isAlive != true) finishOrRetry() else restart()
        }

        override fun onResults(results: Bundle?) {
            if (!live()) return
            addFinal(best(results) ?: partial)
            if (stopping) finishOrRetry() else restart()
        }

        override fun onError(error: Int) {
            if (!live()) return
            Log.i(TAG, "recognizer error $error (streaming=$streaming)")
            if (error != SpeechRecognizer.ERROR_RECOGNIZER_BUSY) busySince = 0
            when (error) {
                // Silence or nothing understood: keep listening, or finish if asked to.
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT ->
                    if (stopping && feeder?.isAlive != true) finishOrRetry() else restart()
                // The recognizer tripped over itself (a start right after a stop, a lost connection
                // to the recognition service): start over with a new one instead of going quiet.
                SpeechRecognizer.ERROR_RECOGNIZER_BUSY ->
                    if (streaming) busy() else if (stopping) finish() else restart(fresh = true)
                SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_SERVER,
                SpeechRecognizer.ERROR_TOO_MANY_REQUESTS, ERROR_SERVER_DISCONNECTED ->
                    if (!streaming) {
                        if (stopping) finish() else restart(fresh = true)
                    } else if (failures >= 2 && !stopping && joined().isEmpty() && testFile == null &&
                        error in listOf(SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_SERVER)
                    ) {
                        // This recognizer does not take our audio: let it use the microphone itself.
                        recorder?.alive = false
                        dropRecognizer()
                        listen()
                    } else {
                        broken()
                    }
                ERROR_NOT_SUPPORTED ->
                    if (streaming && !stopping) {
                        recorder?.alive = false
                        dropRecognizer()
                        listen()
                    } else fail("error$error")
                else -> {
                    val code = when (error) {
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "language"
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "languagePack"
                        SpeechRecognizer.ERROR_AUDIO -> "audio"
                        else -> "error$error"
                    }
                    fail(code)
                }
            }
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    /** The recognizer made out words: it works, and everything up to here is done. */
    private fun understood() {
        sign()
        restarts.clear()
        failures = 0
        busySince = 0
        nudges = 0
        heardTo = feeder?.pos ?: heardTo
    }

    /**
     * The session ended (a pause, silence, a hiccup) while the person still wants to talk: listen
     * again. A recognizer that keeps failing without hearing anything would loop forever, so after
     * a few quick restarts it ends with an error instead. A streaming session, and with [fresh] a
     * busy or confused recognizer, gets a new recognizer a moment later so the old one can let go;
     * the recording goes on meanwhile, and with [fresh] what was not understood is tried again.
     */
    private fun restart(fresh: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        restarts.addLast(now)
        while (restarts.isNotEmpty() && now - restarts.first() > 4000) restarts.removeFirst()
        if (restarts.size > 5) return fail("busy")
        // Words heard but not yet final would be lost to the new session: keep them.
        if (partial.isNotBlank()) addFinal(partial)
        val stream = streaming
        if (stream) {
            // It listened to everything and heard nothing: only the last half second may hold
            // the start of a word.
            if (!fresh) heardTo = maxOf(heardTo, (feeder?.pos ?: 0) - RATE / 2)
            feeder?.alive = false
            feeder = null
        }
        if (stream || fresh) dropRecognizer()
        val g = gen
        main.postDelayed({
            if (!running || g != gen) return@postDelayed
            if (stream && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                startStreaming()
            } else if (stopping) {
                finish()
            } else {
                listen()
            }
        }, if (stream || fresh) 150L else 0L)
    }

    private fun best(b: Bundle?): String? =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.takeIf { it.isNotBlank() }

    companion object {
        private const val TAG = "QuietKeysVoice"
        private const val RATE = 16000
        private const val ERROR_NOT_SUPPORTED = 14 // SpeechRecognizer.ERROR_CANNOT_CHECK_SUPPORT
        private const val ERROR_SERVER_DISCONNECTED = 11 // SpeechRecognizer.ERROR_SERVER_DISCONNECTED

        /** 20 ms of audio. */
        private const val FRAME = RATE / 50

        /** Diagnostics: leaves the audio as it is. */
        @Volatile var plain = false

        /** Diagnostics: the first recognizer never answers. */
        @Volatile var hang = false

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
