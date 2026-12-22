package dev.neru.bare

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.os.SystemClock
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.widget.LinearLayout
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

const val COLUMNS = 6
private const val TALLEST = 10
private const val SETTLE = 250L
private const val ROW = 64

class Widget(val id: String, val label: String, val icon: String, val least: Int, val start: Int, val view: View, val rows: Int = 1)

class Spec(val id: String, var span: Int, var rows: Int)

class Board(private val home: Home, private val save: (String) -> Unit, private val changed: (Boolean) -> Unit) : ViewGroup(home) {
    val widgets = LinkedHashMap<String, Widget>()
    val specs = mutableListOf<Spec>()
    var editing = false
        private set
    var send: ((String, Int) -> Boolean)? = null
    private val gap = home.dp(8)
    private var cell = 0
    private var unit = 0
    private val slots = HashMap<String, Rect>()
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = home.dp(2).toFloat()
    }
    private val disc = Paint(Paint.ANTI_ALIAS_FLAG)
    private val mark = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        strokeWidth = home.dp(2).toFloat()
        strokeCap = Paint.Cap.ROUND
    }
    private val slop = ViewConfiguration.get(home).scaledTouchSlop
    private var downX = 0f
    private var downY = 0f
    private var held: String? = null
    private var mode = ""
    private var grabX = 0f
    private var grabY = 0f
    private var fromSpan = 0
    private var fromHeight = 0
    private var moved = 0L
    private val lift = Runnable {
        val id = held ?: return@Runnable
        edit(true)
        performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        grab(id, downX, downY)
    }

    init {
        setWillNotDraw(false)
        clipChildren = false
    }

    fun add(widget: Widget) {
        widgets[widget.id] = widget
        (widget.view as? LinearLayout)?.let { if (it.gravity == Gravity.START or Gravity.TOP) it.gravity = Gravity.CENTER_VERTICAL }
        if (home.oneui) widget.view.elevation = home.dp(2).toFloat()
    }

    fun load(saved: String?) {
        specs.clear()
        runCatching {
            val list = JSONArray(saved)
            for (i in 0 until list.length()) {
                val item = list.getJSONObject(i)
                val widget = widgets[item.optString("id")] ?: continue
                if (specs.any { it.id == widget.id }) continue
                specs += Spec(widget.id, item.optInt("span", widget.start).coerceIn(widget.least, COLUMNS), item.optInt("tall").coerceIn(0, TALLEST))
            }
        }
        if (saved == null) widgets.values.forEach { specs += Spec(it.id, it.start, 0) }
        attach()
    }

    fun put(id: String) {
        val widget = widgets[id] ?: return
        if (specs.any { it.id == id }) return
        specs += Spec(id, widget.start, 0)
        attach()
        store()
    }

    fun drop(id: String) {
        if (specs.removeAll { it.id == id }) {
            attach()
            store()
        }
    }

    fun edit(on: Boolean) {
        if (editing == on) return
        editing = on
        held = null
        mode = ""
        changed(on)
        invalidate()
    }

    private fun attach() {
        val wanted = specs.mapNotNull { widgets[it.id]?.view }
        for (i in childCount - 1 downTo 0) if (getChildAt(i) !in wanted) removeViewAt(i)
        for (view in wanted) if (view.parent !== this) {
            (view.parent as? ViewGroup)?.removeView(view)
            addView(view)
            view.layout(0, 0, 0, 0)
        }
        requestLayout()
    }

    private fun store() = save(JSONArray(specs.map { JSONObject().put("id", it.id).put("span", it.span).put("tall", it.rows) }).toString())

    private fun width(span: Int) = span * cell + (span - 1) * gap

    private fun tall(rows: Int) = if (rows <= 0) 0 else rows * unit + (rows - 1) * gap

    private fun wanted(spec: Spec) = if (spec.rows > 0 || !home.oneui) spec.rows else widgets.getValue(spec.id).rows

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val total = MeasureSpec.getSize(widthSpec)
        cell = (total - gap * (COLUMNS - 1)) / COLUMNS
        unit = if (home.oneui) home.dp(ROW) else cell
        slots.clear()
        var top = 0
        var used = 0
        val row = mutableListOf<Spec>()
        fun flush() {
            if (row.isEmpty()) return
            val heights = row.map { spec ->
                val view = widgets.getValue(spec.id).view
                view.measure(MeasureSpec.makeMeasureSpec(width(spec.span), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
                maxOf(view.measuredHeight, tall(wanted(spec)))
            }
            val height = heights.max()
            var left = 0
            for (spec in row) {
                val view = widgets.getValue(spec.id).view
                view.measure(MeasureSpec.makeMeasureSpec(width(spec.span), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
                slots[spec.id] = Rect(left, top, left + width(spec.span), top + height)
                left += width(spec.span) + gap
            }
            top += height + gap
            row.clear()
            used = 0
        }
        for (spec in specs) {
            if (used + spec.span > COLUMNS) flush()
            row += spec
            used += spec.span
        }
        flush()
        setMeasuredDimension(total, top)
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        for (spec in specs) {
            val view = widgets.getValue(spec.id).view
            val slot = slots[spec.id] ?: continue
            val was = Rect(view.left, view.top, view.right, view.bottom)
            view.layout(slot.left, slot.top, slot.right, slot.bottom)
            if (spec.id == held && mode == "move") {
                view.translationX = downX - grabX - slot.left
                view.translationY = downY - grabY - slot.top
            } else if (editing && !was.isEmpty && (was.left != slot.left || was.top != slot.top)) {
                view.translationX += (was.left - slot.left).toFloat()
                view.translationY += (was.top - slot.top).toFloat()
                home.glide(view, MORPH).translationX(0f).translationY(0f).setUpdateListener { invalidate() }.withEndAction {
                    view.animate().setUpdateListener(null)
                    invalidate()
                }.start()
            }
        }
    }

    override fun dispatchDraw(canvas: Canvas) {
        super.dispatchDraw(canvas)
        if (!editing) return
        val radius = if (home.oneui) home.dp(RADIUS).toFloat() else 0f
        val badge = home.dp(11).toFloat()
        for (spec in specs) {
            val view = widgets.getValue(spec.id).view
            val box = RectF(view.left + view.translationX, view.top + view.translationY, view.right + view.translationX, view.bottom + view.translationY)
            line.color = home.color("accent")
            canvas.drawRoundRect(box, radius, radius, line)
            disc.color = home.color("bgAlt")
            canvas.drawCircle(box.left + badge, box.top + badge, badge, disc)
            mark.color = home.color("fg")
            canvas.drawLine(box.left + badge * 0.55f, box.top + badge, box.left + badge * 1.45f, box.top + badge, mark)
            disc.color = home.color("accent")
            canvas.drawCircle(box.right - badge, box.bottom - badge, badge * 0.7f, disc)
        }
    }

    private fun at(x: Float, y: Float, skip: String? = null) = specs.firstOrNull { spec ->
        spec.id != skip && slots[spec.id]?.contains(x.toInt(), y.toInt()) == true
    }?.id

    private fun grab(id: String, x: Float, y: Float) {
        val view = widgets.getValue(id).view
        held = id
        mode = "move"
        parent.requestDisallowInterceptTouchEvent(true)
        grabX = x - view.left
        grabY = y - view.top
        view.translationZ = home.dp(8).toFloat()
        home.glide(view, GLIDE).scaleX(1.03f).scaleY(1.03f).start()
        invalidate()
    }

    fun hold() = removeCallbacks(lift)

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        if (editing) {
            if (event.actionMasked == MotionEvent.ACTION_UP && mode == "move") up(event.x, event.y, true)
            return true
        }
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                downX = event.x
                downY = event.y
                held = at(event.x, event.y)
                if (held != null) postDelayed(lift, ViewConfiguration.getLongPressTimeout().toLong())
            }
            MotionEvent.ACTION_MOVE -> if (hypot(event.x - downX, event.y - downY) > slop) removeCallbacks(lift)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> removeCallbacks(lift)
        }
        return false
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!editing) return false
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                down(event.x, event.y)
                if (held != null) parent.requestDisallowInterceptTouchEvent(true)
            }
            MotionEvent.ACTION_MOVE -> drag(event.x, event.y)
            MotionEvent.ACTION_UP -> up(event.x, event.y, true)
            MotionEvent.ACTION_CANCEL -> up(event.x, event.y, false)
        }
        return true
    }

    private fun down(x: Float, y: Float) {
        downX = x
        downY = y
        val badge = home.dp(11).toFloat()
        val reach = home.dp(22).toFloat()
        for (spec in specs.asReversed()) {
            val slot = slots[spec.id] ?: continue
            if (hypot(x - (slot.left + badge), y - (slot.top + badge)) < reach) {
                held = spec.id
                mode = "remove"
                return
            }
            if (hypot(x - (slot.right - badge), y - (slot.bottom - badge)) < reach) {
                held = spec.id
                mode = "resize"
                fromSpan = spec.span
                fromHeight = slot.height()
                return
            }
        }
        held = at(x, y)
        mode = if (held == null) "" else "press"
    }

    private fun drag(x: Float, y: Float) {
        val id = held ?: return
        val spec = specs.firstOrNull { it.id == id } ?: return
        when (mode) {
            "press" -> if (hypot(x - downX, y - downY) > slop) {
                grab(id, downX, downY)
                drag(x, y)
            }
            "move" -> {
                downX = x
                downY = y
                val view = widgets.getValue(id).view
                val slot = slots.getValue(id)
                view.translationX = x - grabX - slot.left
                view.translationY = y - grabY - slot.top
                val target = at(x, y, id)
                val now = SystemClock.uptimeMillis()
                if (target != null && now - moved > SETTLE) {
                    moved = now
                    val to = specs.indexOfFirst { it.id == target }
                    specs.remove(spec)
                    specs.add(to, spec)
                    performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    requestLayout()
                }
                invalidate()
            }
            "resize" -> {
                val widget = widgets.getValue(id)
                val span = ((width(fromSpan) + x - downX + gap) / (cell + gap)).roundToInt().coerceIn(widget.least, COLUMNS)
                val rows = ((fromHeight + y - downY + gap) / (unit + gap)).roundToInt().coerceIn(if (home.oneui) 1 else 0, TALLEST)
                if (span != spec.span || rows != spec.rows) {
                    spec.span = span
                    spec.rows = rows
                    performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                    requestLayout()
                }
            }
        }
    }

    private fun up(x: Float, y: Float, lifted: Boolean) {
        val id = held
        when (mode) {
            "remove" -> if (id != null && lifted && hypot(x - downX, y - downY) < slop) {
                specs.removeAll { it.id == id }
                performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                attach()
                store()
            }
            "move" -> if (id != null) {
                val view = widgets.getValue(id).view
                val edge = home.dp(32)
                val side = if (x < edge) -1 else if (x > width - edge) 1 else 0
                view.translationZ = 0f
                if (side != 0 && send?.invoke(id, side) == true) {
                    view.translationX = 0f
                    view.translationY = 0f
                    view.scaleX = 1f
                    view.scaleY = 1f
                    held = null
                    mode = ""
                    return
                }
                home.glide(view, MORPH).translationX(0f).translationY(0f).scaleX(1f).scaleY(1f).withEndAction { invalidate() }.start()
                store()
            }
            "resize" -> store()
            "" -> if (lifted && abs(x - downX) < slop && abs(y - downY) < slop) edit(false)
        }
        held = null
        mode = ""
        invalidate()
    }
}
