package dev.neru.sessions

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.app.Activity
import android.content.Context
import android.database.ContentObserver
import android.graphics.Color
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
    private val solid = theme.optString("look") == "solid"
    val oneui = theme.optString("design", "oneui") != "bare"
    private val card = shade(theme, "bg", blend(colors.getValue("bgDim"), colors.getValue("bgAlt"), 0.5f)).let {
        if (Color.luminance(colors.getValue("bgDim")) < 0.5f) blend(it, colors.getValue("bgAlt"), 0.35f) else it
    }
    val mono: Typeface = face(activity, theme)
    val face: Typeface = if (oneui) Typeface.DEFAULT else mono
    val heavy: Typeface = if (oneui) Typeface.create(Typeface.DEFAULT, 600, false) else mono
    private val symbols = runCatching { Typeface.createFromAsset(activity.createPackageContext(LAUNCHER, 0).assets, "icons.ttf") }.getOrNull()
    private val ease = TimeInterpolator { 1f - (1f - it).pow(5) }

    fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    fun color(key: String) = if (key == "card") card else colors.getValue(key)

    fun fill(key: String, alpha: Int) = color(key) and 0xffffff or (alpha shl 24)

    fun veil(alpha: Int) = fill("bgDim", if (solid || oneui) 0xff else alpha)

    fun say(value: String) = if (oneui) value else value.lowercase()

    fun frame(stroke: String = "border", tint: Int = veil(0xe0)) = GradientDrawable().apply {
        if (oneui) {
            setColor(if (stroke == "border" && tint == veil(0xe0)) card else tint)
            cornerRadius = dp(20).toFloat()
            if (stroke != "border") setStroke(dp(2), color(stroke))
        } else {
            setColor(tint)
            setStroke(dp(2), color(stroke))
        }
    }

    fun marked() = frame("accent", fill("accent", 0x26))

    fun round(tint: Int, radius: Int = 999) = GradientDrawable().apply {
        setColor(tint)
        if (oneui) cornerRadius = dp(radius).toFloat()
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
        textSize = if (oneui) 16f else 15f
        typeface = face
        setTextColor(color("fg"))
        setHintTextColor(color("fgMuted"))
        textCursorDrawable = GradientDrawable().apply {
            setColor(color("accent"))
            setSize(dp(2), 0)
        }
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        maxLines = 6
        setPadding(dp(if (oneui) 14 else 10), dp(12), dp(10), dp(12))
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
        if (oneui) setPadding(dp(18), dp(16), dp(18), dp(16)) else setPadding(dp(14), dp(12), dp(14), dp(12))
    }

    fun group(vararg children: View) = tile(*children).apply {
        setPadding(dp(if (oneui) 18 else 14), dp(2), dp(if (oneui) 18 else 14), dp(2))
        if (oneui) {
            dividerDrawable = GradientDrawable().apply {
                setColor(fill("border", 0x66))
                setSize(0, maxOf(1, dp(1) / 2))
            }
            showDividers = LinearLayout.SHOW_DIVIDER_MIDDLE
        }
    }

    fun section(label: String) = text(if (oneui) 14f else 12f, "fgMuted", say(label)).apply {
        if (oneui) typeface = heavy
        setPadding(dp(if (oneui) 18 else 2), dp(if (oneui) 22 else 16), 0, dp(if (oneui) 10 else 6))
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
        text(14f, if (oneui && key == "accent") "bgDim" else key, value).apply {
            gravity = Gravity.CENTER
            minWidth = dp(44)
            minHeight = dp(40)
            setPadding(dp(if (oneui) 16 else 12), 0, dp(if (oneui) 16 else 12), 0)
            if (oneui) {
                typeface = heavy
                background = round(
                    when (key) {
                        "accent" -> color("accent")
                        "fg" -> color("bgAlt")
                        else -> fill(key, 0x26)
                    },
                )
            } else {
                background = frame(if (key == "fg") "border" else key)
            }
        },
        0.9f,
        act,
    )

    fun choice(view: TextView, on: Boolean) {
        if (oneui) {
            view.background = round(if (on) color("accent") else color("bgAlt"))
            view.setTextColor(color(if (on) "bgDim" else "fg"))
        } else {
            view.background = if (on) marked() else frame()
            view.setTextColor(color(if (on) "accent" else "fg"))
        }
    }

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

    fun page(title: TextView, body: ScrollView, start: View?, vararg actions: View): LinearLayout {
        val small = line(20f, "fg", title.text).apply {
            typeface = heavy
            alpha = if (oneui) 0f else 1f
        }
        val bar = strip().apply { minimumHeight = dp(if (oneui) 56 else 44) }
        start?.let { bar.addView(it.apply { layoutParams = LinearLayout.LayoutParams(dp(44), dp(44)).apply { marginStart = -dp(8) } }) }
        bar.addView(small.apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(if (start == null) 4 else 4) } })
        actions.forEach(bar::addView)
        if (!oneui) return column(bar, body.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { topMargin = dp(8) } })
        title.apply {
            textSize = 34f
            typeface = heavy
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            setTextColor(color("fg"))
            setPadding(dp(8), dp(4), dp(8), dp(18))
        }
        val header = FrameLayout(activity).apply { addView(title, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM)) }
        val inner = body.getChildAt(0)
        body.removeView(inner)
        body.addView(column(header, inner))
        header.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        body.setOnScrollChangeListener { _, _, y, _, _ ->
            val progress = (y / maxOf(1f, header.height * 0.6f)).coerceIn(0f, 1f)
            title.alpha = 1 - progress
            small.alpha = progress
        }
        return column(bar, body.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f) })
    }

    fun show(root: View) {
        val window = activity.window
        window.setDecorFitsSystemWindows(false)
        root.setBackgroundColor(veil(0xf0))
        root.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
            view.setPadding(bars.left + dp(12), bars.top + dp(if (oneui) 4 else 12), bars.right + dp(12), bars.bottom + dp(12))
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
