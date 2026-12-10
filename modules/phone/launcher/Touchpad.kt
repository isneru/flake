package dev.neru.bare

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Rect
import android.view.Choreographer
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.util.concurrent.Executors
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max

private const val MOVE = 1.5f
private const val WHEEL = 4f
private const val TAP = 300L
private const val HOLD = 450L
private const val RETRY = 3000L

private val stream = Executors.newSingleThreadExecutor()

private class Pointer(private val context: Context, private val status: (String) -> Unit) {
    private val lock = Any()
    private var pipe: Pipe? = null
    private var failed = 0L
    private var dx = 0f
    private var dy = 0f
    private var sx = 0f
    private var sy = 0f
    private var due = false

    fun move(x: Float, y: Float) = add {
        dx += x
        dy += y
    }

    fun scroll(x: Float, y: Float) = add {
        sx += x
        sy += y
    }

    fun press(button: String, down: Boolean) = stream.execute { send(take() + "${if (down) "d" else "u"} $button\n") }

    fun click(button: String) = stream.execute { send(take() + "c $button\n") }

    fun open() = stream.execute { connect(true) }

    fun close() = stream.execute {
        pipe?.let(Link::close)
        pipe = null
    }

    private fun add(change: () -> Unit) {
        synchronized(lock) {
            change()
            if (due) return
            due = true
        }
        stream.execute { send(take()) }
    }

    private fun take(): String = synchronized(lock) {
        due = false
        val mx = dx.toInt()
        val my = dy.toInt()
        val wx = sx.toInt()
        val wy = sy.toInt()
        dx -= mx
        dy -= my
        sx -= wx
        sy -= wy
        buildString {
            if (mx != 0 || my != 0) append("m $mx $my\n")
            if (wx != 0 || wy != 0) append("s $wx $wy\n")
        }
    }

    private fun connect(force: Boolean): Pipe? {
        pipe?.takeIf { !it.channel.isClosed }?.let { return it }
        pipe?.let(Link::close)
        pipe = null
        if (!force && System.currentTimeMillis() - failed < RETRY) return null
        status("connecting")
        val opened = runCatching { Link.open(context, "pointer") }.getOrNull()
        if (opened != null && runCatching { opened.input.bufferedReader().readLine() }.getOrNull() == "ready") {
            pipe = opened
            status("ready")
            return opened
        }
        opened?.let(Link::close)
        failed = System.currentTimeMillis()
        status("unreachable")
        return null
    }

    private fun send(text: String) {
        if (text.isEmpty()) return
        repeat(2) {
            val out = connect(false)?.output ?: return
            try {
                out.write(text.toByteArray())
                out.flush()
                return
            } catch (e: Exception) {
                pipe?.let(Link::close)
                pipe = null
            }
        }
    }
}

@SuppressLint("ViewConstructor")
private class Pad(home: Home, private val pointer: Pointer) : FrameLayout(home) {
    private val density = resources.displayMetrics.density
    private val slop = ViewConfiguration.get(home).scaledTouchSlop
    private val band = home.dp(100)
    private var fingers = 0
    private var start = 0L
    private var stamp = 0L
    private var lastX = 0f
    private var lastY = 0f
    private var travel = 0f
    private var vx = 0f
    private var vy = 0f
    private var dragging = false
    private var coast: Choreographer.FrameCallback? = null
    private val hold = Runnable {
        dragging = true
        pointer.press("left", true)
        performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        systemGestureExclusionRects = listOf(Rect(0, height / 2 - band, width, height / 2 + band))
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        pointer.open()
    }

