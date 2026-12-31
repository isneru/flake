package dev.neru.stickers

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Rect
import android.graphics.drawable.AnimatedImageDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.os.Bundle
import android.text.InputFilter
import android.text.InputType
import android.util.LruCache
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.AbsListView
import android.widget.BaseAdapter
import android.widget.FrameLayout
import android.widget.GridView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.hypot

class Thumbs(private val activity: Activity, private val store: Store, private val size: Int) {
    private val workers = Executors.newFixedThreadPool(4)
    private val cache = LruCache<String, Drawable>(96)

    fun into(view: ImageView, id: String) {
        if (view.tag == id) return
        (view.drawable as? AnimatedImageDrawable)?.stop()
        view.tag = id
        view.setImageDrawable(null)
        cache.get(id)?.let { return play(view, it) }
        workers.execute {
            if (view.tag != id) return@execute
            val image = runCatching {
                ImageDecoder.decodeDrawable(store.source(id)) { decoder, _, _ -> decoder.setTargetSize(size, size) }
            }.getOrNull() ?: return@execute
            activity.runOnUiThread {
                cache.put(id, image)
                if (view.tag == id) play(view, image)
            }
        }
    }

    private fun play(view: ImageView, image: Drawable) {
        view.setImageDrawable(image)
        image.alpha = view.imageAlpha
        (image as? AnimatedImageDrawable)?.start()
    }

    fun close() = workers.shutdownNow()
}

@SuppressLint("ViewConstructor")
class Flow(activity: Activity, private val gap: Int) : ViewGroup(activity) {
    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val width = MeasureSpec.getSize(widthSpec)
        setMeasuredDimension(width, place(width, false))
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        place(r - l, true)
    }

    private fun place(width: Int, move: Boolean): Int {
        var x = 0
        var y = 0
        var row = 0
        for (i in 0 until childCount) {
            val child = getChildAt(i)
            if (!move) child.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.AT_MOST), MeasureSpec.UNSPECIFIED)
            if (x > 0 && x + child.measuredWidth > width) {
                x = 0
                y += row + gap
                row = 0
            }
            if (move) child.layout(x, y, x + child.measuredWidth, y + child.measuredHeight)
            x += child.measuredWidth + gap
            row = maxOf(row, child.measuredHeight)
        }
        return y + row
    }
}

