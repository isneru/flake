package dev.neru.vela

import android.content.Context
import android.view.Gravity
import android.view.MotionEvent
import android.webkit.WebView
import android.widget.FrameLayout

class Page(context: Context) : WebView(context) {
    var atTop = false

    override fun onOverScrolled(x: Int, y: Int, clampedX: Boolean, clampedY: Boolean) {
        super.onOverScrolled(x, y, clampedX, clampedY)
        if (clampedY && y == 0) atTop = true
    }

    override fun onScrollChanged(left: Int, top: Int, oldLeft: Int, oldTop: Int) {
        super.onScrollChanged(left, top, oldLeft, oldTop)
        if (top > 0) atTop = false
    }
}

class Pull(context: Context, private val look: Look, private val target: () -> Page?, private val refresh: () -> Unit) : FrameLayout(context) {
    private val size = look.dp(40)
    private val reach = look.dp(96).toFloat()
    private val spinner = FrameLayout(context).apply {
        background = look.round(look.card)
        elevation = look.dp(4).toFloat()
        addView(look.glyph("refresh-cw", "accent", 20), LayoutParams(look.dp(20), look.dp(20), Gravity.CENTER))
        alpha = 0f
        translationY = -size.toFloat()
    }
    private var last = 0f
    private var pulled = 0f
    private var pulling = false

    fun attach() {
        if (spinner.parent == null) addView(spinner, LayoutParams(size, size, Gravity.CENTER_HORIZONTAL or Gravity.TOP))
        spinner.bringToFront()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        val page = target()
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                page?.atTop = false
                pulling = false
                pulled = 0f
                last = event.y
            }
            MotionEvent.ACTION_MOVE -> {
                val step = event.y - last
                last = event.y
                if (!pulling && page != null && page.atTop && page.scrollY == 0 && step > 0 && event.pointerCount == 1) {
                    pulling = true
                    val cancel = MotionEvent.obtain(event).apply { action = MotionEvent.ACTION_CANCEL }
                    super.dispatchTouchEvent(cancel)
                    cancel.recycle()
                    attach()
                }
                if (pulling) {
                    pulled = (pulled + step * 0.5f).coerceIn(0f, reach * 1.3f)
                    val progress = (pulled / reach).coerceAtMost(1f)
                    spinner.translationY = pulled - size
                    spinner.alpha = progress
                    spinner.rotation = pulled * 2.5f
                    spinner.scaleX = 0.6f + 0.4f * progress
                    spinner.scaleY = spinner.scaleX
                    return true
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> if (pulling) {
                pulling = false
                val go = event.actionMasked == MotionEvent.ACTION_UP && pulled >= reach
                if (go) {
                    spinner.performHapticFeedback(android.view.HapticFeedbackConstants.CONFIRM)
                    refresh()
                    spinner.animate().rotationBy(360f).setDuration(420).withEndAction { hide() }.start()
                } else {
                    hide()
                }
                return true
            }
        }
        return super.dispatchTouchEvent(event)
    }

    private fun hide() {
        spinner.animate().translationY(-size.toFloat()).alpha(0f).setDuration(180).start()
    }
}
