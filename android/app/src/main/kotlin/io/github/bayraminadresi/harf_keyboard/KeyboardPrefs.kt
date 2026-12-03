package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.content.SharedPreferences

/**
 * Keyboard settings, shared by the settings app and the keyboard service.
 * Both Flutter engines read and write them through their method channel, so there is one
 * source of truth and the keyboard hears about changes at once.
 */
object KeyboardPrefs {
    private const val FILE = "harf_prefs"

    fun of(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun toMap(prefs: SharedPreferences): Map<String, Any?> = HashMap(prefs.all)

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