@SuppressLint("ViewConstructor")
class Picker(
    private val activity: Activity,
    private val look: Look,
    private val store: Store,
    private val loose: Boolean,
    private val onPick: (String) -> Unit,
    private val onName: (String?, String) -> Unit,
) : FrameLayout(activity) {
    var picked: String? = null
        private set
    private var renaming: String? = null
    private val flow = Flow(activity, look.dp(6))
    private val chips = object : ScrollView(activity) {
        override fun onMeasure(widthSpec: Int, heightSpec: Int) =
            super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(look.dp(178), MeasureSpec.AT_MOST))
    }
    private val field = look.field("")
    private val naming: LinearLayout
    private val back = OnBackInvokedCallback { shut() }

    init {
        background = look.frame()
        setPadding(look.dp(8), look.dp(8), look.dp(8), look.dp(8))
        chips.isVerticalScrollBarEnabled = false
        chips.isVerticalFadingEdgeEnabled = true
        chips.setFadingEdgeLength(look.dp(26))
        chips.addView(flow)
        field.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        field.imeOptions = EditorInfo.IME_ACTION_DONE
        field.filters = arrayOf(InputFilter.LengthFilter(40))
        field.setOnEditorActionListener { _, _, _ ->
            submit()
            true
        }
        naming = with(look) {
            strip(button(glyph("x", "fgMuted", 20)) { shut() }, field.grow(), button(glyph("check", "accent", 22)) { submit() })
        }
        naming.visibility = View.GONE
        addView(chips, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        addView(naming, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
    }

    fun show(selected: String?) {
        val moved = selected != picked
        picked = selected
        flow.removeAllViews()
        var on: View? = null
        ((if (loose) listOf(NONE) else emptyList()) + store.names).forEach { name ->
            val chip = chip(name, name == selected)
            if (name == selected) on = chip
            flow.addView(chip)
        }
        flow.addView(plus())
        if (moved) chips.post { on?.let { it.requestRectangleOnScreen(Rect(0, 0, it.width, it.height), false) } }
    }

    private fun chip(name: String, on: Boolean) = with(look) {
        val ink = if (on) "bgDim" else "fg"
        val title = line(15f, ink, label(name)).apply {
            typeface = if (on) heavy else face
            maxWidth = dp(230)
        }
        val count = line(15f, ink, store.within(name).size.toString()).after(8).apply { alpha = 0.65f }
        press(
            strip(title, count).apply {
                background = pill(if (on) "accent" else "bgAlt")
                minimumHeight = dp(40)
                setPadding(dp(15), 0, dp(15), 0)
            },
        ) { onPick(name) }
    }

    private fun plus() = with(look) {
        val bare = store.names.isEmpty()
        val sign = glyph("plus", if (bare) "accent" else "fgMuted", 20)
        press(
            (if (bare) strip(sign, line(15f, "fg", "New category").after(8)) else strip(sign)).apply {
                minimumHeight = dp(40)
                setPadding(dp(10), 0, dp(if (bare) 16 else 10), 0)
                if (bare) background = pill("bgAlt")
            },
        ) { ask(null) }
    }

    fun ask(rename: String?) {
        if (naming.visibility != View.VISIBLE) activity.onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, back)
        renaming = rename
        field.hint = "New category"
        field.setText(rename.orEmpty())
        field.selectAll()
        chips.visibility = View.GONE
        naming.visibility = View.VISIBLE
        field.requestFocus()
        field.post { field.windowInsetsController?.show(WindowInsets.Type.ime()) }
    }

    fun shut() {
        if (naming.visibility != View.VISIBLE) return
        activity.onBackInvokedDispatcher.unregisterOnBackInvokedCallback(back)
        field.windowInsetsController?.hide(WindowInsets.Type.ime())
        field.clearFocus()
        naming.visibility = View.GONE
        chips.visibility = View.VISIBLE
    }

    private fun submit() {
        val name = field.text.toString().trim()
        val from = renaming
        shut()
        if (name.isEmpty() || name.equals(label(NONE), true)) return
        val known = store.names.firstOrNull { it.equals(name, true) }
        if (from == null) {
            onName(null, known ?: name)
        } else if (name != from && (known == null || known == from)) {
            onName(from, name)
        }
    }
}

@SuppressLint("ViewConstructor", "ClickableViewAccessibility")
class Pile(private val activity: Activity, private val look: Look, private val thumbs: Thumbs) : GridView(activity) {
    var clearing = false
    var ready: () -> Boolean = { true }
    var onStart: () -> Unit = {}
    var onHit: (String, Boolean) -> Unit = { _, _ -> }
    var onEnd: () -> Unit = {}
    var onPeek: (String?) -> Unit = {}
    var onSettled: () -> Unit = {}
    private var items = listOf<String>()
    private val hits = LinkedHashSet<String>()
    private var moving = false
    private var downX = 0f
    private var downY = 0f
    private var lastX = 0f
    private var lastY = 0f
    private var mode = IDLE
    private val slop = look.dp(8)
    private val hold = Runnable {
        val id = at(downX, downY) ?: return@Runnable
        release()
        mode = PEEK
        performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        onPeek(id)
    }
    private val settle = Runnable { settle() }
    private val edge = object : Runnable {
        override fun run() {
            if (mode != PAINT) return
            val zone = look.dp(44)
            val step = when {
                lastY < zone -> -(zone - lastY)
                lastY > height - zone -> lastY - (height - zone)
                else -> 0f
            }
            if (step != 0f) {
                scrollListBy((step.coerceIn(-zone * 1.4f, zone * 1.4f) / 4).toInt())
                hit(lastX, lastY.coerceIn(1f, height - 1f))
            }
            postOnAnimation(this)
        }
    }
    private val rows = object : BaseAdapter() {
        override fun getCount() = items.size

        override fun getItem(i: Int) = items[i]

        override fun getItemId(i: Int) = i.toLong()

        override fun getView(i: Int, old: View?, parent: ViewGroup): View {
            val view = old as? ImageView ?: ImageView(activity)
            view.layoutParams = AbsListView.LayoutParams(MATCH_PARENT, columnWidth)
            view.translationX = 0f
            view.translationY = 0f
            view.alpha = 1f
            style(view, items[i] in hits)
            thumbs.into(view, items[i])
            return view
        }
    }

