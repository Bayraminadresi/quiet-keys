package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.content.SharedPreferences
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.os.Build
import android.speech.SpeechRecognizer
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.text.InputType
import android.util.TypedValue
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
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
    private var flutterView: FlutterView? = null
    private var heightDp = 260
    private var selStart = 0
    private var selEnd = 0
    private var swipeAnchor = -1
    private var swipeText = ""
    private lateinit var voice: VoiceInput

    private val prefsListener = SharedPreferences.OnSharedPreferenceChangeListener { p, _ ->
        channel.invokeMethod("prefs", KeyboardPrefs.toMap(this, p))
    }

    override fun onCreate() {
        super.onCreate()
        prefs = KeyboardPrefs.of(this)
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
        voice = VoiceInput(this, object : VoiceInput.Events {
            override fun onLevel(level: Float) = channel.invokeMethod("voiceLevel", level.toDouble())
            override fun onText(finalText: String, partial: String) =
                channel.invokeMethod("voiceText", mapOf("final" to finalText, "partial" to partial))
            override fun onDone(text: String) {
                commitVoice(text)
                channel.invokeMethod("voiceDone", mapOf("text" to text, "caps" to capsMode()))
            }
            override fun onError(code: String) = channel.invokeMethod("voiceError", code)
        })
    }

    override fun onDestroy() {
        prefs.unregisterOnSharedPreferenceChangeListener(prefsListener)
        voice.cancel()
        flutterView?.detachFromFlutterEngine()
        engine.destroy()
        super.onDestroy()
    }

    override fun onCreateInputView(): View {
        flutterView?.detachFromFlutterEngine()
        val view = FlutterView(this, FlutterTextureView(this))
        view.attachToFlutterEngine(engine)
        val frame = FixedHeightFrame(this)
        frame.heightPx = dp(heightDp)
        frame.addView(view, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        flutterView = view
        container = frame
        return frame
    }

    // Fullscreen (landscape extract) mode hides the app; keep the keyboard inline instead.
    override fun onEvaluateFullscreenMode(): Boolean = false

    override fun onStartInputView(info: EditorInfo, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        selStart = info.initialSelStart.coerceAtLeast(0)
        selEnd = info.initialSelEnd.coerceAtLeast(0)
        engine.lifecycleChannel.appIsResumed()
        channel.invokeMethod("start", editorMap(info))
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        voice.cancel()
        channel.invokeMethod("finish", null)
        engine.lifecycleChannel.appIsInactive()
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        selStart = newSelStart
        selEnd = newSelEnd
        channel.invokeMethod("caps", capsMode())
    }

    private fun handle(method: String, args: Any?): Any? {
        val ic = currentInputConnection
        when (method) {
            "prefs" -> return KeyboardPrefs.toMap(this, prefs)
            "caps" -> return capsMode()
            "setPref" -> {
                val m = args as Map<*, *>
                KeyboardPrefs.put(prefs, m["key"] as String, m["value"])
                return null
            }
            "commit" -> {
                ic?.commitText(args as String, 1)
                return capsMode()
            }
            "delete" -> {
                deleteBackward()
                return capsMode()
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
            "swipeDelete" -> {
                swipeDelete(args as Int)
                return null
            }
            "swipeDeleteEnd" -> {
                val commit = args == true
                if (swipeAnchor >= 0) {
                    if (commit && selStart != selEnd) ic?.commitText("", 1) else ic?.setSelection(swipeAnchor, swipeAnchor)
                }
                swipeAnchor = -1
                return capsMode()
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

    private fun sendShifted(code: Int) {
        val ic = currentInputConnection ?: return
        val t = android.os.SystemClock.uptimeMillis()
        val meta = KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON
        ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
        ic.sendKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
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
        var text = raw.trim()
        if (text.isEmpty()) return
        val before = ic.getTextBeforeCursor(1, 0)?.toString() ?: ""
        if (capsMode() != 0) {
            val turkish = !prefs.getString("voiceLang", "tr-TR")!!.startsWith("en")
            val first = text.substring(0, 1)
            val up = if (turkish) first.uppercase(java.util.Locale.forLanguageTag("tr")) else first.uppercase()
            text = up + text.substring(1)
        }
        if (before.isNotEmpty() && !before[0].isWhitespace()) text = " $text"
        ic.commitText(text, 1)
    }

    private fun imePicker() {
        (getSystemService(INPUT_METHOD_SERVICE) as android.view.inputmethod.InputMethodManager).showInputMethodPicker()
    }

    private fun deleteBackward() {
        val ic = currentInputConnection ?: return
        val selected = ic.getSelectedText(0)
        when {
            !selected.isNullOrEmpty() -> ic.commitText("", 1)
            ic.getTextBeforeCursor(1, 0).isNullOrEmpty() ->
                // Nothing we can see before the cursor: let the app decide (chips, terminals…).
                sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
            else -> ic.deleteSurroundingTextInCodePoints(1, 0)
        }
    }

    private fun enter() {
        val info = currentInputEditorInfo ?: return
        val ic = currentInputConnection ?: return
        val action = info.imeOptions and EditorInfo.IME_MASK_ACTION
        val multiLine = info.inputType and InputType.TYPE_TEXT_FLAG_MULTI_LINE != 0
        val noAction = info.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION != 0
        if (multiLine || noAction || action == EditorInfo.IME_ACTION_NONE || action == EditorInfo.IME_ACTION_UNSPECIFIED) {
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
            multiLine || noAction -> "newline"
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
        return mapOf(
            "kind" to kind,
            "multiLine" to multiLine,
            "voiceReady" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && VoiceInput.hasPermission(this) &&
                SpeechRecognizer.isOnDeviceRecognitionAvailable(this)),
            "enter" to enterAction,
            "password" to password,
            "caps" to capsMode(),
            "canSwitch" to (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || shouldOfferSwitchingToNextInputMethod()),
            "prefs" to KeyboardPrefs.toMap(this, prefs),
        )
    }

    private fun feedback(kind: String) {
        if (prefs.getBoolean("vibrate", true)) vibrate()
        if (prefs.getBoolean("sound", false)) {
            val fx = when (kind) {
                "delete" -> AudioManager.FX_KEYPRESS_DELETE
                "space" -> AudioManager.FX_KEYPRESS_SPACEBAR
                "enter" -> AudioManager.FX_KEYPRESS_RETURN
                else -> AudioManager.FX_KEYPRESS_STANDARD
            }
            (getSystemService(Context.AUDIO_SERVICE) as AudioManager).playSoundEffect(fx, -1f)
        }
    }

    private fun vibrate() {
        val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return
        val strength = prefs.getInt("vibrateMs", 12).coerceIn(5, 60)
        vibrator.vibrate(VibrationEffect.createOneShot(strength.toLong(), VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()
}

/** The system wraps the input view in WRAP_CONTENT; this keeps the keyboard at the height Dart asks for. */
class FixedHeightFrame(context: Context) : FrameLayout(context) {
    var heightPx = 0

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(heightPx, MeasureSpec.EXACTLY))
    }
}
