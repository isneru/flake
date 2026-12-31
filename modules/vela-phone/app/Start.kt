package dev.neru.vela

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Bitmap
import android.net.Uri
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.MimeTypeMap
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

private const val SITE = "start.invalid"
private const val HOME = "https://$SITE/"
private val WRITTEN = setOf("html", "js", "css")

interface Starter {
    val store: Store
    val look: Look
    val shots: Shots
    fun edit()
    fun go(url: String)
    fun external(uri: Uri): Boolean
    fun reopen(at: Int)
    fun remove(label: String, message: String?, act: () -> Unit)
    fun note(): String?
    fun lost()
}

@SuppressLint("SetJavaScriptEnabled", "ClickableViewAccessibility")
class Start(private val activity: Activity, private val host: Starter) {
    private val store get() = host.store
    private var made: Any? = null
    private var touchX = 0f
    private var touchY = 0f
    @Volatile private var files: Map<String, ByteArray> = emptyMap()
    @Volatile private var html = ""

    val view = WebView(activity).apply {
        isVerticalScrollBarEnabled = false
        overScrollMode = View.OVER_SCROLL_NEVER
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.allowFileAccess = false
        settings.allowContentAccess = false
        webViewClient = Client()
        setOnTouchListener { _, event ->
            if (event.actionMasked == MotionEvent.ACTION_DOWN) {
                touchX = event.x
                touchY = event.y
            }
            false
        }
        setOnLongClickListener {
            if (hitTestResult.type == WebView.HitTestResult.EDIT_TEXT_TYPE) return@setOnLongClickListener false
            held()
            true
        }
    }

    fun show(): View {
        val want = Triple(host.look, host.note(), store.start)
        if (want == made) {
            view.evaluateJavascript("document.dispatchEvent(new Event('visibilitychange'))", null)
        } else {
            made = want
            files = store.start.ifEmpty { shipped("start") }
            html = page()
            view.setBackgroundColor(host.look.color("bg"))
            view.loadUrl(HOME)
        }
        (view.parent as? ViewGroup)?.removeView(view)
        return view
    }

    private fun shipped(dir: String): Map<String, ByteArray> = activity.assets.list(dir).orEmpty().flatMap { name ->
        val path = "$dir/$name"
        if (name.contains('.')) listOf(path.removePrefix("start/") to asset(path)) else shipped(path).toList()
    }.toMap()

    private fun asset(path: String) = activity.assets.open(path).use { it.readBytes() }

    private fun written() = files.filterKeys { it.substringAfterLast('.') in WRITTEN }.values.joinToString("\n") { it.decodeToString() }

    private fun page(): String {
        val look = host.look
        fun hex(key: String) = "#%06x".format(look.color(key) and 0xffffff)
        val named = mapOf("edge" to "border", "warning" to "soon", "time" to "fgDim")
        val colors = listOf("bg", "bgDim", "bgAlt", "edge", "fg", "fgDim", "fgMuted", "accent", "error", "warning", "success", "number", "named", "kind", "time")
        val theme = colors.joinToString("") { "--$it:${hex(named[it] ?: it)};" } +
            "--sans:sans-serif;--mono:monospace;--size:16px;--small:14px;--tiny:12px;--color-scheme:${if (look.dark) "dark" else "light"};"
        val modules = JSONObject()
        files.forEach { (path, body) ->
            if (path.startsWith("modules/") && path.endsWith(".html")) modules.put(path.removePrefix("modules/").removeSuffix(".html"), body.decodeToString())
        }
        val body = (files["phone.html"] ?: files["index.html"])?.decodeToString().orEmpty()
        val note = host.note()?.let { "<p class=\"note\">${android.text.TextUtils.htmlEncode(it)}</p>" }.orEmpty()
        return "<!doctype html><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">" +
            "<style>:root{$theme}${asset("start.css").decodeToString()}.note{margin:0 20px 24px;color:var(--fgMuted);font-size:var(--small)}</style>" +
            "<script>window.phone=true;window.modules=${modules.toString().replace("<", "\\u003c")};${asset("start.js").decodeToString()}</script>$body$note"
    }

    private fun held() {
        val scale = activity.resources.displayMetrics.density
        view.evaluateJavascript("document.elementFromPoint(${touchX / scale},${touchY / scale})?.closest('[data-remove]')?.dataset.remove ?? ''") { result ->
            val (kind, what) = JSONArray("[$result]").getString(0).split(":", limit = 2).takeIf { it.size == 2 } ?: return@evaluateJavascript
            view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
            val pc = "It is removed on your PC too."
            when (kind) {
                "quickmark" -> host.remove(what, pc) { store.dropQuickmark(what) }
                "bookmark" -> host.remove(store.bookmarks.firstOrNull { it.first == what }?.second?.ifEmpty { null } ?: what, pc) { if (store.bookmarked(what)) store.toggleBookmark(what, "") }
                "closed" -> {
                    val row = what.toIntOrNull()?.let { store.closed().getOrNull(it) } ?: return@evaluateJavascript
                    host.remove(row.first.ifEmpty { row.second }, null) { store.dropClosed(what.toInt()) }
                }
            }
        }
    }

