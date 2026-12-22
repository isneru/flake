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
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.text.format.DateFormat
import android.view.Gravity
import android.view.KeyEvent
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

class Main : Activity(), Host {
    override lateinit var store: Store
    override lateinit var look: Look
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
    private var counter: TextView? = null
    private var insetTop = 0
    private var insetBottom = 0
    private var syncing = false
    private val waiting = mutableListOf<(Pair<String, String>?) -> Unit>()
    private var ready = false
    private val adblockDir by lazy { File(filesDir, "adblock") }

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        store = Store(this)
        look = Look(this)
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
        if (System.currentTimeMillis() - store.syncedAt > 10 * 60_000) sync(false)
    }

    override fun onPause() {
        super.onPause()
        current?.view?.onPause()
        save()
        CookieManager.getInstance().flush()
    }

    override fun onDestroy() {
        observer?.let(contentResolver::unregisterContentObserver)
        tabs.forEach(Tab::destroy)
        super.onDestroy()
    }

    private fun save() {
        if (!ready) return
        store.session(JSONArray(tabs.filter { (it.view?.url ?: it.url).isNotEmpty() }.map(Tab::json)), tabs.indexOf(current).coerceAtLeast(0))
    }

    private fun restore() {
        val session = store.session() ?: return
        val list = session.optJSONArray("tabs") ?: return
        for (i in 0 until list.length()) {
            val item = list.getJSONObject(i)
            tabs += Tab(this, item.optString("url"), item.optString("title"))
        }
        tabs.getOrNull(session.optInt("current"))?.let(::select)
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
            addView(row)
        }
        val tools = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(strip, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f))
            addView(countButton())
            addView(look.icon("plus") { open("", fresh = true) })
            addView(menuButton())
        }
        bar = FrameLayout(this).apply { addView(tools, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)) }
        progress = View(this).apply {
            setBackgroundColor(look.color("accent"))
            pivotX = 0f
            scaleX = 0f
        }
        content = FrameLayout(this).apply { setBackgroundColor(look.color("bg")) }
        column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(bar, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(52)))
            addView(progress, LinearLayout.LayoutParams(MATCH_PARENT, look.dp(2)))
            addView(Pull(this@Main, look, { current?.view as? Page }) { current?.view?.reload() }.apply {
                addView(content, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
                attach()
            }, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        }
        root = FrameLayout(this).apply {
            setBackgroundColor(look.color("bgDim"))
            addView(column)
            setOnApplyWindowInsetsListener { _, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                val ime = insets.getInsets(WindowInsets.Type.ime())
                column.setPadding(bars.left, bars.top, bars.right, maxOf(bars.bottom, ime.bottom))
                insetTop = bars.top
                insetBottom = bars.bottom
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

    private fun menuButton(): View {
        val button = TextView(this).apply {
            text = "⋮"
            textSize = 22f
            gravity = Gravity.CENTER
            setTextColor(look.color("fg"))
            layoutParams = LinearLayout.LayoutParams(look.dp(44), look.dp(44))
        }
        return look.press(button, 0.8f) { menu(button) }
    }

    private fun chip(tab: Tab): View {
        val on = tab === current
        val icon = ImageView(this).apply { scaleType = ImageView.ScaleType.FIT_CENTER }
        val label = look.line(14f, if (on) "fg" else "fgMuted").apply {
            maxWidth = look.dp(if (on) 200 else 132)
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
            if (on) addView(look.icon("x", "fgMuted", 32) { close(tab) })
            setOnLongClickListener {
                close(tab)
                true
            }
        }
        refresh(tab)
        return look.press(view, 0.96f) { if (tab === current) edit() else select(tab) }.apply {
            layoutParams = LinearLayout.LayoutParams(WRAP_CONTENT, look.dp(38)).apply { marginEnd = look.dp(4) }
        }
    }

    private fun tabs() {
        counter?.text = tabs.size.coerceAtMost(99).toString()
        row.removeAllViews()
        chips.clear()
        tabs.forEach { row.addView(chip(it)) }
        val index = tabs.indexOf(current)
        row.post { row.getChildAt(index)?.let { strip.smoothScrollTo(maxOf(0, it.left - look.dp(48)), 0) } }
    }

    private fun refresh(tab: Tab) {
        val (icon, label) = chips[tab] ?: return
        val address = tab.view?.url ?: tab.url
        val host = Adblock.host(address).removePrefix("www.")
        label.text = when {
            address.isEmpty() -> "New tab"
            else -> tab.title.ifEmpty { host.ifEmpty { address } }
        }
        if (tab.icon != null) {
            icon.setImageBitmap(tab.icon)
            icon.clearColorFilter()
        } else {
            icon.setImageDrawable(GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(look.color(if (tab === this@Main.current) "accent" else "border"))
            })
        }
    }

    private fun show() {
        val tab = current
        content.removeAllViews()
        start = null
        if (tab == null) return
        if (tab.view == null && tab.url.isEmpty()) {
            start = startPage().also { content.addView(it, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)) }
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

    private fun startPage(): View {
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(12), look.dp(24), look.dp(12), look.dp(24))
        }
        list.addView(look.text(34f, "fg", "Vela").apply {
            typeface = look.heavy
            setPadding(look.dp(8), look.dp(16), look.dp(8), look.dp(20))
        })
        list.addView(look.press(
            look.line(16f, "fgMuted", "Search or type a URL").apply {
                background = look.round(look.card, 26)
                minHeight = look.dp(52)
                gravity = Gravity.CENTER_VERTICAL
                setPadding(look.dp(20), 0, look.dp(20), 0)
            },
            0.98f,
        ) { edit() })
        fun group(name: String, entries: List<Pair<String, String>>, remove: (String, String) -> Unit) {
            if (entries.isEmpty()) return
            list.addView(look.text(14f, "fgMuted", name).apply {
                typeface = look.heavy
                setPadding(look.dp(18), look.dp(24), 0, look.dp(10))
            })
            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                background = look.round(look.card, 20)
                setPadding(0, look.dp(4), 0, look.dp(4))
            }
            entries.forEach { (label, url) ->
                card.addView(look.row(label, url.removePrefix("https://").trimEnd('/')) { go(url) }.apply {
                    setOnLongClickListener {
                        AlertDialog.Builder(this@Main)
                            .setTitle("Remove “$label”?")
                            .setMessage("It is removed on your PC too.")
                            .setPositiveButton("Remove") { _, _ ->
                                remove(label, url)
                                sync(false)
                                show()
                            }
                            .setNegativeButton("Cancel", null)
                            .show()
                        true
                    }
                })
            }
            list.addView(card)
        }
        group("Quickmarks", store.quickmarks.filter { it.second.startsWith("http") }) { name, _ -> store.dropQuickmark(name) }
        group("Bookmarks", store.bookmarks.map { it.second.ifEmpty { it.first } to it.first }) { _, url -> store.toggleBookmark(url, "") }
        if (store.syncedAt == 0L) {
            list.addView(look.text(14f, "fgMuted", if (unauthorized) "This phone's key is not authorized on the PC yet. Run system-manager phone vela with the phone plugged in, or copy the key from the menu." else "Quickmarks, bookmarks and ad blocking come from Vela on your PC.").apply {
                setPadding(look.dp(18), look.dp(24), look.dp(18), 0)
            })
        }
        return ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            addView(list)
        }
    }

    private fun go(url: String) {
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

    private fun back() {
        val tab = current
        when {
            custom != null -> fullscreen(null, null)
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
        if (start != null && tab.url.isNotEmpty()) show()
        if (tab.view != null && tab.view?.parent == null && custom == null) show()
    }

    private fun edit() {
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
                    val target = resolve(view.text.toString())
                    closeEditor()
                    if (target.isNotEmpty()) go(target)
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

    private fun suggest(text: String) {
        suggestions?.let(content::removeView)
        suggestions = null
        if (field == null) return
        val query = if (text == current?.view?.url) "" else text
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, look.dp(4), 0, look.dp(8))
        }
        if (query.isNotBlank()) {
            val target = resolve(query)
            val searching = target.startsWith(SEARCH)
            list.addView(look.row(if (searching) "Search Google for “${query.trim()}”" else "Open $target", null) {
                closeEditor()
                go(target)
            })
        }
        store.suggest(query).forEach { entry ->
            list.addView(look.row(entry.title.ifEmpty { entry.url }, entry.url) {
                closeEditor()
                go(entry.url)
            })
        }
        if (list.childCount == 0) return
        val view = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            setBackgroundColor(look.color("bgDim"))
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
        val label = look.line(13f, "fgMuted").apply { setPadding(look.dp(8), 0, look.dp(4), 0) }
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
        item("New tab") { open("", fresh = true) }
        item("All tabs", "${tabs.size} open") { showOverview() }
        item("History") { showHistory() }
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
                item(if (host in store.allowed) "Block ads on this site" else "Allow ads on this site", host) {
                    store.toggleAllowed(host)
                    tabs.forEach(Tab::inject)
                    web?.reload()
                }
            }
        }
        item("Sync with PC", syncStatus()) { sync(true) }
        if (unauthorized) item("Copy this phone's key", "for modules/vela-phone/authorized_keys") { copy(publicKey(this)) }
        if (tabs.size > 1) item("Close other tabs") { tabs.filter { it !== tab }.forEach(::close) }
        popup.showAsDropDown(anchor, 0, -look.dp(44), Gravity.END)
        look.rise(list)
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

    private fun ask(origin: String, what: String, needs: List<String>, answer: (Boolean) -> Unit) {
        val site = Uri.parse(origin).host ?: origin
        AlertDialog.Builder(this)
            .setTitle("Allow $site to use your $what?")
            .setPositiveButton("Allow") { _, _ ->
                val missing = needs.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
                if (missing.isEmpty()) {
                    answer(true)
                } else {
                    pendingGrant = { answer(missing.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) }
                    requestPermissions(missing.toTypedArray(), PERMISSIONS)
                }
            }
            .setNegativeButton("Block") { _, _ -> answer(false) }
            .setOnCancelListener { answer(false) }
            .show()
    }

    override fun onRequestPermissionsResult(request: Int, permissions: Array<out String>, results: IntArray) {
        if (request != PERMISSIONS) return
        pendingGrant?.invoke()
        pendingGrant = null
    }

    override fun permission(request: PermissionRequest) {
        val wanted = request.resources.filter { it == PermissionRequest.RESOURCE_VIDEO_CAPTURE || it == PermissionRequest.RESOURCE_AUDIO_CAPTURE || it == PermissionRequest.RESOURCE_PROTECTED_MEDIA_ID }
        if (wanted.isEmpty()) return request.deny()
        if (wanted.all { it == PermissionRequest.RESOURCE_PROTECTED_MEDIA_ID }) return request.grant(wanted.toTypedArray())
        val needs = buildList {
            if (PermissionRequest.RESOURCE_VIDEO_CAPTURE in wanted) add(android.Manifest.permission.CAMERA)
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE in wanted) {
                add(android.Manifest.permission.RECORD_AUDIO)
            }
        }
        val what = listOfNotNull(
            "camera".takeIf { android.Manifest.permission.CAMERA in needs },
            "microphone".takeIf { android.Manifest.permission.RECORD_AUDIO in needs },
        ).joinToString(" and ")
        ask(request.origin.toString(), what, needs) { allowed -> if (allowed) request.grant(wanted.toTypedArray()) else request.deny() }
    }

    override fun location(origin: String, callback: GeolocationPermissions.Callback) {
        ask(origin, "location", listOf(android.Manifest.permission.ACCESS_FINE_LOCATION, android.Manifest.permission.ACCESS_COARSE_LOCATION)) { allowed ->
            callback.invoke(origin, allowed, true)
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

    private fun countButton(): View {
        val label = look.text(12f, "fg", tabs.size.toString()).apply {
            typeface = look.heavy
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                cornerRadius = look.dp(6).toFloat()
                setStroke(look.dp(2), look.color("fg"))
            }
        }
        counter = label
        return look.press(
            FrameLayout(this).apply {
                addView(label, FrameLayout.LayoutParams(look.dp(22), look.dp(22), Gravity.CENTER))
                layoutParams = LinearLayout.LayoutParams(look.dp(44), look.dp(44))
            },
            0.8f,
        ) { showOverview() }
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

    private fun showOverview() {
        closeEditor()
        closeFind()
        overview?.let(root::removeView)
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(12), 0, look.dp(12), look.dp(24))
        }
        val heading = look.text(30f, "fg", if (tabs.size == 1) "1 tab" else "${tabs.size} tabs").apply {
            typeface = look.heavy
            setPadding(look.dp(8), look.dp(12), look.dp(8), look.dp(16))
        }
        val header = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(look.dp(4), 0, look.dp(4), 0)
            addView(look.icon("arrow-left") { closeOverview() })
            addView(View(this@Main), LinearLayout.LayoutParams(0, 1, 1f))
            addView(look.press(look.text(15f, "fg", "Close all").apply {
                typeface = look.heavy
                gravity = Gravity.CENTER
                minHeight = look.dp(40)
                setPadding(look.dp(16), 0, look.dp(16), 0)
                background = look.round(look.color("bgAlt"))
            }, 0.92f) {
                AlertDialog.Builder(this@Main)
                    .setTitle("Close all ${tabs.size} tabs?")
                    .setPositiveButton("Close all") { _, _ ->
                        tabs.filter { it !== current }.forEach(::close)
                        current?.let(::close)
                        closeOverview()
                    }
                    .setNegativeButton("Cancel", null)
                    .show()
            })
            addView(look.icon("plus") {
                closeOverview()
                open("", fresh = true)
            })
        }
        list.addView(heading)
        tabs.forEach { tab -> list.addView(card(tab, heading)) }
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
        }
        root.addView(panel, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        overview = panel
        look.rise(panel)
        val index = tabs.indexOf(current)
        list.post { list.getChildAt(index + 1)?.let { scroll.scrollTo(0, maxOf(0, it.top - look.dp(120))) } }
    }

    private fun showHistory() {
        closeEditor()
        closeFind()
        overview?.let(root::removeView)
        val zone = ZoneId.systemDefault()
        val clock = DateFormat.getTimeFormat(this)
        val rows = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val search = EditText(this).apply {
            background = look.round(look.card, 26)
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
                    rows.addView(look.text(14f, "fgMuted", day(at)).apply {
                        typeface = look.heavy
                        setPadding(look.dp(18), look.dp(24), 0, look.dp(10))
                    })
                    group = LinearLayout(this).apply {
                        orientation = LinearLayout.VERTICAL
                        background = look.round(look.card, 20)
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
            addView(look.icon("arrow-left") { closeOverview() })
            addView(View(this@Main), LinearLayout.LayoutParams(0, 1, 1f))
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
                        fill()
                        toast("History cleared")
                    }
                    .setNegativeButton("Cancel", null)
                    .show()
            })
        }
        val list = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(look.dp(12), 0, look.dp(12), look.dp(24))
            addView(look.text(30f, "fg", "History").apply {
                typeface = look.heavy
                setPadding(look.dp(8), look.dp(12), look.dp(8), look.dp(16))
            })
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
        }
        root.addView(panel, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        overview = panel
        look.rise(panel)
    }

    private fun closeOverview() {
        overview?.let(root::removeView)
        overview = null
    }

    private fun card(tab: Tab, heading: TextView): View {
        val on = tab === current
        val address = tab.view?.url ?: tab.url
        val icon = ImageView(this).apply {
            if (tab.icon != null) setImageBitmap(tab.icon) else setImageDrawable(GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(look.color(if (on) "accent" else "border"))
            })
        }
        val words = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(look.line(16f, "fg", tab.title.ifEmpty { if (address.isEmpty()) "New tab" else address }).apply { if (on) typeface = look.heavy })
            if (address.isNotEmpty()) addView(look.line(13f, "fgMuted", Adblock.host(address).removePrefix("www.")))
        }
        val card = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = look.dp(68)
            setPadding(look.dp(18), look.dp(10), look.dp(4), look.dp(10))
            background = look.round(look.card, 20).apply { if (on) setStroke(look.dp(2), look.color("accent")) }
            addView(icon, LinearLayout.LayoutParams(look.dp(20), look.dp(20)).apply { marginEnd = look.dp(14) })
            addView(words, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { bottomMargin = look.dp(8) }
        }
        fun dismiss() {
            close(tab)
            (card.parent as? ViewGroup)?.let { list ->
                card.animate().alpha(0f).setDuration(140).withEndAction { list.removeView(card) }.start()
            }
            heading.text = if (tabs.size == 1) "1 tab" else "${tabs.size} tabs"
            if (tabs.size == 1 && tabs[0].url.isEmpty() && tabs[0].view == null) closeOverview()
        }
        card.addView(look.icon("x", "fgMuted") { dismiss() })
        val slop = android.view.ViewConfiguration.get(this).scaledTouchSlop
        var downX = 0f
        var downY = 0f
        var swiping = false
        card.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                android.view.MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    swiping = false
                    view.isPressed = true
                }
                android.view.MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    if (!swiping && kotlin.math.abs(dx) > slop && kotlin.math.abs(dx) > kotlin.math.abs(event.rawY - downY)) {
                        swiping = true
                        view.isPressed = false
                        view.parent.requestDisallowInterceptTouchEvent(true)
                    }
                    if (swiping) {
                        view.translationX = dx
                        view.alpha = 1f - (kotlin.math.abs(dx) / view.width).coerceIn(0f, 0.8f)
                    }
                }
                android.view.MotionEvent.ACTION_UP -> {
                    view.isPressed = false
                    val dx = event.rawX - downX
                    if (swiping && kotlin.math.abs(dx) > view.width * 0.35f) {
                        view.animate().translationX(if (dx > 0) view.width.toFloat() else -view.width.toFloat()).alpha(0f).setDuration(160).withEndAction { dismiss() }.start()
                    } else if (swiping) {
                        view.animate().translationX(0f).alpha(1f).setDuration(180).start()
                    } else if (kotlin.math.abs(event.rawY - downY) < slop) {
                        view.performClick()
                    }
                }
                android.view.MotionEvent.ACTION_CANCEL -> {
                    view.isPressed = false
                    view.animate().translationX(0f).alpha(1f).setDuration(180).start()
                }
            }
            true
        }
        card.setOnClickListener {
            closeOverview()
            select(tab)
        }
        return card
    }
}
