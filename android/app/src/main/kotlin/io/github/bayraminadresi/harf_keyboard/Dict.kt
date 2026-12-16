package io.github.bayraminadresi.harf_keyboard

import android.content.Context

/**
 * The built-in words of one language, most used first, with what typing needs looked up quickly:
 * the Turkish list has some 42,000 words, too many to go through on every key.
 */
class Dict private constructor(val words: List<String>) {
    private val keys = Array(words.size) { WordStore.lower(words[it]) }
    private val folds = Array(words.size) { WordStore.fold(keys[it]) }

    /** Lower-case word → its place in [words] (0 = most used). */
    val rank = HashMap<String, Int>(words.size * 2)

    /** Word without Turkish marks → the most used word spelled like that, as a place in [words]. */
    val byFold = HashMap<String, Int>(words.size * 2)

    /** Places in [words], in the order of the unmarked spellings: one beginning is one stretch. */
    private val sorted: IntArray

    /** First and last unmarked letter → the places in [words] of the words between them. */
    private val byEnds = HashMap<Int, ArrayList<Int>>()

    /** Places of the words that begin with one of [firsts] and end with one of [lasts] (unmarked letters). */
    fun between(firsts: Set<Char>, lasts: Set<Char>): List<Int> =
        firsts.flatMap { a -> lasts.flatMap { b -> byEnds[ends(a, b)] ?: emptyList() } }

    fun key(i: Int): String = keys[i]

    private fun ends(a: Char, b: Char) = a.code * 65536 + b.code

    init {
        for (i in words.indices) {
            rank.putIfAbsent(keys[i], i)
            byFold.putIfAbsent(folds[i], i)
            if (folds[i].length > 1) byEnds.getOrPut(ends(folds[i].first(), folds[i].last())) { ArrayList() } += i
        }
        sorted = words.indices.sortedWith(compareBy { folds[it] }).toIntArray()
    }

    /** How the lower-case word [k] is written ("ankara" → "Ankara"). */
    fun shown(k: String): String = rank[k]?.let { words[it] } ?: k

    /**
     * Up to [n] words that go on from [prefix] (lower case), most used first, with or without
     * Turkish marks; where marks were typed, words that have them come first.
     */
    fun complete(prefix: String, n: Int, skip: Set<String>): List<String> {
        if (n <= 0) return emptyList()
        fun ok(i: Int) = keys[i] !in skip && !Blocklist.isBlocked(keys[i])
        if (prefix.isEmpty()) return words.indices.asSequence().filter(::ok).take(n).map { words[it] }.toList()
        val f = WordStore.fold(prefix)
        val marked = f != prefix
        val from = firstAt(f)
        val exact = Best(n)
        val loose = Best(n)
        var at = from
        while (at < sorted.size) {
            val i = sorted[at++]
            if (!folds[i].startsWith(f)) break
            if (keys[i].length <= prefix.length) continue
            val into = if (!marked || keys[i].startsWith(prefix)) exact else loose
            if (into.wants(i) && ok(i)) into.add(i)
        }
        return (exact.items + loose.items).take(n).map { words[it] }
    }

    /** The first place in [sorted] whose unmarked spelling is not before [f]. */
    private fun firstAt(f: String): Int {
        var lo = 0
        var hi = sorted.size
        while (lo < hi) {
            val mid = (lo + hi) ushr 1
            if (folds[sorted[mid]] < f) lo = mid + 1 else hi = mid
        }
        return lo
    }

    /** The [n] smallest numbers offered, in order. */
    private class Best(val n: Int) {
        val items = ArrayList<Int>(n + 1)
        fun wants(i: Int) = items.size < n || i < items.last()
        fun add(i: Int) {
            val at = items.indexOfFirst { it > i }.let { if (it < 0) items.size else it }
            items.add(at, i)
            if (items.size > n) items.removeAt(n)
        }
    }

    companion object {
        val EMPTY = Dict(emptyList())

        /** The hand-made list first, then (Turkish) the big one; see tool/build_big_list.py. */
        fun load(context: Context, lang: String): Dict {
            val words = ArrayList<String>()
            val seen = HashSet<String>()
            for (file in listOf("words_$lang.txt", "words_${lang}_big.txt")) {
                runCatching {
                    context.assets.open(file).bufferedReader().useLines { lines ->
                        for (l in lines) {
                            val w = l.trim()
                            if (w.isNotEmpty() && seen.add(WordStore.lower(w))) words += w
                        }
                    }
                }
            }
            return Dict(words)
        }
    }
}
