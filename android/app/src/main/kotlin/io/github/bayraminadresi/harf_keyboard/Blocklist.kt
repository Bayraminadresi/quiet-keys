package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import java.util.Locale

/**
 * Offensive words, kept out of suggestions, learning and voice typing while "Hide offensive
 * words" is on (the default). The list is in assets/blocked.txt; a trailing * there blocks
 * every word that starts with it, so Turkish suffixes are covered too.
 * What the person types by hand is never changed.
 */
object Blocklist {
    private val TR: Locale = Locale.forLanguageTag("tr")

    @Volatile var enabled = true
    private var exact: Set<String> = emptySet()
    private var prefixes: List<String> = emptyList()
    private var loaded = false

    @Synchronized
    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val lines = runCatching {
            context.assets.open("blocked.txt").bufferedReader().readLines()
        }.getOrDefault(emptyList()).map { it.trim().lowercase(TR) }.filter { it.isNotEmpty() && !it.startsWith("#") }
        exact = lines.filter { !it.endsWith("*") }.toHashSet()
        prefixes = lines.filter { it.endsWith("*") }.map { it.dropLast(1) }
    }

    /** The word (any case, with or without a suffix after an apostrophe) is on the list. */
    fun isBlocked(word: String): Boolean {
        if (!enabled || word.isEmpty()) return false
        val w = word.lowercase(TR).substringBefore('\'').substringBefore('’')
        return w in exact || prefixes.any { w.startsWith(it) }
    }

    private val WORD = Regex("[\\p{L}*][\\p{L}'’*]*")

    /** Dictated text without the blocked words, nor the ones the recognizer masked ("f***"). */
    fun clean(text: String): String {
        if (!enabled || text.isEmpty()) return text
        val out = WORD.replace(text) { m ->
            val w = m.value
            if ('*' in w || isBlocked(w)) "\u0000" else w
        }
        if ('\u0000' !in out) return text
        return out
            .replace(Regex("[ \t]*\u0000[ \t]*"), " ")
            .replace(Regex(" {2,}"), " ")
            .replace(Regex(" ([.,!?;:])"), "$1")
    }
}
