package io.github.bayraminadresi.harf_keyboard

import android.content.Intent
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "harf/app").setMethodCallHandler { call, result ->
            when (call.method) {
                "getPrefs" -> result.success(KeyboardPrefs.toMap(prefs))
                "setPref" -> {
                    KeyboardPrefs.put(prefs, call.argument<String>("key")!!, call.argument<Any>("value"))
                    result.success(null)
                }
                "imeStatus" -> result.success(imeStatus())
                "openImeSettings" -> {
                    startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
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

    private fun imeStatus(): Map<String, Boolean> {
        val imm = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
        val enabled = imm.enabledInputMethodList.any { it.packageName == packageName }
        val current = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD) ?: ""
        return mapOf("enabled" to enabled, "selected" to current.startsWith("$packageName/"))
    }
}
