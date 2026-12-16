package io.github.bayraminadresi.harf_keyboard

import android.app.LocaleManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Resources
import android.os.Build
import android.os.LocaleList

/**
 * Keyboard settings, shared by the settings app and the keyboard service.
 * Both Flutter engines read and write them through their method channel, so there is one
 * source of truth and the keyboard hears about changes at once.
 */
object KeyboardPrefs {
    private const val FILE = "harf_prefs"
    private const val LANG = "lang"

    fun of(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** Stored settings plus the app language: `langChoice` (system | en | tr) and `uiLang` (en | tr). */
    fun toMap(context: Context, prefs: SharedPreferences): Map<String, Any?> {
        val m = HashMap<String, Any?>(prefs.all)
        val choice = langChoice(context, prefs)
        m["langChoice"] = choice
        m["uiLang"] = if (choice == "system") systemLang() else choice
        return m
    }

    /**
     * On Android 13+ the per-app language in Android's own settings is the truth, so a change
     * made there shows up here too. Older versions keep the choice in our preferences.
     */
    private fun langChoice(context: Context, prefs: SharedPreferences): String {
        if (Build.VERSION.SDK_INT >= 33) {
            val app = context.getSystemService(LocaleManager::class.java).applicationLocales
            return if (app.isEmpty) "system" else norm(app[0].language)
        }
        return when (val p = prefs.getString(LANG, null)) {
            "en", "tr" -> p
            else -> "system"
        }
    }

    /** Sets the app language: `system`, `en` or `tr`. */
    fun setLang(context: Context, prefs: SharedPreferences, choice: String) {
        prefs.edit().putString(LANG, choice).apply()
        if (Build.VERSION.SDK_INT >= 33) {
            context.getSystemService(LocaleManager::class.java).applicationLocales =
                if (choice == "system") LocaleList.getEmptyLocaleList() else LocaleList.forLanguageTags(choice)
        }
    }

    private fun systemLang(): String = norm(Resources.getSystem().configuration.locales[0].language)

    private fun norm(lang: String): String = if (lang == "tr") "tr" else "en"

    fun langChoice(context: Context): String = langChoice(context, of(context))

    fun put(prefs: SharedPreferences, key: String, value: Any?) {
        val e = prefs.edit()
        when (value) {
            null -> e.remove(key)
            is Boolean -> e.putBoolean(key, value)
            is Int -> e.putInt(key, value)
            is Long -> e.putLong(key, value)
            is Double -> e.putFloat(key, value.toFloat())
            is Float -> e.putFloat(key, value)
            else -> e.putString(key, value.toString())
        }
        e.apply()
    }
}
