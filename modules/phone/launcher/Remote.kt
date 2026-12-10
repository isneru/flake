package dev.neru.bare

import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.util.concurrent.Executors
import org.json.JSONObject

private val queue = Executors.newSingleThreadExecutor()

fun Home.remote(action: String) {
    val context = applicationContext
    queue.execute { runCatching { Link.run(context, "remote $action") } }
}

private class Face(val badge: FrameLayout, val icon: ImageView, val title: TextView, val detail: TextView, val toggle: ImageView) {
    var usb: Boolean? = null
}

private var remoteFace: Face? = null

private fun Home.disc(icon: ImageView, act: () -> Unit) =
    press(
        FrameLayout(this).apply {
            background = dot("fgMuted").apply { setColor(mix(color("card"), color("fgMuted"), 0.22f)) }
            put(icon)
        },
        0.9f,
        act,
    ).apply { layoutParams = LinearLayout.LayoutParams(dp(44), dp(44)).apply { marginStart = dp(8) } }

fun Home.remoteTile(): View {
    val icon = glyph("presentation", "fgMuted", 20)
    val badge = FrameLayout(this).apply {
        background = dot("fgMuted").apply { setColor(mix(color("card"), color("fgMuted"), 0.22f)) }
        layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
        put(icon)
    }
    val title = line(15f, "fg", say("Remote")).apply { typeface = heavy }
    val detail = line(if (oneui) 13f else 12f, "fgMuted", say("PC out of reach"))
    val toggle = glyph("play", "accent", 20)
    val shown = Face(badge, icon, title, detail, toggle)
    remoteFace = shown
    val words = column(title, detail).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = dp(12) } }
    val play = disc(toggle) {
        mark(toggle, if (toggle.contentDescription == "play") "pause" else "play", "accent")
        remote("play")
        remoteState(shown.usb)
    }
    return press(tile(strip(badge, words, play, disc(glyph("mouse", "accent", 20)) { go("touchpad") })), 0.97f) { go("remote") }
}

fun Home.remoteState(usb: Boolean?) {
    val shown = remoteFace ?: return
    shown.usb = usb
    if (usb == null || !shown.badge.isAttachedToWindow) return paint(shown, null)
    val context = applicationContext
    queue.execute {
        val now = runCatching { JSONObject(Link.run(context, "now")) }.getOrNull()
        runOnUiThread { paint(shown, now) }
    }
}

private fun Home.paint(shown: Face, now: JSONObject?) {
    val key = when {
        now == null -> "fgMuted"
        shown.usb == true -> "success"
        else -> "accent"
    }
    val track = now?.optString("title").orEmpty()
    val playing = now?.optBoolean("playing") == true
    (shown.badge.background as GradientDrawable).setColor(mix(color("card"), color(key), 0.22f))
    mark(shown.icon, if (track.isEmpty()) "presentation" else "music", key)
    shown.title.text = track.ifEmpty { say("Remote") }
    shown.detail.text = when {
        now == null -> say("PC out of reach")
        track.isNotEmpty() -> now.optString("artist").ifEmpty { say(if (playing) "Playing on the PC" else "Paused on the PC") }
        shown.usb == true -> say("PC over USB")
        else -> say("PC over the tailnet")
    }
    mark(shown.toggle, if (playing) "pause" else "play", "accent")
}

private fun Home.caption(value: String) = text(if (oneui) 14f else 12f, "fgMuted", say(value)).apply {
    if (oneui) typeface = heavy
    setPadding(dp(if (oneui) 18 else 2), dp(20), 0, dp(10))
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
                strip(glyph("mouse", "accent", 20), text(15f, "fg", say("Touchpad")).after(14)).apply {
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
        text(12f, "fgMuted", say("The volume keys turn slides while this screen is open.")).apply {
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
            setPadding(0, dp(12), 0, 0)
        },
        caption("PC"),
        pads(
            press(
                strip(glyph("lock", "accent", 20), text(15f, "fg", say("Lock the PC")).after(14)).apply {
                    background = frame()
                    setPadding(dp(18), dp(16), dp(18), dp(16))
                },
                0.97f,
            ) { remote("lock") }.apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) },
        ),
    ).apply { keepScreenOn = true }
    return Screen("remote", surface(heading(say("Remote")), scroll(body)))
}
