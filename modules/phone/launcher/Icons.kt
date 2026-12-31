package dev.neru.bare

import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.Drawable

private val CODES = mapOf(
    "arrow-left" to 0xe048,
    "arrow-right" to 0xe049,
    "arrow-up" to 0xe04a,
    "battery-charging" to 0xe054,
    "battery-full" to 0xe055,
    "battery-low" to 0xe056,
    "battery-medium" to 0xe057,
    "battery-warning" to 0xe3ac,
    "bot" to 0xe1bb,
    "calendar" to 0xe063,
    "calendar-plus" to 0xe2bc,
    "calendar-range" to 0xe2bd,
    "check" to 0xe06c,
    "chevron-down" to 0xe06d,
    "chevron-left" to 0xe06e,
    "chevron-right" to 0xe06f,
    "circle-check" to 0xe226,
    "clipboard-paste" to 0xe3e8,
    "clock-4" to 0xe087,
    "cloud" to 0xe088,
    "cloud-drizzle" to 0xe08a,
    "cloud-fog" to 0xe214,
    "cloud-lightning" to 0xe08c,
    "cloud-moon" to 0xe215,
    "cloud-rain" to 0xe08e,
    "cloud-snow" to 0xe090,
    "cloud-sun" to 0xe216,
    "cpu" to 0xe0a9,
    "droplet" to 0xe0b4,
    "ellipsis-vertical" to 0xe0b7,
    "external-link" to 0xe0b9,
    "eye" to 0xe0ba,
    "file-pen" to 0xe31f,
    "file-plus" to 0xe0c9,
    "file-text" to 0xe0cc,
    "folder" to 0xe0d7,
    "globe" to 0xe0e8,
    "hard-drive" to 0xe0ed,
    "history" to 0xe1f5,
    "image" to 0xe0f6,
    "info" to 0xe0f9,
    "link" to 0xe102,
    "list-todo" to 0xe4c3,
    "locate-fixed" to 0xe1db,
    "lock" to 0xe10b,
    "map-pin" to 0xe111,
    "memory-stick" to 0xe445,
    "minus" to 0xe11c,
    "monitor" to 0xe11d,
    "moon" to 0xe11e,
    "mouse" to 0xe28e,
    "music" to 0xe122,
    "palette" to 0xe1dd,
    "panel-left" to 0xe12a,
    "pause" to 0xe12e,
    "pencil" to 0xe1f9,
    "pin" to 0xe259,
    "pin-off" to 0xe2b6,
    "play" to 0xe13c,
    "presentation" to 0xe4ae,
    "plus" to 0xe13d,
    "radio" to 0xe142,
    "refresh-cw" to 0xe145,
    "search" to 0xe151,
    "settings" to 0xe154,
    "skip-back" to 0xe15f,
    "skip-forward" to 0xe160,
    "smartphone" to 0xe163,
    "sparkles" to 0xe412,
    "square" to 0xe167,
    "square-pen" to 0xe172,
    "square-terminal" to 0xe20a,
    "sun" to 0xe178,
    "terminal" to 0xe181,
    "thermometer" to 0xe186,
    "trash-2" to 0xe18e,
    "triangle-alert" to 0xe193,
    "undo-2" to 0xe2a1,
    "usb" to 0xe356,
    "volume-2" to 0xe1ab,
    "volume-x" to 0xe1ac,
    "wind" to 0xe1b0,
    "wrench" to 0xe1b1,
    "x" to 0xe1b2,
)

class Glyph(name: String, face: Typeface) : Drawable() {
    private val code = String(Character.toChars(CODES.getValue(name)))
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = face
        textAlign = Paint.Align.CENTER
    }

    override fun draw(canvas: Canvas) {
        paint.textSize = minOf(bounds.width(), bounds.height()).toFloat()
        val metrics = paint.fontMetrics
        canvas.drawText(code, bounds.exactCenterX(), bounds.exactCenterY() - (metrics.ascent + metrics.descent) / 2, paint)
    }

    override fun setAlpha(alpha: Int) {
        paint.alpha = alpha
    }

    override fun setColorFilter(filter: ColorFilter?) {
        paint.colorFilter = filter
    }

    @Deprecated("Deprecated in Java")
    override fun getOpacity() = PixelFormat.TRANSLUCENT
}
