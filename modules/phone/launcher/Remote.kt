package dev.neru.bare

import android.annotation.SuppressLint
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import org.json.JSONObject
import kotlin.math.roundToInt

private val queue = Executors.newSingleThreadExecutor()

fun Home.remote(action: String) {
    val context = applicationContext
    queue.execute { runCatching { Link.run(context, "remote $action") } }
}

private class Face(val badge: FrameLayout, val icon: ImageView, val title: TextView, val detail: TextView, val toggle: ImageView)

private class Volume(val badge: FrameLayout, val icon: ImageView, val slider: Slider, val value: TextView)

private class Shut(val badge: FrameLayout, val icon: ImageView, val detail: TextView)

private class Slides(val tile: View, val badge: FrameLayout, val icon: ImageView, val detail: TextView, val halves: List<FrameLayout>)

private var remoteFace: Face? = null
private var mediaFace: Face? = null
private var volumeFace: Volume? = null
private var lockFace: Shut? = null
private var padFace: Pair<FrameLayout, ImageView>? = null
private var slidesFace: Slides? = null
private var route: Boolean? = null
private val wanted = AtomicInteger(-1)

var presenting = false
    private set

var touchLocked = false
    private set

private val pressed = mutableSetOf<Int>()
private var chorded = false
private var unlock: Runnable? = null
private var shade: View? = null
private var hint: View? = null

private fun Home.badge(icon: ImageView) = FrameLayout(this).apply {
    background = dot("fgMuted").apply { setColor(mix(color("card"), color("fgMuted"), 0.22f)) }
    layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
    put(icon)
}

private fun Home.tone(badge: FrameLayout, icon: ImageView, name: String, key: String) {
    (badge.background as GradientDrawable).setColor(mix(color("card"), color(key), 0.22f))
    mark(icon, name, key)
}

private fun Home.disc(icon: ImageView, act: () -> Unit) =
    press(
        FrameLayout(this).apply {
            background = dot("fgMuted").apply { setColor(mix(color("card"), color("fgMuted"), 0.22f)) }
            put(icon)
        },
        0.9f,
        act,
    ).apply { layoutParams = LinearLayout.LayoutParams(dp(44), dp(44)).apply { marginStart = dp(8) } }

private fun Home.words(title: TextView, detail: TextView) =
    column(title, detail).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(12) } }

private fun Home.named(value: String) = line(15f, "fg", value).apply { typeface = heavy }

private fun Home.detail(value: String) = line(13f, "named", value)

private fun Home.flip(face: Face) {
    mark(face.toggle, if (face.toggle.contentDescription == "play") "pause" else "play", "accent")
    remote("play")
    remoteState(route)
}

fun Home.remoteTile(): View {
    val icon = glyph("presentation", "fgMuted", 20)
    val badge = badge(icon)
    val toggle = glyph("play", "accent", 20)
    val shown = Face(badge, icon, named("Remote"), detail("PC out of reach"), toggle)
    remoteFace = shown
    val play = disc(toggle) { flip(shown) }
    return press(tile(strip(badge, words(shown.title, shown.detail), play, disc(glyph("mouse", "accent", 20)) { go("touchpad") })), 0.97f) { go("remote") }
}

fun Home.pcMediaTile(): View {
    val icon = glyph("music", "fgMuted", 20)
    val badge = badge(icon)
    val toggle = glyph("play", "accent", 20)
    val shown = Face(badge, icon, named("PC media"), detail("PC out of reach"), toggle)
    mediaFace = shown
    return tile(
        strip(
            badge,
            words(shown.title, shown.detail),
            disc(glyph("skip-back", "accent", 20)) { remote("previous"); remoteState(route) },
            disc(toggle) { flip(shown) },
            disc(glyph("skip-forward", "accent", 20)) { remote("next"); remoteState(route) },
        ),
    ).apply { isClickable = true }
}

