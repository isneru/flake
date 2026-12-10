package dev.neru.vela

import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import java.io.ByteArrayInputStream
import java.io.File

object Adblock {
    init {
        System.loadLibrary("vela_adblock")
    }

    @JvmStatic private external fun load(path: String): Long

    @JvmStatic private external fun free(handle: Long)

    @JvmStatic private external fun blocks(handle: Long, url: String, source: String, kind: String): Boolean

    @JvmStatic private external fun hide(handle: Long, url: String): String

    @JvmStatic private external fun hidden(handle: Long, url: String, classes: String, ids: String): String

    @Volatile private var engine = 0L

    @Volatile var scriptlets = ""
        private set

    @Volatile var version = 0
        private set

    private val main = Handler(Looper.getMainLooper())
    private val images = Regex("\\.(png|jpe?g|gif|webp|avif|svg|ico)$")
    private val fonts = Regex("\\.(woff2?|ttf|otf)$")
    private val media = Regex("\\.(mp4|webm|m3u8|mpd|mp3|m4a)$")

    fun files(dir: File) = mapOf("adblock" to File(dir, "adblock.dat"), "main" to File(dir, "scriptlets-main.js"), "isolated" to File(dir, "scriptlets-isolated.js"))

    fun reload(dir: File) {
        val paths = files(dir)
        val fresh = paths.getValue("adblock").takeIf { it.exists() }?.let { load(it.path) } ?: 0L
        val code = listOf("main", "isolated").mapNotNull { paths.getValue(it).takeIf(File::exists)?.readText() }
        val old = engine
        engine = fresh
        scriptlets = code.joinToString("\n;\n")
        version++
        if (old != 0L) main.postDelayed({ free(old) }, 30_000)
    }

    val ready get() = engine != 0L

    private fun kind(request: WebResourceRequest, path: String): String {
        val accept = request.requestHeaders["Accept"].orEmpty()
        return when {
            accept.startsWith("text/html") -> "sub_frame"
            accept.startsWith("text/css") || path.endsWith(".css") -> "stylesheet"
            accept.startsWith("image/") || images.containsMatchIn(path) -> "image"
            fonts.containsMatchIn(path) -> "font"
            media.containsMatchIn(path) -> "media"
            path.endsWith(".js") || path.endsWith(".mjs") -> "script"
            else -> "other"
        }
    }

    fun intercept(request: WebResourceRequest, page: String): WebResourceResponse? {
        val handle = engine
        if (handle == 0L || request.isForMainFrame) return null
        val url = request.url
        if (url.scheme != "http" && url.scheme != "https") return null
        if (!blocks(handle, url.toString(), page, kind(request, url.path.orEmpty().lowercase()))) return null
        return WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))
    }

    fun specific(url: String): Pair<Boolean, List<String>> {
        val handle = engine
        if (handle == 0L) return false to emptyList()
        val lines = hide(handle, url).split('\n')
        return (lines.firstOrNull() == "1") to lines.drop(1).filter(String::isNotEmpty)
    }

    fun generic(url: String, classes: String, ids: String): List<String> {
        val handle = engine
        if (handle == 0L) return emptyList()
        return hidden(handle, url, classes, ids).split('\n').filter(String::isNotEmpty)
    }

    fun host(url: String?) = url?.let { runCatching { Uri.parse(it).host }.getOrNull() }.orEmpty()
}