    private fun follow(uri: Uri) {
        view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
        if (uri.host != SITE) {
            if (uri.scheme == "http" || uri.scheme == "https") host.go(uri.toString()) else host.external(uri)
            return
        }
        val steps = uri.pathSegments
        if (steps.firstOrNull() != "do") return
        when (steps.getOrNull(1)) {
            "search" -> host.edit()
            "deadlines" -> activity.packageManager.getLaunchIntentForPackage(LAUNCHER)?.let { runCatching { activity.startActivity(it) } }
            "reopen" -> steps.getOrNull(2)?.toIntOrNull()?.let(host::reopen)
        }
    }

    private fun data(name: String, count: Int): JSONArray = JSONArray(when (name) {
        "deadlines" -> store.due.map { JSONObject().put("course", it.course).put("title", it.title).put("due", it.at) }
        "sites" -> store.topSites(count).map { JSONObject().put("host", it.host).put("url", it.url).put("shot", host.shots.pageFile(it.url) != null) }
        "quickmarks" -> store.quickmarks.filter { it.second.startsWith("http") }.map { JSONObject().put("name", it.first).put("url", it.second) }
        "bookmarks" -> store.bookmarks.map { JSONObject().put("title", it.second).put("url", it.first) }
        "closed" -> store.closed().mapIndexed { at, row -> JSONObject().put("title", row.first).put("url", row.second).put("at", at) }
        else -> throw IllegalArgumentException("There is no data called $name")
    })

    private fun read(path: String): String =
        (store.files[path] ?: files[path])?.decodeToString() ?: throw IllegalArgumentException("$path has not been synced from the PC")

    private fun fetch(address: String, options: JSONObject): String {
        var url = URL(address)
        val site = url.host
        if (url.protocol != "http" && url.protocol != "https") throw IllegalArgumentException("$address is not a web address")
        if (!Regex("//${Regex.escape(site)}(?![\\w.-])", RegexOption.IGNORE_CASE).containsMatchIn(written())) {
            throw IllegalArgumentException("Write ${url.protocol}://$site out in a module file to let it be reached")
        }
        repeat(5) {
            val link = url.openConnection() as HttpURLConnection
            try {
                link.connectTimeout = 15_000
                link.readTimeout = 15_000
                link.instanceFollowRedirects = false
                link.requestMethod = options.optString("method", "GET").uppercase()
                link.setRequestProperty("User-Agent", "Mozilla/5.0")
                options.optJSONObject("headers")?.let { headers -> headers.keys().forEach { link.setRequestProperty(it, headers.getString(it)) } }
                options.optString("body").takeIf(String::isNotEmpty)?.let { body ->
                    link.doOutput = true
                    link.outputStream.use { it.write(body.toByteArray()) }
                }
                val status = link.responseCode
                if (status in 200..299) return link.inputStream.use { it.readBytes().decodeToString() }
                val next = link.getHeaderField("Location")?.takeIf { status in 300..399 }?.let { URL(url, it) }
                if (next == null || next.host != site || next.protocol != url.protocol) throw IllegalArgumentException("$site answered $status")
                url = next
            } finally {
                link.disconnect()
            }
        }
        throw IllegalArgumentException("$site redirects too often")
    }

    private fun send(mime: String, body: ByteArray) = WebResourceResponse(mime, "utf-8", body.inputStream())

    private fun send(file: File?) = file?.let { runCatching { send("image/*", it.readBytes()) }.getOrNull() } ?: missing()

    private fun missing() = WebResourceResponse("text/plain", "utf-8", 404, "Not Found", emptyMap(), ByteArray(0).inputStream())

    private fun answer(value: () -> Any): WebResourceResponse {
        val out = runCatching { JSONObject().put("value", value()) }.getOrElse { JSONObject().put("error", it.message ?: it.toString()) }
        return send("application/json", out.toString().toByteArray())
    }

    private fun serve(uri: Uri): WebResourceResponse {
        fun query(key: String) = uri.getQueryParameter(key).orEmpty()
        return when (val path = uri.path.orEmpty().trimStart('/')) {
            "" -> send("text/html", html.toByteArray())
            "~data" -> answer { data(query("name"), query("count").toIntOrNull() ?: 8) }
            "~file" -> answer { read(query("path")) }
            "~fetch" -> answer { fetch(query("url"), JSONObject(query("options"))) }
            "~icon" -> send(host.shots.iconFile(query("url")))
            "~shot" -> send(host.shots.pageFile(query("url")))
            else -> files[path]?.let { send(MimeTypeMap.getSingleton().getMimeTypeFromExtension(path.substringAfterLast('.')) ?: "text/plain", it) } ?: missing()
        }
    }

    private inner class Client : WebViewClient() {
        override fun shouldInterceptRequest(web: WebView, request: WebResourceRequest): WebResourceResponse? =
            if (request.url.host == SITE) serve(request.url) else null

        override fun shouldOverrideUrlLoading(web: WebView, request: WebResourceRequest): Boolean {
            if (!request.isForMainFrame) return false
            web.post { follow(request.url) }
            return true
        }

        override fun onPageStarted(web: WebView, address: String, favicon: Bitmap?) {
            if (address != HOME) web.stopLoading()
        }

        override fun onRenderProcessGone(web: WebView, detail: RenderProcessGoneDetail): Boolean {
            host.lost()
            return true
        }
    }
}