@SuppressLint("ViewConstructor")
private class Slider(private val home: Home, private val moved: (Int) -> Unit) : View(home) {
    var level = 0
    var muted = false
    var held = false
        private set
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val track = Path()

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        val radius = h / 2f
        track.reset()
        track.addRoundRect(0f, 0f, w.toFloat(), h.toFloat(), radius, radius, Path.Direction.CW)
    }

    override fun onDraw(canvas: Canvas) {
        canvas.save()
        canvas.clipPath(track)
        paint.color = home.fill("fgMuted", 0x33)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
        paint.color = home.color(if (muted) "fgMuted" else "accent")
        canvas.drawRect(0f, 0f, width * level / 100f, height.toFloat(), paint)
        canvas.restore()
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                held = true
                parent.requestDisallowInterceptTouchEvent(true)
                generateSequence(parent) { it.parent }.filterIsInstance<Board>().firstOrNull()?.hold()
                performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                slide(event.x)
            }
            MotionEvent.ACTION_MOVE -> slide(event.x)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> held = false
        }
        return true
    }

    private fun slide(x: Float) {
        val next = (x / width * 100).roundToInt().coerceIn(0, 100)
        if (next == level && !muted) return
        level = next
        muted = false
        invalidate()
        moved(next)
    }
}

private fun Home.setLevel(value: Int) {
    if (wanted.getAndSet(value) != -1) return
    val context = applicationContext
    queue.execute {
        val next = wanted.getAndSet(-1)
        if (next >= 0) runCatching { Link.run(context, "level $next") }
    }
}

private fun Home.showVolume(face: Volume) {
    face.value.text = if (face.slider.muted) "Muted" else "${face.slider.level}%"
    mark(face.icon, if (face.slider.muted) "volume-x" else "volume-2", if (face.slider.muted) "fgMuted" else "accent")
    face.slider.invalidate()
}

fun Home.volumeTile(): View {
    val icon = glyph("volume-2", "accent", 20)
    val value = line(13f, "number", "--").apply {
        gravity = Gravity.END
        layoutParams = LinearLayout.LayoutParams(dp(52), WRAP_CONTENT).apply { marginStart = dp(12) }
    }
    lateinit var face: Volume
    val slider = Slider(this) { showVolume(face); setLevel(it) }.apply {
        layoutParams = LinearLayout.LayoutParams(0, dp(32), 1f).apply { marginStart = dp(12) }
    }
    val mute = disc(icon) {
        face.slider.muted = !face.slider.muted
        showVolume(face)
        remote("mute")
    }.apply { layoutParams = LinearLayout.LayoutParams(dp(44), dp(44)) }
    face = Volume(mute, icon, slider, value)
    volumeFace = face
    return tile(strip(mute, slider, value)).apply { isClickable = true }
}

fun Home.lockTile(): View {
    val icon = glyph("lock", "fgMuted", 20)
    val badge = badge(icon)
    val shown = Shut(badge, icon, detail("PC out of reach"))
    lockFace = shown
    return press(tile(strip(badge, words(named("Lock PC"), shown.detail))), 0.97f) {
        shown.detail.text = "Locked"
        remote("lock")
        remoteState(route)
    }
}

fun Home.touchpadTile(): View {
    val icon = glyph("mouse", "fgMuted", 20)
    val badge = badge(icon)
    padFace = badge to icon
    return press(tile(strip(badge, words(named("Touchpad"), detail("Pointer and scrolling")))), 0.97f) { go("touchpad") }
}

fun Home.slideKey(event: KeyEvent): Boolean {
    val turn = when (event.keyCode) {
        KeyEvent.KEYCODE_VOLUME_UP -> "forward"
        KeyEvent.KEYCODE_VOLUME_DOWN -> "back"
        else -> return false
    }
    if (touchLocked) {
        chord(event, turn)
        return true
    }
    if (!presenting && stack.lastOrNull()?.key != "remote") return false
    if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
        remote(turn)
        if (presenting) slidesFace?.halves?.get(if (turn == "back") 0 else 1)?.let(::nudge)
    }
    return true
}

private fun Home.chord(event: KeyEvent, turn: String) {
    val root = window.decorView
    when (event.action) {
        KeyEvent.ACTION_DOWN -> if (event.repeatCount == 0) {
            pressed += event.keyCode
            if (pressed.size == 2) {
                chorded = true
                unlock = Runnable { unlockTouch() }.also { root.postDelayed(it, 3000) }
            }
        }
        KeyEvent.ACTION_UP -> {
            pressed -= event.keyCode
            unlock?.let(root::removeCallbacks)
            unlock = null
            if (!chorded) remote(turn)
            if (pressed.isEmpty()) chorded = false
        }
    }
}