    init {
        numColumns = 4
        stretchMode = STRETCH_COLUMN_WIDTH
        horizontalSpacing = look.dp(6)
        verticalSpacing = look.dp(6)
        selector = ColorDrawable(Color.TRANSPARENT)
        isVerticalScrollBarEnabled = false
        clipToPadding = false
        setPadding(0, look.dp(4), 0, look.dp(20))
        adapter = rows
        setOnScrollListener(object : OnScrollListener {
            override fun onScrollStateChanged(view: AbsListView, state: Int) {
                moving = state != OnScrollListener.SCROLL_STATE_IDLE
                if (moving) removeCallbacks(settle) else later()
            }

            override fun onScroll(view: AbsListView, first: Int, visible: Int, total: Int) {}
        })
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        super.onLayout(changed, l, t, r, b)
        systemGestureExclusionRects = listOf(Rect(0, 0, width, height))
    }

    fun fill(list: List<String>, top: Boolean) {
        removeCallbacks(settle)
        hits.clear()
        items = list
        rows.notifyDataSetChanged()
        if (top) setSelection(0)
        onSettled()
    }

    val size get() = items.size

    private fun style(view: ImageView, hit: Boolean) {
        val pad = look.dp(if (hit && !clearing) 15 else 8)
        view.setPadding(pad, pad, pad, pad)
        view.imageAlpha = if (!hit) 255 else if (clearing) 50 else 140
        view.background = if (hit && clearing) null else look.frame().apply { if (hit) setColor(blend(look.card, look.color("accent"), 0.42f)) }
    }

    private fun at(x: Float, y: Float) = items.getOrNull(pointToPosition(x.toInt(), y.toInt()))

    private fun put(id: String, on: Boolean) {
        if (on) hits += id else hits -= id
        for (i in 0 until childCount) (getChildAt(i) as ImageView).let { if (it.tag == id) style(it, on) }
        onHit(id, on)
    }

    private fun hit(x: Float, y: Float) {
        val id = at(x, y) ?: return
        if (id in hits) return
        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        put(id, true)
    }

