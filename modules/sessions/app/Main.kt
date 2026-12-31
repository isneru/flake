package dev.neru.sessions

import android.Manifest
import android.app.Activity
import android.app.Dialog
import android.app.NotificationManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.provider.MediaStore
import android.text.Editable
import android.text.InputType
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StrikethroughSpan
import android.text.TextWatcher
import android.text.style.StyleSpan
import android.util.Base64
import android.view.Gravity
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TableLayout
import android.widget.TableRow
import android.widget.TextView
import android.window.OnBackInvokedDispatcher
import dev.neru.bare.Side
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.time.Duration
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.concurrent.thread
import kotlin.math.roundToInt

private const val RESULT_LINES = 40
private const val KEEP = 24
private const val ATTACH = 6
private const val SIDE = 1568
private const val SETTLE = 1500L
private val LIMITS = listOf("five_hour" to "Session", "seven_day" to "Weekly")
private val HEADING = Regex("^(#{1,6})\\s+(.*)")
private val LIST = Regex("^(\\s*)([*+-]|\\d{1,9}[.)])\\s+(.*)")
private val RULE = Regex("^\\s{0,3}([-*_])(\\s*\\1){2,}\\s*$")
private val DIVIDER = Regex("^\\s*\\|?\\s*:?-+:?\\s*(\\|\\s*:?-+:?\\s*)*\\|?\\s*$")
private val INLINE = Regex(
    "\\*\\*(.+?)\\*\\*|``\\s?(.+?)\\s?``|`([^`]+)`|\\[([^\\]]+)\\]\\([^)]+\\)|~~(.+?)~~" +
        "|(?<![\\w*])\\*(?![\\s*])(.+?)(?<![\\s*])\\*(?![\\w*])|(?<![\\w_])_(?![\\s_])(.+?)(?<![\\s_])_(?![\\w_])",
)

class Main : Activity() {
    private lateinit var look: Look
    private var observer: ContentObserver? = null
    private var key: String? = null
    private var state: TextView? = null
    private var rows: LinearLayout? = null
    private var feed: LinearLayout? = null
    private var scroller: ScrollView? = null
    private var ask: LinearLayout? = null
    private var action: FrameLayout? = null
    private var side: Side? = null
    private var pulse: View? = null
    private var search = ""
    private var ending = false
    private var end: TextView? = null
    private var again: TextView? = null
    private var sid: String? = null
    private var resuming = false
    private var field: EditText? = null
    private var hints: ScrollView? = null
    private var tray: LinearLayout? = null
    private var commands: List<JSONObject> = emptyList()
    private val attached = mutableListOf<Pair<String, Bitmap>>()
    private var asked = ""
    private var stick = true
    private var creating = false
    private var chosen: String? = null
    private var folders: LinearLayout? = null
    private var prompt: EditText? = null
    private var status: TextView? = null
    private var dirs: List<JSONObject> = emptyList()
    private val tools = mutableMapOf<String, Tool>()
    private val pictures = LinkedHashMap<String, Bitmap>()
    private val waiting = HashMap<String, MutableList<ImageView>>()
    private val listener: (JSONObject) -> Unit = ::receive

