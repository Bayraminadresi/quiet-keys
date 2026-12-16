package io.github.bayraminadresi.harf_keyboard

import android.content.SharedPreferences
import org.json.JSONObject
import java.util.Locale

/** Small text helpers for the keyboard: emoji for words, text shortcuts and spoken punctuation. */
object TextTools {
    private val TR: Locale = Locale.forLanguageTag("tr")

    // ------------------------------------------------------------ emoji for words

    /** A few emoji per everyday word (lower case, Turkish and English). */
    private val EMOJI: Map<String, List<String>> = buildMap {
        fun add(emoji: String, vararg words: String) {
            for (w in words) put(w, (get(w) ?: emptyList()) + emoji)
        }
        add("❤️", "kalp", "aşk", "aşkım", "seviyorum", "sevgiler", "canım", "heart", "love")
        add("😍", "aşığım", "bayıldım", "harika", "amazing")
        add("😂", "haha", "hahaha", "güldüm", "komik", "lol", "funny", "kahkaha")
        add("😊", "mutlu", "mutluyum", "sevindim", "happy", "güzel")
        add("😢", "üzgün", "üzgünüm", "üzüldüm", "ağlıyorum", "sad")
        add("😡", "kızgın", "sinirliyim", "sinir", "angry")
        add("😮", "vay", "şaşırdım", "wow")
        add("😴", "uyku", "uykum", "uyuyorum", "yorgunum", "sleep", "sleepy")
        add("🤔", "düşünüyorum", "hmm", "acaba", "think")
        add("👍", "tamam", "tamamdır", "olur", "peki", "ok", "okay", "anlaştık")
        add("👏", "bravo", "tebrikler", "helal", "congratulations", "congrats")
        add("🙏", "teşekkürler", "teşekkür", "sağol", "sağ", "inşallah", "amin", "lütfen", "thanks", "please")
        add("🎉", "tebrikler", "kutlu", "yaşasın", "party", "congratulations")
        add("🎂", "doğum", "pasta", "birthday", "cake")
        add("🎁", "hediye", "gift")
        add("☕", "kahve", "coffee")
        add("🍵", "çay", "tea")
        add("🍕", "pizza")
        add("🍔", "hamburger", "burger")
        add("🍽️", "yemek", "akşam", "food", "dinner")
        add("💧", "su", "water")
        add("🌹", "gül", "rose")
        add("🌸", "çiçek", "bahar", "flower")
        add("☀️", "güneş", "günaydın", "sun", "morning")
        add("🌙", "gece", "geceler", "ay", "night")
        add("🌧️", "yağmur", "rain")
        add("❄️", "kar", "soğuk", "snow", "cold")
        add("🔥", "ateş", "sıcak", "süper", "fire", "hot")
        add("⭐", "yıldız", "star")
        add("🏠", "ev", "evdeyim", "home")
        add("🚗", "araba", "yoldayım", "car")
        add("✈️", "uçak", "tatil", "flight", "plane")
        add("📞", "ara", "telefon", "arar", "call", "phone")
        add("📷", "fotoğraf", "photo")
        add("💪", "güçlü", "spor", "strong")
        add("⚽", "maç", "futbol", "football", "soccer")
        add("🎵", "müzik", "şarkı", "music", "song")
        add("📚", "kitap", "ders", "book")
        add("💰", "para", "money")
        add("🕌", "cami", "namaz", "cuma", "cumalar")
        add("🤲", "dua", "allah", "rabbim")
        add("🌙", "ramazan", "kandil", "kandiliniz")
        add("🐱", "kedi", "cat")
        add("🐶", "köpek", "dog")
        add("👋", "merhaba", "selam", "hello", "hi", "bye")
        add("😘", "öptüm", "öpüyorum", "kiss")
        add("🤗", "sarıldım", "hug")
        add("😎", "havalı", "cool")
        add("🥳", "kutlama", "celebrate")
        add("🤒", "hasta", "hastayım", "sick")
        add("👌", "mükemmel", "perfect")
        add("✅", "bitti", "tamamlandı", "done")
    }

    fun emojiFor(word: String): List<String> = EMOJI[word.lowercase(TR)] ?: emptyList()

    fun isEmoji(s: String): Boolean = s.isNotEmpty() && !s[0].isLetterOrDigit() && s.codePointAt(0) > 0x2000

    // ------------------------------------------------------------ capitals

