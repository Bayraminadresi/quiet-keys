package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors

/**
 * Words learned from what the person types, for the suggestion strip.
 *
 * Kept only in the app's private storage on this phone (the app has no internet permission
 * and is excluded from backups). Stores how often each word was typed and which word tends
 * to follow which, nothing else: no sentences, no fields, no apps.
 */
object WordStore {
    private val TR: Locale = Locale.forLanguageTag("tr")
    private const val FILE = "learned_words.tsv"
    private const val MAX_WORDS = 30000
    private const val KEEP_WORDS = 20000
    private const val MAX_NEXT = 24

    /** lower-case word → times typed */
    private val counts = HashMap<String, Int>()

    /** lower-case word → how it is written when it is not just lower case (names: "İstanbul") */
    private val forms = HashMap<String, String>()

    /** lower-case word → (following word → times) */
    private val next = HashMap<String, HashMap<String, Int>>()

    private var loaded = false

    /** Built-in common words per language ("tr", "en"), most frequent first; read from assets once. */
    private val dictionaries = HashMap<String, List<String>>()

    private fun dictionary(context: Context, lang: String): List<String> = dictionaries.getOrPut(lang) {
        runCatching {
            context.assets.open("words_$lang.txt").bufferedReader().readLines()
                .map { it.trim() }.filter { it.isNotEmpty() }.distinctBy { lower(it) }
        }.getOrDefault(emptyList())
    }
    private var unsaved = 0

    fun lower(s: String): String = s.lowercase(TR)

    /** Lower case without Turkish marks, so "selamu" still finds "selamünaleyküm". */
    fun fold(s: String): String {
        val b = StringBuilder(s.length)
        for (ch in lower(s)) b.append(
            when (ch) {
                'ç' -> 'c'; 'ğ' -> 'g'; 'ı' -> 'i'; 'ö' -> 'o'; 'ş' -> 's'; 'ü' -> 'u'
                'â' -> 'a'; 'î' -> 'i'; 'û' -> 'u'; 'ê' -> 'e'; '’' -> '\''
                else -> ch
            }
        )
        return b.toString()
    }

    /** Unmarked spellings already worked out, so typing does not redo them for every word. */
    private val folded = HashMap<String, String>()

    /** [word] (lower case) continues [prefix] (lower case), exactly or ignoring Turkish marks. */
    private fun continues(word: String, prefix: String, foldedPrefix: String): Boolean =
        word.length > prefix.length &&
            (word.startsWith(prefix) || folded.getOrPut(word) { fold(word) }.startsWith(foldedPrefix))

    /** Writes in the background, one after another, so the keys never wait for the file. */
    private val writer = Executors.newSingleThreadExecutor { r -> Thread(r, "learned-words").apply { isDaemon = true } }

    /** Bumped by [clear], so a write that was already waiting does not bring the words back. */
    private var generation = 0

    /**
     * Reads everything typing needs (learned words, both word lists) ahead of time, off the
     * keys' thread: the first key after the phone starts would otherwise wait for it.
     */
    @Synchronized
    fun warm(context: Context) {
        load(context)
        forgetListed(context)
        for (lang in listOf("tr", "en")) dict(context, lang).rank.keys.forEach { k -> folded.getOrPut(k) { fold(k) } }
        for (k in counts.keys) folded.getOrPut(k) { fold(k) }
        learnedByFold()
    }