    private class Tool(val mark: TextView, val detail: LinearLayout, val result: TextView, val shots: LinearLayout)

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        look = Look(this)
        Link.restore(this)
        key = intent.getStringExtra("key")
        observer = look.follow { recreate() }
        onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) {
            when {
                side?.shown == true -> side?.close()
                key != null -> leave()
                creating -> {
                    creating = false
                    render()
                }
                else -> finish()
            }
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
        render()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra("key")?.let {
            key = it
            render()
            enter()
        }
    }

    override fun onStart() {
        super.onStart()
        Link.listen(listener)
        Link.hold(this)
        enter()
    }

    override fun onStop() {
        Link.viewing = null
        Link.unlisten(listener)
        Link.letGo()
        super.onStop()
    }

    override fun onDestroy() {
        observer?.let(contentResolver::unregisterContentObserver)
        super.onDestroy()
    }

    private fun enter() {
        val current = key ?: return
        Link.viewing = current
        getSystemService(NotificationManager::class.java).cancel(current, 0)
        Link.open(current)
    }

    private fun leave() {
        key = null
        resuming = false
        Link.viewing = null
        Link.send(JSONObject().put("t", "close"))
        render()
    }

    private fun render() {
        tools.clear()
        asked = ""
        side = null
        pulse = null
        search = ""
        when {
            key != null -> chat()
            creating -> create()
            else -> list()
        }
    }

    private fun fresh() = Link.state == "connecting" && Link.last.isNotEmpty() && SystemClock.elapsedRealtime() - Link.since < SETTLE

    private fun stateWord() = when {
        fresh() -> if (Link.last == "tether") "Connected over USB" else "Connected over the tailnet"
        else -> when (Link.state) {
            "connected" -> if (Link.route == "tether") "Connected over USB" else "Connected over the tailnet"
            "connecting" -> "Connecting"
            "unauthorized" -> "Not allowed on the PC"
            else -> "Offline"
        }
    }

    private fun begun() {
        creating = true
        if (key != null) leave() else render()
    }

    private fun index(status: View?): LinearLayout = with(look) {
        rows = column().apply { setPadding(0, 0, 0, dp(12)) }
        val head = strip(title("Sessions", 30f)).apply {
            minimumHeight = dp(64)
            setPadding(dp(4), 0, dp(12), 0)
        }
        val find = field("Search").apply {
            background = round(color("card"))
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            setPadding(dp(18), 0, dp(18), 0)
            layoutParams = LinearLayout.LayoutParams(0, dp(44), 1f)
            addTextChangedListener(
                object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}

                    override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}

                    override fun afterTextChanged(s: Editable?) {
                        search = s?.toString().orEmpty().trim()
                        fillRows()
                    }
                },
            )
        }
        val dock = strip(find, disc("square-pen", "bgDim", color("accent"), 44) { begun() }.after(8)).apply { setPadding(dp(4), dp(8), dp(4), 0) }
        val body = scroll(rows!!).apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f) }
        column(*listOfNotNull(head, status?.apply { setPadding(dp(12), 0, dp(12), 0) }, body, dock).toTypedArray())
    }

    private fun matches(row: JSONObject) = search.isEmpty() || row.optString("name").contains(search, true) || row.optString("cwd").contains(search, true)

    private fun entry(row: JSONObject, tail: View?): View = with(look) {
        val target = row.getString("key")
        val top = strip(line(16f, "fg", row.optString("name")).grow())
        tail?.let { top.addView(it.after(12)) }
        val card = column(top, line(13f, "fgMuted", row.optString("cwd") + if (row.has("via") && row.optString("via").isEmpty()) "  (watch only)" else "").below(1)).apply {
            setPadding(dp(12), dp(9), dp(12), dp(9))
            if (target == key) background = round(color("bgAlt"), 14)
        }
        row.optJSONObject("ask")?.let { card.addView(line(13f, "accent", "${it.optString("name")}: ${it.optString("head")}").below(3)) }
        press(card, 0.98f) {
            val shut = side
            when {
                shut == null -> open(target)
                target == key -> shut.close()
                else -> shut.close { open(target) }
            }
        }.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT) }
    }

    private fun lamp(status: String): View = with(look) {
        val dot = View(this@Main).apply {
            background = round(color(if (status == "idle") "fgMuted" else "accent"))
            layoutParams = LinearLayout.LayoutParams(dp(8), dp(8))
        }
        if (status == "busy") busy(dot)
        if (status == "idle") strip(dot) else strip(line(13f, statusColor(status), statusWord(status)), dot.after(8))
    }

    private fun composer(add: View?, action: View, hint: String): LinearLayout = with(look) {
        field = field(hint).apply {
            minHeight = dp(36)
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(if (add == null) 10 else 12), dp(4), dp(10), dp(4))
        }
        strip(*listOfNotNull(add, field!!.grow(), action.after(6)).toTypedArray()).apply { gravity = Gravity.BOTTOM }
    }

    private fun boxed(vararg parts: View): LinearLayout = with(look) {
        column(*parts).apply {
            background = round(color("card"), 24)
            setPadding(dp(10), dp(10), dp(10), dp(10))
            layoutParams = wide(8)
        }
    }

    private fun create() = with(look) {
        rows = null
        feed = null
        state = null
        folders = group()
        status = text(13f, "fgDim").apply {
            visibility = View.GONE
            setPadding(dp(12), dp(8), dp(12), 0)
        }
        val input = composer(null, disc("arrow-up", "bgDim", color("accent"), 36) { begin() }, "First message (optional)")
        prompt = field
        field = null
        val head = strip(
            icon("arrow-left") {
                creating = false
                render()
            },
            title("New session"),
        ).apply { minimumHeight = dp(56) }
        val body = scroll(column(section("Folder"), folders!!.apply { layoutParams = wide(0) }).apply { setPadding(dp(6), 0, dp(6), dp(12)) })
        show(column(head, well(body), status!!, boxed(input)))
        fillDirs()
        Link.send(JSONObject().put("t", "dirs"))
    }

    private fun list() = with(look) {
        feed = null
        state = line(14f, "fgMuted", stateWord()).apply { setPadding(dp(8), 0, 0, dp(4)) }
        if (fresh()) state?.postDelayed({ if (key == null && Link.state == "connecting") state?.text = stateWord() }, SETTLE)
        show(index(state))
        fillRows()
    }

    private fun fillDirs(): Unit = with(look) {
        val box = folders ?: return
        box.removeAllViews()
        if (dirs.isEmpty()) {
            box.addView(text(15f, "fgMuted", if (Link.state == "connected") "Loading" else "Not connected to the PC").apply { setPadding(dp(12), dp(14), 0, dp(14)) })
            return
        }
        if (chosen == null || dirs.none { it.optString("full") == chosen }) chosen = dirs.first().optString("full")
        for (dir in dirs) {
            val full = dir.optString("full")
            val on = full == chosen
            val tile = strip(
                glyph("folder", if (on) "accent" else "fgMuted", 18),
                line(16f, "fg", dir.optString("path")).grow().after(14),
                glyph("check", "accent", 18).apply { visibility = if (on) View.VISIBLE else View.INVISIBLE },
            ).apply {
                setPadding(dp(12), dp(14), dp(12), dp(14))
                if (on) background = round(color("bgAlt"), 14)
            }
            box.addView(
                press(tile, 0.98f) {
                    chosen = full
                    fillDirs()
                },
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT),
            )
        }
    }

    private fun begin() {
        val cwd = chosen ?: return
        if (status?.text?.startsWith("starting", ignoreCase = true) == true) return
        if (Link.state != "connected") return say("Not connected to the PC", "error")
        Link.send(JSONObject().put("t", "new").put("cwd", cwd).put("text", prompt?.text?.toString()?.trim().orEmpty()))
        say("Starting Claude in " + (dirs.firstOrNull { it.optString("full") == cwd }?.optString("path") ?: cwd), "fgDim")
    }

    private fun say(text: String, key: String) {
        val view = status ?: return
        view.text = text
        view.setTextColor(look.color(key))
        view.visibility = View.VISIBLE
    }

    private fun fillRows(): Unit = with(look) {
        val box = rows ?: return
        box.removeAllViews()
        if (Link.state == "unauthorized") {
            box.addView(
                tile(
                    text(14f, "fg", "This phone's key is not allowed on the PC yet."),
                    text(13f, "fgDim", "Add this key to modules/sessions/authorized_keys on the PC, or plug the phone in by USB and run system-manager phone sessions. Then just switch.").below(8),
                    text(11f, "fgMuted", publicKey(this@Main)).apply { setTextIsSelectable(true) }.below(8),
                    strip(
                        word("copy key", "accent") {
                            getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("key", publicKey(this@Main)))
                        },
                    ).below(10),
                ),
                wide(8),
            )
            return
        }
        box.addView(section("On the PC"))
        if (Link.rows.isEmpty()) {
            if (Link.state != "connecting") {
                val why = if (Link.state == "connected") "Nothing is running on the PC." else "Not connected to the PC."
                box.addView(text(14f, "fgMuted", why).apply { setPadding(dp(18), dp(4), 0, 0) })
                if (Link.state != "connected" && Link.reason.isNotEmpty()) box.addView(text(13f, "fgDim", Link.reason).apply { setPadding(dp(18), 0, 0, 0) }.below(8))
            }
            fillEnded(box)
            return
        }
        val list = group().apply { alpha = if (Link.state == "offline") 0.5f else 1f }
        for (row in Link.rows.filter(::matches)) {
            val status = row.optString("status")
            list.addView(entry(row, lamp(status)))
        }
        box.addView(list, wide(0))
        fillEnded(box)
    }

    private fun usage(box: LinearLayout): Unit = with(look) {
        meters()?.let {
            box.addView(section("Usage"))
            box.addView(it, wide(0))
        }
    }

    private fun fillEnded(box: LinearLayout): Unit = with(look) {
        if (search.isEmpty()) usage(box)
        val ended = Link.ended.filter(::matches)
        if (ended.isEmpty()) return
        box.addView(section("Ended"))
        val list = group().apply { alpha = if (Link.state == "offline") 0.5f else 1f }
        for (row in ended) {
            list.addView(entry(row, line(13f, "fgMuted", ago(row.optLong("since")))))
        }
        box.addView(list, wide(0))
    }

    private fun ago(at: Long): String {
        val left = Duration.ofMillis(System.currentTimeMillis() - at)
        val text = when {
            left.toMinutes() < 1 -> "Just now"
            left.toHours() < 1 -> "${left.toMinutes()} min ago"
            left.toDays() < 1 -> "${left.toHours()} h ago"
            else -> Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("EEE d MMM"))
        }
        return text
    }

    private fun meters(): View? = with(look) {
        val limits = Link.usage?.optJSONArray("limits") ?: return null
        val found = (0 until limits.length()).map(limits::getJSONObject)
        val box = group()
        for ((kind, label) in LIMITS) {
            val limit = found.firstOrNull { it.optString("kind") == kind } ?: continue
            val percent = limit.optDouble("percent", 0.0).coerceIn(0.0, 100.0)
            val key = if (percent >= 80) "error" else "accent"
            val fillBar = View(this@Main).apply {
                background = round(color(key))
                pivotX = 0f
                scaleX = (percent / 100).toFloat()
            }
            val bar = FrameLayout(this@Main).apply {
                background = round(fill("fgMuted", 0x33))
                clipToOutline = true
                addView(fillBar, MATCH_PARENT, MATCH_PARENT)
            }
            box.addView(
                column(
                    strip(text(16f, "fg", label).grow(), text(15f, key, "${percent.roundToInt()}%").apply { typeface = heavy }),
                    bar.apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(6)).apply { topMargin = dp(10) } },
                    line(13f, "fgMuted", resets(limit.optString("resets"), kind == "seven_day")).below(8),
                ).apply { setPadding(dp(12), dp(9), dp(12), dp(9)) },
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT),
            )
        }
        if (box.childCount == 0) null else box
    }

    private fun resets(value: String, weekly: Boolean): String {
        val at = when {
            value.isEmpty() -> null
            value.all(Char::isDigit) -> value.toLong().let { Instant.ofEpochMilli(if (it < 100_000_000_000L) it * 1000 else it) }
            else -> runCatching { Instant.parse(value) }.getOrNull() ?: runCatching { OffsetDateTime.parse(value).toInstant() }.getOrNull()
        } ?: return ""
        val left = Duration.between(Instant.now(), at)
        val text = when {
            left.isNegative -> "Resets soon"
            weekly -> "Resets " + at.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("EEE HH:mm"))
            left.toHours() > 0 -> "Resets in ${left.toHours()} h ${left.toMinutesPart()} min"
            else -> "Resets in ${left.toMinutesPart()} min"
        }
        return text
    }

    private fun busy(view: View) {
        view.animate().alpha(0.3f).setDuration(700).withEndAction {
            if (view.isAttachedToWindow) view.animate().alpha(1f).setDuration(700).withEndAction { if (view.isAttachedToWindow) busy(view) }.start()
        }.start()
    }

    private fun wide(top: Int) = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = look.dp(top) }

    private fun open(target: String) {
        key = target
        render()
        enter()
    }

    private fun statusWord(status: String) = when (status) {
        "busy" -> "Working"
        "waiting" -> "Waiting"
        else -> "Idle"
    }

    private fun statusColor(status: String) = when (status) {
        "busy" -> "fgDim"
        "waiting" -> "accent"
        else -> "fgMuted"
    }

    private fun row() = Link.rows.firstOrNull { it.optString("key") == key }

    private fun chat() = with(look) {
        rows = null
        val row = row()
        state = line(12f, statusColor(row?.optString("status").orEmpty()), statusWord(row?.optString("status").orEmpty())).apply { gravity = Gravity.CENTER }
        ending = false
        resuming = false
        sid = key?.takeIf { it.startsWith("s:") }?.drop(2) ?: row?.optString("id")?.takeIf { it.isNotEmpty() }
        lateinit var stop: TextView
        stop = word("End", "error") {
            val target = key ?: return@word
            if (!ending) {
                ending = true
                stop.text = "End?"
                stop.postDelayed({
                    ending = false
                    stop.text = "End"
                }, 3000)
            } else {
                Link.send(JSONObject().put("t", "kill").put("key", target))
                stop.text = "Ending"
            }
        }
        end = stop
        again = word("Resume", "accent") { submit(true) }
        val name = row?.optString("name") ?: Link.ended.firstOrNull { it.optString("key") == key }?.optString("name")
        val head = strip(
            icon("panel-left") {
                getSystemService(android.view.inputmethod.InputMethodManager::class.java).hideSoftInputFromWindow(window.decorView.windowToken, 0)
                fillRows()
                side?.open()
            },
            title(name ?: "Session"),
            icon("square-pen") { begun() },
            stop.after(4),
            again!!.after(4),
        ).apply { minimumHeight = dp(56) }
        feed = column().apply { setPadding(dp(4), dp(4), dp(4), dp(12)) }
        scroller = scroll(feed!!).apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { topMargin = dp(4) } }
        stick = true
        scroller!!.setOnScrollChangeListener { view, _, y, _, _ -> stick = y + view.height >= feed!!.height - dp(48) }
        feed!!.addOnLayoutChangeListener { view, _, _, _, _, _, _, _, _ -> if (stick) scroller?.scrollTo(0, view.height) }
        ask = column().apply { visibility = View.GONE }
        action = disc("arrow-up", "bgDim", color("accent"), 36) { act() }
        val add = disc("plus", "fg", color("bgAlt"), 36) { pick() }
        val input = composer(add, action!!, "Reply to Claude")
        hints = ScrollView(this@Main).apply {
            visibility = View.GONE
            background = round(color("card"), 22)
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
        }
        tray = strip().apply {
            visibility = View.GONE
            setPadding(dp(10), dp(8), dp(10), 0)
        }
        attached.clear()
        field!!.addTextChangedListener(
            object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}

                override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}

                override fun afterTextChanged(s: Editable?) {
                    flip()
                    hint()
                }
            },
        )
        val shelf = HorizontalScrollView(this@Main).apply {
            isHorizontalScrollBarEnabled = false
            addView(tray)
        }
        feed!!.setPadding(dp(16), dp(4), dp(16), dp(16))
        pulse = strip(View(this@Main).apply {
            background = round(color("accent"))
            layoutParams = LinearLayout.LayoutParams(dp(8), dp(8))
            busy(this)
        }, state!!.apply { textSize = 14f }.after(10)).apply {
            setPadding(dp(16), dp(10), dp(12), dp(2))
            visibility = View.GONE
        }
        val stage = column(head, well(scroller!!), pulse!!, ask!!, hints!!, boxed(shelf, input))
        val panel = index(null)
        side = Side(this@Main, stage, panel, color("bgDim"))
        show(side!!) { bars ->
            stage.setPadding(bars.left + dp(8), bars.top + dp(4), bars.right + dp(8), bars.bottom + dp(8))
            panel.setPadding(bars.left + dp(12), bars.top + dp(4), dp(8), bars.bottom + dp(8))
        }
        feed!!.addView(note("Loading"))
        refresh()
    }

    private fun working() = row()?.optString("status") == "busy"

    private fun flip() {
        val button = action ?: return
        val empty = field?.text.isNullOrBlank() && attached.isEmpty()
        val stopping = working() && empty
        val quiet = stopping || empty
        look.mark(button.getChildAt(0) as ImageView, if (stopping) "square" else "arrow-up", if (!quiet) "bgDim" else if (stopping) "fg" else "fgMuted")
        button.background = look.round(look.color(if (quiet) "bgAlt" else "accent"))
    }

    private fun act() {
        if (working() && field?.text.isNullOrBlank() && attached.isEmpty()) key?.let { Link.keys(it, "esc") } else submit()
    }

    private fun submit(wake: Boolean = false) {
        val box = field ?: return
        val text = box.text.toString().trim()
        val target = key ?: return
        val over = row() == null
        if (text.isEmpty() && attached.isEmpty() && !(over && wake)) return
        if (over && (resuming || sid == null)) return
        if (over && Link.state != "connected") return append(listOf(note("Not connected to the PC")))
        Link.send(
            JSONObject().put("t", if (over) "resume" else "send").put("key", target).put("text", text).apply {
                if (over) put("id", sid)
                if (attached.isNotEmpty()) put("images", JSONArray(attached.map { JSONObject().put("data", it.first) }))
            },
        )
        box.text.clear()
        attached.clear()
        paint()
        append(listOf(note(if (over) "Resuming on the PC" else "Sent")))
        if (over) {
            resuming = true
            refresh()
        }
    }

    private fun hint(): Unit = with(look) {
        val box = hints ?: return
        val typed = field?.text?.toString().orEmpty()
        val query = typed.drop(1).lowercase()
        val matches = if (typed.startsWith("/") && typed.none(Char::isWhitespace)) {
            commands.filter { query in it.optString("name").lowercase() }
                .sortedBy { !it.optString("name").lowercase().startsWith(query) }
        } else {
            emptyList()
        }
        box.removeAllViews()
        box.visibility = if (matches.isEmpty()) View.GONE else View.VISIBLE
        if (matches.isEmpty()) return
        val list = column().apply { setPadding(0, dp(6), 0, dp(6)) }
        matches.forEach { command ->
            val name = command.optString("name")
            val desc = command.optString("desc")
            val row = column(line(15f, "fg", "/$name").apply { typeface = mono }).apply {
                setPadding(dp(18), dp(9), dp(18), dp(9))
                if (desc.isNotEmpty()) addView(line(12f, "fgMuted", desc).below(2))
            }
            list.addView(
                press(row, 0.98f) {
                    field?.setText("/$name ")
                    field?.setSelection(field!!.text.length)
                },
            )
        }
        box.addView(list)
        box.layoutParams = (box.layoutParams as LinearLayout.LayoutParams).apply {
            height = if (matches.size > 4) dp(236) else WRAP_CONTENT
        }
    }

    private fun pick() {
        val room = ATTACH - attached.size
        if (room <= 0) return
        val intent = Intent(MediaStore.ACTION_PICK_IMAGES)
        if (room > 1) intent.putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, room)
        startActivityForResult(intent, 1)
    }

    @Deprecated("Activity result")
    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        super.onActivityResult(request, result, data)
        if (request != 1 || result != RESULT_OK || data == null) return
        val clip = data.clipData
        val uris = if (clip != null) (0 until clip.itemCount).map { clip.getItemAt(it).uri } else listOfNotNull(data.data)
        thread {
            val ready = uris.mapNotNull(::encode)
            runOnUiThread {
                attached += ready.take(ATTACH - attached.size)
                paint()
            }
        }
    }

    private fun encode(uri: Uri): Pair<String, Bitmap>? = runCatching {
        val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver, uri)) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val long = maxOf(info.size.width, info.size.height)
            if (long > SIDE) {
                val scale = SIDE.toFloat() / long
                decoder.setTargetSize((info.size.width * scale).roundToInt(), (info.size.height * scale).roundToInt())
            }
        }
        val bytes = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
        Base64.encodeToString(bytes, Base64.NO_WRAP) to bitmap
    }.getOrNull()

    private fun paint(): Unit = with(look) {
        val box = tray ?: return
        box.removeAllViews()
        box.visibility = if (attached.isEmpty()) View.GONE else View.VISIBLE
        attached.toList().forEach { entry ->
            val thumb = ImageView(this@Main).apply {
                scaleType = ImageView.ScaleType.CENTER_CROP
                setImageBitmap(entry.second)
                background = round(color("bgAlt"), 14)
                clipToOutline = true
            }
            val drop = disc("x", "fg", color("bgAlt"), 22) {
                attached.remove(entry)
                paint()
            }
            box.addView(
                FrameLayout(this@Main).apply {
                    addView(thumb, FrameLayout.LayoutParams(dp(64), dp(64), Gravity.BOTTOM or Gravity.START))
                    addView(drop, FrameLayout.LayoutParams(dp(22), dp(22), Gravity.TOP or Gravity.END))
                    layoutParams = LinearLayout.LayoutParams(dp(72), dp(72)).apply { marginEnd = dp(6) }
                },
            )
        }
        flip()
    }

    private fun refresh(): Unit = with(look) {
        val row = row()
        val status = row?.optString("status").orEmpty()
        state?.text = if (row == null) "Ended" else statusWord(status)
        state?.setTextColor(color("fgMuted"))
        pulse?.visibility = if (row == null || status == "busy") View.VISIBLE else View.GONE
        (pulse as? LinearLayout)?.getChildAt(0)?.visibility = if (row == null) View.GONE else View.VISIBLE
        row?.optString("id")?.takeIf { it.isNotEmpty() }?.let { sid = it }
        end?.visibility = if (row == null) View.GONE else View.VISIBLE
        again?.visibility = if (row == null && sid != null) View.VISIBLE else View.GONE
        again?.text = if (resuming) "Resuming" else "Resume"
        flip()
        val panel = ask ?: return
        val pending = row?.optJSONObject("ask")
        val signature = if (status == "waiting") "${row?.optString("waiting")}|${pending?.optString("ref")}" else ""
        if (signature == asked) return
        asked = signature
        panel.removeAllViews()
        if (status != "waiting") {
            panel.visibility = View.GONE
            return
        }
        val target = key ?: return
        val questions = pending?.optJSONArray("questions")
        val card = column().apply {
            background = frame()
            setPadding(dp(18), dp(16), dp(18), dp(16))
        }
        if (questions == null || questions.length() == 0) card.addView(line(13f, "accent", "Waiting for " + row?.optString("waiting")).apply { typeface = heavy })
        if (pending != null && questions == null) {
            card.addView(text(14f, "fg", "${pending.optString("name")}: ${pending.optString("head")}").below(4))
        }
        val options = pending?.optJSONArray("options")
        val buttons = LinearLayout(this@Main).apply { orientation = LinearLayout.VERTICAL }
        if (questions != null && questions.length() > 0) {
            buttons.addView(Questions(target, (0 until questions.length()).map { questions.getJSONObject(it) }).view)
        } else if (options != null && options.length() > 0) {
            for (i in 0 until options.length()) {
                val keys = Array(i) { "down" } + "enter"
                buttons.addView(word(options.getString(i)) { Link.keys(target, *keys) }.apply { gravity = Gravity.START or Gravity.CENTER_VERTICAL }.below(6))
            }
            buttons.addView(word("Dismiss", "error") { Link.keys(target, "esc") }.below(6))
        } else {
            buttons.addView(strip(word("Allow", "success") { Link.keys(target, "enter") }, word("Deny", "error") { Link.keys(target, "esc") }.after(8)).below(8))
        }
        card.addView(buttons)
        val cap = resources.displayMetrics.heightPixels / 2
        val holder = object : ScrollView(this@Main) {
            override fun onMeasure(width: Int, height: Int) =
                super.onMeasure(width, View.MeasureSpec.makeMeasureSpec(cap, View.MeasureSpec.AT_MOST))
        }.apply {
            isVerticalScrollBarEnabled = false
            addView(card)
        }
        panel.addView(holder, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) })
        panel.visibility = View.VISIBLE
        rise(holder)
    }

    private inner class Questions(private val target: String, private val asks: List<JSONObject>) {
        private val quick = asks.size == 1 && !asks[0].optBoolean("multi")
        private val picks = asks.map { mutableSetOf<Int>() }
        private val typed = Array(asks.size) { "" }
        private val paints = mutableListOf<() -> Unit>()
        private var go: TextView? = null
        private var at = 0
        private val tabs = look.strip()
        private val page = look.column()
        val view: View = look.column(
            HorizontalScrollView(this@Main).apply {
                isHorizontalScrollBarEnabled = false
                visibility = if (quick) View.GONE else View.VISIBLE
                addView(tabs)
            },
            page,
        )

        init {
            show(0)
        }

        private fun size(q: Int) = asks[q].optJSONArray("options")?.length() ?: 0

        private fun multi(q: Int) = asks[q].optBoolean("multi")

        private fun header(q: Int) = asks[q].optString("header").ifEmpty { "Question ${q + 1}" }

        private fun answer(q: Int) = picks[q].sorted().joinToString(", ") {
            if (it == size(q)) typed[q].trim() else asks[q].getJSONArray("options").getString(it)
        }

        private fun ready(q: Int) = if (q < asks.size) picks[q].isNotEmpty() else picks.all { it.isNotEmpty() }

        private fun show(step: Int): Unit = with(look) {
            at = step
            paints.clear()
            tabs.removeAllViews()
            if (!quick) {
                for (s in 0..asks.size) {
                    val done = s < asks.size && picks[s].isNotEmpty()
                    val name = line(13f, if (s == at) "accent" else if (done) "fg" else "fgMuted", if (s == asks.size) "Submit" else header(s)).apply { typeface = heavy }
                    val top = strip(name).apply { setPadding(dp(12), dp(8), dp(12), dp(6)) }
                    if (done && s != at) top.addView(glyph("check", "fgDim", 14).after(4))
                    val bar = View(this@Main).apply {
                        setBackgroundColor(color("accent"))
                        visibility = if (s == at) View.VISIBLE else View.INVISIBLE
                        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, dp(2))
                    }
                    tabs.addView(press(column(top, bar), 0.95f) { show(s) })
                }
            }
            page.removeAllViews()
            if (at == asks.size) review() else question(at)
            repaint()
        }

        private fun question(q: Int) = with(look) {
            page.addView(text(16f, "fg", asks[q].optString("question")).apply { typeface = heavy }.below(if (quick) 0 else 12))
            if (multi(q)) page.addView(line(12f, "fgMuted", "Pick any").below(2))
            val notes = asks[q].optJSONArray("notes")
            val list = column().below(8)
            for (i in 0 until size(q)) {
                val body = column(text(15f, "fg", asks[q].getJSONArray("options").getString(i)))
                notes?.optString(i)?.takeIf { it.isNotBlank() }?.let { body.addView(text(13f, "fgDim", it).below(2)) }
                list.addView(row(q, i, body, true))
            }
            list.addView(other(q))
            page.addView(list)
            footer(if (quick) "Send" else "Next") { if (quick) send() else show(q + 1) }
        }

        private fun review() = with(look) {
            val list = column().below(10)
            asks.indices.forEach { q ->
                val answered = picks[q].isNotEmpty()
                val item = column(
                    line(12f, "fgMuted", header(q)),
                    text(15f, if (answered) "fg" else "fgMuted", if (answered) answer(q) else "Not answered").below(2),
                ).apply { setPadding(dp(12), dp(10), dp(12), dp(10)) }
                list.addView(press(item, 0.98f) { show(q) })
            }
            page.addView(list)
            footer("Send") { send() }
        }

        private fun footer(label: String, act: () -> Unit) = with(look) {
            go = word(label, "accent") { if (ready(at)) act() }
            page.addView(
                strip(word("Dismiss", "error") { Link.keys(target, "esc") }, View(this@Main).grow(), go!!).below(12),
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT),
            )
        }

        private fun row(q: Int, i: Int, body: View, tap: Boolean): LinearLayout = with(look) {
            val tick = glyph("check", "bgDim", 14)
            val mark = FrameLayout(this@Main).apply {
                addView(tick, FrameLayout.LayoutParams(dp(14), dp(14), Gravity.CENTER))
                layoutParams = LinearLayout.LayoutParams(dp(20), dp(20)).apply { topMargin = dp(1) }
            }
            val line = strip(mark, body.grow().after(14)).apply {
                gravity = Gravity.TOP
                setPadding(dp(12), dp(12), dp(12), dp(12))
            }
            paints += {
                val on = i in picks[q]
                mark.background = GradientDrawable().apply {
                    shape = if (!multi(q)) GradientDrawable.OVAL else GradientDrawable.RECTANGLE
                    if (multi(q)) cornerRadius = dp(6).toFloat()
                    if (on) setColor(color("accent")) else setStroke(dp(2), color("fgMuted"))
                }
                tick.visibility = if (on) View.VISIBLE else View.GONE
                line.background = if (on) round(fill("accent", 0x1f), 14) else null
            }
            if (tap) press(line, 0.98f) { choose(q, i) } else line
        }

        private fun other(q: Int): View = with(look) {
            val n = size(q)
            val input = field("Type something else").apply {
                setText(typed[q])
                textSize = 15f
                setPadding(0, 0, 0, 0)
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
                imeOptions = EditorInfo.IME_ACTION_DONE
                setOnEditorActionListener { _, _, _ ->
                    if (quick && ready(q)) send() else if (!quick && ready(q)) show(q + 1)
                    true
                }
                addTextChangedListener(
                    object : TextWatcher {
                        override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}

                        override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}

                        override fun afterTextChanged(s: Editable?) {
                            typed[q] = s?.toString().orEmpty()
                            if (typed[q].isBlank()) {
                                picks[q].remove(n)
                            } else {
                                if (!multi(q)) picks[q].clear()
                                picks[q].add(n)
                            }
                            repaint()
                        }
                    },
                )
            }
            row(q, n, input, false)
        }

        private fun choose(q: Int, i: Int) {
            if (multi(q)) {
                if (!picks[q].remove(i)) picks[q].add(i)
            } else {
                picks[q].clear()
                picks[q].add(i)
            }
            repaint()
            if (multi(q)) return
            if (quick) return send()
            page.postDelayed({ if (at == q) show(q + 1) }, 160)
        }

        private fun repaint() {
            paints.forEach { it() }
            go?.alpha = if (ready(at)) 1f else 0.4f
        }

        private fun send() {
            val steps = JSONArray()
            asks.forEachIndexed { q, _ ->
                val n = size(q)
                val own = typed[q].trim().takeIf { n in picks[q] && it.isNotEmpty() }
                if (multi(q)) {
                    var pos = 0
                    picks[q].filter { it < n }.sorted().forEach { i ->
                        repeat(i - pos) { steps.put("down") }
                        steps.put("space")
                        pos = i
                    }
                    if (own != null) {
                        repeat(n - pos) { steps.put("down") }
                        steps.put(JSONObject().put("text", own))
                        pos = n
                    }
                    repeat(n + 1 - pos) { steps.put("down") }
                } else if (own != null) {
                    repeat(n) { steps.put("down") }
                    steps.put(JSONObject().put("text", own))
                } else {
                    repeat(picks[q].first()) { steps.put("down") }
                }
                steps.put("enter")
            }
            if (!quick) steps.put("enter")
            Link.send(JSONObject().put("t", "keys").put("key", target).put("keys", steps))
        }
    }

    private fun receive(message: JSONObject) {
        val mine = message.optString("key") == key
        when (message.optString("t")) {
            "state" -> {
                val settle = {
                    state?.let { if (key == null) it.text = stateWord() }
                    if (key == null || side?.shown == true) fillRows()
                }
                if (Link.state == "connecting") {
                    state?.postDelayed({ if (Link.state == "connecting") settle() }, SETTLE)
                } else {
                    settle()
                }
            }
            "usage" -> if (key == null && !creating || side?.shown == true) fillRows()
            "image" -> picture(message)
            "commands" -> if (mine) {
                val list = message.getJSONArray("list")
                commands = (0 until list.length()).map { list.getJSONObject(it) }
                hint()
            }
            "sessions" -> {
                if (key == null || side?.shown == true) fillRows()
                if (key != null) refresh()
            }
            "history" -> if (mine) {
                feed?.removeAllViews()
                tools.clear()
                val items = message.getJSONArray("items")
                append((0 until items.length()).mapNotNull { item(items.getJSONObject(it)) }, true)
            }
            "items" -> if (mine) {
                val items = message.getJSONArray("items")
                append((0 until items.length()).mapNotNull { item(items.getJSONObject(it)) })
            }
            "gone" -> if (mine) append(listOf(note("This session has ended")))
            "note" -> if (mine) append(listOf(note(message.optString("text"))))
            "dirs" -> {
                val list = message.getJSONArray("list")
                dirs = (0 until list.length()).map { list.getJSONObject(it) }
                if (creating) fillDirs()
            }
            "started" -> if (creating) {
                creating = false
                prompt?.text?.clear()
                open(message.getString("key"))
            } else if (resuming) {
                open(message.getString("key"))
            }
            "failed" -> if (creating) {
                say(message.optString("text"), "error")
            } else if (resuming) {
                resuming = false
                append(listOf(note(message.optString("text"))))
                refresh()
            }
        }
    }

    private fun append(views: List<View>, jump: Boolean = false) {
        val box = feed ?: return
        val scroll = scroller ?: return
        if (jump) stick = true
        views.forEach(box::addView)
        if (!jump) views.forEach(look::rise)
        if (stick) scroll.post { scroll.scrollTo(0, box.height) }
    }

    private fun note(value: String) = look.text(12f, "fgMuted", value).apply {
        gravity = Gravity.CENTER
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = look.dp(10) }
    }

    private fun item(item: JSONObject): View? = with(look) {
        when (item.optString("k")) {
            "user" -> strip(
                text(16f, "fg", item.optString("text")).apply {
                    setTextIsSelectable(true)
                    setLineSpacing(0f, 1.2f)
                    maxWidth = resources.displayMetrics.widthPixels * 4 / 5
                    background = round(fill("accent", 0x2e), 20)
                    setPadding(dp(16), dp(12), dp(16), dp(12))
                },
            ).apply {
                gravity = Gravity.END
                layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(18) }
            }
            "image" -> strip(shot(item.optString("id"))).apply {
                gravity = Gravity.END
                layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) }
            }
            "text" -> prose(item.optString("text")).apply {
                layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) }
            }
            "tool" -> tool(item)
            "result" -> {
                tools[item.optString("ref")]?.let { attach(it, item) }
                null
            }
            "note" -> note(item.optString("text"))
            else -> null
        }
    }

    private fun shot(id: String): ImageView = with(look) {
        ImageView(this@Main).apply {
            adjustViewBounds = true
            scaleType = ImageView.ScaleType.FIT_CENTER
            maxHeight = dp(240)
            maxWidth = resources.displayMetrics.widthPixels * 4 / 5
            minimumWidth = dp(160)
            minimumHeight = dp(120)
            background = round(color("card"), 14)
            clipToOutline = true
            layoutParams = LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT)
            press(this, 0.97f) { pictures[id]?.let(::viewer) }
            load(id, this)
        }
    }

    private fun load(id: String, view: ImageView) {
        pictures[id]?.let { return show(view, it) }
        val queue = waiting.getOrPut(id) {
            key?.let { Link.image(it, id) }
            mutableListOf()
        }
        queue += view
    }

    private fun show(view: ImageView, bitmap: Bitmap) {
        view.minimumWidth = 0
        view.minimumHeight = 0
        view.setImageBitmap(bitmap)
    }

    private fun picture(message: JSONObject) {
        val id = message.optString("id")
        if (id !in waiting) return
        val data = message.optString("data")
        thread {
            val bitmap = runCatching {
                val bytes = Base64.decode(data, Base64.DEFAULT)
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1600) sample *= 2
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
            }.getOrNull() ?: return@thread
            runOnUiThread {
                pictures[id] = bitmap
                while (pictures.size > KEEP) pictures.remove(pictures.keys.first())
                waiting.remove(id)?.forEach { show(it, bitmap) }
            }
        }
    }

    private fun viewer(bitmap: Bitmap) {
        Dialog(this, android.R.style.Theme_Black_NoTitleBar_Fullscreen).apply {
            val dialog = this
            setContentView(
                ImageView(context).apply {
                    setImageBitmap(bitmap)
                    scaleType = ImageView.ScaleType.FIT_CENTER
                    setBackgroundColor(Color.BLACK)
                    setOnClickListener { dialog.dismiss() }
                },
            )
            show()
        }
    }

    private fun prose(source: String): LinearLayout = with(look) {
        val box = column()
        val para = mutableListOf<String>()
        fun gap() = if (box.childCount == 0) 0 else 8
        fun add(view: View, space: Int = gap()) = box.addView(view, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(space) })
        fun flush() {
            if (para.isNotEmpty()) add(body(joined(para)))
            para.clear()
        }
        val lines = source.lines()
        var i = 0
        while (i < lines.size) {
            val line = lines[i]
            val trimmed = line.trimStart()
            when {
                trimmed.startsWith("```") -> {
                    flush()
                    val language = trimmed.removePrefix("```").trim()
                    val code = mutableListOf<String>()
                    i++
                    while (i < lines.size && !lines[i].trimStart().startsWith("```")) code.add(lines[i++])
                    i++
                    val block = column().apply {
                        background = round(color("card"), 14)
                        setPadding(dp(12), dp(10), dp(12), dp(10))
                    }
                    if (language.isNotEmpty()) block.addView(line(11f, "fgMuted", language))
                    block.addView(
                        HorizontalScrollView(this@Main).apply {
                            isHorizontalScrollBarEnabled = false
                            addView(text(12f, "fgDim", code.joinToString("\n")).apply { typeface = mono; setTextIsSelectable(true) })
                        },
                    )
                    add(block)
                }
                tableAt(lines, i) -> {
                    flush()
                    val align = cells(lines[i + 1]).map {
                        when {
                            it.startsWith(":") && it.endsWith(":") -> Gravity.CENTER_HORIZONTAL
                            it.endsWith(":") -> Gravity.END
                            else -> Gravity.START
                        }
                    }
                    val rows = mutableListOf(cells(line))
                    i += 2
                    while (i < lines.size && lines[i].isNotBlank() && lines[i].contains('|')) rows.add(cells(lines[i++]))
                    add(table(rows, align), if (box.childCount == 0) 0 else 10)
                }
                HEADING.find(line) != null -> {
                    flush()
                    add(text(17f, "fg", inline(HEADING.find(line)!!.groupValues[2])).apply { typeface = heavy }, if (box.childCount == 0) 0 else 14)
                    i++
                }
                RULE.matches(line) -> {
                    flush()
                    box.addView(View(this@Main).apply { setBackgroundColor(color("border")) }, LinearLayout.LayoutParams(MATCH_PARENT, dp(2)).apply { topMargin = dp(12) })
                    i++
                }
                trimmed.startsWith(">") -> {
                    flush()
                    val inner = mutableListOf<String>()
                    while (i < lines.size && lines[i].trimStart().startsWith(">")) inner.add(lines[i++].trimStart().removePrefix(">").removePrefix(" "))
                    val bar = View(this@Main).apply { setBackgroundColor(color("border")) }
                    add(strip(bar, prose(inner.joinToString("\n")).grow().after(10)).apply { bar.layoutParams = LinearLayout.LayoutParams(dp(2), MATCH_PARENT) })
                }
                LIST.find(line) != null -> {
                    flush()
                    val items = mutableListOf<Triple<Int, String, MutableList<String>>>()
                    while (i < lines.size) {
                        val item = LIST.find(lines[i])
                        if (item != null) {
                            items.add(Triple(item.groupValues[1].length, item.groupValues[2], mutableListOf(item.groupValues[3])))
                        } else if (lines[i].isBlank() || startsBlock(lines, i)) {
                            break
                        } else {
                            items.last().third.add(lines[i])
                        }
                        i++
                    }
                    add(list(items))
                }
                line.isBlank() -> {
                    flush()
                    i++
                }
                else -> {
                    para.add(line)
                    i++
                }
            }
        }
        flush()
        box
    }

    private fun startsBlock(lines: List<String>, i: Int): Boolean {
        val trimmed = lines[i].trimStart()
        return trimmed.startsWith("```") || trimmed.startsWith(">") || HEADING.containsMatchIn(lines[i]) || RULE.matches(lines[i]) || tableAt(lines, i)
    }

    private fun tableAt(lines: List<String>, i: Int) =
        i + 1 < lines.size && lines[i].contains('|') && lines[i + 1].contains('|') && DIVIDER.matches(lines[i + 1])

    private fun joined(lines: List<String>) = buildString {
        for ((n, line) in lines.withIndex()) {
            if (n > 0) append(if (lines[n - 1].endsWith("  ") || lines[n - 1].trimEnd().endsWith("\\")) "\n" else " ")
            append(line.trim().removeSuffix("\\"))
        }
    }

    private fun body(source: String) = look.text(16f, "fg", inline(source)).apply {
        setTextIsSelectable(true)
        setLineSpacing(0f, 1.25f)
    }

    private fun list(items: List<Triple<Int, String, List<String>>>): View = with(look) {
        val box = column()
        val depth = mutableListOf<Int>()
        val marks = items.map { (_, marker, _) -> text(14f, "fgMuted", if (marker[0].isDigit()) marker else "\u2022") }
        val width = marks.maxOf { it.paint.measureText(it.text.toString()) }.toInt()
        for ((n, item) in items.withIndex()) {
            val (indent, _, lines) = item
            while (depth.isNotEmpty() && depth.last() > indent) depth.removeAt(depth.lastIndex)
            if (depth.isEmpty() || depth.last() < indent) depth.add(indent)
            val mark = marks[n].apply { minWidth = width }
            val row = strip(mark.after(16 * (depth.size - 1)), body(joined(lines)).grow().after(8)).apply { gravity = Gravity.TOP }
            box.addView(row.below(if (n == 0) 0 else 4))
        }
        box
    }

    private fun cells(row: String): List<String> {
        var source = row.trim().removePrefix("|")
        if (source.endsWith("|") && !source.endsWith("\\|")) source = source.dropLast(1)
        val out = mutableListOf<String>()
        val cell = StringBuilder()
        var code = false
        var i = 0
        while (i < source.length) {
            val c = source[i]
            when {
                c == '\\' && source.getOrNull(i + 1) == '|' -> {
                    cell.append('|')
                    i++
                }
                c == '`' -> {
                    code = !code
                    cell.append(c)
                }
                c == '|' && !code -> {
                    out.add(cell.toString().trim())
                    cell.setLength(0)
                }
                else -> cell.append(c)
            }
            i++
        }
        out.add(cell.toString().trim())
        return out
    }

    private fun table(rows: List<List<String>>, align: List<Int>): View = with(look) {
        val rule = dp(1)
        val grid = TableLayout(this@Main).apply {
            setBackgroundColor(color("border"))
            setPadding(rule, rule, 0, 0)
            isStretchAllColumns = true
        }
        for ((r, cells) in rows.withIndex()) {
            val row = TableRow(this@Main)
            for ((c, gravity) in align.withIndex()) {
                val cell = text(13f, "fg", inline(cells.getOrElse(c) { "" })).apply {
                    maxWidth = dp(240)
                    this.gravity = gravity or Gravity.TOP
                    setPadding(dp(8), dp(6), dp(8), dp(6))
                    setLineSpacing(0f, 1.1f)
                    setBackgroundColor(color(if (r == 0) "bgAlt" else "bgDim"))
                    if (r == 0) setTypeface(face, Typeface.BOLD)
                    setTextIsSelectable(true)
                }
                row.addView(cell, TableRow.LayoutParams(WRAP_CONTENT, MATCH_PARENT).apply { setMargins(0, 0, rule, rule) })
            }
            grid.addView(row)
        }
        HorizontalScrollView(this@Main).apply {
            isHorizontalScrollBarEnabled = false
            isFillViewport = true
            addView(grid)
        }
    }

    private fun inline(source: String): CharSequence {
        val out = SpannableStringBuilder()
        var last = 0
        for (match in INLINE.findAll(source)) {
            out.append(source, last, match.range.first)
            val (bold, quoted, plain, label, struck, star, under) = match.destructured
            val code = quoted.ifEmpty { plain }
            val start = out.length
            val span: Any = when {
                bold.isNotEmpty() -> StyleSpan(Typeface.BOLD).also { out.append(inline(bold)) }
                code.isNotEmpty() -> ForegroundColorSpan(look.color("accent")).also { out.append(code) }
                label.isNotEmpty() -> ForegroundColorSpan(look.color("accent")).also { out.append(inline(label)) }
                struck.isNotEmpty() -> StrikethroughSpan().also { out.append(inline(struck)) }
                else -> StyleSpan(Typeface.ITALIC).also { out.append(inline(star.ifEmpty { under })) }
            }
            out.setSpan(span, start, out.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            last = match.range.last + 1
        }
        out.append(source, last, source.length)
        return out
    }

    private fun sign(name: String) = when (name) {
        "Bash" -> "terminal"
        "Read" -> "file-text"
        "Edit", "MultiEdit", "NotebookEdit" -> "file-pen"
        "Write" -> "file-plus"
        "Grep", "Glob" -> "search"
        "WebFetch", "WebSearch" -> "globe"
        "Agent", "Task" -> "bot"
        "TodoWrite" -> "list-todo"
        "AskUserQuestion" -> "sparkles"
        else -> "wrench"
    }

    private fun tool(item: JSONObject): View = with(look) {
        val mark = line(12f, "fgMuted", "...")
        val name = item.optString("name")
        val top = strip(
            glyph(sign(name), "fgMuted", 16),
            line(13f, "fgDim", name).apply { typeface = heavy }.after(10),
            line(13f, "fgMuted", item.optString("head")).grow().after(8),
            mark.after(8),
        )
        val chevron = glyph("chevron-right", "fgMuted", 16)
        chevron?.let { top.addView(it.after(4)) }
        val detail = column().apply {
            visibility = View.GONE
            background = round(color("card"), 14)
            setPadding(dp(12), dp(10), dp(12), dp(10))
        }
        val body = item.optString("body")
        if (body.isNotEmpty()) detail.addView(text(12f, "fgDim", colored(body)).apply { typeface = mono; setTextIsSelectable(true) })
        val result = text(12f, "fgMuted").apply {
            typeface = mono
            visibility = View.GONE
            setTextIsSelectable(true)
        }
        detail.addView(result.below(6))
        val shots = column()
        val box = column(top, detail.below(6), shots).apply {
            setPadding(dp(2), dp(6), dp(2), dp(6))
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(4) }
        }
        press(top, 0.98f) {
            detail.visibility = if (detail.visibility == View.GONE) View.VISIBLE else View.GONE
            chevron?.rotation = if (detail.visibility == View.VISIBLE) 90f else 0f
        }
        tools[item.optString("ref")] = Tool(mark, detail, result, shots)
        box
    }

    private fun attach(tool: Tool, item: JSONObject) {
        val error = item.optBoolean("error")
        tool.mark.text = if (error) "Failed" else ""
        tool.mark.setTextColor(look.color(if (error) "error" else "fgMuted"))
        item.optJSONArray("images")?.let { ids ->
            for (i in 0 until ids.length()) tool.shots.addView(with(look) { shot(ids.getString(i)).below(8) })
        }
        val text = item.optString("text").trimEnd()
        if (text.isEmpty()) return
        val lines = text.lines()
        tool.result.text = if (lines.size > RESULT_LINES) lines.take(RESULT_LINES).joinToString("\n") + "\n(${lines.size - RESULT_LINES} more lines)" else text
        tool.result.setTextColor(look.color(if (error) "error" else "fgMuted"))
        tool.result.visibility = View.VISIBLE
    }

    private fun colored(body: String): CharSequence {
        val out = SpannableStringBuilder()
        for ((i, line) in body.lines().withIndex()) {
            if (i > 0) out.append("\n")
            val key = when {
                line.startsWith("@@") -> "fgMuted"
                line.startsWith("+") -> "success"
                line.startsWith("-") -> "error"
                else -> null
            }
            val start = out.length
            out.append(line)
            if (key != null) out.setSpan(ForegroundColorSpan(look.color(key)), start, out.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        return out
    }
}
