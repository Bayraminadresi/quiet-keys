package io.github.bayraminadresi.harf_keyboard

import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.os.Bundle
import android.text.InputType
import android.util.TypedValue
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.CursorAnchorInfo
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InlineSuggestionsRequest
import android.view.inputmethod.InlineSuggestionsResponse
import android.view.inputmethod.InputConnection
import android.widget.FrameLayout
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * The keyboard. Keys are drawn and handled by Flutter (Dart entry point `keyboardMain`);
 * this service owns the input connection and does the actual typing.
 */
class HarfImeService : InputMethodService() {
    private lateinit var engine: FlutterEngine
    private lateinit var channel: MethodChannel
    private lateinit var prefs: SharedPreferences
    private var container: FixedHeightFrame? = null
    private lateinit var dust: DustOverlay
    private var flutterView: FlutterView? = null
    private var heightDp = 260
    private var selStart = 0
    private var selEnd = 0
    private var swipeAnchor = -1
    private var swipeText = ""
    private lateinit var voice: VoiceInput

    /** Saved passwords and SMS codes from the phone's autofill service, shown in the strip. */
    private val autofill = AutofillStrip(this) { on -> channel.invokeMethod("autofill", on) }

    /** This field may show suggestions and learn words (text, not a password, not marked private). */
    private var suggestField = false

    /** Autocorrection allowed: not in fields that asked for no suggestions. */
    private var autoFixField = false

    /** An address bar: words are suggested (people search there), but never inside an address. */
    private var urlField = false

    /**
     * Text copied since the keyboard last typed anything, offered in the strip for one tap;
     * gone once something is typed (it stays on the clipboard). [freshClipSecret] when Android
     * marks it sensitive (a password): the strip then shows dots instead.
     */
    private var freshClip: String? = null
    private var freshClipSecret = false
    private var freshClipAt = 0L
    private var clipListener: ClipboardManager.OnPrimaryClipChangedListener? = null
    private var learnField = false

    /** Where the space added after a picked suggestion ends, so punctuation can replace it. */
    private var autoSpaceAt = -1

    /** The result of the sum just typed ("25*4="), offered in the strip. */
    private var sum: String? = null

    /** The word just written by gliding, with the other words the line could have meant. */
    private class Glided(val word: String, val others: List<String>, val context: WordContext, val end: Int)
    private var glided: Glided? = null

    /** Whether the keys were last told that text is selected. */
    private var sentSelected = false

    /** The word being typed right now, so it can still be learned if the app sends and clears the field. */
    private var pending: WordContext? = null

    /** The last autocorrection, undone by ⌫ right after it. */
    private class Fix(val original: String, val fixed: String, var sep: String = "")
    private var lastFix: Fix? = null

    /**
     * The word last changed by hand, not learned yet. [corrected]: an existing word that was
     * fixed (after voice typing, say), not a new one that may still be half typed.
     */
    private class Edited(val word: WordContext, val start: Int, val corrected: Boolean) {
        val end get() = start + word.prefix.length
    }
    private var edited: Edited? = null

    /** Letters just typed (> 0) or something just erased (-1); 0 when the cursor only moved. */
    private var edit = 0

    private val prefsListener = SharedPreferences.OnSharedPreferenceChangeListener { p, key ->
        // Turning clipboard history off forgets what it kept.
        if (key == "clipHistory" && !p.getBoolean("clipHistory", true)) ClipStore.clearAll(this)
        if (key == "filterOffensive") Blocklist.enabled = p.getBoolean(key, true)
        channel.invokeMethod("prefs", KeyboardPrefs.toMap(this, p))
    }

    private var stalls: StallWatch? = null

