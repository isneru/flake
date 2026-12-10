package dev.neru.stickers

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.StateListAnimator
import android.animation.TimeInterpolator
import android.animation.ValueAnimator
import android.app.Activity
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
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.inputmethod.EditorInfo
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
private const val STAGGER = 14L
private const val CAP = 8

fun blend(a: Int, b: Int, t: Float) = Color.rgb(
    (Color.red(a) + (Color.red(b) - Color.red(a)) * t).toInt(),
    (Color.green(a) + (Color.green(b) - Color.green(a)) * t).toInt(),
    (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t).toInt(),
)

class Look(private val activity: Activity) {
    private val theme = runCatching {
        activity.contentResolver.query(THEME, null, null, null, null)?.use { if (it.moveToFirst()) JSONObject(it.getString(0)) else null }
    }.getOrNull() ?: JSONObject()
    private val colors = COLORS.associateWith {
        val fallback = if (it.startsWith("bg")) Color.BLACK else if (it == "border") Color.DKGRAY else Color.WHITE
        runCatching { Color.parseColor(theme.getString(it)) }.getOrDefault(fallback)
    }
    private val solid = theme.optString("look") == "solid"
    val oneui = theme.optString("design", "oneui") != "bare"
    private val dark = Color.luminance(colors.getValue("bgDim")) < 0.5f
    private val card = runCatching { Color.parseColor(theme.getString("bg")) }.getOrDefault(blend(colors.getValue("bgDim"), colors.getValue("bgAlt"), 0.5f)).let {
        if (dark) blend(it, colors.getValue("bgAlt"), 0.35f) else it
    }
    private val assets = runCatching { activity.createPackageContext(LAUNCHER, 0).assets }.getOrNull()
    val face: Typeface = if (oneui) Typeface.DEFAULT else assets?.let { runCatching { Typeface.createFromAsset(it, "fonts/${theme.optString("font")}.ttf") }.getOrNull() } ?: Typeface.MONOSPACE
    val heavy: Typeface = if (oneui) Typeface.create(Typeface.DEFAULT, 600, false) else face
    private val symbols = assets?.let { runCatching { Typeface.createFromAsset(it, "icons.ttf") }.getOrNull() }
    private val ease = TimeInterpolator { 1f - (1f - it).pow(5) }

    fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    fun color(key: String) = colors.getValue(key)

    fun fill(key: String, alpha: Int) = color(key) and 0xffffff or (alpha shl 24)

    fun veil(alpha: Int) = fill("bgDim", if (solid || oneui) 0xff else alpha)

    fun cap(value: String) = if (oneui && value.isNotEmpty()) value[0].titlecase() + value.substring(1) else value

    fun frame(stroke: String = "border", tint: Int = veil(0xe0)) = GradientDrawable().apply {
        if (oneui) {
            setColor(if (stroke == "border") card else tint)
            cornerRadius = dp(20).toFloat()
            if (stroke != "border") setStroke(dp(2), color(stroke))
        } else {
            setColor(tint)
            setStroke(dp(2), color(stroke))
        }
    }

    fun pill(key: String) = GradientDrawable().apply {
        setColor(if (key == "card") card else color(key))
        cornerRadius = dp(999).toFloat()
    }

    fun marked() = frame("accent", fill("accent", 0x26))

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
        textSize = 15f
        typeface = face
        setTextColor(color("fg"))
        setHintTextColor(color("fgMuted"))
        textCursorDrawable = GradientDrawable().apply {
            setColor(color("accent"))
            setSize(dp(2), 0)
        }
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
        imeOptions = EditorInfo.IME_ACTION_GO
        setSingleLine()
        setPadding(dp(10), dp(12), dp(10), dp(12))
    }

    fun strip(vararg children: View) = LinearLayout(activity).apply {
        gravity = android.view.Gravity.CENTER_VERTICAL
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

    fun button(view: View, act: () -> Unit) = press(
        FrameLayout(activity).apply {
            minimumWidth = dp(44)
            minimumHeight = dp(44)
            addView(view, FrameLayout.LayoutParams(view.layoutParams ?: ViewGroup.LayoutParams(WRAP_CONTENT, WRAP_CONTENT)).apply { gravity = android.view.Gravity.CENTER })
        },
        0.8f,
        act,
    )

    fun busy(view: View, on: Boolean) {
        val running = view.tag as? ValueAnimator
        if (on == (running != null)) return
        if (on) {
            view.tag = ObjectAnimator.ofFloat(view, View.ALPHA, 1f, 0.3f).apply {
                duration = 700
                repeatMode = ValueAnimator.REVERSE
                repeatCount = ValueAnimator.INFINITE
                start()
            }
        } else {
            running?.cancel()
            view.tag = null
            view.alpha = 1f
        }
    }

    fun rise(view: View, index: Int) {
        view.alpha = 0f
        view.translationY = dp(14).toFloat()
        view.animate().setStartDelay(minOf(index, CAP) * STAGGER).setDuration(ENTER).setInterpolator(ease).alpha(1f).translationY(0f).start()
    }

    fun surface(title: String, close: String?, body: View, vararg actions: View) = if (oneui) headed(title, close, body, *actions) else LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        setBackgroundColor(veil(0xf0))
        val head = strip()
        if (close != null) {
            head.addView(button(glyph(close, "fg", 22)) { activity.finish() }.apply { layoutParams = LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = -dp(11) } })
        } else {
            head.addView(glyph("sticker", "accent", 22).apply { layoutParams = LinearLayout.LayoutParams(dp(22), dp(22)).apply { marginEnd = dp(5) } })
        }
        head.addView(line(20f, "fg", title).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(6) } })
        actions.forEach(head::addView)
        head.minimumHeight = dp(44)
        addView(head)
        addView(body, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { topMargin = dp(8) })
    }

    private fun headed(title: String, close: String?, body: View, vararg actions: View) = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        setBackgroundColor(color("bgDim"))
        val small = line(20f, "fg", cap(title)).apply {
            typeface = heavy
            alpha = 0f
            layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(if (close == null) 12 else 4) }
        }
        val head = strip()
        if (close != null) head.addView(button(glyph(close, "fg", 22)) { activity.finish() }.apply { layoutParams = LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { marginStart = -dp(8) } })
        head.addView(small)
        actions.forEach(head::addView)
        head.minimumHeight = dp(56)
        addView(head)
        val big = text(34f, "fg", cap(title)).apply {
            typeface = heavy
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(8), dp(4), dp(8), dp(18))
        }
        val header = FrameLayout(activity).apply { addView(big, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, android.view.Gravity.BOTTOM)) }
        if (body is ScrollView) {
            val inner = body.getChildAt(0)
            body.removeView(inner)
            body.addView(column(header, inner))
            header.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
            body.setOnScrollChangeListener { _, _, y, _, _ ->
                val progress = (y / maxOf(1f, header.height * 0.6f)).coerceIn(0f, 1f)
                big.alpha = 1 - progress
                small.alpha = progress
            }
        } else {
            small.alpha = 1f
        }
        addView(body, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
    }

    fun scroll(content: View) = ScrollView(activity).apply {
        isVerticalScrollBarEnabled = false
        clipToPadding = false
        addView(content)
    }

    fun show(root: View) {
        val window = activity.window
        window.setDecorFitsSystemWindows(false)
        root.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
            view.setPadding(bars.left + dp(12), bars.top + dp(12), bars.right + dp(12), bars.bottom + dp(12))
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