    override fun onDetachedFromWindow() {
        rest()
        pointer.close()
        super.onDetachedFromWindow()
    }

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        if (visibility == View.VISIBLE) {
            pointer.open()
        } else {
            rest()
            pointer.close()
        }
    }

    private fun rest() {
        removeCallbacks(hold)
        coast?.let(Choreographer.getInstance()::removeFrameCallback)
        coast = null
        if (dragging) pointer.press("left", false)
        dragging = false
    }

    private fun centre(event: MotionEvent, skip: Int = -1): Pair<Float, Float> {
        var x = 0f
        var y = 0f
        var n = 0
        for (i in 0 until event.pointerCount) {
            if (i == skip) continue
            x += event.getX(i)
            y += event.getY(i)
            n++
        }
        return x / n to y / n
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                rest()
                parent.requestDisallowInterceptTouchEvent(true)
                fingers = 1
                start = event.eventTime
                stamp = start
                travel = 0f
                vx = 0f
                vy = 0f
                lastX = event.x
                lastY = event.y
                postDelayed(hold, HOLD)
                pointer.open()
            }
            MotionEvent.ACTION_POINTER_DOWN, MotionEvent.ACTION_POINTER_UP -> {
                val up = event.actionMasked == MotionEvent.ACTION_POINTER_UP
                if (!up) fingers = max(fingers, event.pointerCount)
                if (!dragging) removeCallbacks(hold)
                val (x, y) = centre(event, if (up) event.actionIndex else -1)
                lastX = x
                lastY = y
            }
            MotionEvent.ACTION_MOVE -> {
                val (x, y) = centre(event)
                val ddx = (x - lastX) / density
                val ddy = (y - lastY) / density
                lastX = x
                lastY = y
                val far = travel > slop
                travel += hypot(ddx, ddy) * density
                if (travel > slop) removeCallbacks(hold)
                val dt = (event.eventTime - stamp).coerceAtLeast(1)
                stamp = event.eventTime
                vx = vx * 0.5f + ddx * 1000 / dt * 0.5f
                vy = vy * 0.5f + ddy * 1000 / dt * 0.5f
                if (!far && !dragging) return true
                if (fingers == 1) pointer.move(ddx * MOVE, ddy * MOVE) else pointer.scroll(-ddx * WHEEL, ddy * WHEEL)
            }
            MotionEvent.ACTION_UP -> {
                removeCallbacks(hold)
                when {
                    dragging -> {
                        dragging = false
                        pointer.press("left", false)
                    }
                    travel <= slop && event.eventTime - start < TAP -> {
                        pointer.click(
                            when (fingers) {
                                1 -> "left"
                                2 -> "right"
                                else -> "middle"
                            },
                        )
                        performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                    }
                    fingers >= 2 && event.eventTime - stamp < 60 && hypot(vx, vy) > 300 -> glide(vx, vy)
                }
            }
            MotionEvent.ACTION_CANCEL -> rest()
        }
        return true
    }

    private fun glide(fromX: Float, fromY: Float) {
        var x = fromX
        var y = fromY
        var last = 0L
        coast = object : Choreographer.FrameCallback {
            override fun doFrame(now: Long) {
                if (last != 0L) {
                    val dt = (now - last) / 1e9f
                    pointer.scroll(-x * dt * WHEEL, y * dt * WHEEL)
                    val decay = exp(-dt / 0.35f)
                    x *= decay
                    y *= decay
                }
                last = now
                if (hypot(x, y) > 40) Choreographer.getInstance().postFrameCallback(this) else coast = null
            }
        }.also(Choreographer.getInstance()::postFrameCallback)
    }
}

private fun Home.mouseButton(pointer: Pointer, label: String, button: String) =
    LinearLayout(this).apply {
        gravity = Gravity.CENTER
        background = frame()
        minimumHeight = dp(84)
        addView(text(15f, "fg", say(label)))
        setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    pointer.press(button, true)
                    view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                    view.animate().scaleX(0.96f).scaleY(0.96f).setDuration(80).start()
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    pointer.press(button, false)
                    view.animate().scaleX(1f).scaleY(1f).setDuration(120).start()
                }
            }
            true
        }
    }

fun Home.touchpadScreen(): Screen {
    lateinit var hint: TextView
    val words = mapOf(
        "connecting" to "Connecting to the PC…",
        "unreachable" to "The PC is out of reach. Touch to try again.",
        "ready" to "Move with one finger and tap to click.\nTwo fingers scroll, and a two finger tap is a right click.\nHold still for a moment, then move, to drag.",
    )
    val pointer = Pointer(applicationContext) { state -> hint.post { hint.text = say(words.getValue(state)) } }
    hint = text(13f, "fgMuted", say(words.getValue("connecting"))).apply {
        gravity = Gravity.CENTER
        setPadding(dp(24), 0, dp(24), 0)
    }
    val pad = Pad(this, pointer).apply {
        background = frame()
        addView(hint, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER))
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
    }
    val buttons = LinearLayout(this).apply {
        addView(mouseButton(pointer, "Left", "left"), LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginEnd = dp(8) })
        addView(mouseButton(pointer, "Right", "right"), LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
    }
    return Screen("touchpad", surface(heading(say("Touchpad")), column(pad, buttons), large = false).apply { keepScreenOn = true })
}
