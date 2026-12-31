package dev.neru.bare

import android.content.Context
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.FrameLayout
import kotlin.math.abs
import kotlin.math.pow

private const val SLIDE = 240L

class Side(context: Context, private val scene: View, private val panel: View, page: Int) : FrameLayout(context) {
    private val wide = (resources.displayMetrics.widthPixels * 0.84f).toInt()
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var progress = 0f
    private var fromX = 0f
    private var fromY = 0f
    private var dragging = false
    var shown = false
        private set

    init {
        setBackgroundColor(page)
        panel.visibility = INVISIBLE
        addView(panel, wide, MATCH_PARENT)
        addView(scene, MATCH_PARENT, MATCH_PARENT)
    }

    fun open() {
        shown = true
        slide(1f) {}
    }

    fun close(then: () -> Unit = {}) {
        shown = false
        slide(0f, then)
    }

    private fun slide(to: Float, then: () -> Unit) {
        scene.animate().cancel()
        val from = progress
        scene.animate().setDuration(SLIDE).setInterpolator { 1f - (1f - it).pow(4) }
            .setUpdateListener { place(from + (to - from) * it.animatedValue as Float) }
            .withEndAction {
                scene.animate().setUpdateListener(null)
                place(to)
                then()
            }.start()
    }

    private fun place(value: Float) {
        progress = value
        panel.visibility = if (value > 0f) VISIBLE else INVISIBLE
        panel.alpha = value
        panel.translationX = (value - 1f) * wide / 4
        scene.translationX = value * wide
    }

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        if (!shown) return false
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                fromX = event.x
                fromY = event.y
                dragging = false
                return event.x > wide
            }
            MotionEvent.ACTION_MOVE -> if (fromX - event.x > slop && fromX - event.x > abs(event.y - fromY)) {
                dragging = true
                fromX = event.x
            }
        }
        return dragging
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> {
                if (fromX - event.x > slop) dragging = true
                if (dragging) place((1f - (fromX - event.x) / wide).coerceIn(0f, 1f))
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                val stay = if (dragging) progress > 0.7f else event.x < wide
                dragging = false
                if (stay) open() else close()
            }
        }
        return shown
    }
}