    override fun onCreate() {
        super.onCreate()
        prefs = KeyboardPrefs.of(this)
        dust = DustOverlay(this)
        heightDp = prefs.getInt("_heightDp", 260)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        engine = FlutterEngine(this)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "harf/ime")
        channel.setMethodCallHandler { call, result ->
            try {
                result.success(handle(call.method, call.arguments))
            } catch (e: Exception) {
                result.error("ime", e.message, null)
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "keyboardMain")
        )
        prefs.registerOnSharedPreferenceChangeListener(prefsListener)
        Blocklist.enabled = prefs.getBoolean("filterOffensive", true)
        stalls = StallWatch(this).also { it.start() }
        Thread {
            Blocklist.load(this)
            WordStore.warm(this)
            // A box opened while the lists were being read is still without words.
            android.os.Handler(mainLooper).post { if (isInputViewShown) pushSuggestions() }
        }.start()
        ClipStore.start(this) { prefs.getBoolean("clipHistory", true) }
        watchClipboard()
        KeySounds.load(this)
        voice = VoiceInput(this, object : VoiceInput.Events {
            override fun onLevel(level: Float) = channel.invokeMethod("voiceLevel", level.toDouble())
            override fun onText(finalText: String, partial: String) {
                var final = TextTools.voiceCommands(Blocklist.clean(finalText), voiceTurkish())
                var heard = TextTools.voiceCommands(Blocklist.clean(partial), voiceTurkish())
                // The preview shows what will be typed: a single sentence without its full stop.
                val raw = listOf(finalText, partial).filter { it.isNotBlank() }.joinToString(" ")
                val all = listOf(final, heard).filter { it.isNotBlank() }.joinToString(" ").trim()
                if (!TextTools.saysFullStop(raw, voiceTurkish()) && TextTools.voiceSentence(all) != all) {
                    if (heard.isNotBlank()) heard = TextTools.voiceSentence(heard.trimEnd()) else final = TextTools.voiceSentence(final.trimEnd())
                }
                channel.invokeMethod("voiceText", mapOf("final" to final, "partial" to heard))
            }
            override fun onDone(text: String) {
                commitVoice(text)
                channel.invokeMethod("voiceDone", mapOf("text" to text, "caps" to capsMode()))
            }
            override fun onError(code: String) = channel.invokeMethod("voiceError", code)
        })
    }

    override fun onDestroy() {
        stalls?.alive = false
        prefs.unregisterOnSharedPreferenceChangeListener(prefsListener)
        ClipStore.stop(this)
        clipListener?.let { (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager).removePrimaryClipChangedListener(it) }
        KeySounds.release()
        voice.cancel()
        flutterView?.detachFromFlutterEngine()
        engine.destroy()
        super.onDestroy()
    }

    override fun onCreateInputView(): View {
        stalls?.shown = true
        flutterView?.detachFromFlutterEngine()
        val view = FlutterView(this, FlutterTextureView(this))
        view.attachToFlutterEngine(engine)
        val frame = FixedHeightFrame(this)
        frame.heightPx = dp(heightDp)
        frame.addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        flutterView = view
        container = frame
        autofill.attach(frame)
        return frame
    }

    // Fullscreen (landscape extract) mode hides the app; keep the keyboard inline instead.
    override fun onEvaluateFullscreenMode(): Boolean = false

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        stalls?.shown = true
        selStart = info.initialSelStart.coerceAtLeast(0)
        selEnd = info.initialSelEnd.coerceAtLeast(0)
        if (restarting) {
            learnPendingIfCleared()
        } else {
            pending = null
            edited = null
            glided = null
            edit = 0
        }
        autoSpaceAt = -1
        lastFix = null
        engine.lifecycleChannel.appIsResumed()
        // Where the app shows its text, so deleted letters can crumble right there.
        dust.update(null)
        if (dustOn()) {
            runCatching {
                currentInputConnection?.requestCursorUpdates(
                    InputConnection.CURSOR_UPDATE_IMMEDIATE or InputConnection.CURSOR_UPDATE_MONITOR
                )
            }
        }
        // An app that only refreshes its box (browsers do, while words come in) does not end the dictation.
        channel.invokeMethod("start", editorMap(info) + ("keepVoice" to (restarting && voice.active)))
        pushSelected(force = true)
        pushClip()
        pushSuggestions()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        stalls?.shown = false
        voice.cancel()
        dust.hide()
        settleGlide()
        edited?.let { leaveEdited(it) }
        WordStore.save(this)
        autofill.clear()
        channel.invokeMethod("finish", null)
        engine.lifecycleChannel.appIsInactive()
    }

    // Android asks for this whenever a field may be autofilled (Android 11+, our minimum).
    override fun onCreateInlineSuggestionsRequest(uiExtras: Bundle): InlineSuggestionsRequest? =
        runCatching { autofill.request() }.getOrNull()

    override fun onInlineSuggestionsResponse(response: InlineSuggestionsResponse): Boolean {
        autofill.respond(response)
        return true
    }

    override fun onUpdateCursorAnchorInfo(info: CursorAnchorInfo?) {
        dust.update(info)
    }

    private fun watchClipboard() {
        val cm = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
        val l = ClipboardManager.OnPrimaryClipChangedListener {
            runCatching {
                val clip = cm.primaryClip ?: return@runCatching
                if (clip.itemCount == 0) return@runCatching
                val text = clip.getItemAt(0).coerceToText(this)?.toString() ?: return@runCatching
                if (text.isBlank()) return@runCatching
                freshClip = text
                freshClipSecret = Build.VERSION.SDK_INT >= 33 &&
                    clip.description.extras?.getBoolean(ClipDescription.EXTRA_IS_SENSITIVE) == true
                freshClipAt = System.currentTimeMillis()
                pushClip()
            }
        }
        cm.addPrimaryClipChangedListener(l)
        clipListener = l
    }

    /** Tells the strip which copied text to offer, if any (null hides it). */
    private fun pushClip() {
        val text = freshClip
        if (text != null && System.currentTimeMillis() - freshClipAt > FRESH_CLIP_MS) freshClip = null
        val shown = freshClip?.let { if (freshClipSecret) "•".repeat(minOf(it.length, 8)) else it.replace(Regex("\\s+"), " ").trim() }
        channel.invokeMethod("clip", shown)
    }

    /** Tells the editing panel whether there is something to copy or cut. */
    private fun pushSelected(force: Boolean = false) {
        val on = selStart != selEnd
        if (!force && on == sentSelected) return
        sentSelected = on
        channel.invokeMethod("selected", on)
    }

    private fun dustOn() = prefs.getBoolean("deleteDust", true)

    /**
     * Lets [gone] crumble where it was in the app ([lines], found before deleting); returns what
     * the keys should show crumbling instead: nothing when it went at the text, or all of it
     * when the app does not say where its text is.
     */
    private fun dustAt(gone: String, lines: List<DustOverlay.Line>?): String {
        val parent = container
        if (gone.isEmpty() || lines == null || parent == null) return gone
        // If the popup cannot be shown, the dust falls above the keys instead.
        if (!dust.burst(parent, lines)) return gone
        return ""
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        selStart = newSelStart
        selEnd = newSelEnd
        if (newSelStart != autoSpaceAt) autoSpaceAt = -1
        if (newSelStart == 0 && newSelEnd == 0) learnPendingIfCleared()
        glided?.let { if (newSelStart != it.end || newSelEnd != it.end) settleGlide() }
        followEdited()
        channel.invokeMethod("caps", capsMode())
        pushSelected()
        pushSuggestions()
    }

    private fun handle(method: String, args: Any?): Any? {
        val ic = currentInputConnection
        if (method in TYPING && freshClip != null) {
            freshClip = null
            pushClip()
        }
        when (method) {
            "commit" -> {
                val text = args as String
                if (text.isNotEmpty() && text.all { it.isLetter() || it == '\'' || it == '’' }) edit = maxOf(edit, 0) + text.length
                else forgetEdited()
            }
            "delete" -> if (selStart > 0 || selStart != selEnd) edit = -1
            "pick", "pasteClip", "doubleSpace", "swipeDeleteEnd", "undo", "redo", "edit", "case", "glide" -> forgetEdited()
        }
        // The space after a glided word is there already.
        if (method == "commit" && args == " " && glided?.end == selStart && selStart == selEnd) {
            settleGlide()
            autoSpaceAt = -1
            return capsMode()
        }
        if (method in TYPING && method != "delete" && !(method == "pick" && args in (glided?.others ?: emptyList()))) settleGlide()
        when (method) {
            "pasteClip" -> {
                val text = freshClip
                freshClip = null
                pushClip()
                if (text != null) ic?.commitText(text, 1)
                return capsMode()
            }
            "prefs" -> return KeyboardPrefs.toMap(this, prefs)
            "caps" -> return capsMode()
            "setPref" -> {
                val m = args as Map<*, *>
                KeyboardPrefs.put(prefs, m["key"] as String, m["value"])
                return null
            }
            "commit" -> {
                val text = args as String
                val separator = text.isNotEmpty() && text.all { it in SEPARATORS }
                val fix = if (separator) autocorrect() else null
                if (separator) learnTypedWord()
                lastFix = null
                if (text.length == 1 && (text[0] in PUNCTUATION || urlField && text == "/") && autoSpaceAt == selStart && autoSpaceAt > 0 &&
                    ic?.getTextBeforeCursor(1, 0)?.toString() == " "
                ) {
                    // "word␣" from a suggestion, then "." → "word.␣"
                    ic!!.beginBatchEdit()
                    ic!!.deleteSurroundingText(1, 0)
                    // In an address bar no space follows: "duckduckgo.com".
                    ic!!.commitText(if (urlField) text else "$text ", 1)
                    ic!!.endBatchEdit()
                } else {
                    ic?.commitText(text, 1)
                }
                if (fix != null) lastFix = fix.also { it.sep = text }
                autoSpaceAt = -1
                return capsMode()
            }
            "pick" -> {
                lastFix = null
                val w = args as String
                when {
                    // A result goes right after "=", and is no word to learn.
                    w == sum -> ic?.commitText(w, 1)
                    glided?.others?.contains(w) == true -> swapGlide(w)
                    TextTools.isEmoji(w) -> pickEmoji(w)
                    else -> pick(w)
                }
                return capsMode()
            }
            "clips" -> return ClipStore.list(this)
            "pinClip" -> {
                ClipStore.togglePin(this, (args as Number).toLong())
                return ClipStore.list(this)
            }
            "deleteClip" -> {
                ClipStore.remove(this, (args as Number).toLong())
                return ClipStore.list(this)
            }
            "clearClips" -> {
                ClipStore.clear(this)
                return ClipStore.list(this)
            }
            "forget" -> {
                if (args == sum) return null
                WordStore.forget(this, args as String)
                pushSuggestions()
                return null
            }
            "delete" -> {
                // What was deleted goes back to the keys, which let it crumble to dust.
                // Only text selected by sliding from ⌫ crumbles to dust (swipeDeleteEnd), not
                // single letters or held ⌫.
                if (!undoGlide() && !undoFix()) deleteBackward()
                return mapOf("caps" to capsMode(), "gone" to "")
            }
            "undo" -> {
                lastFix = null
                sendCtrl(KeyEvent.KEYCODE_Z, shift = false)
                return null
            }
            "redo" -> {
                lastFix = null
                sendCtrl(KeyEvent.KEYCODE_Z, shift = true)
                return null
            }
            "doubleSpace" -> {
                // "word␣" + space → "word.␣"
                val before = ic?.getTextBeforeCursor(2, 0)?.toString() ?: ""
                if (before.length == 2 && before[1] == ' ' && before[0].isLetterOrDigit()) {
                    ic?.beginBatchEdit()
                    ic?.deleteSurroundingText(1, 0)
                    ic?.commitText(". ", 1)
                    ic?.endBatchEdit()
                    return true
                }
                return false
            }
            "enter" -> {
                learnTypedWord()
                enter()
                return capsMode()
            }
            "cursorH" -> {
                val m = args as Map<*, *>
                moveHorizontal(m["dir"] as Int, m["select"] == true)
                return null
            }
            "cursorV" -> {
                val m = args as Map<*, *>
                moveVertical(m["dir"] as Int, m["select"] == true)
                return null
            }
            "glide" -> {
                lastFix = null
                glide(args as Map<*, *>)
                return capsMode()
            }
            "case" -> {
                val text = ic?.getSelectedText(0)?.toString() ?: return capsMode()
                val from = minOf(selStart, selEnd)
                val new = TextTools.nextCase(text, lang() == "tr")
                if (text.isNotEmpty() && new != text) {
                    ic.beginBatchEdit()
                    ic.commitText(new, 1)
                    // Still selected, so that the next press goes on to the next way.
                    ic.setSelection(from, from + new.length)
                    ic.endBatchEdit()
                }
                return capsMode()
            }
            "edit" -> {
                val m = args as Map<*, *>
                if (m["op"] == "paste") {
                    freshClip = null
                    pushClip()
                }
                lastFix = null
                editText(m["op"] as String, m["select"] == true)
                return capsMode()
            }
            "swipeDelete" -> {
                swipeDelete(args as Int)
                return null
            }
            "swipeDeleteEnd" -> {
                val commit = args == true
                var gone = ""
                if (swipeAnchor >= 0) {
                    if (commit && selStart != selEnd) {
                        val hi = maxOf(selStart, selEnd)
                        val text = ic?.getSelectedText(0)?.toString() ?: ""
                        val lines = if (dustOn()) dust.linesBefore(hi, text) else null
                        gone = dustAt(text, lines)
                        ic?.commitText("", 1)
                    } else {
                        ic?.setSelection(swipeAnchor, swipeAnchor)
                    }
                }
                swipeAnchor = -1
                return mapOf("caps" to capsMode(), "gone" to gone)
            }
            "voiceStart" -> {
                voice.start(args as String)
                return null
            }
            "voiceStop" -> {
                voice.stop()
                return null
            }
            "voiceCancel" -> {
                voice.cancel()
                return null
            }
            "feedback" -> {
                feedback(args as String)
                return null
            }
            "autofillArea" -> {
                autofill.setArea((args as? List<*>)?.map { (it as Number).toDouble() })
                return null
            }
            "autofillStyle" -> {
                val m = args as Map<*, *>
                autofill.chipColor = (m["chip"] as Number).toInt()
                autofill.textColor = (m["text"] as Number).toInt()
                return null
            }
            "setHeight" -> {
                val h = (args as Number).toInt()
                if (h != heightDp) {
                    heightDp = h
                    prefs.edit().putInt("_heightDp", h).apply()
                    container?.let { it.heightPx = dp(h); it.requestLayout() }
                }
                return null
            }
            "nextIme" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && shouldOfferSwitchingToNextInputMethod()) {
                    switchToNextInputMethod(false)
                } else {
                    imePicker()
                }
                return null
            }
            "imePicker" -> {
                imePicker()
                return null
            }
            "hide" -> {
                requestHideSelf(0)
                return null
            }
            "openSettings" -> {
                // Opens Harf straight at voice typing, which then asks for the microphone itself:
                // a keyboard cannot show the permission dialog.
                requestHideSelf(0)
                startActivity(
                    packageManager.getLaunchIntentForPackage(packageName)!!
                        .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                        .putExtra(MainActivity.EXTRA_VOICE_SETUP, true)
                )
                return null
            }
        }
        throw IllegalArgumentException("unknown method $method")
    }

    // ------------------------------------------------------------ suggestions

    private class WordContext(val prefix: String, val prev: String?, val sentenceStart: Boolean)

    /** The word being typed before the cursor, the word before it and whether a sentence starts here. */
    private fun wordContext(before: String): WordContext {
        val prefix = WORD_TAIL.find(before)?.value ?: ""
        val rest = before.substring(0, before.length - prefix.length)
        val trimmed = rest.trimEnd(' ')
        val spaces = rest.length - trimmed.length
        val prev = if (spaces in 1..2) WORD_TAIL.find(trimmed)?.value else null
        val sentenceStart = prev == null && (trimmed.isEmpty() || trimmed.last() in ".!?\n")
        return WordContext(prefix, prev, sentenceStart)
    }

    /** Typing an address rather than words to search for: "duckduckgo.co", "site.com/ab". */
    private fun inAddress(ic: InputConnection): Boolean = urlField &&
        (ic.getTextBeforeCursor(80, 0)?.toString() ?: "").takeLastWhile { !it.isWhitespace() }.any { it in "./:@?&=#" }

    private fun suggestionsOn() = prefs.getBoolean("suggest", true)

    /** Called before a space, punctuation or Enter: learns the word just finished. */
    private fun learnTypedWord() {
        if (!learnField || !suggestionsOn()) return
        val ic = currentInputConnection ?: return
        if (selStart != selEnd) return
        val after = ic.getTextAfterCursor(1, 0)?.toString() ?: ""
        if (after.isNotEmpty() && after[0].isLetter()) return
        val c = wordContext(ic.getTextBeforeCursor(80, 0)?.toString() ?: return)
        if (c.prefix.isNotEmpty()) WordStore.learn(this, c.prev, c.prefix, c.sentenceStart)
    }

    /** The rest of the word the cursor is in, after the cursor ("" when it sits at a word's end). */
    private fun wordAfter(ic: android.view.inputmethod.InputConnection): String =
        WORD_HEAD.find(ic.getTextAfterCursor(40, 0)?.toString() ?: "")?.value ?: ""

    /**
     * Replaces the word being typed with [word] and a space. With the cursor inside or at the
     * start of a word (going back to fix it), the whole word is replaced and no space is added.
     */
    private fun pick(word: String) {
        val ic = currentInputConnection ?: return
        val c = wordContext(ic.getTextBeforeCursor(80, 0)?.toString() ?: "")
        val tail = if (selStart == selEnd) wordAfter(ic) else ""
        ic.beginBatchEdit()
        if (c.prefix.isNotEmpty() || tail.isNotEmpty()) ic.deleteSurroundingText(c.prefix.length, tail.length)
        ic.commitText(if (tail.isEmpty()) "$word " else word, 1)
        ic.endBatchEdit()
        autoSpaceAt = if (tail.isEmpty()) selStart - c.prefix.length + word.length + 1 else -1
        if (learnField && suggestionsOn()) WordStore.learn(this, c.prev, word, c.sentenceStart)
    }

    // ------------------------------------------------------------ glide typing

    /** Writes the likeliest word for a line drawn over the keys, and a space; the strip offers the others. */
    private fun glide(m: Map<*, *>) {
        val ic = currentInputConnection ?: return
        fun numbers(o: Any?) = (o as List<*>).map { (it as Number).toFloat() }
        val path = numbers(m["path"]).chunked(2) { Glide.Point(it[0], it[1]) }
        val keys = (m["keys"] as Map<*, *>).entries.associate { (k, v) -> (k as String)[0] to numbers(v).let { Glide.Point(it[0], it[1]) } }
        if (path.size < 2) return
        // A word typed letter by letter right before: finished now.
        learnTypedWord()
        val before = ic.getTextBeforeCursor(80, 0)?.toString() ?: ""
        val lead = if (selStart == selEnd && before.isNotEmpty() && (before.last().isLetterOrDigit() || before.last() in ".,?!:;)")) " " else ""
        val c = wordContext(before + lead)
        val found = WordStore.glide(this, Glide(keys, path), c.prev, lang()).map {
            when (m["caps"]) {
                2 -> WordStore.upper(it)
                1 -> WordStore.capitalize(it)
                else -> it
            }
        }.distinct()
        val word = found.firstOrNull() ?: return
        val from = minOf(selStart, selEnd)
        ic.commitText("$lead$word ", 1)
        val end = from + lead.length + word.length + 1
        selStart = end
        selEnd = end
        autoSpaceAt = end
        glided = Glided(word, found.drop(1), c, end)
        pushSuggestions()
    }

    /** Another of the words the line could have meant, in place of the one written. */
    private fun swapGlide(word: String) {
        val g = glided ?: return
        val ic = currentInputConnection ?: return
        val old = g.word + " "
        if (ic.getTextBeforeCursor(old.length, 0)?.toString() != old) return
        val end = g.end - g.word.length + word.length
        glided = Glided(word, listOf(g.word) + (g.others - word), g.context, end)
        ic.beginBatchEdit()
        ic.deleteSurroundingText(old.length, 0)
        ic.commitText("$word ", 1)
        ic.endBatchEdit()
        selStart = end
        selEnd = end
        autoSpaceAt = end
        pushSuggestions()
    }

    /** ⌫ right after gliding takes the whole word back. */
    private fun undoGlide(): Boolean {
        val g = glided ?: return false
        glided = null
        val ic = currentInputConnection ?: return false
        val text = g.word + " "
        if (selStart != selEnd || ic.getTextBeforeCursor(text.length, 0)?.toString() != text) return false
        ic.deleteSurroundingText(text.length, 0)
        return true
    }

    /** The glided word stayed: it is learned, like a typed one. */
    private fun settleGlide() {
        val g = glided ?: return
        glided = null
        if (learnField && suggestionsOn()) WordStore.learn(this, g.context.prev, g.word, g.context.sentenceStart)
    }

    private fun autocorrectOn() = prefs.getBoolean("autocorrect", true)

    private fun lang() = if (prefs.getString("layout", "f") == "q") "en" else "tr"

    private fun voiceTurkish() = !(prefs.getString("voiceLang", "tr-TR") ?: "tr-TR").startsWith("en")

    /** [fix] written the way [typed] was: all capitals, first capital, or as the fix has it. */
    private fun matchCase(typed: String, fix: String): String = when {
        typed.length > 1 && typed == WordStore.upper(typed) -> WordStore.upper(fix)
        typed[0].isUpperCase() -> WordStore.capitalize(fix)
        else -> fix
    }

    /**
     * Before a space or punctuation: replaces an unknown word just typed with what it most
     * likely meant. Leaves names alone (a capital in the middle of a sentence) and shortcuts.
     */
    private fun autocorrect(): Fix? {
        if (!autoFixField || !suggestionsOn() || !autocorrectOn()) return null
        val ic = currentInputConnection ?: return null
        if (selStart != selEnd) return null
        val after = ic.getTextAfterCursor(1, 0)?.toString() ?: ""
        if (after.isNotEmpty() && after[0].isLetter()) return null
        val c = wordContext(ic.getTextBeforeCursor(80, 0)?.toString() ?: return null)
        val w = c.prefix
        if (w.length < 2) return null
        if (w[0].isUpperCase() && !c.sentenceStart && w != WordStore.upper(w)) return null
        if (TextTools.shortcuts(prefs).containsKey(WordStore.lower(w))) return null
        val fixed = matchCase(w, WordStore.correction(this, w, lang()) ?: return null)
        if (fixed == w) return null
        ic.beginBatchEdit()
        ic.deleteSurroundingText(w.length, 0)
        ic.commitText(fixed, 1)
        ic.endBatchEdit()
        return Fix(w, fixed)
    }

    /** ⌫ right after an autocorrection brings back what was typed, and remembers it. */
    private fun undoFix(): Boolean {
        val f = lastFix ?: return false
        lastFix = null
        val ic = currentInputConnection ?: return false
        if (selStart != selEnd) return false
        val tail = f.fixed + f.sep
        if (ic.getTextBeforeCursor(tail.length, 0)?.toString() != tail) return false
        ic.beginBatchEdit()
        ic.deleteSurroundingText(tail.length, 0)
        ic.commitText(f.original, 1)
        ic.endBatchEdit()
        if (learnField && suggestionsOn()) WordStore.learn(this, null, f.original, false)
        return true
    }

    /** The field was emptied (the app sent the message): learn the last word, which had no space after it. */
    private fun learnPendingIfCleared() {
        val p = pending ?: edited?.word ?: return
        pending = null
        if (!learnField || !suggestionsOn()) return
        val ic = currentInputConnection ?: return
        if (!ic.getTextBeforeCursor(1, 0).isNullOrEmpty() || !ic.getTextAfterCursor(1, 0).isNullOrEmpty()) return
        // Emptied by erasing it here rather than by sending it.
        if (edit == -1) return
        forgetEdited()
        WordStore.learn(this, p.prev, p.prefix, p.sentenceStart)
    }

    private fun forgetEdited() {
        edited = null
        edit = 0
    }

    /**
     * Keeps up with the word being changed by hand. Fixing a word in the middle of a text ends
     * with the cursor moving on, not with a space, so that is when the word is learned.
     */
    private fun followEdited() {
        val last = edited
        val how = edit
        edit = 0
        if (how == 0) {
            if (last != null && (selStart < last.start || selEnd > last.end)) leaveEdited(last)
            return
        }
        edited = null
        if (!learnField || !suggestionsOn() || selStart != selEnd) return
        val ic = currentInputConnection ?: return
        val c = wordContext(ic.getTextBeforeCursor(80, 0)?.toString() ?: return)
        val tail = wordAfter(ic)
        val more = !ic.getTextAfterCursor(tail.length + 1, 0)?.toString().isNullOrBlank()
        // Erasing at the end of the text: what is left is not a word meant yet.
        if (how < 0 && !more) return
        val word = c.prefix + tail
        // Kept from the first letter on (too short to learn yet), to know the word began here.
        if (word.isEmpty()) return
        val start = selStart - c.prefix.length
        // Letters that were there before the ones just typed: an existing word is being fixed.
        val corrected = more || last?.takeIf { it.start == start }?.corrected ?: (c.prefix.length > how)
        edited = Edited(WordContext(word, c.prev, c.sentenceStart), start, corrected)
    }

    /** The cursor left the changed word: learns it if it was fixed and is still there as it was. */
    private fun leaveEdited(e: Edited) {
        forgetEdited()
        if (!e.corrected || !suggestionsOn()) return
        val ic = currentInputConnection ?: return
        val before = ic.getTextBeforeCursor(1000, 0)?.toString() ?: return
        val text = before + (ic.getSelectedText(0) ?: "") + (ic.getTextAfterCursor(1000, 0) ?: "")
        val at = e.start - (minOf(selStart, selEnd) - before.length)
        val word = e.word.prefix
        val there = at >= 0 && text.startsWith(word, at) &&
            text.getOrNull(at - 1)?.isLetter() != true && text.getOrNull(at + word.length)?.isLetter() != true
        // An empty text: the message was sent.
        if (there || text.isEmpty()) WordStore.learn(this, e.word.prev, word, e.word.sentenceStart)
    }

    /** An emoji from the strip goes after the word being typed, which is learned first. */
    private fun pickEmoji(emoji: String) {
        val ic = currentInputConnection ?: return
        learnTypedWord()
        val before = ic.getTextBeforeCursor(1, 0)?.toString() ?: ""
        val lead = if (before.isNotEmpty() && !before[0].isWhitespace()) " " else ""
        ic.commitText("$lead$emoji ", 1)
    }

    /**
     * Sends the strip its words, best first: a text shortcut, the autocorrection, completions
     * or likely next words, the word as typed when it is unknown, and an emoji for the word.
     */
    private fun pushSuggestions() {
        pending = null
        if (!suggestField) return
        val ic = currentInputConnection ?: return
        val hadSum = sum != null
        sum = if (selStart == selEnd && !inAddress(ic)) Calc.result(ic.getTextBeforeCursor(80, 0)?.toString() ?: "", lang() == "tr") else null
        if (sum != null || hadSum && !suggestionsOn()) {
            channel.invokeMethod("suggestions", mapOf("words" to listOfNotNull(sum), "fix" to false))
            return
        }
        glided?.let {
            if (it.others.isNotEmpty()) {
                channel.invokeMethod("suggestions", mapOf("words" to it.others.take(3), "fix" to false))
                return
            }
        }
        if (!suggestionsOn()) return
        var words = emptyList<String>()
        var fix = false
        if (selStart == selEnd && !inAddress(ic)) {
            // With the cursor inside or at the start of a word (going back to fix it), suggest
            // for the whole word.
            val tail = wordAfter(ic)
            run {
                val typed = wordContext(ic.getTextBeforeCursor(80, 0)?.toString() ?: "")
                val c = if (tail.isEmpty()) typed else WordContext(typed.prefix + tail, typed.prev, typed.sentenceStart)
                if (tail.isEmpty() && c.prefix.isNotEmpty()) pending = c
                val lang = lang()
                val completions = WordStore.suggest(this, c.prev, c.prefix, lang).map { w ->
                    when {
                        c.prefix.length > 1 && c.prefix == WordStore.upper(c.prefix) -> WordStore.upper(w)
                        c.prefix.isNotEmpty() && c.prefix[0].isUpperCase() -> WordStore.capitalize(w)
                        c.prefix.isEmpty() && capsMode() != 0 -> WordStore.capitalize(w)
                        else -> w
                    }
                }
                val out = ArrayList<String>()
                fun add(w: String) {
                    if (Blocklist.isBlocked(w)) return
                    if (out.none { WordStore.lower(it) == WordStore.lower(w) }) out += w
                }
                val shortcut = if (c.prefix.isNotEmpty()) TextTools.shortcuts(prefs)[WordStore.lower(c.prefix)] else null
                if (shortcut != null) out += shortcut
                val unknown = c.prefix.length >= 2 && !WordStore.isKnown(this, c.prefix)
                if (shortcut == null && unknown && autocorrectOn() &&
                    !(c.prefix[0].isUpperCase() && !c.sentenceStart && c.prefix != WordStore.upper(c.prefix))
                ) {
                    WordStore.correction(this, c.prefix, lang)?.let {
                        add(matchCase(c.prefix, it))
                        // Marked as the fix only where space will put it in.
                        fix = autoFixField
                        // Keep what was typed one tap away, to refuse the correction.
                        add(c.prefix)
                    }
                }
                for (w in completions) add(w)
                if (tail.isNotEmpty()) {
                    // Back in a finished word, to change it: a whole known word has few longer
                    // forms, so also offer words one slip away and what the part before the
                    // cursor could become; the word itself keeps the strip from staying empty.
                    for (w in WordStore.similar(this, c.prefix, lang)) add(matchCase(c.prefix, w))
                    if (typed.prefix.isNotEmpty()) {
                        for (w in WordStore.suggest(this, typed.prev, typed.prefix, lang)) add(matchCase(typed.prefix, w))
                    }
                    if (out.isEmpty()) add(c.prefix)
                }
                // Nothing (or little) to offer for an unknown word: show the word itself, so a tap
                // writes it with a space and the keyboard learns it for next time.
                if (unknown && out.size < 3) add(c.prefix)
                val emoji = TextTools.emojiFor(c.prefix).firstOrNull()
                if (emoji != null) {
                    while (out.size > 2) out.removeAt(out.size - 1)
                    out += emoji
                }
                words = out.take(3)
            }
        }
        channel.invokeMethod("suggestions", mapOf("words" to words, "fix" to fix))
    }

    /** Moves the cursor one character (one code point) left or right; with [select], extends the selection. */
    private fun moveHorizontal(dir: Int, select: Boolean) {
        val ic = currentInputConnection ?: return
        if (select) {
            // Shift+arrow keeps the editor's own idea of which end of the selection moves.
            sendShifted(if (dir < 0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT)
            return
        }
        if (selStart != selEnd) {
            val p = if (dir < 0) minOf(selStart, selEnd) else maxOf(selStart, selEnd)
            setCursor(p)
            return
        }
        if (dir < 0) {
            val before = ic.getTextBeforeCursor(2, 0) ?: return
            if (before.isEmpty()) return
            val step = if (before.length == 2 && Character.isSurrogatePair(before[0], before[1])) 2 else 1
            setCursor(selStart - step)
        } else {
            val after = ic.getTextAfterCursor(2, 0) ?: return
            if (after.isEmpty()) return
            val step = if (after.length == 2 && Character.isSurrogatePair(after[0], after[1])) 2 else 1
            setCursor(selEnd + step)
        }
    }

    private fun setCursor(p: Int) {
        val pos = p.coerceAtLeast(0)
        currentInputConnection?.setSelection(pos, pos)
        selStart = pos
        selEnd = pos
    }

    /** Line up/down; only in multi-line fields, where arrow keys cannot move focus out. */
    private fun moveVertical(dir: Int, select: Boolean) {
        val info = currentInputEditorInfo ?: return
        if (info.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE == 0) return
        val code = if (dir < 0) KeyEvent.KEYCODE_DPAD_UP else KeyEvent.KEYCODE_DPAD_DOWN
        if (select) sendShifted(code) else sendDownUpKeyEvents(code)
    }

    private fun sendShifted(code: Int) = sendKey(code, shift = true)

    private fun sendKey(code: Int, shift: Boolean = false, ctrl: Boolean = false) {
        val ic = currentInputConnection ?: return
        val t = android.os.SystemClock.uptimeMillis()
        var meta = 0
        if (ctrl) meta = meta or KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
        if (shift) meta = meta or KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON
        // Android's own text boxes select only while the Shift key itself is down; the mark on
        // the arrow is not enough for them.
        val hold = shift && code != KeyEvent.KEYCODE_Z
        if (hold) ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_SHIFT_LEFT, 0, KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON))
        ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
        ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
        if (hold) ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_SHIFT_LEFT, 0, 0))
    }

    /** The editing panel's keys; the app does the work, as if chosen from its own text menu. */
    private fun editText(op: String, select: Boolean) {
        val ic = currentInputConnection ?: return
        when (op) {
            "selectAll" -> ic.performContextMenuAction(android.R.id.selectAll)
            "copy" -> if (selStart != selEnd) ic.performContextMenuAction(android.R.id.copy)
            "cut" -> if (selStart != selEnd) ic.performContextMenuAction(android.R.id.cut)
            "paste" -> ic.performContextMenuAction(android.R.id.paste)
            "lineStart" -> sendKey(KeyEvent.KEYCODE_MOVE_HOME, shift = select)
            "lineEnd" -> sendKey(KeyEvent.KEYCODE_MOVE_END, shift = select)
            "textStart" -> sendKey(KeyEvent.KEYCODE_MOVE_HOME, shift = select, ctrl = true)
            "textEnd" -> sendKey(KeyEvent.KEYCODE_MOVE_END, shift = select, ctrl = true)
        }
    }

    /** Backspace swipe: selects the last [words] words before the cursor; swipeDeleteEnd deletes them. */
    private fun swipeDelete(words: Int) {
        val ic = currentInputConnection ?: return
        if (swipeAnchor < 0) {
            swipeAnchor = minOf(selStart, selEnd)
            swipeText = ic.getTextBeforeCursor(2000, 0)?.toString() ?: ""
        }
        val text = swipeText
        var i = text.length
        repeat(words) {
            while (i > 0 && text[i - 1].isWhitespace()) i--
            while (i > 0 && !text[i - 1].isWhitespace()) i--
        }
        val start = swipeAnchor - (text.length - i)
        ic.setSelection(start, swipeAnchor)
        selStart = start
        selEnd = swipeAnchor
    }

    /** Inserts dictated text with a space before it when needed, and a capital at a sentence start. */
    private fun commitVoice(raw: String) {
        val ic = currentInputConnection ?: return
        var text = TextTools.voiceCommands(Blocklist.clean(raw), voiceTurkish()).trim()
        // A full stop the person spoke out ("nokta") stays.
        if (!TextTools.saysFullStop(raw, voiceTurkish())) text = TextTools.voiceSentence(text)
        if (text.isEmpty()) return
        val before = ic.getTextBeforeCursor(1, 0)?.toString() ?: ""
        if (capsMode() != 0) {
            val turkish = voiceTurkish()
            val first = text.substring(0, 1)
            val up = if (turkish) first.uppercase(java.util.Locale.forLanguageTag("tr")) else first.uppercase()
            text = up + text.substring(1)
        }
        if (before.isNotEmpty() && !before[0].isWhitespace() && text[0] !in ".,?!:;\n") text = " $text"
        ic.commitText(text, 1)
    }

    private fun imePicker() {
        (getSystemService(INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager).showInputMethodPicker()
    }

    /** Deletes the selection or the character before the cursor; returns what was deleted. */
    private fun deleteBackward(): String {
        val ic = currentInputConnection ?: return ""
        val selected = ic.getSelectedText(0)
        val before = ic.getTextBeforeCursor(2, 0)?.toString() ?: ""
        return when {
            !selected.isNullOrEmpty() -> {
                ic.commitText("", 1)
                selected.toString()
            }
            before.isEmpty() -> {
                // Nothing we can see before the cursor: let the app decide (chips, terminals…).
                sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
                ""
            }
            else -> {
                ic.deleteSurroundingTextInCodePoints(1, 0)
                if (before.length == 2 && Character.isSurrogatePair(before[0], before[1])) before else before.takeLast(1)
            }
        }
    }

    /**
     * Undo / redo: Ctrl+Z and Ctrl+Shift+Z, which Android's text fields and browsers understand;
     * the app keeps the history, so this undoes typing, pasting and deleting alike.
     */
    private fun sendCtrl(code: Int, shift: Boolean) = sendKey(code, shift, ctrl = true)

    private fun enter() {
        val info = currentInputEditorInfo ?: return
        val ic = currentInputConnection ?: return
        val action = info.imeOptions and EditorInfo.IME_MASK_ACTION
        val multiLine = info.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        val noAction = info.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0
        // Like other keyboards: a field that asks for an action (search, go, send) gets it even when
        // it can hold several lines, as browsers' search boxes do; a new line only when it asks for none.
        if (noAction || action == EditorInfo.IME_ACTION_NONE || action == EditorInfo.IME_ACTION_UNSPECIFIED) {
            if (multiLine) ic.commitText("\n", 1) else sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER)
        } else {
            ic.performEditorAction(action)
        }
    }

    private fun capsMode(): Int {
        val info = currentInputEditorInfo ?: return 0
        if (info.inputType == InputType.TYPE_NULL) return 0
        return currentInputConnection?.getCursorCapsMode(info.inputType) ?: 0
    }

    private fun editorMap(info: EditorInfo): Map<String, Any?> {
        val cls = info.inputType and InputType.TYPE_MASK_CLASS
        val variation = info.inputType and InputType.TYPE_MASK_VARIATION
        val action = info.imeOptions and EditorInfo.IME_MASK_ACTION
        val multiLine = info.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        val noAction = info.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0
        val kind = when (cls) {
            InputType.TYPE_CLASS_NUMBER -> "number"
            InputType.TYPE_CLASS_PHONE -> "phone"
            InputType.TYPE_CLASS_DATETIME -> "number"
            else -> when (variation) {
                InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS -> "email"
                InputType.TYPE_TEXT_VARIATION_URI -> "url"
                else -> "text"
            }
        }
        val enterAction = when {
            noAction -> "newline"
            action == EditorInfo.IME_ACTION_GO -> "go"
            action == EditorInfo.IME_ACTION_SEARCH -> "search"
            action == EditorInfo.IME_ACTION_SEND -> "send"
            action == EditorInfo.IME_ACTION_NEXT -> "next"
            action == EditorInfo.IME_ACTION_DONE -> "done"
            action == EditorInfo.IME_ACTION_PREVIOUS -> "previous"
            else -> "newline"
        }
        val password = cls == InputType.TYPE_CLASS_TEXT && (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
            variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD || variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD) ||
            cls == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
        val privateField = info.imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING != 0
        val noSuggestions = info.inputType and InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS != 0
        // Some note apps (Google Keep) ask for no suggestions in the body of a note, and only after
        // the cursor is moved; like other keyboards, a multi-line text still gets the strip, but
        // nothing in such a field is ever changed without a tap.
        // Browsers do the same in the address bar and in search boxes of pages (DuckDuckGo). One
        // line that asked for none may hold a user name or a code: nothing is learned from it.
        urlField = kind == "url"
        suggestField = (kind == "text" || urlField) && cls == InputType.TYPE_CLASS_TEXT && !password
        autoFixField = kind == "text" && suggestField && !noSuggestions
        learnField = kind == "text" && suggestField && (!noSuggestions || multiLine) && !privateField
        return mapOf(
            "kind" to kind,
            "suggest" to suggestField,
            "screen" to screen(),
            "multiLine" to multiLine,
            "enter" to enterAction,
            "password" to password,
            "caps" to capsMode(),
            "canSwitch" to (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || shouldOfferSwitchingToNextInputMethod()),
            "prefs" to KeyboardPrefs.toMap(this, prefs),
        )
    }

    /** The screen's height in dp when it lies sideways (the keyboard must leave room for the app), else 0. */
    private fun screen(config: Configuration = resources.configuration): Int =
        if (config.orientation == Configuration.ORIENTATION_LANDSCAPE) config.screenHeightDp else 0

    override fun onConfigurationChanged(newConfig: Configuration) {
        channel.invokeMethod("screen", screen(newConfig))
        super.onConfigurationChanged(newConfig)
    }

    private fun feedback(kind: String) {
        if (prefs.getBoolean("vibrate", true)) vibrate()
        if (prefs.getBoolean("sound", true)) KeySounds.play(kind)
    }

    private fun vibrate() = Haptics.play(
        this,
        prefs.getString("vibrateStyle", Haptics.DEFAULT) ?: Haptics.DEFAULT,
        (prefs.all["vibrateStrength"] as? Number)?.toInt() ?: Haptics.DEFAULT_STRENGTH,
        (prefs.all["vibrateLength"] as? Number)?.toInt() ?: Haptics.DEFAULT_LENGTH,
    )

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()
}

private val WORD_TAIL = Regex("\\p{L}[\\p{L}'’]*$")
private val WORD_HEAD = Regex("^(?:\\p{L}|['’](?=\\p{L}))+")
private const val SEPARATORS = " .,?!:;\n"
private const val PUNCTUATION = ".,?!:;"

/** Anything the keyboard writes or erases: after it, a copied text is no longer offered. */
private val TYPING = setOf("commit", "pick", "delete", "enter", "doubleSpace", "swipeDeleteEnd", "voiceStart", "undo", "redo", "glide", "case")

/** A copy older than this is not offered in the strip. */
private const val FRESH_CLIP_MS = 60 * 60 * 1000L

/** The system wraps the input view in WRAP_CONTENT; this keeps the keyboard at the height Dart asks for. */
class FixedHeightFrame(context: Context) : FrameLayout(context) {
    var heightPx = 0

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        // Just after the screen is turned sideways this may still be the upright height: never
        // let it cover the app.
        val dm = resources.displayMetrics
        val h = if (dm.widthPixels > dm.heightPixels) minOf(heightPx, (dm.heightPixels * 0.65f).toInt()) else heightPx
        super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY))
    }
}
