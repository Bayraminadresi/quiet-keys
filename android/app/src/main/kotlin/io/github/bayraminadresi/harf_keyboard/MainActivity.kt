package io.github.bayraminadresi.harf_keyboard

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Settings app: setup steps, layout choice and options. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val prefs = KeyboardPrefs.of(this)
        voiceSetupPending = intent?.getBooleanExtra(EXTRA_VOICE_SETUP, false) == true
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "harf/app")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPrefs" -> result.success(KeyboardPrefs.toMap(this, prefs))
                "setLang" -> {
                    KeyboardPrefs.setLang(this, prefs, call.argument<String>("lang") ?: "system")
                    result.success(KeyboardPrefs.toMap(this, prefs))
                }
                "learnedCount" -> result.success(WordStore.size(this))
                "clearLearned" -> {
                    WordStore.clear(this)
                    result.success(null)
                }
                "takeVoiceSetup" -> {
                    result.success(voiceSetupPending)
                    voiceSetupPending = false
                }
                "setPref" -> {
                    KeyboardPrefs.put(prefs, call.argument<String>("key")!!, call.argument<Any>("value"))
                    result.success(null)
                }
                "imeStatus" -> result.success(imeStatus())
                "openImeSettings" -> {
                    startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                "voiceStatus" -> VoiceInput.status(this, call.argument<String>("lang") ?: "tr-TR") { result.success(it) }
                "requestMic" -> {
                    pendingMic = result
                    requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 7)
                }
                "downloadPack" -> result.success(VoiceInput.downloadPack(this, call.argument<String>("lang") ?: "tr-TR"))
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                    result.success(null)
                }
                "showImePicker" -> {
                    (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private var pendingMic: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var voiceSetupPending = false

    /** The keyboard's voice panel sent the person here to set voice typing up. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra(EXTRA_VOICE_SETUP, false)) channel?.invokeMethod("voiceSetup", null)
    }

    companion object {
        const val EXTRA_VOICE_SETUP = "voiceSetup"
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7) {
            pendingMic?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingMic = null
        }
    }

    private fun imeStatus(): Map<String, Boolean> {
        val imm = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
        val enabled = imm.enabledInputMethodList.any { it.packageName == packageName }
        val current = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD) ?: ""
        return mapOf("enabled" to enabled, "selected" to current.startsWith("$packageName/"))
    }
}