private fun Home.showShade() {
    shade?.let { (it.parent as? ViewGroup)?.removeView(it) }
    val words = text(14f, "fg", "Touch is locked. The volume keys turn slides.\nHold both volume keys for 3 seconds to unlock.").apply { gravity = Gravity.CENTER }
    val note = column(glyph("lock", "accent", 40), words.below(16)).apply { gravity = Gravity.CENTER_HORIZONTAL; setPadding(dp(32), 0, dp(32), 0) }
    hint = note
    shade = FrameLayout(this).apply {
        setBackgroundColor(Color.BLACK)
        keepScreenOn = true
        put(note)
    }
    (window.decorView as ViewGroup).addView(shade, MATCH_PARENT, MATCH_PARENT)
    dim(true)
    showHint()
}

private fun Home.dim(on: Boolean) {
    window.attributes = window.attributes.apply {
        screenBrightness = if (on) WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_OFF else WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
    }
    window.insetsController?.run {
        systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (on) hide(WindowInsets.Type.systemBars()) else show(WindowInsets.Type.systemBars())
    }
}

private fun Home.showHint() {
    val note = hint ?: return
    note.animate().cancel()
    note.alpha = 1f
    note.animate().alpha(0f).setStartDelay(4000).setDuration(400).start()
}

fun Home.touchBlocked(event: MotionEvent): Boolean {
    if (!touchLocked) return false
    if (shade?.parent !== window.decorView) showShade() else if (event.actionMasked == MotionEvent.ACTION_DOWN) showHint()
    return true
}

private fun Home.lockTouch() {
    touchLocked = true
    presenting = true
    pressed.clear()
    chorded = false
    paintSlides()
    showShade()
}

private fun Home.unlockTouch() {
    touchLocked = false
    unlock = null
    shade?.let { (it.parent as? ViewGroup)?.removeView(it) }
    shade = null
    hint = null
    dim(false)
    window.decorView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
    paintSlides()
}

private fun Home.nudge(half: View) {
    half.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
    half.scaleX = 0.94f
    half.scaleY = 0.94f
    glide(half).scaleX(1f).scaleY(1f).start()
}

private fun Home.paintSlides() {
    val face = slidesFace ?: return
    val key = if (presenting) "accent" else "fgMuted"
    tone(face.badge, face.icon, "presentation", key)
    face.detail.text = if (presenting) "Volume keys turn slides" else "Not presenting"
    face.detail.setTextColor(color(key))
    face.tile.keepScreenOn = presenting
    for (half in face.halves) {
        (half.background as GradientDrawable).setColor(mix(color("card"), color(key), if (presenting) 0.18f else 0.12f))
    }
}

fun Home.slidesTile(): View {
    val icon = glyph("presentation", "fgMuted", 20)
    val badge = badge(icon)
    val detail = detail("")
    val header = press(strip(badge, words(named("Slides"), detail), disc(glyph("lock", "accent", 20)) { lockTouch() }), 0.97f) {
        presenting = !presenting
        paintSlides()
    }
    val halves = listOf("arrow-left" to "back", "arrow-right" to "forward").map { (name, action) ->
        press(
            FrameLayout(this).apply {
                background = GradientDrawable().apply { cornerRadius = dp(18).toFloat() }
                put(glyph(name, "accent", 28))
            },
            0.94f,
        ) { remote(action) }
    }
    val pads = LinearLayout(this).apply {
        halves.forEachIndexed { i, half -> addView(half, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f).apply { if (i == 0) marginEnd = dp(8) }) }
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { topMargin = dp(10) }
    }
    val tile = tile(header, pads).apply { isClickable = true }
    slidesFace = Slides(tile, badge, icon, detail, halves)
    paintSlides()
    return tile
}

