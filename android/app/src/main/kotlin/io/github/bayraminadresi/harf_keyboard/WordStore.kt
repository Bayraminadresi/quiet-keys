package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import org.json.JSONObject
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

    /** The built-in words per language ("tr", "en"); filled by [warm], never read on the keys' thread. */
    @Volatile private var dicts: Map<String, Dict> = emptyMap()

    private fun dict(lang: String): Dict = dicts[lang] ?: Dict.EMPTY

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
     * Reads everything typing needs (learned words, the word lists) ahead of time, off the
     * keys' thread: the first key after the phone starts would otherwise wait for it.
     */
    fun warm(context: Context) {
        synchronized(this) {
            load(context)
            forgetListed(context)
            for (k in counts.keys) folded.getOrPut(k) { fold(k) }
            learnedByFold()
        }
        // Without the lock: it takes a moment, and typing must not wait for it.
        if (dicts.isEmpty()) dicts = listOf("tr", "en").associateWith { Dict.load(context, it) }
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

    /** Every learned word as the person writes it, with how often it was typed; most used first. */
    @Synchronized
    fun list(context: Context): List<Pair<String, Int>> {
        load(context)
        return counts.entries
            .sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { it.key })
            .map { (forms[it.key] ?: it.key) to it.value }
    }

    /** Everything learned, for a backup file. */
    @Synchronized
    fun toJson(context: Context): JSONObject {
        load(context)
        val n = JSONObject()
        for ((a, m) in next) n.put(a, JSONObject(m as Map<*, *>))
        return JSONObject().put("counts", JSONObject(counts as Map<*, *>)).put("forms", JSONObject(forms as Map<*, *>)).put("next", n)
    }

    /**
     * Adds the words of a backup to the ones on this phone; a word in both keeps the higher
     * count, so restoring the same file twice changes nothing. Returns how many words were new.
     */
    @Synchronized
    fun addJson(context: Context, o: JSONObject): Int {
        load(context)
        val before = counts.size
        fun ok(w: String) = isWord(w) && w == lower(w) && !Blocklist.isBlocked(w)
        val c = o.optJSONObject("counts") ?: JSONObject()
        for (k in c.keys()) {
            val v = c.optInt(k)
            if (v > 0 && ok(k)) counts[k] = maxOf(counts[k] ?: 0, minOf(v, 1_000_000))
        }
        val f = o.optJSONObject("forms") ?: JSONObject()
        for (k in f.keys()) {
            val v = f.optString(k)
            if (k in counts && lower(v) == k) forms.putIfAbsent(k, v)
        }
        val n = o.optJSONObject("next") ?: JSONObject()
        for (a in n.keys()) {
            if (a !in counts) continue
            val m = n.optJSONObject(a) ?: continue
            val mine = next.getOrPut(a) { HashMap() }
            for (b in m.keys()) {
                val v = m.optInt(b)
                if (v > 0 && b in counts) mine[b] = maxOf(mine[b] ?: 0, minOf(v, 1_000_000))
            }
            while (mine.size > MAX_NEXT) mine.remove(mine.minByOrNull { it.value }!!.key)
        }
        if (counts.size > MAX_WORDS) prune()
        for (k in counts.keys) folded.getOrPut(k) { fold(k) }
        learnedFold = null
        val added = maxOf(0, counts.size - before)
        unsaved++
        save(context)
        return added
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
        runCatching { forget(context, f.readLines()) }
        f.delete()
    }

    /** Forgets all of [words]. */
    @Synchronized
    fun forget(context: Context, words: Collection<String>) {
        load(context)
        val gone = words.map { lower(it.trim()) }.filter { it.isNotEmpty() }.toHashSet()
        counts.keys.removeAll(gone)
        forms.keys.removeAll(gone)
        next.keys.removeAll(gone)
        for (m in next.values) m.keys.removeAll(gone)
        gone.forEach { folded.remove(it) }
        learnedFold = null
        unsaved++
        save(context)
    }

    /** Forgets one word (long press on a suggestion). */
    fun forget(context: Context, word: String) = forget(context, listOf(word))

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
        for (l in listOf(lang, if (lang == "tr") "en" else "tr")) {
            for (w in dict(l).complete(p, n - out.size, seen)) {
                seen += lower(w)
                out += w
            }
            if (out.size >= n) return out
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
        return counts.containsKey(k) || k in dict("tr").rank || k in dict("en").rank
    }

    /** Slips are corrected towards this many of the most used words. */
    private const val FIX_RANK = 8_000

    /** A stem before a suffix must be among this many of the most used words. */
    private const val STEM_RANK = 8_000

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
        // Until the lists are read every word looks unknown: correct nothing yet.
        if (dict(lang) === Dict.EMPTY || k.length < 2 || !isWord(k) || isKnown(context, k)) return null
        val other = if (lang == "tr") "en" else "tr"
        val f = fold(k)
        learnedByFold()[f]?.takeIf { !Blocklist.isBlocked(it) }?.let { return forms[it] ?: it }
        dict(lang).byFold[f]?.let { return dict(lang).words[it] }
        if (lang == "tr") dict(other).byFold[f]?.let { return dict(other).words[it] }
        if (k.length < 4) return null
        val main = dict(lang)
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
            // So does another last letter: "geleceğin" is not "geleceğim".
            if (c.length == k.length && c.startsWith(k.dropLast(1))) continue
            // Slips are fixed within the typing language only ("evden" must not become "even").
            val score = when {
                counts.containsKey(c) -> 1_000_000 + (counts[c] ?: 0)
                // Only towards words in common use: a rare one is seldom what was meant.
                (main.rank[c] ?: Int.MAX_VALUE) < FIX_RANK -> 500_000 - main.rank[c]!!
                else -> continue
            }
            if (score > bestScore) {
                bestScore = score
                best = c
            }
        }
        return best?.let { forms[it] ?: main.shown(it) }
    }

    private val SUFFIXES = ("m n e a i ı u ü de da te ta den dan ten tan ler lar im ım um üm in ın un ün " +
        "le la ki yi yı yu yü ye ya nin nın nun nün mi mı mu mü dir dır dur dür miş mış muş müş " +
        "di dı du dü ti tı tu tü yim yım sin sın iz ız uz üz niz nız miz mız lık lik luk lük " +
        "ce ca çe ça si sı su sü").split(' ').toHashSet()

    /** The word is a known word (three letters or more, typed before or listed) plus a common ending. */
    private fun hasKnownStem(k: String, main: Dict): Boolean {
        for (i in 3 until k.length) {
            val stem = k.substring(0, i)
            if (k.substring(i) in SUFFIXES && (counts.containsKey(stem) || (main.rank[stem] ?: Int.MAX_VALUE) < STEM_RANK)) return true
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
        val main = dict(lang)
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
        return scored.sortedByDescending { it.second }.take(n).map { (c, _) -> forms[c] ?: main.shown(c) }
    }

    // ------------------------------------------------------------ glide typing

    /** Up to [n] words for a line drawn over the keys, the likeliest first, after the word [prev]. */
    @Synchronized
    fun glide(context: Context, glide: Glide, prev: String?, lang: String, n: Int = 4): List<String> {
        if (!glide.usable) return emptyList()
        load(context)
        val after = prev?.let { next[lower(it)] }
        val best = HashMap<String, Float>()
        fun offer(k: String, rank: Float) {
            if (Blocklist.isBlocked(k)) return
            // What usually follows the word before counts as much more common.
            val r = after?.get(k)?.let { minOf(rank, 60f) / (1 + it) } ?: rank
            val cost = glide.cost(k, r) ?: return
            val old = best[k]
            if (old == null || cost < old) best[k] = cost
        }
        val main = dict(lang)
        val other = dict(if (lang == "tr") "en" else "tr")
        for (i in main.between(glide.firsts, glide.lasts)) offer(main.key(i), i.toFloat())
        // The other language's words only when they fit clearly better.
        for (i in other.between(glide.firsts, glide.lasts)) if (main.rank[other.key(i)] == null) offer(other.key(i), i * 3f + 3000f)
        for ((k, c) in counts) {
            if (k.length < 2) continue
            val f = folded.getOrPut(k) { fold(k) }
            if (f.first() in glide.firsts && f.last() in glide.lasts) offer(k, 1500f / c)
        }
        return best.entries.sortedBy { it.value }.take(n).map { (k, _) -> forms[k] ?: main.rank[k]?.let { main.words[it] } ?: other.shown(k) }
    }

    // ------------------------------------------------------------ spell checking

    /** More endings than autocorrect needs, to see that a word the lists lack is put together right. */
    private val ENDINGS = SUFFIXES + ("iyor ıyor uyor üyor yor ecek acak eceğ acağ mek mak me ma en an ip ıp up üp yen yan " +
        "sa se arak erek ken yken ar er ır ir ur ür maz mez dık dik duk dük tık tik tuk tük dığ diğ duğ düğ tığ tiğ tuğ tüğ " +
        "abil ebil yabil yebil meli malı siz sız suz süz ci cı cu cü çi çı çu çü li lı lu lü lığ liğ luğ lüğ " +
        "imiz ımız umuz ümüz iniz ınız unuz ünüz leri ları sini sını sunu sünü ine ına una üne ini ını unu ünü inde ında unda ünde " +
        "yıp yip yup yüp mıyor miyor muyor müyor leş laş len lan ama eme yama yeme am em yam yem ası esi yası yesi " +
        "ğı ği ğu ğü ğa ğe dıkça dikçe dukça dükçe cık cik cuk cük inden ından undan ünden nda nde ndan nden yla yle ca ce cağ ceğ tır tir tur tür t k iş ış uş üş il ıl ul ül").split(' ')

    /**
     * The word looks misspelled: not known, and no known word with endings either. Names (a
     * capital first), short words and anything with a digit or apostrophe are left alone.
     */
    @Synchronized
    fun looksWrong(context: Context, word: String): Boolean {
        load(context)
        val tr = dict("tr")
        if (tr === Dict.EMPTY || word.length < 3 || !isWord(word) || !word.all { it.isLetter() } || word[0].isUpperCase()) return false
        val k = lower(word)
        // Typing a word once already teaches it, slips included: only words typed a few times count as right.
        fun known(w: String) = (counts[w] ?: 0) >= 3 || w in tr.rank
        if (known(k) || k in dict("en").rank) return false
        for (i in 2 until k.length) {
            // Two-letter stems ("as", "an") only under a long run of endings.
            if (i == 2 && k.length < 7) continue
            val stem = k.substring(0, i)
            // "kitab-ı" comes from "kitap", "durağ-ı" from "durak".
            val hard = when (stem.last()) { 'b' -> 'p'; 'c' -> 'ç'; 'd' -> 't'; 'ğ' -> 'k'; else -> null }?.let { stem.dropLast(1) + it }
            if ((known(stem) || hard != null && hard in tr.rank) && endings(k, i)) return false
        }
        return true
    }

    /** The rest of [k] from [from] is made of endings. */
    private fun endings(k: String, from: Int): Boolean {
        if (from == k.length) return true
        for (to in from + 1..minOf(k.length, from + 5)) {
            if (k.substring(from, to) in ENDINGS && endings(k, to)) return true
        }
        return false
    }

    /** Letters, with an apostrophe inside for Turkish suffixes ("Ali'nin"); 2 to 32 long. */
    fun isWord(s: String): Boolean =
        s.length in 2..32 && s[0].isLetter() && s.last().isLetter() && s.all { it.isLetter() || it == '\'' || it == '’' }

    fun capitalize(s: String): String = if (s.isEmpty()) s else s.substring(0, 1).uppercase(TR) + s.substring(1)

    fun upper(s: String): String = s.uppercase(TR)
}
