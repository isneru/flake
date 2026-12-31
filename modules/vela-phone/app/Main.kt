package dev.neru.vela

import android.app.Activity
import android.app.AlertDialog
import android.app.DownloadManager
import android.app.SearchManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.SystemClock
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.text.format.DateFormat
import android.view.Gravity
import android.view.KeyEvent
import android.view.PixelCopy
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.HttpAuthHandler
import android.webkit.PermissionRequest
import android.webkit.URLUtil
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import dev.neru.bare.Side
import org.json.JSONArray
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Date

private const val SEARCH = "https://www.google.com/search?q="
private const val FILES = 1
private const val PERMISSIONS = 2
private val DEV = Regex("^(localhost|::1|127\\..*|10\\..*|192\\.168\\..*|172\\.(1[6-9]|2\\d|3[01])\\..*|[\\d.]+)$|\\.(localhost|local|test)$")
private val DOMAIN = Regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.[a-z][a-z0-9-]+$", RegexOption.IGNORE_CASE)
private val LINK = Regex("https?://\\S+")

private const val IDLE = 30 * 60_000L

private class Suggestion(val title: String, val detail: String, val tone: String, val site: String?, val act: () -> Unit)

class Main : Activity(), Host, Starter {
    override lateinit var store: Store
    override lateinit var look: Look
    override lateinit var shots: Shots
    private val main = Handler(Looper.getMainLooper())
    private val tabs = mutableListOf<Tab>()
    private var current: Tab? = null
    private val chips = mutableMapOf<Tab, Pair<ImageView, TextView>>()
    private lateinit var root: FrameLayout
    private lateinit var column: LinearLayout
    private lateinit var bar: FrameLayout
    private lateinit var strip: HorizontalScrollView
    private lateinit var row: LinearLayout
    private lateinit var progress: View
    private lateinit var content: FrameLayout
    private var home: Start? = null
    private var start: View? = null
    private var field: EditText? = null
    private var suggestions: View? = null
    private var finder: LinearLayout? = null
    private var count: TextView? = null
    private var custom: View? = null
    private var customDone: WebChromeClient.CustomViewCallback? = null
    private var pendingFiles: ValueCallback<Array<Uri>>? = null
    private var pendingGrant: (() -> Unit)? = null
    private var observer: ContentObserver? = null
    private var unauthorized = false
    private var overview: View? = null
    private var side: Side? = null
    private var panel: LinearLayout? = null
    private var centred = 0
    private var insetTop = 0
    private var insetBottom = 0
    private var syncing = false
    private val waiting = mutableListOf<(Pair<String, String>?) -> Unit>()
    private var ready = false
    private var picked: (() -> Unit)? = null
    private val shutter = Runnable { capture {} }
    private val tick = object : Runnable {
        override fun run() {
            settle()
            main.postDelayed(this, 5 * 60_000)
        }
    }
    private val adblockDir by lazy { File(filesDir, "adblock") }

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        store = Store(this)
        look = Look(this)
        shots = Shots(this)
        adopt()
        runCatching { Sites.load(this, look) }
        build()
        Thread {
            runCatching { Adblock.reload(adblockDir) }
            main.post {
                ready = true
                restore()
                handle(intent)
                if (tabs.isEmpty()) open("", fresh = true)
            }
        }.start()
        observer = object : ContentObserver(main) {
            override fun onChange(self: Boolean) {
                look = Look(this@Main)
                runCatching { Sites.load(this@Main, look) }
                tabs.forEach(Tab::inject)
                build()
            }
        }.also { o -> runCatching { contentResolver.registerContentObserver(THEME, false, o) } }
        onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) { back() }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (ready) handle(intent)
    }

    override fun onResume() {
        super.onResume()
        current?.view?.onResume()
        home?.view?.onResume()
        main.postDelayed(tick, 2_000)
        if (System.currentTimeMillis() - store.syncedAt > 10 * 60_000) sync(false)
    }

    override fun onPause() {
        super.onPause()
        main.removeCallbacks(tick)
        current?.view?.onPause()
        home?.view?.onPause()
        save()
        CookieManager.getInstance().flush()
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        observer?.let(contentResolver::unregisterContentObserver)
        tabs.forEach(Tab::destroy)
        home?.view?.destroy()
        super.onDestroy()
    }

    private fun address(tab: Tab?) = tab?.view?.url ?: tab?.url ?: ""

    private fun adopt() {
        if (store.adopted) return
        store.adopted = true
        val kept = GeolocationPermissions.getInstance()
        kept.getOrigins { origins ->
            origins.orEmpty().forEach { site -> kept.getAllowed(site) { store.remember(origin(site), "location", it) } }
            kept.clearAll()
        }
    }

    private fun settle() {
        if (getSystemService(AudioManager::class.java).isMusicActive) return
        val now = SystemClock.elapsedRealtime()
        tabs.filter { it !== current && it.view != null && now - it.seen > IDLE }.forEach { tab ->
            tab.sleep({ tab === current || tabs.any { it.parent === tab && it.view != null } }) { refresh(tab) }
        }
    }

    private fun capture(then: () -> Unit) {
        val tab = current
        val web = tab?.view
        val url = web?.url.orEmpty()
        val wide = content.width
        if (web == null || !url.startsWith("http") || web.parent == null || tab.progress < 100 || suggestions != null || overview != null || custom != null || side?.shown == true || wide == 0 || content.height < wide) return then()
        val tall = minOf(content.height, wide * 5 / 4)
        val at = IntArray(2).also(content::getLocationInWindow)
        val image = Bitmap.createBitmap(360, 360 * tall / wide, Bitmap.Config.ARGB_8888)
        runCatching {
            PixelCopy.request(window, Rect(at[0], at[1], at[0] + wide, at[1] + tall), image, { result ->
                if (result == PixelCopy.SUCCESS && web.url == url) shots.keepPage(url, image)
                then()
            }, main)
        }.onFailure { then() }
    }

    override fun icon(url: String, image: Bitmap) = shots.keepIcon(url, image)

    private fun save() {
        if (!ready) return
        val kept = tabs.filter { address(it).isNotEmpty() }
        store.session(JSONArray(kept.map(Tab::json)), kept.indexOf(current))
    }

    private fun restore() {
        val session = store.session() ?: return
        val list = session.optJSONArray("tabs") ?: return
        for (i in 0 until list.length()) {
            val item = list.getJSONObject(i)
            tabs += Tab(this, item.optString("url"), item.optString("title"))
        }
        val at = tabs.getOrNull(session.optInt("current"))
        if (at != null) select(at) else open("")
    }

    private fun handle(intent: Intent?) {
        intent ?: return
        val target = when (intent.action) {
            Intent.ACTION_VIEW -> intent.dataString
            Intent.ACTION_WEB_SEARCH -> intent.getStringExtra(SearchManager.QUERY)?.let(::resolve)
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)?.let { LINK.find(it)?.value ?: resolve(it) }
            else -> null
        } ?: return
        setIntent(Intent())
        val blank = current?.takeIf { (it.view?.url ?: it.url).isEmpty() }
        if (blank != null) blank.load(target).also { show() } else open(target)
    }

    fun resolve(input: String): String {
        val text = input.trim()
        if (text.isEmpty()) return ""
        store.mark(text)?.let { return it }
        if (Regex("^(about|data|view-source|javascript|mailto):", RegexOption.IGNORE_CASE).containsMatchIn(text)) return text
        if (Regex("^[a-z][a-z0-9+.-]*://", RegexOption.IGNORE_CASE).containsMatchIn(text) && !text.contains(Regex("\\s"))) return text
        if (text.contains(Regex("\\s"))) return SEARCH + Uri.encode(text)
        val hostPort = text.split('/', '?', '#').first()
        val host = hostPort.replace(Regex(":\\d+$"), "")
        if (Regex(":\\d+$").containsMatchIn(hostPort) || DEV.containsMatchIn(host)) return "http://$text"
        if (DOMAIN.matches(host)) return "https://$text"
        return SEARCH + Uri.encode(text)
    }

    private fun build() {
        val old = current?.view
        (old?.parent as? ViewGroup)?.removeView(old)
        custom = null
        row = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(look.dp(4), 0, look.dp(4), 0)
        }
        strip = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = false
            isFillViewport = true
            isHorizontalFadingEdgeEnabled = true
            setFadingEdgeLength(look.dp(24))
            addView(row)
        }
        row.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            val chip = row.getChildAt(tabs.indexOf(current)) ?: return@addOnLayoutChangeListener
            if (chip.width == centred) return@addOnLayoutChangeListener
            centred = chip.width
            strip.post { strip.smoothScrollTo(chip.left - (strip.width - chip.width) / 2, 0) }
        }
        val tools = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(look.dp(4), 0, look.dp(4), 0)
            addView(look.icon("panel-left") { showSide() })
            addView(strip, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f))
            addView(look.icon("plus") { open("", fresh = true) })
            lateinit var more: View
            more = look.icon("ellipsis-vertical") { menu(more) }
            addView(more)
        }
        bar = FrameLayout(this).apply { addView(tools, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)) }
        progress = View(this).apply {
            setBackgroundColor(look.color("accent"))
            pivotX = 0f
            scaleX = 0f
        }
        content = FrameLayout(this).apply { setBackgroundColor(look.card) }
        column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(bar, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(52)))
            addView(progress, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(2)))
            addView(Pull(this@Main, look, { current?.view as? Page }) { current?.view?.reload() }.apply {
                addView(content, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
                attach()
                background = look.round(look.card, 20)
                clipToOutline = true
            }, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f).apply { setMargins(look.dp(6), 0, look.dp(6), look.dp(6)) })
        }
        root = FrameLayout(this).apply {
            setBackgroundColor(look.color("bgDim"))
            panel = LinearLayout(this@Main).apply { orientation = LinearLayout.VERTICAL }
            side = Side(this@Main, column, panel!!, look.color("bgDim"))
            addView(side)
            setOnApplyWindowInsetsListener { _, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                val ime = insets.getInsets(WindowInsets.Type.ime())
                column.setPadding(bars.left, bars.top, bars.right, maxOf(bars.bottom, ime.bottom))
                insetTop = bars.top
                insetBottom = bars.bottom
                panel?.setPadding(bars.left + look.dp(12), bars.top, look.dp(8), maxOf(bars.bottom, ime.bottom) + look.dp(12))
                overview?.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                insets
            }
        }
        setContentView(root)
        val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.insetsController?.setSystemBarsAppearance(if (look.dark) 0 else light, light)
        field = null
        suggestions = null
        finder = null
        start = null
        chips.clear()
        tabs()
        show()
    }

    private fun chip(tab: Tab): View {
        val on = tab === current
        val icon = ImageView(this).apply { scaleType = ImageView.ScaleType.FIT_CENTER }
        val label = look.line(14f, if (on) "fg" else "fgMuted").apply {
            maxWidth = look.dp(112)
            if (on) typeface = look.heavy
        }
        chips[tab] = icon to label
        val view = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = look.dp(38)
            setPadding(look.dp(12), 0, look.dp(if (on) 4 else 12), 0)
            background = if (on) look.round(look.card, 14) else null
            addView(icon, LinearLayout.LayoutParams(look.dp(16), look.dp(16)).apply { marginEnd = look.dp(8) })
            addView(label)
            if (on) addView(look.icon("x", "fgMuted", 32) { shut(tab) })
            setOnLongClickListener {
                shut(tab)
                true
            }
        }
        refresh(tab)
        return look.press(view, 0.96f) { if (tab === current) edit() else select(tab) }.apply {
            layoutParams = LinearLayout.LayoutParams(WRAP_CONTENT, look.dp(38)).apply { marginEnd = look.dp(4) }
        }
    }

    private fun tabs() {
        row.removeAllViews()
        chips.clear()
        tabs.forEach { row.addView(chip(it)) }
        centred = 0
    }

    private fun refresh(tab: Tab) {
        val (icon, label) = chips[tab] ?: return
        val address = tab.view?.url ?: tab.url
        val host = Adblock.host(address).removePrefix("www.")
        label.text = when {
            address.isEmpty() -> "New tab"
            else -> tab.title.ifEmpty { host.ifEmpty { address } }
        }
        icon.alpha = if (tab.asleep) 0.45f else 1f
        if (tab.icon != null) {
            icon.setImageBitmap(tab.icon)
            icon.clearColorFilter()
        } else {
            icon.setImageDrawable(GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(look.color(if (tab === this@Main.current) "accent" else "border"))
            })
            if (address.isNotEmpty()) shots.loadIcon(address) { if (chips[tab]?.first === icon && tab.icon == null) icon.setImageBitmap(it) }
        }
    }

    private fun show() {
        val tab = current
        content.removeAllViews()
        start = null
        if (tab == null) return
        if (tab.view == null && tab.url.isEmpty()) {
            val page = home ?: Start(this, this).also { home = it }
            start = page.show().also { content.addView(it, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)) }
        } else {
            val web = tab.create(this)
            (web.parent as? ViewGroup)?.removeView(web)
            content.addView(web, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        }
        suggestions?.let { content.addView(it) }
        progressTo(tab)
    }

    private fun progressTo(tab: Tab) {
        val value = if (tab.view == null || tab.progress >= 100) 0f else tab.progress / 100f
        progress.animate().cancel()
        if (value == 0f) {
            progress.animate().scaleX(if (progress.scaleX > 0f) 1f else 0f).setDuration(120).withEndAction { progress.scaleX = 0f }.start()
        } else {
            progress.animate().scaleX(value).setDuration(160).start()
        }
    }

    override fun note() = when {
        store.syncedAt != 0L -> null
        unauthorized -> "This phone's key is not authorized on the PC yet. Run system-manager phone vela with the phone plugged in, or copy the key from the menu."
        else -> "Quickmarks, bookmarks and ad blocking come from Vela on your PC."
    }

    override fun lost() {
        home?.view?.let {
            (it.parent as? ViewGroup)?.removeView(it)
            it.destroy()
        }
        home = null
        if (start != null) show()
    }

    override fun remove(label: String, message: String?, act: () -> Unit) {
        AlertDialog.Builder(this)
            .setTitle("Remove “$label”?")
            .setMessage(message)
            .setPositiveButton("Remove") { _, _ ->
                act()
                sync(false)
                show()
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    override fun reopen(at: Int) {
        val url = store.closed().getOrNull(at)?.second ?: return
        store.dropClosed(at)
        go(url)
    }

    override fun go(url: String) {
        val tab = current ?: return open(url).let { }
        tab.load(url)
        show()
        refresh(tab)
    }

    private fun open(url: String, fresh: Boolean = false, background: Boolean = false, parent: Tab? = null): Tab {
        val tab = Tab(this, url)
        tab.parent = parent
        val at = parent?.let { tabs.indexOf(it) + 1 + tabs.count { t -> t.parent === it } } ?: tabs.size
        tabs.add(at.coerceAtMost(tabs.size), tab)
        if (background) {
            row.addView(chip(tab), at.coerceAtMost(row.childCount))
        } else {
            select(tab)
            if (fresh) edit()
        }
        return tab
    }

    private fun select(tab: Tab) {
        if (tab === current) return
        current?.view?.onPause()
        current?.seen = SystemClock.elapsedRealtime()
        current = tab
        closeEditor()
        closeFind()
        show()
        tab.view?.onResume()
        tabs()
    }

    override fun close(tab: Tab) {
        val index = tabs.indexOf(tab)
        if (index < 0) return
        tabs.remove(tab)
        tabs.filter { it.parent === tab }.forEach { it.parent = tab.parent }
        if (tab === current) {
            current = null
            val next = tab.parent?.takeIf { it in tabs } ?: tabs.getOrNull(index) ?: tabs.getOrNull(index - 1)
            if (next != null) select(next) else open("", fresh = true)
        }
        tab.destroy()
        tabs()
    }

    private fun shut(tab: Tab) {
        store.addClosed(tab.title, address(tab))
        close(tab)
    }

    private fun back() {
        val tab = current
        when {
            custom != null -> fullscreen(null, null)
            side?.shown == true -> side?.close()
            overview != null -> closeOverview()
            field != null -> closeEditor()
            finder != null -> closeFind()
            tab?.view?.canGoBack() == true -> tab.view?.goBack()
            tab?.parent != null && tab.parent in tabs -> close(tab)
            else -> moveTaskToBack(true)
        }
    }

    override fun changed(tab: Tab) {
        refresh(tab)
        if (tab !== current) return
        progressTo(tab)
        main.removeCallbacks(shutter)
        if (tab.progress >= 100) main.postDelayed(shutter, 900)
        if (start != null && tab.url.isNotEmpty()) show()
        if (tab.view != null && tab.view?.parent == null && custom == null) show()
    }

    override fun edit() {
        if (field != null) return
        val tab = current
        val address = tab?.view?.url ?: tab?.url ?: ""
        val input = EditText(this).apply {
            background = null
            textSize = 16f
            typeface = look.face
            setTextColor(look.color("fg"))
            setHintTextColor(look.color("fgMuted"))
            hint = "Search or type a URL"
            setSingleLine()
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            imeOptions = EditorInfo.IME_ACTION_GO
            setSelectAllOnFocus(true)
            setText(address)
            setPadding(look.dp(16), 0, look.dp(8), 0)
            textCursorDrawable = GradientDrawable().apply {
                setColor(look.color("accent"))
                setSize(look.dp(2), 0)
            }
            setOnEditorActionListener { view, action, event ->
                if (action == EditorInfo.IME_ACTION_GO || event?.keyCode == KeyEvent.KEYCODE_ENTER) {
                    val act = picked
                    val target = resolve(view.text.toString())
                    closeEditor()
                    if (act != null) act() else if (target.isNotEmpty()) go(target)
                    true
                } else {
                    false
                }
            }
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun afterTextChanged(s: Editable?) = suggest(s?.toString().orEmpty())
            })
        }
        val panel = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(look.color("bgDim"))
            setPadding(look.dp(8), look.dp(6), look.dp(4), look.dp(6))
            addView(input.apply { background = look.round(look.card, 22) }, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f))
            addView(look.icon("x", "fgMuted") { closeEditor() })
        }
        bar.addView(panel, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        look.rise(panel)
        field = input
        input.requestFocus()
        input.selectAll()
        getSystemService(InputMethodManager::class.java).showSoftInput(input, 0)
        suggest("")
    }

    private fun best(query: String): List<Suggestion> {
        val search = Suggestion(query, "Search Google", "fgMuted", null) { go(SEARCH + Uri.encode(query)) }
        store.engine(query)?.let { return listOf(Suggestion(it.query, "Search ${it.name}", "fgMuted", it.url) { go(it.url) }, search) }
        val url = resolve(query)
        if (!url.startsWith(SEARCH)) {
            val mark = store.mark(query) != null
            return listOf(Suggestion(if (mark) query else plain(url), if (mark) plain(url) else "Open", if (mark) "named" else "fgMuted", url) { go(url) })
        }
        val site = store.siteFor(query) ?: return listOf(search)
        return listOf(Suggestion(site.host, "Open", "fgMuted", site.url) { go(site.url) }, search)
    }

    private fun suggest(text: String) {
        suggestions?.let(content::removeView)
        suggestions = null
        picked = null
        if (field == null) return
        val query = if (text == address(current)) "" else text.trim()
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(6), look.dp(6), look.dp(6), look.dp(8))
        }
        fun section(name: String, rows: List<Suggestion>) {
            if (rows.isEmpty()) return
            if (name.isNotEmpty()) {
                list.addView(look.text(14f, "kind", name).apply {
                    typeface = look.heavy
                    setPadding(look.dp(18), look.dp(14), 0, look.dp(4))
                })
            }
            rows.forEach { row ->
                val icon = if (row.site == null) look.glyph("search", "fgMuted", 20) else look.site(shots, row.site, 20)
                list.addView(look.entry(icon, row.title, row.detail, row.tone) {
                    closeEditor()
                    row.act()
                })
            }
        }
        if (query.isNotEmpty()) {
            val top = best(query)
            picked = top.first().act
            section("", top)
            list.getChildAt(0).background = look.round(look.color("bgAlt"), 16)
        }
        val words = query.lowercase().split(Regex("\\s+")).filter(String::isNotEmpty)
        val others = if (words.isEmpty()) emptyList() else tabs.filter { tab ->
            tab !== current && address(tab).isNotEmpty() && words.all { (tab.title + " " + address(tab)).lowercase().contains(it) }
        }.take(3)
        section("Open tabs", others.map { tab ->
            Suggestion(tab.title.ifEmpty { plain(address(tab)) }, plain(address(tab)), "named", address(tab)) {
                val blank = current?.takeIf { address(it).isEmpty() }
                select(tab)
                blank?.let(::close)
            }
        })
        val shown = others.map(::address).toSet()
        val saved = store.suggest(query).filter { it.url !in shown }
        listOf("quickmark" to "Quickmarks", "bookmark" to "Bookmarks", "history" to "History").forEach { (kind, name) ->
            section(name, saved.filter { it.kind == kind }.map { Suggestion(it.title.ifEmpty { plain(it.url) }, plain(it.url), "named", it.url) { go(it.url) } })
        }
        if (list.childCount == 0) return
        val view = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            setBackgroundColor(look.card)
            addView(list)
            layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        }
        suggestions = view
        content.addView(view)
    }

    private fun closeEditor() {
        val input = field ?: return
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(input.windowToken, 0)
        bar.removeView(input.parent as View)
        field = null
        suggestions?.let(content::removeView)
        suggestions = null
    }

    private fun find() {
        if (finder != null) return
        val web = current?.view ?: return
        val label = look.line(13f, "number").apply { setPadding(look.dp(8), 0, look.dp(4), 0) }
        val input = EditText(this).apply {
            background = look.round(look.card, 22)
            textSize = 16f
            setTextColor(look.color("fg"))
            setHintTextColor(look.color("fgMuted"))
            hint = "Find in page"
            setSingleLine()
            imeOptions = EditorInfo.IME_ACTION_SEARCH
            setPadding(look.dp(16), 0, look.dp(8), 0)
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun afterTextChanged(s: Editable?) {
                    if (s.isNullOrEmpty()) web.clearMatches().also { label.text = "" } else web.findAllAsync(s.toString())
                }
            })
            setOnEditorActionListener { _, _, _ ->
                web.findNext(true)
                true
            }
        }
        val panel = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(look.color("bgDim"))
            setPadding(look.dp(8), look.dp(6), look.dp(4), look.dp(6))
            addView(input, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f))
            addView(label)
            addView(look.icon("chevron-down", "fg", 40) { web.findNext(false) }.apply { rotation = 180f })
            addView(look.icon("chevron-down", "fg", 40) { web.findNext(true) })
            addView(look.icon("x", "fgMuted", 40) { closeFind() })
        }
        bar.addView(panel, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        look.rise(panel)
        finder = panel
        count = label
        input.requestFocus()
        getSystemService(InputMethodManager::class.java).showSoftInput(input, 0)
    }

    private fun closeFind() {
        val panel = finder ?: return
        getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(panel.windowToken, 0)
        current?.view?.clearMatches()
        bar.removeView(panel)
        finder = null
        count = null
    }

    override fun found(active: Int, count: Int) {
        this.count?.text = if (count == 0) "0" else "${active + 1}/$count"
    }

    private fun menu(anchor: View) {
        val tab = current
        val web = tab?.view
        val address = web?.url ?: tab?.url ?: ""
        val host = Adblock.host(address)
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = look.round(look.card, 24)
            setPadding(0, look.dp(8), 0, look.dp(8))
            elevation = look.dp(8).toFloat()
        }
        val popup = PopupWindow(list, look.dp(280), WRAP_CONTENT, true).apply {
            setBackgroundDrawable(null)
            elevation = look.dp(8).toFloat()
        }
        fun item(label: String, detail: String? = null, act: () -> Unit) = list.addView(look.row(label, detail) {
            popup.dismiss()
            act()
        })
        val nav = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            setPadding(look.dp(8), 0, look.dp(8), look.dp(4))
            fun add(view: View) = addView(view, LinearLayout.LayoutParams(0, look.dp(48), 1f))
            add(look.icon("arrow-left", if (web?.canGoBack() == true) "fg" else "fgMuted") { popup.dismiss(); web?.goBack() })
            add(look.icon("arrow-right", if (web?.canGoForward() == true) "fg" else "fgMuted") { popup.dismiss(); web?.goForward() })
            add(look.icon(if ((tab?.progress ?: 100) < 100) "x" else "refresh-cw") {
                popup.dismiss()
                if ((tab?.progress ?: 100) < 100) web?.stopLoading() else web?.reload()
            })
            add(look.icon("external-link") { popup.dismiss(); share(address, tab?.title.orEmpty()) })
        }
        list.addView(nav)
        if (address.isNotEmpty()) {
            item("Find in page") { find() }
            item("Send to PC") { toPc(address) }
            item("Copy link") { copy(address) }
            if (address.startsWith("http")) {
                item(if (store.bookmarked(address)) "Remove bookmark" else "Bookmark this page") {
                    val added = store.toggleBookmark(address, tab?.title.orEmpty())
                    toast(if (added) "Bookmarked" else "Bookmark removed")
                    sync(false)
                }
                item("Add quickmark") { quickmark(address) }
            }
            item(if (tab?.desktop == true) "Mobile site" else "Desktop site") { tab?.toggleDesktop() }
            if (host.isNotEmpty()) {
                item("Site settings", host.removePrefix("www.")) { site(anchor, address) }
            }
        }
        if (unauthorized) item("Copy this phone's key", "for modules/vela-phone/authorized_keys") { copy(publicKey(this)) }
        if (tabs.size > 1) item("Close other tabs") { tabs.filter { it !== tab }.forEach(::shut) }
        popup.showAsDropDown(anchor, 0, -look.dp(44), Gravity.END)
        look.rise(list)
    }

    private fun site(anchor: View, address: String) {
        val panel = Panel(this, store, look, shots, address) { reload ->
            tabs.forEach(Tab::zoom)
            if (!reload) return@Panel
            tabs.forEach(Tab::inject)
            current?.darken()
            current?.view?.reload()
            sync(false)
        }.view
        PopupWindow(panel, look.dp(340), WRAP_CONTENT, true).apply {
            setBackgroundDrawable(null)
            elevation = look.dp(8).toFloat()
            showAsDropDown(anchor, 0, -look.dp(44), Gravity.END)
        }
        look.rise(panel)
    }

    private fun card(tab: Tab, leave: (() -> Unit) -> Unit): View {
        val on = tab === current
        val url = address(tab)
        val shot = ImageView(this).apply {
            scaleType = ImageView.ScaleType.FIT_XY
            if (url.isNotEmpty()) shots.loadPage(url, ::setImageBitmap)
        }
        val ink = if (on) look.color("bgDim") else look.color("fg")
        return look.press(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = look.round(if (on) look.color("accent") else look.color("bgAlt"), 14)
            clipToOutline = true
            addView(Frame(this@Main).apply { addView(shot, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)); setBackgroundColor(look.card) }, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(LinearLayout(this@Main).apply {
                gravity = Gravity.CENTER_VERTICAL
                setPadding(look.dp(10), 0, 0, 0)
                if (url.isNotEmpty()) addView(look.site(shots, url, 16).apply { if (tab.asleep) alpha = 0.45f })
                addView(look.line(14f, "fg", if (url.isEmpty()) "New tab" else tab.title.ifEmpty { plain(url) }).apply { setTextColor(ink) }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = look.dp(8) })
                addView(look.icon("x", if (on) "bgDim" else "fgMuted", 40) {
                    shut(tab)
                    fillSide()
                })
            }, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(40)))
        }, 0.97f) { leave { select(tab) } }
    }

    private fun syncStatus(): String {
        val at = store.syncedAt
        if (at == 0L) return if (unauthorized) "this phone is not authorized yet" else "never synced"
        val minutes = (System.currentTimeMillis() - at) / 60_000
        val ads = if (Adblock.ready) "ad blocking on" else "no ad filters yet"
        return when {
            minutes < 1 -> "just now, $ads"
            minutes < 60 -> "$minutes min ago, $ads"
            minutes < 48 * 60 -> "${minutes / 60} h ago, $ads"
            else -> "${minutes / 1440} days ago, $ads"
        }
    }

    private fun sync(asked: Boolean) {
        if (syncing) return
        syncing = true
        if (asked) toast("Syncing with your PC")
        Thread {
            val result = runCatching { Link.sync(this, store, adblockDir) }
            if (result.getOrNull() == true) runCatching { Adblock.reload(adblockDir) }
            main.post {
                syncing = false
                unauthorized = result.exceptionOrNull() is Unauthorized
                if (waiting.isNotEmpty()) {
                    val login = Login.load(this)
                    waiting.toList().also { waiting.clear() }.forEach { it(login) }
                }
                result.onSuccess { filters ->
                    tabs.forEach(Tab::inject)
                    if (start != null) show()
                    if (asked) toast(if (filters) "Synced, with new ad filters" else "Synced")
                }.onFailure {
                    if (asked || unauthorized) toast(it.message ?: "Sync failed")
                    if (start != null) show()
                }
            }
        }.start()
    }

    private fun toPc(url: String) {
        toast("Sending to your PC")
        Thread {
            val reply = runCatching { Link.open(this, url) }
            main.post {
                unauthorized = reply.exceptionOrNull() is Unauthorized
                toast(reply.fold({ if (it == "ok") "Opened on your PC" else "The PC said: $it" }, { it.message ?: "Could not reach the PC" }))
            }
        }.start()
    }

    private fun share(url: String, title: String) {
        if (url.isEmpty()) return
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, url).putExtra(Intent.EXTRA_SUBJECT, title), null))
    }

    private fun copy(text: String) {
        getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("link", text))
    }

    private fun toast(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    override fun credentials(done: (Pair<String, String>?) -> Unit) {
        Login.load(this)?.let { return done(it) }
        waiting += done
        sync(false)
    }

    override fun notice(text: String) = Toast.makeText(this, text, Toast.LENGTH_LONG).show()

    override fun auth(handler: HttpAuthHandler, site: String, realm: String) {
        fun field(hint: String, type: Int) = EditText(this).apply {
            setSingleLine()
            this.hint = hint
            inputType = type
        }
        val user = field("User", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS)
        val password = field("Password", InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD)
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(24), look.dp(8), look.dp(24), 0)
            addView(user)
            addView(password)
        }
        AlertDialog.Builder(this)
            .setTitle("Sign in to $site")
            .apply { if (realm.isNotBlank()) setMessage(realm) }
            .setView(box)
            .setPositiveButton("Sign in") { _, _ -> handler.proceed(user.text.toString(), password.text.toString()) }
            .setNegativeButton("Cancel") { _, _ -> handler.cancel() }
            .setOnCancelListener { handler.cancel() }
            .show()
        user.requestFocus()
    }

    override fun popup(parent: Tab, message: Message) {
        val tab = open("", parent = parent)
        val web = tab.create(this)
        show()
        (message.obj as WebView.WebViewTransport).webView = web
        message.sendToTarget()
    }

    override fun context(tab: Tab): Boolean {
        val web = tab.view ?: return false
        val hit = web.hitTestResult
        val extra = hit.extra ?: return false
        when (hit.type) {
            WebView.HitTestResult.SRC_ANCHOR_TYPE -> linkMenu(tab, extra, null)
            WebView.HitTestResult.SRC_IMAGE_ANCHOR_TYPE -> {
                val reply = Handler(Looper.getMainLooper()) { message ->
                    linkMenu(tab, message.data.getString("url") ?: extra, extra)
                    true
                }
                web.requestFocusNodeHref(reply.obtainMessage())
            }
            WebView.HitTestResult.IMAGE_TYPE -> linkMenu(tab, null, extra)
            else -> return false
        }
        return true
    }

    private fun linkMenu(tab: Tab, link: String?, image: String?) {
        val actions = mutableListOf<Pair<String, () -> Unit>>()
        if (link != null) {
            actions += "Open in new tab" to { open(link, parent = tab).let { } }
            actions += "Open in background" to { open(link, background = true, parent = tab).let { } }
            actions += "Copy link" to { copy(link) }
            actions += "Share link" to { share(link, "") }
            actions += "Send to PC" to { toPc(link) }
        }
        if (image != null && !image.startsWith("data:")) {
            actions += "Open image in new tab" to { open(image, parent = tab).let { } }
            actions += "Save image" to { download(image, tab.view?.settings?.userAgentString.orEmpty(), "", "") }
            actions += "Copy image link" to { copy(image) }
        }
        AlertDialog.Builder(this)
            .setTitle((link ?: image).orEmpty().take(200))
            .setItems(actions.map { it.first }.toTypedArray()) { _, which -> actions[which].second() }
            .show()
    }

    override fun download(url: String, agent: String, disposition: String, mime: String) {
        if (!url.startsWith("http")) {
            toast("Vela can't save this kind of download yet")
            return
        }
        val name = URLUtil.guessFileName(url, disposition, mime.ifEmpty { null })
        val request = DownloadManager.Request(Uri.parse(url)).apply {
            CookieManager.getInstance().getCookie(url)?.let { addRequestHeader("Cookie", it) }
            if (agent.isNotEmpty()) addRequestHeader("User-Agent", agent)
            if (mime.isNotEmpty()) setMimeType(mime)
            setTitle(name)
            setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
        }
        runCatching { getSystemService(DownloadManager::class.java).enqueue(request) }
            .onSuccess { toast("Downloading $name") }
            .onFailure { toast("Download failed: ${it.message}") }
    }

    override fun external(uri: Uri): Boolean {
        val intent = if (uri.scheme == "intent") {
            runCatching { Intent.parseUri(uri.toString(), Intent.URI_INTENT_SCHEME) }.getOrNull() ?: return true
        } else {
            Intent(Intent.ACTION_VIEW, uri)
        }
        intent.addCategory(Intent.CATEGORY_BROWSABLE)
        intent.component = null
        intent.selector = null
        val opened = runCatching { startActivity(intent) }.isSuccess
        if (!opened) intent.getStringExtra("browser_fallback_url")?.takeIf { it.startsWith("http") }?.let(::go)
        return true
    }

    override fun files(callback: ValueCallback<Array<Uri>>, params: WebChromeClient.FileChooserParams): Boolean {
        pendingFiles?.onReceiveValue(null)
        pendingFiles = callback
        return runCatching { startActivityForResult(params.createIntent(), FILES) }.onFailure {
            pendingFiles = null
            callback.onReceiveValue(null)
        }.isSuccess
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        super.onActivityResult(request, result, data)
        if (request == FILES) {
            pendingFiles?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(result, data))
            pendingFiles = null
        }
    }

    private fun ask(from: String, kinds: List<String>, needs: List<String>, answer: (Boolean) -> Unit) {
        val origin = origin(from)
        val site = Uri.parse(from).host ?: from
        val known = store.permissions(origin)
        val grant = {
            val missing = needs.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
            if (missing.isEmpty()) {
                answer(true)
            } else {
                pendingGrant = { answer(missing.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) }
                requestPermissions(missing.toTypedArray(), PERMISSIONS)
            }
        }
        if (kinds.any { known[it] == false }) return answer(false)
        if (kinds.all { known[it] == true }) return grant()
        val keep = booleanArrayOf(kinds == listOf("location"))
        fun remember(allowed: Boolean) {
            if (keep[0]) kinds.forEach { store.remember(origin, it, allowed) }
        }
        AlertDialog.Builder(this)
            .setTitle("Allow $site to use your ${kinds.joinToString(" and ")}?")
            .setMultiChoiceItems(arrayOf("Remember for this site"), keep) { _, _, on -> keep[0] = on }
            .setPositiveButton("Allow") { _, _ ->
                remember(true)
                grant()
            }
            .setNegativeButton("Block") { _, _ ->
                remember(false)
                answer(false)
            }
            .setOnCancelListener { answer(false) }
            .show()
    }

    override fun onRequestPermissionsResult(request: Int, permissions: Array<out String>, results: IntArray) {
        if (request != PERMISSIONS) return
        pendingGrant?.invoke()
        pendingGrant = null
    }

    override fun permission(tab: Tab, request: PermissionRequest) {
        val wanted = request.resources.filter { it == PermissionRequest.RESOURCE_VIDEO_CAPTURE || it == PermissionRequest.RESOURCE_AUDIO_CAPTURE || it == PermissionRequest.RESOURCE_PROTECTED_MEDIA_ID }
        if (wanted.isEmpty()) return request.deny()
        if (wanted.all { it == PermissionRequest.RESOURCE_PROTECTED_MEDIA_ID }) return request.grant(wanted.toTypedArray())
        val needs = buildList {
            if (PermissionRequest.RESOURCE_VIDEO_CAPTURE in wanted) add(android.Manifest.permission.CAMERA)
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE in wanted) {
                add(android.Manifest.permission.RECORD_AUDIO)
            }
        }
        val kinds = listOfNotNull(
            "camera".takeIf { android.Manifest.permission.CAMERA in needs },
            "microphone".takeIf { android.Manifest.permission.RECORD_AUDIO in needs },
        )
        ask(request.origin.toString(), kinds, needs) { allowed ->
            if (allowed) {
                tab.capturing = true
                request.grant(wanted.toTypedArray())
            } else {
                request.deny()
            }
        }
    }

    override fun location(origin: String, callback: GeolocationPermissions.Callback) {
        ask(origin, listOf("location"), listOf(android.Manifest.permission.ACCESS_FINE_LOCATION, android.Manifest.permission.ACCESS_COARSE_LOCATION)) { allowed ->
            callback.invoke(origin, allowed, false)
        }
    }

    override fun fullscreen(view: View?, callback: WebChromeClient.CustomViewCallback?) {
        val controller = window.insetsController
        if (view == null) {
            custom?.let(root::removeView)
            custom = null
            customDone?.onCustomViewHidden()
            customDone = null
            controller?.show(WindowInsets.Type.systemBars())
            return
        }
        custom?.let(root::removeView)
        custom = view
        customDone = callback
        view.setBackgroundColor(Color.BLACK)
        root.addView(view, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        controller?.hide(WindowInsets.Type.systemBars())
        controller?.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    }

    private fun quickmark(url: String) {
        val suggested = Adblock.host(url).removePrefix("www.").substringBefore('.')
        val input = EditText(this).apply {
            setSingleLine()
            setText(suggested)
            setSelectAllOnFocus(true)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        }
        val box = FrameLayout(this).apply {
            setPadding(look.dp(24), look.dp(8), look.dp(24), 0)
            addView(input)
        }
        AlertDialog.Builder(this)
            .setTitle("Quickmark name")
            .setMessage("Typing it in the address bar opens this page, here and on your PC.")
            .setView(box)
            .setPositiveButton("Save") { _, _ ->
                val name = input.text.toString().trim()
                if (name.isEmpty() || name.contains(Regex("\\s"))) {
                    toast("A quickmark name is one word")
                } else {
                    store.setQuickmark(name, url)
                    toast("Saved as $name")
                    sync(false)
                }
            }
            .setNegativeButton("Cancel", null)
            .show()
        input.requestFocus()
    }

    private fun closeAll(then: () -> Unit) {
        AlertDialog.Builder(this)
            .setTitle("Close all ${tabs.size} tabs?")
            .setPositiveButton("Close all") { _, _ ->
                tabs.filter { it !== current }.forEach(::shut)
                current?.let(::shut)
                then()
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun showSide() {
        closeEditor()
        closeFind()
        capture {
            fillSide()
            side?.open()
        }
    }

    private fun fillSide() {
        val box = panel ?: return
        box.removeAllViews()
        fun leave(act: () -> Unit) = side?.close(act)
        box.addView(LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = look.dp(64)
            addView(look.text(26f, "fg", if (tabs.size == 1) "1 tab" else "${tabs.size} tabs").apply {
                typeface = look.heavy
                setPadding(look.dp(12), 0, 0, 0)
            }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            addView(look.press(look.text(14f, "fgMuted", "Close all").apply { setPadding(look.dp(12), look.dp(12), look.dp(12), look.dp(12)) }) { closeAll { leave {} } })
        })
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        var chosen: View? = null
        tabs.chunked(2).forEach { pair ->
            val line = LinearLayout(this)
            pair.forEach { tab ->
                val card = card(tab) { leave(it) }
                if (tab === current) chosen = line
                line.addView(card, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { setMargins(look.dp(5), look.dp(5), look.dp(5), look.dp(5)) })
            }
            if (pair.size == 1) line.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f).apply { setMargins(look.dp(5), 0, look.dp(5), 0) })
            list.addView(line)
        }
        box.addView(ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(list)
            post { scrollTo(0, (chosen?.top ?: 0) - look.dp(80)) }
        }, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        fun more(icon: String, name: String, detail: String?, act: () -> Unit) = box.addView(look.press(LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = look.dp(52)
            setPadding(look.dp(12), 0, look.dp(12), 0)
            addView(look.glyph(icon, "fg", 22))
            addView(LinearLayout(this@Main).apply {
                orientation = LinearLayout.VERTICAL
                addView(look.line(16f, "fg", name))
                detail?.let { addView(look.line(13f, "named", it)) }
            }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = look.dp(18) })
        }, 0.98f, act))
        more("history", "History", null) { leave { showHistory() } }
        more("refresh-cw", "Sync with PC", syncStatus()) { leave { sync(true) } }
    }

    private fun showHistory() {
        closeEditor()
        closeFind()
        overview?.let(root::removeView)
        val zone = ZoneId.systemDefault()
        val clock = DateFormat.getTimeFormat(this)
        val rows = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val search = EditText(this).apply {
            background = look.round(look.color("bgAlt"), 26)
            textSize = 16f
            typeface = look.face
            setTextColor(look.color("fg"))
            setHintTextColor(look.color("fgMuted"))
            hint = "Search history"
            setSingleLine()
            imeOptions = EditorInfo.IME_ACTION_SEARCH
            minHeight = look.dp(52)
            setPadding(look.dp(20), 0, look.dp(20), 0)
            textCursorDrawable = GradientDrawable().apply {
                setColor(look.color("accent"))
                setSize(look.dp(2), 0)
            }
            setOnEditorActionListener { view, _, _ ->
                getSystemService(InputMethodManager::class.java).hideSoftInputFromWindow(view.windowToken, 0)
                true
            }
        }
        fun day(date: LocalDate): String {
            val today = LocalDate.now(zone)
            return when {
                date == today -> "Today"
                date == today.minusDays(1) -> "Yesterday"
                date.year == today.year -> date.format(DateTimeFormatter.ofPattern("EEEE, d MMMM"))
                else -> date.format(DateTimeFormatter.ofPattern("d MMMM yyyy"))
            }
        }
        fun fill() {
            rows.removeAllViews()
            val visits = store.history(search.text.toString())
            if (visits.isEmpty()) {
                rows.addView(look.text(14f, "fgMuted", if (search.text.isBlank()) "No history yet." else "Nothing found.").apply {
                    setPadding(look.dp(18), look.dp(24), look.dp(18), 0)
                })
                return
            }
            var date: LocalDate? = null
            var group = LinearLayout(this)
            for (visit in visits) {
                val at = Instant.ofEpochSecond(visit.atime).atZone(zone).toLocalDate()
                if (at != date) {
                    date = at
                    rows.addView(look.text(14f, "kind", day(at)).apply {
                        typeface = look.heavy
                        setPadding(look.dp(18), look.dp(24), 0, look.dp(10))
                    })
                    group = LinearLayout(this).apply {
                        orientation = LinearLayout.VERTICAL
                        setPadding(0, look.dp(4), 0, look.dp(4))
                    }
                    rows.addView(group)
                }
                val address = visit.url.replace(Regex("^https?://(www\\.)?"), "").trimEnd('/')
                group.addView(look.row(visit.title.ifEmpty { address }, clock.format(Date(visit.atime * 1000)) + "  " + address) {
                    closeOverview()
                    go(visit.url)
                }.apply {
                    setOnLongClickListener {
                        AlertDialog.Builder(this@Main)
                            .setTitle("Remove “${visit.title.ifEmpty { address }}” from history?")
                            .setPositiveButton("Remove") { _, _ ->
                                store.forget(visit.url)
                                shots.forget(visit.url)
                                fill()
                            }
                            .setNegativeButton("Cancel", null)
                            .show()
                        true
                    }
                })
            }
        }
        search.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
            override fun afterTextChanged(s: Editable?) = fill()
        })
        val header = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(look.dp(4), 0, look.dp(4), 0)
            setPadding(look.dp(4), 0, look.dp(12), 0)
            addView(look.icon("arrow-left") { closeOverview() })
            addView(look.line(18f, "fg", "History").apply { typeface = look.heavy }, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { marginStart = look.dp(8) })
            addView(look.press(look.text(15f, "fg", "Clear").apply {
                typeface = look.heavy
                gravity = Gravity.CENTER
                minHeight = look.dp(40)
                setPadding(look.dp(16), 0, look.dp(16), 0)
                background = look.round(look.color("bgAlt"))
            }, 0.92f) {
                val now = System.currentTimeMillis() / 1000
                val ranges = listOf(
                    "Last hour" to now - 3600,
                    "Today" to LocalDate.now(zone).atStartOfDay(zone).toEpochSecond(),
                    "Everything" to 0L,
                )
                var picked = 0
                AlertDialog.Builder(this@Main)
                    .setTitle("Clear history on this phone")
                    .setSingleChoiceItems(ranges.map { it.first }.toTypedArray(), picked) { _, which -> picked = which }
                    .setPositiveButton("Clear") { _, _ ->
                        store.clear(ranges[picked].second)
                        shots.clear(ranges[picked].second * 1000)
                        store.dropClosed()
                        fill()
                        toast("History cleared")
                    }
                    .setNegativeButton("Cancel", null)
                    .show()
            })
        }
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(12), look.dp(16), look.dp(12), look.dp(24))
            addView(search)
            addView(rows)
        }
        fill()
        val scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            clipToPadding = false
            addView(list)
        }
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(look.color("bgDim"))
            isClickable = true
            setPadding(0, insetTop, 0, insetBottom)
            addView(header, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(52)))
            addView(scroll, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            scroll.background = look.round(look.card, 20)
            scroll.clipToOutline = true
            (scroll.layoutParams as LinearLayout.LayoutParams).setMargins(look.dp(6), 0, look.dp(6), look.dp(6))
        }
        root.addView(panel, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        overview = panel
        look.rise(panel)
    }

    private fun closeOverview() {
        overview?.let(root::removeView)
        overview = null
    }

}
