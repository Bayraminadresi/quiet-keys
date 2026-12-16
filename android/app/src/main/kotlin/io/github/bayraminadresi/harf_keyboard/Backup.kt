package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import org.json.JSONObject

/**
 * Settings, text shortcuts and learned words in one file, which the person saves where they
 * like and can bring back on this phone or another. The clipboard is left out.
 */
object Backup {
    private const val APP = "quiet-keys"
    private const val FORMAT = 1

    /** The settings that go into the file, and what each must be when it comes back. */
    private val FLAGS = setOf(
        "numberRow", "autoCaps", "doubleSpace", "vibrate", "sound", "autocorrect",
        "filterOffensive", "deleteDust", "clipHistory", "suggest", "glide",
    )
    private val NUMBERS = setOf("vibrateStrength", "vibrateLength", "keyHeightDp")
    private val CHOICES = mapOf(
        "layout" to Regex("[a-z]{1,10}"),
        "enabledLayouts" to Regex("[a-z,]{1,60}"),
        "theme" to Regex("system|light|dark"),
        "palette" to Regex("[A-Za-z0-9_]{1,30}"),
        "vibrateStyle" to Regex("[a-z]{1,20}"),
        "split" to Regex("off|sideways|always"),
        "keyHeight" to Regex("[sml]"),
        "voiceLang" to Regex("tr-TR|en-US"),
    )

    fun write(context: Context): String {
        val all = KeyboardPrefs.of(context).all
        val settings = JSONObject()
        for (k in FLAGS) (all[k] as? Boolean)?.let { settings.put(k, it) }
        for (k in NUMBERS) (all[k] as? Number)?.let { settings.put(k, it.toDouble()) }
        for (k in CHOICES.keys) (all[k] as? String)?.let { settings.put(k, it) }
        settings.put("lang", KeyboardPrefs.langChoice(context))
        return JSONObject()
            .put("app", APP)
            .put("format", FORMAT)
            .put("settings", settings)
            .put("shortcuts", shortcuts(all["shortcuts"] as? String))
            .put("words", WordStore.toJson(context))
            .toString()
    }

    /**
     * Brings [text] back: settings are set as in the file, shortcuts and words are added to the
     * ones here. Returns what came back, or null when the text is no Quiet Keys backup.
     */
    fun read(context: Context, text: String): Map<String, Any>? {
        val o = runCatching { JSONObject(text) }.getOrNull() ?: return null
        if (o.optString("app") != APP || o.optInt("format") !in 1..FORMAT) return null
        val prefs = KeyboardPrefs.of(context)
        val s = o.optJSONObject("settings") ?: JSONObject()
        // A setting that is not in the file was never changed there: back to its default.
        if (s.length() > 0) for (k in FLAGS + NUMBERS + CHOICES.keys) if (!s.has(k)) KeyboardPrefs.put(prefs, k, null)
        for (k in FLAGS) (s.opt(k) as? Boolean)?.let { KeyboardPrefs.put(prefs, k, it) }
        for (k in NUMBERS) (s.opt(k) as? Number)?.let { if (it.toDouble() in 1.0..200.0) KeyboardPrefs.put(prefs, k, it.toDouble()) }
        for ((k, ok) in CHOICES) (s.opt(k) as? String)?.let { if (ok.matches(it)) KeyboardPrefs.put(prefs, k, it) }
        val mine = shortcuts(prefs.getString("shortcuts", null))
        val theirs = o.optJSONObject("shortcuts") ?: JSONObject()
        var count = 0
        for (k in theirs.keys()) {
            val v = theirs.opt(k) as? String ?: continue
            if (k.isBlank() || k.any { it.isWhitespace() } || v.isBlank()) continue
            mine.put(k, v)
            count++
        }
        if (count > 0) KeyboardPrefs.put(prefs, "shortcuts", mine.toString())
        val words = WordStore.addJson(context, o.optJSONObject("words") ?: JSONObject())
        val lang = s.optString("lang")
        if (lang in setOf("system", "en", "tr") && lang != KeyboardPrefs.langChoice(context)) KeyboardPrefs.setLang(context, prefs, lang)
        return mapOf("shortcuts" to count, "words" to words)
    }

    private fun shortcuts(raw: String?): JSONObject =
        raw?.let { runCatching { JSONObject(it) }.getOrNull() } ?: JSONObject()
}