    @Synchronized
    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val f = File(context.filesDir, FILE)
        if (!f.exists()) return
        runCatching {
            f.forEachLine { line ->
                val p = line.split('\t')
                when {
                    p.size == 3 && p[0] == "w" -> counts[p[1]] = p[2].toIntOrNull() ?: 1
                    p.size == 3 && p[0] == "f" -> forms[p[1]] = p[2]
                    p.size == 4 && p[0] == "n" -> next.getOrPut(p[1]) { HashMap() }[p[2]] = p[3].toIntOrNull() ?: 1
                }
            }
        }
    }

    /** Saves what was learned; the copy is taken now, the file is written in the background. */
    @Synchronized
    fun save(context: Context) {
        if (unsaved == 0) return
        unsaved = 0
        val c = HashMap(counts)
        val f = HashMap(forms)
        val n = HashMap<String, Map<String, Int>>(next.size)
        for ((a, m) in next) n[a] = HashMap(m)
        val g = generation
        val dir = context.filesDir
        writer.execute {
            val tmp = File(dir, "$FILE.tmp")
            runCatching {
                tmp.bufferedWriter().use { w ->
                    for ((k, v) in c) w.append("w\t").append(k).append('\t').append(v.toString()).append('\n')
                    for ((k, v) in f) w.append("f\t").append(k).append('\t').append(v).append('\n')
                    for ((a, m) in n) for ((b, v) in m) {
                        w.append("n\t").append(a).append('\t').append(b).append('\t').append(v.toString()).append('\n')
                    }
                }
                synchronized(this) { if (g == generation) tmp.renameTo(File(dir, FILE)) else tmp.delete() }
            }
        }
    }

    /**
     * The learned words as text, most used first: "word<TAB>count" per line, written the way the
     * person writes them. Offensive words stay out. For adding them to the built-in lists.
     */
    @Synchronized
    fun export(context: Context): String {
        load(context)
        return counts.entries
            .filter { !Blocklist.isBlocked(it.key) }
            .sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key })
            .joinToString("") { "${forms[it.key] ?: it.key}\t${it.value}\n" }
    }

    @Synchronized
    fun size(context: Context): Int {
        load(context)
        return counts.size
    }

    @Synchronized
    fun clear(context: Context) {
        counts.clear()
        learnedFold = null
        forms.clear()
        next.clear()
        loaded = true
        unsaved = 0
        generation++
        File(context.filesDir, FILE).delete()
    }

    /**
     * Forgets the words in Android/data/<app>/files/forget.txt (one per line), then deletes the
     * file. Only the app itself and a computer connected with USB debugging can put it there.
     */
    private fun forgetListed(context: Context) {
        val f = File(context.getExternalFilesDir(null) ?: return, "forget.txt")
        if (!f.exists()) return
        runCatching {
            val gone = f.readLines().map { lower(it.trim()) }.filter { it.isNotEmpty() }.toHashSet()
            counts.keys.removeAll(gone)
            forms.keys.removeAll(gone)
            next.keys.removeAll(gone)
            for (m in next.values) m.keys.removeAll(gone)
            gone.forEach { folded.remove(it) }
            learnedFold = null
            unsaved++
            save(context)
        }
        f.delete()
    }

    /** Forgets one word (long press on a suggestion). */
    @Synchronized
    fun forget(context: Context, word: String) {
        val k = lower(word)
        counts.remove(k)
        forms.remove(k)
        learnedFold = null
        next.remove(k)
        for (m in next.values) m.remove(k)
        unsaved++
        save(context)
    }

    /**
     * Learns [word], typed after [prev] (null at the start of a sentence or after punctuation).
     * [sentenceStart] tells a capital that only starts a sentence from a name's capital.
     */
    @Synchronized
    fun learn(context: Context, prev: String?, word: String, sentenceStart: Boolean) {
        if (!isWord(word) || Blocklist.isBlocked(word)) return
        load(context)
        val k = lower(word)
        if (!counts.containsKey(k)) learnedFold = null
        counts[k] = (counts[k] ?: 0) + 1
        if (word != k && !sentenceStart) forms[k] = word
        if (prev != null && isWord(prev) && !Blocklist.isBlocked(prev)) {
            val m = next.getOrPut(lower(prev)) { HashMap() }
            m[k] = (m[k] ?: 0) + 1
            if (m.size > MAX_NEXT) m.remove(m.minByOrNull { it.value }!!.key)
        }
        if (counts.size > MAX_WORDS) prune()
        if (++unsaved >= 20) save(context)
    }

    private fun prune() {
        learnedFold = null
        val keep = counts.entries.sortedByDescending { it.value }.take(KEEP_WORDS).map { it.key }.toHashSet()
        counts.keys.retainAll(keep)
        forms.keys.retainAll(keep)
        next.keys.retainAll(keep)
        for (m in next.values) m.keys.retainAll(keep)
    }

    /**
     * Up to [n] words: completions of [prefix] when something is typed, otherwise the words
     * that usually follow [prev]. Best first.
     */
    @Synchronized
    fun suggest(context: Context, prev: String?, prefix: String, lang: String = "tr", n: Int = 3): List<String> {
        load(context)
        val learned = learnedSuggest(prev, prefix, n)
        if (learned.size >= n) return learned
        // Fill up from the built-in word list: the keyboard's language first, then the other.
        val out = ArrayList(learned)
        val seen = learned.map { lower(it) }.toHashSet()
        val p = lower(prefix)
        val fp = fold(p)
        for (l in listOf(lang, if (lang == "tr") "en" else "tr")) {
            for (w in dictionary(context, l)) {
                if (out.size >= n) return out
                val k = lower(w)
                if (k in seen || !continues(k, p, fp) || Blocklist.isBlocked(k)) continue
                seen += k
                out += w
            }
            // With nothing typed, common words of the keyboard's own language only.
            if (p.isEmpty()) break
        }
        return out
    }

    private fun learnedSuggest(prev: String?, prefix: String, n: Int): List<String> {
        val after = prev?.let { next[lower(it)] }
        val ranked: List<String> = if (prefix.isEmpty()) {
            after?.entries?.sortedByDescending { it.value }?.map { it.key } ?: emptyList()
        } else {
            val p = lower(prefix)
            val fp = fold(p)
            counts.entries
                .filter { continues(it.key, p, fp) }
                .sortedByDescending { it.value + 6 * (after?.get(it.key) ?: 0) }
                .map { it.key }
        }
        return ranked.filter { !Blocklist.isBlocked(it) }.take(n).map { forms[it] ?: it }
    }

    // ------------------------------------------------------------ autocorrect

    /** Built-in words of a language: lower case → rank (0 = most common) and → how it is written. */
    private class Dict(val rank: HashMap<String, Int>, val shown: HashMap<String, String>, val byFold: HashMap<String, String>)

    private val dicts = HashMap<String, Dict>()

    private fun dict(context: Context, lang: String): Dict = dicts.getOrPut(lang) {
        val rank = HashMap<String, Int>()
        val shown = HashMap<String, String>()
        val byFold = HashMap<String, String>()
        dictionary(context, lang).forEachIndexed { i, w ->
            val k = lower(w)
            rank.putIfAbsent(k, i)
            shown.putIfAbsent(k, w)
            byFold.putIfAbsent(fold(k), k)
        }
        Dict(rank, shown, byFold)
    }

    /** Learned words by their unmarked spelling, most typed first; rebuilt after learning. */
    private var learnedFold: HashMap<String, String>? = null

    private fun learnedByFold(): HashMap<String, String> = learnedFold ?: HashMap<String, String>().also { m ->
        for ((k, v) in counts.entries.sortedByDescending { it.value }) m.putIfAbsent(fold(k), k)
        learnedFold = m
    }

    /** The word is one the keyboard knows: typed before or in a built-in list. */
    @Synchronized
    fun isKnown(context: Context, word: String): Boolean {
        load(context)
        val k = lower(word)
        return counts.containsKey(k) || dict(context, "tr").rank.containsKey(k) || dict(context, "en").rank.containsKey(k)
    }

    private const val LETTERS = "abcçdefgğhıijklmnoöprsştuüvyzqwx"

    /** Every spelling one slip away: a letter missing, extra, wrong, or two letters swapped. */
    private fun edits1(w: String): Set<String> {
        val out = HashSet<String>()
        for (i in 0..w.length) {
            if (i < w.length) out += w.removeRange(i, i + 1)
            if (i < w.length - 1) out += w.substring(0, i) + w[i + 1] + w[i] + w.substring(i + 2)
            for (c in LETTERS) {
                if (i < w.length && c != w[i]) out += w.substring(0, i) + c + w.substring(i + 1)
                out += w.substring(0, i) + c + w.substring(i)
            }
        }
        return out
    }

    /**
     * What an unknown typed word most likely meant (lower case), or null to leave it.
     * First the same word with its Turkish marks ("cok" → "çok", "gorusuruz" → "görüşürüz"),
     * then, for words of four letters or more, the most used known word one slip away
     * ("mrehaba" → "merhaba"). Words typed before always win over the built-in lists.
     */
    @Synchronized
    fun correction(context: Context, word: String, lang: String): String? {
        load(context)
        val k = lower(word)
        if (k.length < 2 || !isWord(k) || isKnown(context, k)) return null
        val other = if (lang == "tr") "en" else "tr"
        val f = fold(k)
        learnedByFold()[f]?.takeIf { !Blocklist.isBlocked(it) }?.let { return forms[it] ?: it }
        dict(context, lang).let { d -> d.byFold[f]?.let { return d.shown[it] ?: it } }
        if (lang == "tr") dict(context, other).let { d -> d.byFold[f]?.let { return d.shown[it] ?: it } }
        if (k.length < 4) return null
        val main = dict(context, lang)
        val second = dict(context, other)
        // A known Turkish word with a suffix ("arabam", "evdeki") is not a slip: the lists
        // only hold base forms, so leave it as typed.
        if (lang == "tr" && hasKnownStem(k, main)) return null
        var best: String? = null
        var bestScore = Int.MIN_VALUE
        for (c in edits1(k)) {
            // Keep the first letter: slips there are rare, and changing it changes the word too much.
            if (c.isEmpty() || fold(c.substring(0, 1)) != f.substring(0, 1) || Blocklist.isBlocked(c)) continue
            // Cutting or adding an ending ("evden" → "evde") changes the meaning, not a slip.
            if (k.startsWith(c) || c.startsWith(k)) continue
            // Slips are fixed within the typing language only ("evden" must not become "even").
            val score = when {
                counts.containsKey(c) -> 1_000_000 + (counts[c] ?: 0)
                main.rank.containsKey(c) -> 500_000 - main.rank[c]!!
                else -> continue
            }
            if (score > bestScore) {
                bestScore = score
                best = c
            }
        }
        return best?.let { forms[it] ?: main.shown[it] ?: second.shown[it] ?: it }
    }

    private val SUFFIXES = ("m n e a i ı u ü de da te ta den dan ten tan ler lar im ım um üm in ın un ün " +
        "le la ki yi yı yu yü ye ya nin nın nun nün mi mı mu mü dir dır dur dür miş mış muş müş " +
        "di dı du dü ti tı tu tü yim yım sin sın iz ız uz üz niz nız miz mız lık lik luk lük " +
        "ce ca çe ça si sı su sü").split(' ').toHashSet()

    /** The word is a known word (three letters or more, typed before or listed) plus a common ending. */
    private fun hasKnownStem(k: String, main: Dict): Boolean {
        for (i in 3 until k.length) {
            val stem = k.substring(0, i)
            if (k.substring(i) in SUFFIXES && (counts.containsKey(stem) || main.rank.containsKey(stem))) return true
        }
        return false
    }

    /**
     * Known words one slip away from [word] (lower case, most used first), for offering other
     * words when the person goes back into a finished word. Words typed before come first.
     */
    @Synchronized
    fun similar(context: Context, word: String, lang: String, n: Int = 3): List<String> {
        load(context)
        val k = lower(word)
        if (k.length < 2 || !isWord(k)) return emptyList()
        val main = dict(context, lang)
        val scored = ArrayList<Pair<String, Int>>()
        for (c in edits1(k)) {
            if (c == k || c.length < 2 || Blocklist.isBlocked(c)) continue
            val score = when {
                counts.containsKey(c) -> 1_000_000 + (counts[c] ?: 0)
                main.rank.containsKey(c) -> 500_000 - main.rank[c]!!
                else -> continue
            }
            scored += c to score
        }
        return scored.sortedByDescending { it.second }.take(n).map { (c, _) -> forms[c] ?: main.shown[c] ?: c }
    }

    /** Letters, with an apostrophe inside for Turkish suffixes ("Ali'nin"); 2 to 32 long. */
    fun isWord(s: String): Boolean =
        s.length in 2..32 && s[0].isLetter() && s.last().isLetter() && s.all { it.isLetter() || it == '\'' || it == '’' }

    fun capitalize(s: String): String = if (s.isEmpty()) s else s.substring(0, 1).uppercase(TR) + s.substring(1)

    fun upper(s: String): String = s.uppercase(TR)
}