    /** The next way to write selected text: lower case → First Letters → CAPITALS → lower case. */
    fun nextCase(text: String, turkish: Boolean): String {
        val loc = if (turkish) TR else Locale.ENGLISH
        val low = text.lowercase(loc)
        val up = text.uppercase(loc)
        val title = StringBuilder(low.length)
        for (ch in low) {
            val inside = title.isNotEmpty() && (title.last().isLetter() || title.last() in "'’")
            title.append(if (ch.isLetter() && !inside) ch.toString().uppercase(loc) else ch)
        }
        return when (text) {
            up -> low
            low -> title.toString()
            title.toString() -> up
            else -> low
        }
    }

    // ------------------------------------------------------------ text shortcuts

    /** Shortcut (lower case) → the text it stands for, from the "shortcuts" preference (JSON). */
    fun shortcuts(prefs: SharedPreferences): Map<String, String> {
        val raw = prefs.getString("shortcuts", null) ?: return emptyMap()
        return runCatching {
            val o = JSONObject(raw)
            buildMap { for (k in o.keys()) put(k.lowercase(TR), o.getString(k)) }
        }.getOrDefault(emptyMap())
    }

    // ------------------------------------------------------------ spoken punctuation

    private val TR_COMMANDS = listOf(
        "yeni paragraf" to "\n\n",
        "yeni satır" to "\n",
        "alt satır" to "\n",
        "noktalı virgül" to ";",
        "iki nokta üst üste" to ":",
        "iki nokta" to ":",
        "soru işareti" to "?",
        "ünlem işareti" to "!",
        "ünlem" to "!",
        "virgül" to ",",
        "nokta" to ".",
    )
    private val EN_COMMANDS = listOf(
        "new paragraph" to "\n\n",
        "new line" to "\n",
        "semicolon" to ";",
        "colon" to ":",
        "question mark" to "?",
        "exclamation mark" to "!",
        "exclamation point" to "!",
        "comma" to ",",
        "full stop" to ".",
        "period" to ".",
    )

    /** Whether the dictated text ends with the spoken words for a full stop. */
    fun saysFullStop(raw: String, turkish: Boolean): Boolean {
        val end = raw.trim().trimEnd('.').lowercase(if (turkish) TR else Locale.ENGLISH)
        return if (turkish) end.endsWith(" nokta") else end.endsWith(" full stop") || end.endsWith(" period")
    }

    /**
     * A single dictated sentence goes in without its full stop, as people type short messages;
     * a question or exclamation mark stays, and so do the full stops of several sentences.
     */
    fun voiceSentence(text: String): String {
        if (!text.endsWith('.') || text.endsWith("..")) return text
        val body = text.dropLast(1)
        // Inside the text a sentence ends with a mark and a space (not "9.30"), or with a new line.
        // and not "Dr. Ahmet" or "3. kat".
        val several = Regex("(\\S*)([.!?…])\\s").findAll(body).any { m ->
            val word = m.groupValues[1].lowercase(TR)
            m.groupValues[2] != "." || !(word.isNotEmpty() && word.all { it.isDigit() } || word in SHORT_FORMS)
        }
        return if (several || '\n' in body) text else body.trimEnd()
    }

    private val SHORT_FORMS = setOf("dr", "prof", "doç", "av", "sn", "öğr", "yrd", "cad", "sok", "mah", "no", "tel", "mr", "mrs", "ms", "st")

    /**
     * Turns spoken punctuation into marks: "merhaba virgül nasılsın soru işareti" →
     * "merhaba, nasılsın?". Marks stick to the word before them; a sentence or line that
     * starts after them gets a capital.
     */
    fun voiceCommands(text: String, turkish: Boolean): String {
        if (text.isBlank()) return text
        val loc = if (turkish) TR else Locale.ENGLISH
        val commands = if (turkish) TR_COMMANDS else EN_COMMANDS
        var s = " $text "
        for ((phrase, mark) in commands) {
            val re = Regex("(?iu)(?<=\\s)" + Regex.escape(phrase) + "(?=[\\s.,!?;:]|$)")
            s = re.replace(s) { "\u0000$mark\u0000" }
        }
        // Attach marks: no space before them; one space after (none after a line break).
        s = s.replace(Regex("\\s*\u0000([.,!?;:])\u0000\\s*"), "$1 ")
        s = s.replace(Regex("[ \\t]*\u0000(\n+)\u0000[ \\t]*"), "$1")
        s = s.replace("\u0000", "").trim(' ')
        // Capital after . ! ? and new lines.
        val out = StringBuilder(s.length)
        var cap = false
        for (ch in s) {
            if (cap && ch.isLetter()) {
                out.append(ch.toString().uppercase(loc))
                cap = false
            } else {
                out.append(ch)
                if (ch == '.' || ch == '!' || ch == '?' || ch == '\n') cap = true
                else if (!ch.isWhitespace()) cap = false
            }
        }
        return out.toString()
    }
}