fun Home.remoteState(usb: Boolean?) {
    route = usb
    val shown = listOfNotNull(remoteFace?.badge, mediaFace?.badge, volumeFace?.badge, lockFace?.badge, padFace?.first)
    if (usb == null || shown.none { it.isAttachedToWindow }) return paint(null)
    val context = applicationContext
    queue.execute {
        val now = runCatching { JSONObject(Link.run(context, "now")) }.getOrNull()
        runOnUiThread { paint(now) }
    }
}

private fun Home.paint(now: JSONObject?) {
    val key = when {
        now == null -> "fgMuted"
        route == true -> "success"
        else -> "accent"
    }
    remoteFace?.let { paint(it, now, key, "Remote", "presentation") }
    mediaFace?.let { paint(it, now, key, "PC media", "music") }
    padFace?.let { (badge, icon) -> tone(badge, icon, "mouse", key) }
    lockFace?.let {
        tone(it.badge, it.icon, "lock", key)
        it.detail.text = when {
            now == null -> "PC out of reach"
            now.optBoolean("locked") -> "Locked"
            else -> "Unlocked"
        }
    }
    volumeFace?.let {
        val level = now?.optInt("level", -1) ?: -1
        if (it.slider.held) return@let
        if (level < 0) {
            it.value.text = "--"
            return@let
        }
        it.slider.level = level.coerceIn(0, 100)
        it.slider.muted = now?.optBoolean("muted") == true
        showVolume(it)
    }
}

private fun Home.paint(shown: Face, now: JSONObject?, key: String, name: String, idle: String) {
    val track = now?.optString("title").orEmpty()
    val playing = now?.optBoolean("playing") == true
    tone(shown.badge, shown.icon, if (track.isEmpty()) idle else "music", key)
    shown.title.text = track.ifEmpty { name }
    shown.detail.text = when {
        now == null -> "PC out of reach"
        track.isNotEmpty() -> now.optString("artist").ifEmpty { if (playing) "Playing on the PC" else "Paused on the PC" }
        route == true -> "PC over USB"
        else -> "PC over the tailnet"
    }
    mark(shown.toggle, if (playing) "pause" else "play", "accent")
}

private fun Home.caption(value: String) = text(14f, "fgMuted", value).apply {
    typeface = heavy
    setPadding(dp(18), dp(20), 0, dp(10))
}

private fun Home.slab(icon: String, action: String, size: Int, tall: Int) =
    press(
        LinearLayout(this).apply {
            gravity = Gravity.CENTER
            background = frame()
            minimumHeight = dp(tall)
            addView(glyph(icon, "accent", size))
        },
        0.94f,
    ) { remote(action) }.apply {
        layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginEnd = dp(8) }
    }

private fun Home.pads(vararg pads: View) = LinearLayout(this).apply {
    pads.forEach(::addView)
    (pads.last().layoutParams as LinearLayout.LayoutParams).marginEnd = 0
    layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
}

fun Home.remoteScreen(): Screen {
    val body = column(
        caption("Pointer"),
        pads(
            press(
                strip(glyph("mouse", "accent", 20), text(15f, "fg", "Touchpad").after(14)).apply {
                    background = frame()
                    setPadding(dp(18), dp(16), dp(18), dp(16))
                },
                0.97f,
            ) { go("touchpad") }.apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) },
        ),
        caption("Media"),
        pads(slab("skip-back", "previous", 26, 72), slab("play", "play", 26, 72), slab("skip-forward", "next", 26, 72)),
        caption("Volume"),
        pads(slab("minus", "quieter", 24, 64), slab("volume-x", "mute", 24, 64), slab("plus", "louder", 24, 64)),
        caption("Slides"),
        pads(slab("arrow-left", "back", 32, 140), slab("arrow-right", "forward", 32, 140)),
        caption("PC"),
        pads(
            press(
                strip(glyph("lock", "accent", 20), text(15f, "fg", "Lock the PC").after(14)).apply {
                    background = frame()
                    setPadding(dp(18), dp(16), dp(18), dp(16))
                },
                0.97f,
            ) { remote("lock") }.apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) },
        ),
    ).apply { keepScreenOn = true }
    return Screen("remote", surface(heading("Remote"), scroll(body)))
}
