package dev.neru.sessions

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.app.Activity
import android.content.Context
import android.database.ContentObserver
import android.graphics.Color
import android.graphics.Insets
import android.graphics.PorterDuff
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.text.TextUtils
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import dev.neru.bare.Glyph
import org.json.JSONObject
import kotlin.math.pow

const val LAUNCHER = "dev.neru.bare"
val THEME: Uri = Uri.parse("content://$LAUNCHER.theme")
private val COLORS = listOf("bgDim", "bgAlt", "border", "fg", "fgDim", "fgMuted", "accent", "error", "success")
private const val ENTER = 190L
private const val GLIDE = 110L

fun theme(context: Context): JSONObject = runCatching {
    context.contentResolver.query(THEME, null, null, null, null)?.use { if (it.moveToFirst()) JSONObject(it.getString(0)) else null }
}.getOrNull() ?: JSONObject()

fun shade(theme: JSONObject, key: String, fallback: Int) = runCatching { Color.parseColor(theme.getString(key)) }.getOrDefault(fallback)

fun face(context: Context, theme: JSONObject): Typeface = runCatching {
    Typeface.createFromAsset(context.createPackageContext(LAUNCHER, 0).assets, "fonts/${theme.optString("font").replace(" ", "")}.ttf")
}.getOrDefault(Typeface.MONOSPACE)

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
    private val card = shade(theme, "bg", blend(colors.getValue("bgDim"), colors.getValue("bgAlt"), 0.5f)).let {
        if (Color.luminance(colors.getValue("bgDim")) < 0.5f) blend(it, colors.getValue("bgAlt"), 0.35f) else it
    }
    val mono: Typeface = face(activity, theme)
    val face: Typeface = Typeface.DEFAULT
    val heavy: Typeface = Typeface.create(Typeface.DEFAULT, 600, false)
    private val symbols = runCatching { Typeface.createFromAsset(activity.createPackageContext(LAUNCHER, 0).assets, "icons.ttf") }.getOrNull()
    private val ease = TimeInterpolator { 1f - (1f - it).pow(5) }

    fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    fun color(key: String) = if (key == "card") card else colors.getValue(key)

    fun fill(key: String, alpha: Int) = color(key) and 0xffffff or (alpha shl 24)

    fun frame() = round(card, 20)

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
        mark(this, name, key)
    }

    fun mark(view: ImageView, name: String, key: String) {
        view.setColorFilter(color(key), PorterDuff.Mode.SRC_IN)
        view.setImageDrawable(symbols?.let { Glyph(name, it) })
    }

    fun field(hint: String) = EditText(activity).apply {
        background = null
        this.hint = hint
        textSize = 16f
        typeface = face
        setTextColor(color("fg"))
        setHintTextColor(color("fgMuted"))
        textCursorDrawable = GradientDrawable().apply {
            setColor(color("accent"))
            setSize(dp(2), 0)
        }
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        maxLines = 6
        setPadding(dp(14), dp(12), dp(10), dp(12))
    }

    fun strip(vararg children: View) = LinearLayout(activity).apply {
        gravity = Gravity.CENTER_VERTICAL
        children.forEach(::addView)
    }

    fun column(vararg children: View) = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        children.forEach(::addView)
    }

    fun tile(vararg children: View) = column(*children).apply {
        background = frame()
        setPadding(dp(18), dp(16), dp(18), dp(16))
    }

    fun group(vararg children: View) = column(*children)

    fun section(label: String) = text(14f, "fgMuted", label).apply {
        typeface = heavy
        setPadding(dp(12), dp(22), 0, dp(10))
    }

    fun <T : View> T.grow(): T = apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) }

    fun <T : View> T.after(space: Int): T = apply { layoutParams = params().apply { marginStart = dp(space) } }

    fun <T : View> T.below(space: Int): T = apply { layoutParams = params().apply { topMargin = dp(space) } }

    private fun View.params() =
        layoutParams as? LinearLayout.LayoutParams ?: LinearLayout.LayoutParams(layoutParams ?: ViewGroup.LayoutParams(WRAP_CONTENT, WRAP_CONTENT))

    private fun scale(to: Float, time: Long) = AnimatorSet().apply {
        playTogether(ObjectAnimator.ofFloat(null, View.SCALE_X, to), ObjectAnimator.ofFloat(null, View.SCALE_Y, to))
        duration = time
        interpolator = ease
    }

    fun <T : View> press(view: T, amount: Float = 0.96f, act: () -> Unit): T = view.apply {
        stateListAnimator = StateListAnimator().apply {
            addState(intArrayOf(android.R.attr.state_pressed), scale(amount, GLIDE))
            addState(intArrayOf(), scale(1f, ENTER))
        }
        setOnClickListener {
            it.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
            act()
        }
    }

    fun word(value: String, key: String = "fg", act: () -> Unit) = press(
        text(14f, if (key == "accent") "bgDim" else key, value).apply {
            gravity = Gravity.CENTER
            minWidth = dp(44)
            minHeight = dp(40)
            setPadding(dp(16), 0, dp(16), 0)
            typeface = heavy
            background = round(
                when (key) {
                    "accent" -> color("accent")
                    "fg" -> color("bgAlt")
                    else -> fill(key, 0x26)
                },
            )
        },
        0.9f,
        act,
    )

    fun disc(name: String, key: String, tint: Int, size: Int = 40, act: () -> Unit) = press(
        FrameLayout(activity).apply {
            background = round(tint)
            addView(glyph(name, key, size * 9 / 20), FrameLayout.LayoutParams(dp(size * 9 / 20), dp(size * 9 / 20), Gravity.CENTER))
            layoutParams = LinearLayout.LayoutParams(dp(size), dp(size))
        },
        0.88f,
        act,
    )

    fun icon(name: String, key: String = "fg", act: () -> Unit) = press(
        FrameLayout(activity).apply {
            addView(glyph(name, key, 22), FrameLayout.LayoutParams(dp(22), dp(22), Gravity.CENTER))
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(44))
        },
        0.8f,
        act,
    )

    fun title(value: String, size: Float = 18f) = line(size, "fg", value).apply {
        typeface = heavy
        layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(8); marginEnd = dp(8) }
    }

    fun well(body: View) = FrameLayout(activity).apply {
        background = round(color("card"), 22)
        clipToOutline = true
        addView(body, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
    }

    fun rise(view: View) {
        view.alpha = 0f
        view.translationY = dp(10).toFloat()
        view.animate().setDuration(ENTER).setInterpolator(ease).alpha(1f).translationY(0f).start()
    }

    fun scroll(content: View) = ScrollView(activity).apply {
        isVerticalScrollBarEnabled = false
        clipToPadding = false
        addView(content)
    }

    fun show(root: View, place: ((Insets) -> Unit)? = null) {
        val window = activity.window
        window.setDecorFitsSystemWindows(false)
        root.setBackgroundColor(color("bgDim"))
        root.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
            if (place != null) place(bars) else view.setPadding(bars.left + dp(12), bars.top + dp(4), bars.right + dp(12), bars.bottom + dp(12))
            insets
        }
        activity.setContentView(root)
        val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.insetsController?.setSystemBarsAppearance(if (Color.luminance(color("bgDim")) > 0.5f) light else 0, light)
    }

    fun follow(onChange: () -> Unit): ContentObserver? {
        val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(self: Boolean) = onChange()
        }
        return runCatching { activity.contentResolver.registerContentObserver(THEME, false, observer) }.map { observer }.getOrNull()
    }
}
