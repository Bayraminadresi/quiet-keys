package io.github.bayraminadresi.harf_keyboard

import android.os.Build
import android.service.textservice.SpellCheckerService
import android.view.textservice.SuggestionsInfo
import android.view.textservice.TextInfo

/**
 * Draws the red line under misspelled words, and nothing more: it asks Android not to open the
 * box with "Add to dictionary" and "Delete" when such a word is tapped, so that the person can
 * put the cursor there and fix the word. Everything happens on the phone.
 */
class SpellService : SpellCheckerService() {
    override fun onCreate() {
        super.onCreate()
        Thread {
            Blocklist.load(this)
            WordStore.warm(this)
        }.start()
    }

    override fun createSession(): Session = Checker()

    private inner class Checker : Session() {
        override fun onCreate() {}

        override fun onGetSuggestions(textInfo: TextInfo, suggestionsLimit: Int): SuggestionsInfo {
            // Before Android 12 the box cannot be kept away: leave the words alone there.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return SuggestionsInfo(0, NONE)
            val word = textInfo.text ?: return SuggestionsInfo(0, NONE)
            val turkish = KeyboardPrefs.of(this@SpellService).getString("layout", "f") != "q"
            // The English list is small: there, only words that have a likely correction.
            val wrong = WordStore.looksWrong(this@SpellService, word) &&
                (turkish || WordStore.correction(this@SpellService, word, "en") != null)
            if (!wrong) return SuggestionsInfo(SuggestionsInfo.RESULT_ATTR_IN_THE_DICTIONARY, NONE)
            return SuggestionsInfo(
                SuggestionsInfo.RESULT_ATTR_LOOKS_LIKE_TYPO or SuggestionsInfo.RESULT_ATTR_DONT_SHOW_UI_FOR_SUGGESTIONS,
                NONE,
            )
        }
    }

    private companion object {
        val NONE = emptyArray<String>()
    }
}
