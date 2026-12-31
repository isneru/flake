package dev.neru.vela

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.PorterDuff
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.text.TextUtils
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import dev.neru.bare.Glyph
import org.json.JSONObject
import kotlin.math.pow

const val LAUNCHER = "dev.neru.bare"
val THEME: Uri = Uri.parse("content://$LAUNCHER.theme")
private val COLORS = listOf("bg", "bgDim", "bgAlt", "border", "fg", "fgDim", "fgMuted", "accent", "error", "success")

fun theme(context: Context): JSONObject = runCatching {
    context.contentResolver.query(THEME, null, null, null, null)?.use { if (it.moveToFirst()) JSONObject(it.getString(0)) else null }
}.getOrNull() ?: JSONObject()

fun shade(theme: JSONObject, key: String, fallback: Int) = runCatching { Color.parseColor(theme.getString(key)) }.getOrDefault(fallback)

fun blend(a: Int, b: Int, t: Float) = Color.rgb(
    (Color.red(a) + (Color.red(b) - Color.red(a)) * t).toInt(),
    (Color.green(a) + (Color.green(b) - Color.green(a)) * t).toInt(),
    (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t).toInt(),
)

fun plain(url: String) = url.replace(Regex("^https?://(www\\.)?"), "").trimEnd('/')

fun readable(ink: Int, paper: Int, fg: Int): Int {
    val back = Color.luminance(paper)
    for (step in 0..9) {
        val out = blend(ink, fg, step / 10f)
        val front = Color.luminance(out)
        if ((maxOf(front, back) + 0.05f) / (minOf(front, back) + 0.05f) >= 4.5f) return out
    }
    return fg
}

class Frame(context: Context) : FrameLayout(context) {
    override fun onMeasure(wide: Int, tall: Int) =
        super.onMeasure(wide, MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(wide) * 5 / 4, MeasureSpec.EXACTLY))
}

class Look(private val activity: Activity) {
    private val theme = theme(activity)
    private val colors = COLORS.associateWith {
        shade(theme, it, if (it.startsWith("bg")) Color.BLACK else if (it == "border") Color.DKGRAY else Color.WHITE)
    }
    val card: Int = blend(colors.getValue("bgDim"), colors.getValue("bgAlt"), 0.6f)
    private val roles = mapOf("number" to "cyan", "named" to "blue", "kind" to "green", "soon" to "yellow").mapValues {
        readable(shade(theme, it.value, colors.getValue("fgMuted")), card, colors.getValue("fg"))
    }
    val face: Typeface = Typeface.DEFAULT
    val heavy: Typeface = Typeface.create(Typeface.DEFAULT, 600, false)
    val dark = Color.luminance(color("bgDim")) < 0.5f
    private val symbols = runCatching { Typeface.createFromAsset(activity.createPackageContext(LAUNCHER, 0).assets, "icons.ttf") }.getOrNull()
    private val ease = TimeInterpolator { 1f - (1f - it).pow(5) }

    fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    fun color(key: String): Int = if (key == "card") card else roles[key] ?: colors.getValue(key)

    fun fill(key: String, alpha: Int) = color(key) and 0xffffff or (alpha shl 24)

    fun round(tint: Int, radius: Int = 999) = GradientDrawable().apply {
        setColor(tint)
        cornerRadius = dp(radius).toFloat()
    }

    fun text(size: Float, key: String, value: CharSequence = "") = TextView(activity).apply {
        textSize = size
        typeface = face
        setTextColor(color(key))
        text = value
    }

    fun line(size: Float, key: String, value: CharSequence = "") = text(size, key, value).apply {
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }

    fun glyph(name: String, key: String, size: Int = 20) = ImageView(activity).apply {
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        scaleType = ImageView.ScaleType.FIT_XY
        setColorFilter(color(key), PorterDuff.Mode.SRC_IN)
        setImageDrawable(symbols?.let { Glyph(name, it) })
    }

    private fun scale(to: Float, time: Long) = AnimatorSet().apply {
        playTogether(ObjectAnimator.ofFloat(null, View.SCALE_X, to), ObjectAnimator.ofFloat(null, View.SCALE_Y, to))
        duration = time
        interpolator = ease
    }

    fun <T : View> press(view: T, amount: Float = 0.94f, act: () -> Unit): T = view.apply {
        stateListAnimator = StateListAnimator().apply {
            addState(intArrayOf(android.R.attr.state_pressed), scale(amount, 110))
            addState(intArrayOf(), scale(1f, 190))
        }
        setOnClickListener {
            it.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
            act()
        }
    }

    fun icon(name: String, key: String = "fg", size: Int = 44, act: () -> Unit) = press(
        FrameLayout(activity).apply {
            addView(glyph(name, key, 22), FrameLayout.LayoutParams(dp(22), dp(22), Gravity.CENTER))
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        },
        0.8f,
        act,
    )

    fun rise(view: View) {
        view.alpha = 0f
        view.translationY = -dp(6).toFloat()
        view.animate().setDuration(190).setInterpolator(ease).alpha(1f).translationY(0f).start()
    }

    fun chip(label: String, on: Boolean, act: () -> Unit) = press(
        text(14f, if (on) "accent" else "fgMuted", label).apply {
            typeface = heavy
            gravity = Gravity.CENTER
            minHeight = dp(36)
            setPadding(dp(14), 0, dp(14), 0)
            background = round(if (on) blend(card, color("accent"), 0.18f) else color("bgAlt"))
            layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(36)).apply { marginStart = dp(6) }
        },
        0.92f,
        act,
    )

    fun site(shots: Shots, url: String, size: Int) = FrameLayout(activity).apply {
        layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        val letter = text(size * 0.6f, "fgMuted", plain(url).take(1).uppercase()).apply {
            gravity = Gravity.CENTER
            typeface = heavy
            includeFontPadding = false
        }
        val image = ImageView(activity).apply { scaleType = ImageView.ScaleType.FIT_CENTER }
        addView(letter, FrameLayout.LayoutParams(dp(size), dp(size), Gravity.CENTER))
        addView(image, FrameLayout.LayoutParams(dp(size), dp(size), Gravity.CENTER))
        shots.loadIcon(url) {
            letter.text = ""
            image.setImageBitmap(it)
        }
    }

    fun entry(icon: View, label: String, detail: String?, key: String, act: () -> Unit) = press(
        LinearLayout(activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(52)
            setPadding(dp(18), dp(6), dp(18), dp(6))
            addView(icon)
            addView(LinearLayout(activity).apply {
                orientation = LinearLayout.VERTICAL
                addView(line(16f, "fg", label))
                detail?.let { addView(line(13f, key, it)) }
            }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { marginStart = dp(16) })
        },
        0.98f,
        act,
    )

    fun row(label: String, detail: String? = null, act: () -> Unit) = press(
        LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(52)
            setPadding(dp(20), dp(8), dp(20), dp(8))
            addView(line(16f, "fg", label))
            detail?.let { addView(line(13f, "named", it)) }
        },
        0.98f,
        act,
    )
}
