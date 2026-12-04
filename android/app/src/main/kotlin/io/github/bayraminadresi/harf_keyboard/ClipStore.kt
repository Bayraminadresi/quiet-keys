package io.github.bayraminadresi.harf_keyboard

import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Clipboard history for the keyboard: texts copied on this phone, kept only in the app's
 * private storage (no internet, no backup). Unpinned items disappear after an hour; pinned
 * ones stay until removed. Texts Android marks as sensitive (passwords) are never kept.
 */
object ClipStore {
    private const val FILE = "clips.json"
    private const val MAX = 30
    private const val TTL_MS = 60 * 60 * 1000L

    data class Clip(val id: Long, val text: String, val pinned: Boolean)

    private val clips = ArrayList<Clip>()
    private var loaded = false
    private var listener: ClipboardManager.OnPrimaryClipChangedListener? = null

    @Synchronized
    fun start(context: Context, enabled: () -> Boolean) {
        load(context)
        if (listener != null) return
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val l = ClipboardManager.OnPrimaryClipChangedListener {
            if (!enabled()) return@OnPrimaryClipChangedListener
            runCatching {
                val clip = cm.primaryClip ?: return@runCatching
                val desc = clip.description
                if (Build.VERSION.SDK_INT >= 33 &&
                    desc.extras?.getBoolean(ClipDescription.EXTRA_IS_SENSITIVE) == true
                ) return@runCatching
                if (clip.itemCount == 0) return@runCatching
                val text = clip.getItemAt(0).coerceToText(context)?.toString()?.trim() ?: return@runCatching
                if (text.isNotEmpty() && text.length <= 5000) add(context, text)
            }
        }
        cm.addPrimaryClipChangedListener(l)
        listener = l
    }

    @Synchronized
    fun stop(context: Context) {
        val l = listener ?: return
        (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).removePrimaryClipChangedListener(l)
        listener = null
    }

    @Synchronized
    fun list(context: Context): List<Map<String, Any>> {
        load(context)
        expire(context)
        return clips.map { mapOf("id" to it.id, "text" to it.text, "pinned" to it.pinned) }
    }

    @Synchronized
    fun add(context: Context, text: String) {
        load(context)
        val old = clips.firstOrNull { it.text == text }
        clips.removeAll { it.text == text }
        clips.add(0, Clip(System.currentTimeMillis(), text, old?.pinned ?: false))
        while (clips.count { !it.pinned } > MAX) clips.removeAt(clips.indexOfLast { !it.pinned })
        save(context)
    }

    @Synchronized
    fun togglePin(context: Context, id: Long) {
        val i = clips.indexOfFirst { it.id == id }
        if (i >= 0) clips[i] = clips[i].copy(pinned = !clips[i].pinned)
        save(context)
    }

    @Synchronized
    fun remove(context: Context, id: Long) {
        clips.removeAll { it.id == id }
        save(context)
    }

    /** Removes everything not pinned. */
    @Synchronized
    fun clear(context: Context) {
        load(context)
        clips.removeAll { !it.pinned }
        save(context)
    }

    @Synchronized
    fun clearAll(context: Context) {
        clips.clear()
        loaded = true
        File(context.filesDir, FILE).delete()
    }

    private fun expire(context: Context) {
        val now = System.currentTimeMillis()
        if (clips.removeAll { !it.pinned && now - it.id > TTL_MS }) save(context)
    }

    private fun load(context: Context) {
        if (loaded) return
        loaded = true
        val f = File(context.filesDir, FILE)
        if (!f.exists()) return
        runCatching {
            val a = JSONArray(f.readText())
            for (i in 0 until a.length()) {
                val o = a.getJSONObject(i)
                clips.add(Clip(o.getLong("id"), o.getString("text"), o.optBoolean("pinned")))
            }
        }
    }

    private fun save(context: Context) {
        runCatching {
            val a = JSONArray()
            for (c in clips) a.put(JSONObject().put("id", c.id).put("text", c.text).put("pinned", c.pinned))
            val tmp = File(context.filesDir, "$FILE.tmp")
            tmp.writeText(a.toString())
            tmp.renameTo(File(context.filesDir, FILE))
        }
    }
}
