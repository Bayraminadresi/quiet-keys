package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Notes when the keys' thread is stuck for a second or more: the time, how long, and where in
 * the code it was. Never what was typed. Kept in the app's own files on the phone
 * (Android/data/<app>/files/stalls.txt), the newest last, at most [MAX_BYTES].
 */
class StallWatch(context: Context) : Thread("stall-watch") {
    private val dir: File? = context.getExternalFilesDir(null)
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var answered = 0L
    @Volatile var alive = true

    /** Watches only while the keyboard is on screen; otherwise it sleeps and costs nothing. */
    @Volatile var shown = false

    init { isDaemon = true }

    override fun run() {
        var stuckSince = 0L
        var where: Array<StackTraceElement>? = null
        while (alive) {
            if (!shown && stuckSince == 0L) {
                try { sleep(1000) } catch (_: InterruptedException) { return }
                continue
            }
            val asked = SystemClock.uptimeMillis()
            main.post { answered = SystemClock.uptimeMillis() }
            try { sleep(STEP) } catch (_: InterruptedException) { return }
            if (answered >= asked) {
                if (stuckSince != 0L) {
                    note(answered - stuckSince, where)
                    stuckSince = 0L
                    where = null
                }
                continue
            }
            if (stuckSince == 0L) stuckSince = asked
            // Where it is stuck, seen once it has been stuck long enough to feel.
            if (where == null && SystemClock.uptimeMillis() - stuckSince >= LONG) {
                where = Looper.getMainLooper().thread.stackTrace
            }
        }
    }

    private fun note(ms: Long, where: Array<StackTraceElement>?) {
        if (ms < LONG || where == null) return
        val d = dir ?: return
        runCatching {
            val f = File(d, "stalls.txt")
            if (f.length() > MAX_BYTES) f.writeText(f.readText().takeLast((MAX_BYTES / 2).toInt()))
            val time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.ROOT).format(Date(System.currentTimeMillis() - (SystemClock.uptimeMillis() - (answered - ms))))
            f.appendText("$time  stuck $ms ms\n" + where.take(30).joinToString("") { "    at $it\n" } + "\n")
        }
    }

    companion object {
        private const val STEP = 250L
        private const val LONG = 1000L
        private const val MAX_BYTES = 64 * 1024L
    }
}
