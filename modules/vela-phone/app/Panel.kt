package dev.neru.vela

import android.app.Activity
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout

private val ASKED = listOf("camera" to "Camera", "microphone" to "Microphone", "location" to "Location")

class Panel(private val activity: Activity, private val store: Store, private val look: Look, private val shots: Shots, private val url: String, private val changed: (reload: Boolean) -> Unit) {
    private val host = Adblock.host(url)
    val view = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        background = look.round(look.card, 24)
        setPadding(look.dp(20), look.dp(16), look.dp(16), look.dp(16))
    }

    init {
        fill()
    }

    private fun set(reload: Boolean, act: () -> Unit) {
        act()
        changed(reload)
        fill()
    }

    private fun line(label: String, vararg controls: View) = view.addView(LinearLayout(activity).apply {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = look.dp(48)
        addView(look.line(16f, "fg", label), LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
        controls.forEach(::addView)
    })

    private fun fill() {
        view.removeAllViews()
        view.addView(LinearLayout(activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, look.dp(8))
            addView(look.site(shots, url, 20))
            addView(look.line(17f, "fg", host.removePrefix("www.")).apply { typeface = look.heavy }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = look.dp(12) })
            if (url.startsWith("http://")) addView(look.line(13f, "soon", "Not encrypted"))
        })
        val zoom = store.zoom(host)
        line(
            "Text size",
            *listOfNotNull(
                look.chip("Reset", false) { set(false) { store.zoom(host, 100) } }.takeIf { zoom != 100 },
                look.icon("minus", "fg", 40) { set(false) { store.zoom(host, (zoom - 10).coerceAtLeast(50)) } },
                look.line(15f, "number", "$zoom%").apply {
                    gravity = Gravity.CENTER
                    minWidth = look.dp(48)
                },
                look.icon("plus", "fg", 40) { set(false) { store.zoom(host, (zoom + 10).coerceAtMost(200)) } },
            ).toTypedArray(),
        )
        if (look.dark) {
            val dark = host !in store.light
            line("Darken pages", look.chip(if (dark) "On" else "Off", dark) { set(true) { store.toggleLight(host) } })
        }
        val blocking = host !in store.allowed
        line("Block ads", look.chip(if (blocking) "On" else "Off", blocking) { set(true) { store.toggleAllowed(host) } })
        val origin = origin(url)
        val answers = store.permissions(origin)
        val asked = ASKED.filter { it.first in answers }
        if (asked.isEmpty()) return
        view.addView(look.text(14f, "kind", "Permissions").apply {
            typeface = look.heavy
            setPadding(0, look.dp(12), 0, look.dp(4))
        })
        asked.forEach { (kind, name) ->
            val answer = answers.getValue(kind)
            line(
                name,
                look.chip("Ask", false) { set(true) { store.remember(origin, kind, null) } },
                look.chip("Allow", answer) { set(true) { store.remember(origin, kind, true) } },
                look.chip("Block", !answer) { set(true) { store.remember(origin, kind, false) } },
            )
        }
    }
}