    private fun release() {
        val now = android.os.SystemClock.uptimeMillis()
        val cancel = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, downX, downY, 0)
        super.onTouchEvent(cancel)
        cancel.recycle()
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x
        val y = event.y
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                removeCallbacks(settle)
                downX = x
                downY = y
                mode = if (moving) SCROLL else DOWN
                if (mode == DOWN) postDelayed(hold, 380)
            }
            MotionEvent.ACTION_MOVE -> {
                if (mode == PEEK) return true
                if (mode == PAINT) {
                    val steps = maxOf(1, (hypot(x - lastX, y - lastY) / look.dp(20)).toInt() + 1)
                    for (i in 1..steps) hit(lastX + (x - lastX) * i / steps, lastY + (y - lastY) * i / steps)
                    lastX = x
                    lastY = y
                    return true
                }
                if (mode == DOWN && maxOf(abs(x - downX), abs(y - downY)) > slop) {
                    removeCallbacks(hold)
                    mode = SCROLL
                    if (abs(x - downX) > abs(y - downY) && ready()) {
                        release()
                        mode = PAINT
                        onStart()
                        hit(downX, downY)
                        lastX = downX
                        lastY = downY
                        postOnAnimation(edge)
                        return onTouchEvent(event)
                    }
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                removeCallbacks(hold)
                val was = mode
                mode = IDLE
                if (was == DOWN && event.actionMasked == MotionEvent.ACTION_UP) {
                    release()
                    at(downX, downY)?.takeIf { ready() }?.let {
                        performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
                        onStart()
                        put(it, it !in hits)
                        onEnd()
                    }
                }
                if (was == PEEK) onPeek(null)
                if (was == PAINT) onEnd()
                later()
                if (was == PAINT || was == PEEK || was == DOWN && event.actionMasked == MotionEvent.ACTION_UP) return true
            }
        }
        return super.onTouchEvent(event)
    }

    private fun later() {
        removeCallbacks(settle)
        if (hits.isNotEmpty() && mode == IDLE) postDelayed(settle, 900)
    }

    fun settle() {
        removeCallbacks(settle)
        if (hits.isEmpty()) return
        val before = HashMap<String, Pair<Int, Int>>()
        for (i in 0 until childCount) getChildAt(i).let { before[it.tag as String] = it.left to it.top }
        val first = firstVisiblePosition
        val gone = items.take(first).count { it in hits }
        val top = getChildAt(0)?.top ?: 0
        items = items.filter { it !in hits }
        hits.clear()
        rows.notifyDataSetChanged()
        if (gone > 0) setSelectionFromTop((first - gone).coerceAtLeast(0), top)
        onSettled()
        viewTreeObserver.addOnPreDrawListener(object : android.view.ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                viewTreeObserver.removeOnPreDrawListener(this)
                for (i in 0 until childCount) {
                    val child = getChildAt(i)
                    val was = before[child.tag as String]
                    if (was == null) {
                        look.rise(child)
                    } else if (was.first != child.left || was.second != child.top) {
                        child.translationX = (was.first - child.left).toFloat()
                        child.translationY = (was.second - child.top).toFloat()
                        child.animate().translationX(0f).translationY(0f).setDuration(260).setInterpolator(look.ease).start()
                    }
                }
                return true
            }
        })
    }

    private companion object {
        const val IDLE = 0
        const val DOWN = 1
        const val SCROLL = 2
        const val PAINT = 3
        const val PEEK = 4
    }
}

class Sort : Activity() {
    private lateinit var look: Look
    private lateinit var store: Store
    private lateinit var thumbs: Thumbs
    private lateinit var pile: Pile
    private lateinit var picker: Picker
    private lateinit var tabs: LinearLayout
    private lateinit var about: LinearLayout
    private lateinit var packs: TextView
    private lateinit var undo: View
    private lateinit var none: TextView
    private val past = ArrayDeque<String>()
    private var current: String? = null
    private var inside = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        look = Look(this)
        store = Store(this)
        thumbs = Thumbs(this, store, resources.displayMetrics.widthPixels / 4)
        val open = intent.getStringExtra("category").orEmpty()
        inside = open in store.names
        current = if (inside) open else store.names.firstOrNull()
        with(look) {
            tabs = strip().apply {
                background = pill("card")
                setPadding(dp(4), dp(4), dp(4), dp(4))
            }
            undo = button(glyph("undo-2", "fg", 22)) { back() }
            packs = line(14f, "named")
            about = strip(
                packs.grow(),
                button(glyph("pencil", "fg", 19)) { picker.ask(current) },
                button(glyph("trash-2", "error", 19)) { delete() },
            ).apply { setPadding(dp(8), 0, 0, 0) }
            none = text(16f, "fgMuted").apply { gravity = Gravity.CENTER }
            pile = Pile(this@Sort, this, thumbs)
            picker = Picker(this@Sort, this, store, false, ::pick, ::name)
            picker.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(6) }
            val peek = ImageView(this@Sort).apply {
                val side = resources.displayMetrics.widthPixels * 78 / 100
                layoutParams = FrameLayout.LayoutParams(side, side, Gravity.CENTER)
            }
            val shade = FrameLayout(this@Sort).apply {
                setBackgroundColor(fill("bgDim", 0xd0))
                alpha = 0f
                addView(peek)
            }
            pile.ready = {
                picker.shut()
                (current != null).also { if (!it) picker.ask(null) }
            }
            pile.onStart = ::mark
            pile.onHit = { id, on ->
                store.put(id, if (on == inside) NONE else current!!)
                refresh()
            }
            pile.onEnd = store::save
            pile.onSettled = { none.text = if (pile.size > 0) "" else if (inside) "Empty" else "Everything is sorted" }
            pile.onPeek = { id ->
                if (id != null) {
                    val image = runCatching { ImageDecoder.decodeDrawable(store.source(id)) }.getOrNull()
                    peek.setImageDrawable(image)
                    (image as? AnimatedImageDrawable)?.start()
                }
                shade.animate().alpha(if (id == null) 0f else 1f).setDuration(140).start()
            }
            val body = FrameLayout(this@Sort).apply {
                addView(pile)
                addView(none, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            }
            val page = column(strip(tabs.grow(), undo.after(4)).apply { setPadding(0, 0, 0, dp(6)) }, about, body, picker)
            body.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f)
            about.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
            page.setBackgroundColor(color("bgDim"))
            show(page)
            addContentView(shade, ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
        turn(inside)
    }

