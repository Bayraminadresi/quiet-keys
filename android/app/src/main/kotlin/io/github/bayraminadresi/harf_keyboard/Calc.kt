package io.github.bayraminadresi.harf_keyboard

import java.math.BigDecimal
import java.math.MathContext
import java.math.RoundingMode

/** Works out a sum typed in the text: "25*4=" → "100". */
object Calc {
    private val TAIL = Regex("[0-9.,+\\-−–*×xX÷/:%() ]+=$")
    private val THOUSANDS = mapOf('.' to Regex("[1-9]\\d{0,2}(\\.\\d{3})+"), ',' to Regex("[1-9]\\d{0,2}(,\\d{3})+"))

    /**
     * The result of the sum that ends right before the cursor with "=", or null when there is
     * none. [comma]: decimals are written with a comma (Turkish), unless the sum itself uses a dot.
     */
    fun result(before: String, comma: Boolean): String? {
        var s = TAIL.find(before)?.value?.dropLast(1)?.trim() ?: return null
        if (s.length > 100) return null
        // What stands before the sum may look like part of it ("1. 5+3=", "- 5+3="): drop it piece by piece.
        while (s.isNotEmpty()) {
            if (s[0].isDigit() || s[0] == '(' || s[0] == '%' || s[0] in MINUS && s.getOrNull(1)?.let { it.isDigit() || it == '(' } == true) {
                Parser(s, comma).run()?.let { return it }
            }
            s = s.substringAfter(' ', "").trim()
        }
        return null
    }

    private const val MINUS = "-−–"

    private class Parser(text: String, val comma: Boolean) {
        private val s = text.trim()
        private var at = 0
        private var steps = 0
        private var dotUsed = false
        private var commaUsed = false

        private class Value(val n: BigDecimal, val percent: Boolean = false)
        private class Bad : Exception()

        fun run(): String? = try {
            val v = sum()
            skip()
            if (at < s.length || steps == 0) null else write(plain(v))
        } catch (_: Bad) {
            null
        } catch (_: ArithmeticException) {
            null
        }

        private fun write(n: BigDecimal): String {
            val r = n.setScale(8, RoundingMode.HALF_UP).stripTrailingZeros()
            if (r.precision() - r.scale() > 18) throw Bad()
            val out = r.toPlainString()
            return if (commaUsed || comma && !dotUsed) out.replace('.', ',') else out
        }

        private fun plain(v: Value) = if (v.percent) v.n.divide(HUNDRED, MC) else v.n

        private fun skip() {
            while (at < s.length && s[at] == ' ') at++
        }

        private fun take(chars: String): Char? {
            skip()
            val c = s.getOrNull(at) ?: return null
            if (c !in chars) return null
            at++
            return c
        }

        private fun sum(): Value {
            var a = product()
            while (true) {
                val op = take("+$MINUS") ?: return a
                steps++
                val b = product()
                val left = plain(a)
                // As on a pocket calculator, "200+10%" is 220.
                val right = if (b.percent) left.multiply(plain(b), MC) else b.n
                a = Value(if (op == '+') left.add(right, MC) else left.subtract(right, MC))
            }
        }

        private fun product(): Value {
            var a = factor()
            while (true) {
                val op = take("*×xX÷/:") ?: return a
                steps++
                val b = plain(factor())
                a = Value(if (op in "÷/:") plain(a).divide(b, MC) else plain(a).multiply(b, MC))
            }
        }

        private fun factor(): Value {
            if (take(MINUS) != null) return factor().let { Value(it.n.negate(), it.percent) }
            // "%15" as it is written in Turkish.
            if (take("%") != null) return Value(number(), percent = true)
            val n = if (take("(") != null) plain(sum()).also { if (take(")") == null) throw Bad() } else number()
            return Value(n, percent = take("%") != null)
        }

        private fun number(): BigDecimal {
            skip()
            val from = at
            while (at < s.length && (s[at].isDigit() || s[at] == '.' || s[at] == ',')) at++
            val t = s.substring(from, at)
            val group = if (comma) '.' else ','
            val dots = t.count { it == '.' }
            val commas = t.count { it == ',' }
            val clean = when {
                dots > 0 && commas > 0 -> {
                    // Both: the last one is the decimal point.
                    val dec = if (t.lastIndexOf('.') > t.lastIndexOf(',')) '.' else ','
                    val (whole, rest) = t.split(dec).also { if (it.size != 2) throw Bad() }
                    if (!THOUSANDS[if (dec == '.') ',' else '.']!!.matches(whole)) throw Bad()
                    note(dec)
                    whole.filter { it.isDigit() } + "." + rest
                }
                // "1.250" is 1250 in Turkish, "1,250" in English.
                THOUSANDS[group]!!.matches(t) -> t.replace(group.toString(), "")
                dots + commas == 0 -> t
                dots + commas == 1 -> {
                    note(if (dots == 1) '.' else ',')
                    t.replace(',', '.')
                }
                THOUSANDS[if (comma) ',' else '.']!!.matches(t) -> t.filter { it.isDigit() }
                else -> throw Bad()
            }
            if (clean.length > 30 || !Regex("\\d+(\\.\\d+)?").matches(clean)) throw Bad()
            return BigDecimal(clean)
        }

        private fun note(dec: Char) {
            if (dec == '.') dotUsed = true else commaUsed = true
        }
    }

    private val MC = MathContext(30, RoundingMode.HALF_UP)
    private val HUNDRED = BigDecimal(100)
}
