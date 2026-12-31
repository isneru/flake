package dev.neru.vela

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Message
import android.os.SystemClock
import android.view.View
import android.webkit.HttpAuthHandler
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.ScriptHandler
import androidx.webkit.UserAgentMetadata
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import org.json.JSONArray
import org.json.JSONObject

interface Host {
    val store: Store
    val look: Look
    fun changed(tab: Tab)
    fun icon(url: String, image: Bitmap)
    fun popup(parent: Tab, message: Message)
    fun close(tab: Tab)
    fun files(callback: ValueCallback<Array<Uri>>, params: WebChromeClient.FileChooserParams): Boolean
    fun permission(tab: Tab, request: PermissionRequest)
    fun location(origin: String, callback: GeolocationPermissions.Callback)
    fun fullscreen(view: View?, callback: WebChromeClient.CustomViewCallback?)
    fun download(url: String, agent: String, disposition: String, mime: String)
    fun external(uri: Uri): Boolean
    fun context(tab: Tab): Boolean
    fun found(active: Int, count: Int)
    fun auth(handler: HttpAuthHandler, site: String, realm: String)
    fun notice(text: String)
    fun credentials(done: (Pair<String, String>?) -> Unit)
}

private const val COLLECT = """(() => {
  const c = new Set(), i = new Set();
  for (const e of document.querySelectorAll('[class],[id]')) {
    for (const n of e.classList) c.add(n);
    if (e.id) i.add(e.id);
    if (c.size > 4000) break;
  }
  return [...c].join(' ') + '\n' + [...i].join(' ');
})()"""

private const val TYPED = """(() => {
  const changed = e => e.type === 'checkbox' || e.type === 'radio' ? e.checked !== e.defaultChecked : e.value !== e.defaultValue;
  return [...document.querySelectorAll('input:not([type=hidden]),textarea')].some(changed) || !!document.activeElement?.isContentEditable;
})()"""

class Tab(private val host: Host, var url: String, var title: String = "") {
    var view: WebView? = null
        private set
    var icon: Bitmap? = null
    var progress = 100
    var parent: Tab? = null
    var desktop = false
    var capturing = false
    var seen = SystemClock.elapsedRealtime()
    private var state: Bundle? = null
    private var waking = false
    private var scale = 100
    @Volatile private var page = url
    private var scripts: ScriptHandler? = null
    private var scriptVersion = -1
    private var scriptAllowed: Set<String> = emptySet()
    private var sites: List<ScriptHandler> = emptyList()
    private var sitesVersion = -1
    private var loginAt = 0L

    val asleep get() = view == null && url.isNotEmpty()

    fun json(): JSONObject = JSONObject().put("url", view?.url ?: url).put("title", title)