    private fun mark() {
        past += store.snapshot()
        if (past.size > 100) past.removeFirst()
    }

    private fun refresh() {
        val category = current
        tabs.removeAllViews()
        with(look) {
            fun tab(name: String, on: Boolean, act: () -> Unit) = press(
                strip(line(15f, if (on) "fg" else "fgMuted", label(name)).apply { maxWidth = dp(150) }, line(15f, "number", store.within(name).size.toString()).after(7)).apply {
                    gravity = Gravity.CENTER
                    minimumHeight = dp(38)
                    setPadding(dp(14), 0, dp(14), 0)
                    if (on) background = pill("bgAlt")
                },
            ) { act() }
            tabs.addView(tab(NONE, !inside) { turn(false) }, LinearLayout.LayoutParams(if (category == null) MATCH_PARENT else WRAP_CONTENT, WRAP_CONTENT))
            if (category != null) tabs.addView(tab(category, inside) { turn(true) }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
        }
        about.visibility = if (inside) View.VISIBLE else View.GONE
        if (inside && category != null) packs.text = size(store.within(category).size)
        undo.isEnabled = past.isNotEmpty()
        undo.alpha = if (past.isEmpty()) 0.25f else 1f
        picker.show(category)
    }

    private fun size(count: Int) = when {
        count == 0 -> "Empty"
        count < MIN_PACK -> "${MIN_PACK - count} more for a pack"
        count <= PER_PACK -> "1 pack"
        else -> "${(count + PER_PACK - 1) / PER_PACK} packs"
    }

    private fun turn(into: Boolean, top: Boolean = true) {
        picker.shut()
        inside = into && current != null
        pile.clearing = inside
        pile.fill(store.within(if (inside) current!! else NONE), top)
        refresh()
    }

    private fun pick(name: String) {
        pile.settle()
        current = name
        if (inside) turn(true) else refresh()
    }

    private fun name(from: String?, to: String) {
        if (from != null || to !in store.names) mark()
        if (from != null) store.rename(from, to) else if (to !in store.names) store.names += to
        store.save()
        pick(to)
    }

    private fun delete() {
        val category = current ?: return
        mark()
        val index = store.names.indexOf(category)
        store.delete(category)
        store.save()
        current = store.names.getOrNull(maxOf(0, index - 1))
        turn(false)
    }

    private fun back() {
        store.restore(past.removeLastOrNull() ?: return)
        store.save()
        if (current !in store.names) current = store.names.firstOrNull()
        turn(inside, false)
    }

    override fun onDestroy() {
        thumbs.close()
        super.onDestroy()
    }
}
