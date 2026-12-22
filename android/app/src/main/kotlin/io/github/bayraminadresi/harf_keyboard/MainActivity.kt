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
                "learnedList" -> result.success(WordStore.list(this).map { listOf(it.first, it.second) })
                "forgetLearned" -> {
                    WordStore.forget(this, call.argument<List<String>>("words") ?: emptyList())
                    result.success(null)
                }
                "backup" -> pickFile(
                    result,
                    Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/json")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")),
                    BACKUP,
                )
                // File managers disagree on the type of a .json file, so any file can be picked; it is checked.
                "restore" -> pickFile(result, Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*"), RESTORE)
                "exportLearned" -> result.success(exportLearned())
                "clearLearned" -> {
                    WordStore.clear(this)
                    result.success(null)
                }
                "shareText" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                    startActivity(Intent.createChooser(send, null))
                    result.success(true)
                }
                "shareApk" -> result.success(shareApk(call.argument<String>("name") ?: "QuietKeys.apk"))
                "takeVoiceSetup" -> {
                    result.success(voiceSetupPending)
                    voiceSetupPending = false
                }
                "setPref" -> {
                    KeyboardPrefs.put(prefs, call.argument<String>("key")!!, call.argument<Any>("value"))
                    result.success(null)
                }
                "imeStatus" -> result.success(imeStatus())
                "previewVibrate" -> {
                    Haptics.play(
                        this,
                        call.argument<String>("style") ?: Haptics.DEFAULT,
                        call.argument<Number>("strength")?.toInt() ?: Haptics.DEFAULT_STRENGTH,
                        call.argument<Number>("length")?.toInt() ?: Haptics.DEFAULT_LENGTH,
                    )
                    result.success(null)
                }
                "ownSelection" -> {
                    // Where the text selected in this app's own box is, for the dust.
                    val at = IntArray(2)
                    window.decorView.getLocationOnScreen(at)
                    DustOverlay.ownText = call.argument<String>("text")
                    DustOverlay.ownLines = call.argument<List<Map<String, Any>>>("lines").orEmpty().map {
                        fun px(key: String) = (it[key] as Number).toFloat()
                        DustOverlay.Line(it["text"] as String, at[0] + px("x"), at[1] + px("top"), px("h"))
                    }
                    result.success(null)
                }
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
                // Whether the red lines come from Quiet Keys, which opens no box when a word is tapped.
                "spellStatus" -> result.success(
                    if (android.os.Build.VERSION.SDK_INT < 31) "unsupported"
                    else getSystemService(android.view.textservice.TextServicesManager::class.java).let {
                        when {
                            !it.isSpellCheckerEnabled -> "off"
                            it.currentSpellCheckerInfo?.packageName == packageName -> "ours"
                            else -> "other"
                        }
                    }
                )
                "openSpellSettings" -> {
                    val direct = Intent().setClassName("com.android.settings", "com.android.settings.Settings\$SpellCheckersSettingsActivity")
                    runCatching { startActivity(direct) }.onFailure { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
                    result.success(null)
                }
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

    private var pendingFile: MethodChannel.Result? = null

    /** Android's own file screen: the person chooses the place, so no storage permission is needed. */
    private fun pickFile(result: MethodChannel.Result, intent: Intent, code: Int) {
        pendingFile?.success(mapOf("status" to "cancelled"))
        pendingFile = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent.addCategory(Intent.CATEGORY_OPENABLE), code)
        } catch (_: android.content.ActivityNotFoundException) {
            pendingFile = null
            result.success(mapOf("status" to "failed"))
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != BACKUP && requestCode != RESTORE) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingFile
        pendingFile = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result?.success(mapOf("status" to "cancelled"))
            return
        }
        Thread {
            val answer: Map<String, Any> = runCatching {
                if (requestCode == BACKUP) {
                    val text = Backup.write(this)
                    // "wt": a longer file that was there before leaves no tail behind.
                    contentResolver.openOutputStream(uri, "wt")!!.use { it.write(text.toByteArray()) }
                    mapOf("status" to "ok")
                } else {
                    val bytes = contentResolver.openInputStream(uri)!!.use { input ->
                        val out = java.io.ByteArrayOutputStream()
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            if (out.size() > MAX_BACKUP) return@runCatching mapOf("status" to "invalid")
                        }
                        out.toByteArray()
                    }
                    Backup.read(this, String(bytes))?.plus("status" to "ok") ?: mapOf("status" to "invalid")
                }
            }.getOrDefault(mapOf("status" to "failed"))
            runOnUiThread { result?.success(answer) }
        }.start()
    }

    private var pendingMic: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private var voiceSetupPending = false

    /** Saves the learned words to Downloads/QuietKeys-words.txt; returns the file name, or null. */
    private fun exportLearned(): String? = runCatching {
        val name = "QuietKeys-words.txt"
        val resolver = contentResolver
        val downloads = android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI
        // Replace an earlier export of this app rather than piling up "(1)", "(2)" copies.
        resolver.delete(
            downloads,
            "${android.provider.MediaStore.MediaColumns.DISPLAY_NAME} = ?",
            arrayOf(name)
        )
        val values = android.content.ContentValues().apply {
            put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "text/plain")
        }
        val uri = resolver.insert(downloads, values) ?: return null
        resolver.openOutputStream(uri)?.use { it.write(WordStore.export(this).toByteArray()) } ?: return null
        name
    }.getOrNull()

    /**
     * Diagnostics, started over adb: recognizes `voice_test.pcm` (16 kHz mono PCM) from the
     * app's own external files folder and writes the text to the log (tag QuietKeysVoice).
     */
    private fun voiceSelfTest(intent: Intent?) {
        // Only in debug builds: release builds ignore it.
        if ((applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) == 0) return
        val lang = intent?.getStringExtra("voiceSelfTest") ?: return
        val file = java.io.File(getExternalFilesDir(null), (intent.getStringExtra("file") ?: "voice_test") + ".pcm")
        VoiceInput.plain = intent.getBooleanExtra("plain", false)
        VoiceInput.hang = intent.getBooleanExtra("hang", false)
        if (!file.exists()) return
        val started = android.os.SystemClock.elapsedRealtime()
        VoiceInput(this, object : VoiceInput.Events {
            override fun onLevel(level: Float) {}
            override fun onText(finalText: String, partial: String) =
                android.util.Log.i("QuietKeysVoice", "text final=[$finalText] partial=[$partial]").let {}
            override fun onDone(text: String) =
                android.util.Log.i("QuietKeysVoice", "DONE after ${android.os.SystemClock.elapsedRealtime() - started} ms: [$text]").let {}
            override fun onError(code: String) = android.util.Log.i("QuietKeysVoice", "ERROR $code").let {}
        }).startFromFile(lang, file)
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        voiceSelfTest(intent)
    }

    /** The keyboard's voice panel sent the person here to set voice typing up. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        voiceSelfTest(intent)
        if (intent.getBooleanExtra(EXTRA_VOICE_SETUP, false)) channel?.invokeMethod("voiceSetup", null)
    }

    companion object {
        const val EXTRA_VOICE_SETUP = "voiceSetup"
        private const val BACKUP = 21
        private const val RESTORE = 22
        private const val MAX_BACKUP = 30 * 1024 * 1024
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7) {
            pendingMic?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingMic = null
        }
    }

    /**
     * Sends the installed app itself, so it can go to a phone nearby without internet
     * (Quick Share, Bluetooth). The APK is copied to the cache and shared through a FileProvider.
     */
    private fun shareApk(name: String): Boolean = runCatching {
        val dir = java.io.File(cacheDir, "apk").apply { deleteRecursively(); mkdirs() }
        val target = java.io.File(dir, name)
        java.io.File(applicationInfo.sourceDir).copyTo(target, overwrite = true)
        val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.files", target)
        val send = Intent(Intent.ACTION_SEND)
            .setType("application/vnd.android.package-archive")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(Intent.createChooser(send, null))
        true
    }.getOrDefault(false)

    private fun imeStatus(): Map<String, Boolean> {
        val imm = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
        val enabled = imm.enabledInputMethodList.any { it.packageName == packageName }
        val current = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD) ?: ""
        return mapOf("enabled" to enabled, "selected" to current.startsWith("$packageName/"))
    }
}
