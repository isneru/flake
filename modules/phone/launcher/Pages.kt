package dev.neru.bare

import android.animation.ValueAnimator
import android.view.MotionEvent
import android.view.VelocityTracker
import android.view.ViewConfiguration
import android.view.ViewGroup
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sign

class Pages(private val home: Home, private val turned: (Int) -> Unit) : ViewGroup(home) {
    var page = 0
        private set
    private val slop = ViewConfiguration.get(home).scaledTouchSlop
    private val fling = ViewConfiguration.get(home).scaledMinimumFlingVelocity * 4
    private var downX = 0f
    private var downY = 0f
    private var from = 0
    private var dragging = false
    private var tracker: VelocityTracker? = null
    private var settling: ValueAnimator? = null

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val width = MeasureSpec.getSize(widthSpec)
        val height = MeasureSpec.getSize(heightSpec)
        for (i in 0 until childCount) {
            getChildAt(i).measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
        }
        setMeasuredDimension(width, height)
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        for (i in 0 until childCount) getChildAt(i).layout(i * width, 0, (i + 1) * width, b - t)
        if (settling == null && !dragging) scrollTo(page * width, 0)
    }

    fun show(index: Int, animate: Boolean = true) {
        val target = index.coerceIn(0, maxOf(0, childCount - 1))
        val moved = target != page
        page = target
        settling?.cancel()
        settling = null
        if (!animate || width == 0) {
            scrollTo(page * width, 0)
        } else {
            settling = ValueAnimator.ofInt(scrollX, page * width).apply {
                duration = MORPH
                interpolator = home.ease
                addUpdateListener { scrollTo(it.animatedValue as Int, 0) }
                start()
            }
        }
        if (moved) turned(page)
    }

    private fun sideways(event: MotionEvent): Boolean {
        val dx = event.x - downX
        val dy = event.y - downY
        return childCount > 1 && abs(dx) > slop && abs(dx) > abs(dy) * 1.5f
    }

    private fun start(event: MotionEvent) {
        downX = event.x
        downY = event.y
        from = scrollX
        dragging = false
        tracker?.recycle()
        tracker = VelocityTracker.obtain().apply { addMovement(event) }
    }

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> start(event)
            MotionEvent.ACTION_MOVE -> {
                tracker?.addMovement(event)
                if (sideways(event)) {
                    dragging = true
                    settling?.cancel()
                    settling = null
                    downX = event.x
                    from = scrollX
                    parent.requestDisallowInterceptTouchEvent(true)
                }
            }
        }
        return dragging
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> start(event)
            MotionEvent.ACTION_MOVE -> {
                tracker?.addMovement(event)
                if (!dragging && sideways(event)) {
                    dragging = true
                    downX = event.x
                    from = scrollX
                }
                if (dragging) {
                    val end = (childCount - 1) * width
                    var to = from - (event.x - downX)
                    if (to < 0) to /= 3
                    if (to > end) to = end + (to - end) / 3
                    scrollTo(to.roundToInt(), 0)
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (dragging) {
                    val speed = tracker?.run {
                        computeCurrentVelocity(1000)
                        xVelocity
                    } ?: 0f
                    val target = if (abs(speed) > fling) page - speed.sign.toInt() else (scrollX.toFloat() / width).roundToInt()
                    dragging = false
                    show(target)
                }
                tracker?.recycle()
                tracker = null
            }
        }
        return true
    }
}