    @SuppressLint("SetJavaScriptEnabled")
    fun create(context: android.content.Context): WebView {
        view?.let { return it }
        val web = Page(context)
        view = web
        web.setBackgroundColor(host.look.color("bg"))
        web.isVerticalScrollBarEnabled = false
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            setSupportMultipleWindows(true)
            javaScriptCanOpenWindowsAutomatically = false
            builtInZoomControls = true
            displayZoomControls = false
            loadWithOverviewMode = true
            useWideViewPort = true
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            mediaPlaybackRequiresUserGesture = true
            allowFileAccess = false
            setGeolocationEnabled(true)
        }
        scale = web.settings.textZoom
        agent(web)
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, true)
        web.webViewClient = Client()
        web.webChromeClient = Chrome()
        web.setDownloadListener { link, agent, disposition, mime, _ -> host.download(link, agent, disposition, mime) }
        web.setFindListener { active, count, done -> if (done) host.found(active, count) }
        web.setOnLongClickListener { host.context(this) }
        inject()
        darken()
        val saved = state
        state = null
        waking = saved != null && web.restoreState(saved) != null
        zoom()
        if (!waking && url.isNotEmpty()) web.loadUrl(url)
        return web
    }

    fun sleep(stay: () -> Boolean, done: () -> Unit) {
        val web = view ?: return
        if (capturing || progress < 100) return
        web.evaluateJavascript(TYPED) { typed ->
            if (typed != "false" || view !== web || stay()) return@evaluateJavascript
            val bundle = Bundle()
            web.saveState(bundle)
            url = web.url ?: url
            destroy()
            state = bundle
            done()
        }
    }

    fun zoom() {
        view?.settings?.textZoom = scale * host.store.zoom(Adblock.host(page)) / 100
    }

    private fun agent(web: WebView) {
        val stock = WebSettings.getDefaultUserAgent(web.context)
        val full = Regex("Chrome/([\\d.]+)").find(stock)?.groupValues?.get(1) ?: "140.0.0.0"
        val major = full.substringBefore('.')
        web.settings.userAgentString = if (desktop) {
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/$major.0.0.0 Safari/537.36"
        } else {
            "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/$major.0.0.0 Mobile Safari/537.36"
        }
        if (WebViewFeature.isFeatureSupported(WebViewFeature.USER_AGENT_METADATA)) {
            fun brand(name: String, version: String, fullVersion: String) =
                UserAgentMetadata.BrandVersion.Builder().setBrand(name).setMajorVersion(version).setFullVersion(fullVersion).build()
            WebSettingsCompat.setUserAgentMetadata(
                web.settings,
                UserAgentMetadata.Builder(WebSettingsCompat.getUserAgentMetadata(web.settings))
                    .setBrandVersionList(listOf(brand("Chromium", major, full), brand("Google Chrome", major, full), brand("Not)A;Brand", "8", "8.0.0.0")))
                    .setFullVersion(full)
                    .setMobile(!desktop)
                    .setPlatform(if (desktop) "Linux" else "Android")
                    .build(),
            )
        }
    }

    fun toggleDesktop() {
        desktop = !desktop
        view?.let {
            agent(it)
            it.reload()
        }
    }

    fun inject() {
        val web = view ?: return
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return
        if (Sites.version != sitesVersion) {
            sites.forEach(ScriptHandler::remove)
            sitesVersion = Sites.version
            sites = Sites.scripts.map { WebViewCompat.addDocumentStartJavaScript(web, it.source, it.origins) }
        }
        val allowed = host.store.allowed
        if (Adblock.version == scriptVersion && allowed == scriptAllowed) return
        scripts?.remove()
        scripts = null
        scriptVersion = Adblock.version
        scriptAllowed = allowed
        if (Adblock.scriptlets.isEmpty()) return
        val skip = JSONArray(allowed.toList()).toString()
        scripts = WebViewCompat.addDocumentStartJavaScript(web, "if (!$skip.includes(location.hostname)) {\n${Adblock.scriptlets}\n}", setOf("*"))
    }

    fun darken() {
        val web = view ?: return
        val light = Adblock.host(page) in host.store.light
        if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) {
            WebSettingsCompat.setAlgorithmicDarkeningAllowed(web.settings, host.look.dark && !light)
        }
        web.setBackgroundColor(if (light) Color.WHITE else host.look.color("bg"))
    }

    fun load(target: String) {
        url = target
        page = target
        state = null
        val web = view
        if (web == null) return
        darken()
        web.loadUrl(target)
    }

    fun destroy() {
        scripts?.remove()
        sites.forEach(ScriptHandler::remove)
        sites = emptyList()
        sitesVersion = -1
        view?.apply {
            stopLoading()
            (parent as? android.view.ViewGroup)?.removeView(this)
            destroy()
        }
        view = null
    }

    private fun hide(web: WebView, address: String) {
        if (!Adblock.ready || Adblock.host(address) in host.store.allowed) return
        val (generic, selectors) = Adblock.specific(address)
        style(web, selectors)
        if (!generic) return
        web.evaluateJavascript(COLLECT) { result ->
            val text = runCatching { JSONArray("[$result]").getString(0) }.getOrNull() ?: return@evaluateJavascript
            Thread {
                val found = Adblock.generic(address, text.substringBefore('\n'), text.substringAfter('\n'))
                web.post { if (view === web && web.url == address) style(web, found) }
            }.start()
        }
    }

    private fun style(web: WebView, selectors: List<String>) {
        if (selectors.isEmpty()) return
        val css = selectors.chunked(200).joinToString("\n") { it.joinToString(",") + "{display:none!important}" }
        web.evaluateJavascript(
            "(() => { try { const s = new CSSStyleSheet(); s.replaceSync(${JSONObject.quote(css)}); document.adoptedStyleSheets = [...document.adoptedStyleSheets, s]; } catch (e) {} })()",
            null,
        )
    }

    private fun autologin(web: WebView, address: String) {
        val form = Login.forms[Adblock.host(address)] ?: return
        if (!address.startsWith("https://") || System.currentTimeMillis() - loginAt < 60_000) return
        web.evaluateJavascript("!!document.querySelector(${JSONObject.quote(form[1])})") { found ->
            if (found != "true" || view !== web) return@evaluateJavascript
            loginAt = System.currentTimeMillis()
            host.credentials { login -> if (view === web) fill(web, form, login) }
        }
    }

    private fun fill(web: WebView, form: List<String>, login: Pair<String, String>?) {
        val (user, password) = login ?: return host.notice("ISEP autologin: no login from the PC. It needs system-manager isep login, and the phone must reach it")
        web.evaluateJavascript(
            "((sel, u, p) => { const [user, pass, submit] = sel.map(s => document.querySelector(s)); if (!user || !pass || !submit) return; user.value = u; pass.value = p; submit.click(); })(${JSONArray(form)}, ${JSONObject.quote(user)}, ${JSONObject.quote(password)})",
            null,
        )
    }

    private inner class Client : WebViewClient() {
        override fun shouldInterceptRequest(web: WebView, request: WebResourceRequest): WebResourceResponse? {
            if (Adblock.host(page) in host.store.allowed) return null
            return Adblock.intercept(request, page)
        }

        override fun shouldOverrideUrlLoading(web: WebView, request: WebResourceRequest): Boolean {
            val scheme = request.url.scheme.orEmpty()
            if (scheme == "http" || scheme == "https" || scheme == "about" || scheme == "data" || scheme == "blob" || scheme == "javascript") return false
            return host.external(request.url)
        }

        override fun onPageStarted(web: WebView, address: String, favicon: Bitmap?) {
            url = address
            page = address
            icon = favicon
            capturing = false
            darken()
            zoom()
            host.changed(this@Tab)
        }

        override fun doUpdateVisitedHistory(web: WebView, address: String, reload: Boolean) {
            url = address
            page = address
            if (!reload && !waking) host.store.visit(address, "")
            host.changed(this@Tab)
        }

        override fun onPageCommitVisible(web: WebView, address: String) = hide(web, address)

        override fun onPageFinished(web: WebView, address: String) {
            title = web.title.orEmpty()
            waking = false
            host.store.title(address, title)
            hide(web, address)
            autologin(web, address)
            host.changed(this@Tab)
        }

        override fun onReceivedHttpAuthRequest(web: WebView, handler: HttpAuthHandler, site: String, realm: String) = host.auth(handler, site, realm)

        override fun onRenderProcessGone(web: WebView, detail: RenderProcessGoneDetail): Boolean {
            val context = web.context
            destroy()
            create(context)
            host.changed(this@Tab)
            return true
        }
    }

    private inner class Chrome : WebChromeClient() {
        override fun onProgressChanged(web: WebView, value: Int) {
            progress = value
            host.changed(this@Tab)
        }

        override fun onReceivedTitle(web: WebView, value: String?) {
            title = value.orEmpty()
            web.url?.let { host.store.title(it, title) }
            host.changed(this@Tab)
        }

        override fun onReceivedIcon(web: WebView, value: Bitmap?) {
            icon = value
            if (value != null) host.icon(web.url ?: url, value)
            host.changed(this@Tab)
        }

        override fun onCreateWindow(web: WebView, dialog: Boolean, gesture: Boolean, message: Message): Boolean {
            if (!gesture && !dialog) return false
            host.popup(this@Tab, message)
            return true
        }

        override fun onCloseWindow(web: WebView) = host.close(this@Tab)

        override fun onShowFileChooser(web: WebView, callback: ValueCallback<Array<Uri>>, params: FileChooserParams) = host.files(callback, params)

        override fun onPermissionRequest(request: PermissionRequest) = host.permission(this@Tab, request)

        override fun onGeolocationPermissionsShowPrompt(origin: String, callback: GeolocationPermissions.Callback) = host.location(origin, callback)

        override fun onShowCustomView(view: View, callback: CustomViewCallback) = host.fullscreen(view, callback)

        override fun onHideCustomView() = host.fullscreen(null, null)
    }
}
