package io.github.bayraminadresi.harf_keyboard

import android.content.Context
import android.graphics.Color
import android.graphics.drawable.Icon
import android.os.Bundle
import android.util.Size
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InlineSuggestion
import android.view.inputmethod.InlineSuggestionsRequest
import android.view.inputmethod.InlineSuggestionsResponse
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.inline.InlinePresentationSpec
import androidx.autofill.inline.UiVersions
import androidx.autofill.inline.common.ImageViewStyle
import androidx.autofill.inline.common.TextViewStyle
import androidx.autofill.inline.common.ViewStyle
import androidx.autofill.inline.v1.InlineSuggestionUi
import kotlin.math.roundToInt

/**
 * Android 11+ inline autofill: the phone's autofill service (Google's by default) offers saved
 * passwords, e-mail addresses and codes from SMS; the keyboard only shows its chips in the
 * strip. The chips are drawn and filled in by the service: the keyboard never reads the SMS
 * or the password itself.
 *
 * Flutter draws the strip and leaves an empty slot ([area], logical pixels = dp) where the
 * chips go; they lie in a native row over it.
 */
class AutofillStrip(private val context: Context, private val onChanged: (Boolean) -> Unit) {
    private var bar: HorizontalScrollView? = null
    private var row: LinearLayout? = null
    private var views: List<View> = emptyList()
    private var area: List<Double>? = null
    private var generation = 0

    /** Theme colours of the chips (ARGB), sent by Dart. */
    var chipColor = 0xFFE6E8EC.toInt()
    var textColor = 0xFF1B1B1F.toInt()

    val showing get() = views.isNotEmpty()

    /** Puts the (still hidden) row over the keyboard; called for each new input view. */
    fun attach(parent: FrameLayout) {
        (bar?.parent as? ViewGroup)?.removeView(bar)
        val r = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = android.view.Gravity.CENTER_VERTICAL
        }
        val b = HorizontalScrollView(context).apply {
            isHorizontalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
            isFillViewport = true
            addView(r, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT))
            visibility = View.GONE
        }
        parent.addView(b, FrameLayout.LayoutParams(0, 0))
        bar = b
        row = r
        fill()
        place()
    }

    fun request(): InlineSuggestionsRequest {
        val h = px(CHIP_DP)
        val pad = px(12.0)
        val background = Icon.createWithResource(context, R.drawable.autofill_chip).setTint(chipColor)
        val subtle = Color.argb(170, Color.red(textColor), Color.green(textColor), Color.blue(textColor))
        val style = InlineSuggestionUi.newStyleBuilder()
            .setSingleIconChipStyle(
                ViewStyle.Builder().setBackground(background).setPadding(pad, 0, pad, 0).build()
            )
            .setChipStyle(
                ViewStyle.Builder().setBackground(background).setPadding(pad, 0, pad, 0).build()
            )
            .setTitleStyle(
                TextViewStyle.Builder().setTextColor(textColor).setTextSize(15f)
                    .setLayoutMargin(px(4.0), 0, px(4.0), 0).build()
            )
            .setSubtitleStyle(
                TextViewStyle.Builder().setTextColor(subtle).setTextSize(13f)
                    .setLayoutMargin(px(4.0), 0, px(4.0), 0).build()
            )
            .setStartIconStyle(ImageViewStyle.Builder().setLayoutMargin(0, 0, px(4.0), 0).build())
            .setEndIconStyle(ImageViewStyle.Builder().setLayoutMargin(px(4.0), 0, 0, 0).build())
            .build()
        val styles: Bundle = UiVersions.newStylesBuilder().addStyle(style).build()
        val width = context.resources.displayMetrics.widthPixels
        val spec = InlinePresentationSpec.Builder(Size(px(40.0), h), Size(width, h))
            .setStyle(styles)
            .build()
        return InlineSuggestionsRequest.Builder(listOf(spec))
            .setMaxSuggestionCount(MAX_CHIPS)
            .build()
    }

    /** New chips for the field (none when the service has nothing to offer there). */
    fun respond(response: InlineSuggestionsResponse) {
        val gen = ++generation
        // Pinned chips (usually the service's own icon) go last, like other keyboards.
        val list: List<InlineSuggestion> = response.inlineSuggestions.sortedBy { it.info.isPinned }
        if (list.isEmpty()) {
            show(emptyList())
            return
        }
        val got = arrayOfNulls<View>(list.size)
        var left = list.size
        val size = Size(ViewGroup.LayoutParams.WRAP_CONTENT, px(CHIP_DP))
        list.forEachIndexed { i, s ->
            runCatching {
                s.inflate(context, size, context.mainExecutor) { v ->
                    got[i] = v
                    if (--left == 0 && gen == generation) show(got.filterNotNull())
                }
            }.onFailure { if (--left == 0 && gen == generation) show(got.filterNotNull()) }
        }
    }

    fun clear() {
        generation++
        show(emptyList())
    }

    /** Where Dart left room for the chips, or null when the strip cannot show them now. */
    fun setArea(a: List<Double>?) {
        if (a == area) return
        area = a
        place()
    }

    private fun show(list: List<View>) {
        val was = views.isNotEmpty()
        views = list
        fill()
        place()
        if (was != list.isNotEmpty()) onChanged(list.isNotEmpty())
    }

    private fun fill() {
        val r = row ?: return
        r.removeAllViews()
        val gap = px(4.0)
        for (v in views) {
            (v.parent as? ViewGroup)?.removeView(v)
            r.addView(v, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, px(CHIP_DP)).apply {
                marginStart = gap
                marginEnd = gap
            })
        }
        bar?.scrollTo(0, 0)
    }

    private fun place() {
        val b = bar ?: return
        val a = area
        if (a == null || views.isEmpty()) {
            b.visibility = View.GONE
            return
        }
        b.layoutParams = (b.layoutParams as FrameLayout.LayoutParams).apply {
            leftMargin = px(a[0])
            topMargin = px(a[1])
            width = px(a[2])
            height = px(a[3])
        }
        b.visibility = View.VISIBLE
    }

    private fun px(dp: Double): Int = (dp * context.resources.displayMetrics.density).roundToInt()

    private companion object {
        const val CHIP_DP = 32.0
        const val MAX_CHIPS = 6
    }
}
