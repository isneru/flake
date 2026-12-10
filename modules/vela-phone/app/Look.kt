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

class Look(private val activity: Activity) {
    private val theme = theme(activity)
    private val colors = COLORS.associateWith {
        shade(theme, it, if (it.startsWith("bg")) Color.BLACK else if (it == "border") Color.DKGRAY else Color.WHITE)
    }
    val card: Int = blend(colors.getValue("bgDim"), colors.getValue("bgAlt"), 0.6f)
    val face: Typeface = Typeface.DEFAULT
    val heavy: Typeface = Typeface.create(Typeface.DEFAULT, 600, false)
    val dark = Color.luminance(color("bgDim")) < 0.5f
    private val symbols = runCatching { Typeface.createFromAsset(activity.createPackageContext(LAUNCHER, 0).assets, "icons.ttf") }.getOrNull()
    private val ease = TimeInterpolator { 1f - (1f - it).pow(5) }

    fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    fun color(key: String): Int = if (key == "card") card else colors.getValue(key)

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

    fun row(label: String, detail: String? = null, act: () -> Unit) = press(
        LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(52)
            setPadding(dp(20), dp(8), dp(20), dp(8))
            addView(line(16f, "fg", label))
            detail?.let { addView(line(13f, "fgMuted", it)) }
        },
        0.98f,
        act,
    )
}
