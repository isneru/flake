package dev.neru.bare

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RuntimeShader
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.View
import org.json.JSONObject
import java.io.IOException
import java.io.InputStream
import java.net.DatagramPacket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.Socket
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import java.util.concurrent.Callable
import java.util.concurrent.ExecutorCompletionService
import java.util.concurrent.Executors
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

private const val GROUP = "224.0.0.167"
private const val PORT = 53317
private const val API = "/api/localsend/v2"
private const val SPIN = 2400L
private const val IDLE = 50L
private const val LINGER = 4000L

private const val VORTEX = """
uniform float time;
uniform float cell;
uniform float horizon;
uniform float arms;
uniform float2 dims;
layout(color) uniform half4 ink;

float bayer2(float2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(float2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

half4 main(float2 p) {
    float2 c = floor(p / cell);
    float2 h = dims * 0.5;
    float2 q = ((c + 0.5) * cell - h) / max(h, float2(1.0));
    float r = length(q);
    float a = atan(q.y, q.x);
    float edge = max(r - horizon, 0.0);
    float spiral = 0.5 + 0.5 * sin(a * arms + log(max(r, 0.001)) * 7.0 + time * 6.2831853);
    float fall = exp(-edge * 3.2);
    float ring = exp(-pow(edge * 22.0, 2.0));
    float v = r < horizon ? 0.0 : clamp(spiral * fall * 0.85 + ring * 0.9, 0.0, 1.0);
    half on = half(step(bayer8(c) + 1.0 / 128.0, v));
    return half4(ink.rgb * ink.a, ink.a) * on;
}
"""

class Vortex(context: Context) : View(context) {
    private val shader = runCatching { RuntimeShader(VORTEX) }.getOrNull()
    private val paint = Paint().apply { shader = this@Vortex.shader }
    private val tick = Runnable { invalidate() }
    var cell = 3f
    var horizon = 0.64f
    var arms = 3f
    var ink = 0
        set(value) {
            field = value
            invalidate()
        }
    var surge = 0f
        set(value) {
            field = value
            invalidate()
        }
    var fast = false
        set(value) {
            field = value
            invalidate()
        }

    override fun onDraw(canvas: Canvas) {
        val shader = shader ?: return
        shader.setFloatUniform("time", (SystemClock.uptimeMillis() % SPIN) / SPIN.toFloat() + surge)
        shader.setFloatUniform("cell", cell)
        shader.setFloatUniform("horizon", horizon)
        shader.setFloatUniform("arms", arms)
        shader.setFloatUniform("dims", width.toFloat(), height.toFloat())
        shader.setColorUniform("ink", ink)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
        removeCallbacks(tick)
        if (windowVisibility != VISIBLE || !isShown) return
        if (fast) postOnAnimation(tick) else postDelayed(tick, IDLE)
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) =
        setMeasuredDimension(resolveSize(suggestedMinimumWidth, widthSpec), resolveSize(suggestedMinimumHeight, heightSpec))

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        if (visibility == VISIBLE) invalidate()
    }
}

class Item(val name: String, val size: Long, val type: String, val preview: String?, val open: () -> InputStream)

private fun ByteArray.hex() = joinToString("") { "%02X".format(it) }

private class Pinned(val fingerprint: String) : X509TrustManager {
    override fun checkClientTrusted(chain: Array<out X509Certificate>?, type: String?) {
        throw CertificateException()
    }

    override fun checkServerTrusted(chain: Array<out X509Certificate>?, type: String?) {
        val leaf = chain?.firstOrNull() ?: throw CertificateException()
        if (MessageDigest.getInstance("SHA-256").digest(leaf.encoded).hex() != fingerprint) throw CertificateException()
    }

    override fun getAcceptedIssuers() = arrayOf<X509Certificate>()
}

class Beam(private val context: Context, pin: JSONObject) {
    val alias: String = pin.optString("alias").ifEmpty { "pc" }
    private val fingerprint = pin.optString("fingerprint").uppercase()
    private val prefs = context.getSharedPreferences("portal", Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())
    private val self = prefs.getString("self", null)
        ?: ByteArray(32).also(SecureRandom()::nextBytes).hex().also { prefs.edit().putString("self", it).apply() }
    private val tls by lazy { SSLContext.getInstance("TLS").apply { init(null, arrayOf(Pinned(fingerprint)), null) }.socketFactory }
    var changed: () -> Unit = {}
    var phase = "idle"
        private set
    var visible = false
        private set
    private var what = ""
    private var error = ""
    private var total = 0L

    @Volatile
    private var sent = 0L

    @Volatile
    private var cancelled = false
    private var stamp = 0
    private var looking = false
    private var checked = 0L
    private var ear: MulticastSocket? = null
    private var queued: Pair<List<Item>, String>? = null

    val live get() = phase == "waiting" || phase == "sending"

    fun fraction() = if (total > 0) (sent.toFloat() / total).coerceIn(0f, 1f) else 0f

    fun line() = when (phase) {
        "looking" -> "looking for $alias"
        "missing" -> "$alias not visible"
        "waiting" -> "waiting for $alias"
        "sending" -> "sending ${(fraction() * 100).toInt()}%"
        "done" -> "sent $what"
        "declined" -> "$alias declined"
        "busy" -> "$alias is busy"
        "cancelled" -> "cancelled"
        "failed" -> "failed: $error"
        else -> alias
    }

    private fun set(next: String, linger: Boolean = false) {
        phase = next
        val mine = ++stamp
        if (linger) {
            main.postDelayed({
                if (stamp == mine) {
                    phase = "idle"
                    changed()
                }
            }, LINGER)
        }
        changed()
    }

    private fun remember(ip: String, port: Int) {
        prefs.edit().putString("ip", ip).putInt("port", port).apply()
    }

    fun look(force: Boolean = false) {
        if (looking || live) return
        val now = SystemClock.elapsedRealtime()
        if (!force && now - checked < 60_000) return
        checked = now
        looking = true
        if (force) set("looking")
        val ip = prefs.getString("ip", null)
        val port = prefs.getInt("port", PORT)
        Thread {
            val hit = (ip?.takeIf { reach(it, port) }?.let { it to port }) ?: scan()
            main.post {
                looking = false
                hit?.let { remember(it.first, it.second) }
                visible = hit != null
                val next = queued
                queued = null
                when {
                    next != null && visible -> send(next.first, next.second)
                    phase == "looking" -> set(if (visible) "idle" else "missing", !visible)
                    else -> changed()
                }
            }
        }.start()
    }

    fun listen() {
        if (ear != null) return
        val socket = runCatching { MulticastSocket(PORT) }.getOrNull() ?: return
        ear = socket
        Thread {
            val lock = context.getSystemService(WifiManager::class.java)?.createMulticastLock("portal")?.apply {
                setReferenceCounted(false)
                acquire()
            }
            runCatching {
                socket.joinGroup(InetAddress.getByName(GROUP))
                val buf = ByteArray(65536)
                while (!socket.isClosed) {
                    val packet = DatagramPacket(buf, buf.size)
                    socket.receive(packet)
                    val msg = runCatching { JSONObject(String(packet.data, 0, packet.length)) }.getOrNull() ?: continue
                    if (!msg.optString("fingerprint").equals(fingerprint, true)) continue
                    val ip = packet.address.hostAddress ?: continue
                    val port = msg.optInt("port", PORT)
                    if (!reach(ip, port)) continue
                    main.post {
                        remember(ip, port)
                        if (!visible) {
                            visible = true
                            changed()
                        }
                    }
                }
            }
            socket.close()
            lock?.release()
        }.start()
    }

    fun quiet() {
        ear?.close()
        ear = null
    }

    fun cancel() {
        if (phase == "sending") cancelled = true
    }

    fun send(items: List<Item>, what: String): Boolean {
        if (live || items.isEmpty()) return false
        val ip = prefs.getString("ip", null)
        if (!visible || ip == null || looking) {
            queued = items to what
            if (looking) set("looking") else look(true)
            return true
        }
        val port = prefs.getInt("port", PORT)
        this.what = what
        error = ""
        total = items.sumOf { it.size }
        sent = 0
        cancelled = false
        set("waiting")
        Thread {
            val (end, why) = try {
                transfer(ip, port, items)
            } catch (e: Exception) {
                if (cancelled) "cancelled" to "" else "failed" to (e.message ?: e.javaClass.simpleName)
            }
            main.post {
                error = why
                set(end, true)
                if (end == "failed") {
                    checked = 0
                    look()
                }
            }
        }.start()
        return true
    }

    private fun info() = JSONObject()
        .put("alias", Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL)
        .put("version", "2.1")
        .put("deviceModel", Build.MODEL)
        .put("deviceType", "mobile")
        .put("fingerprint", self)
        .put("port", PORT)
        .put("protocol", "https")
        .put("download", false)

    private fun connect(ip: String, port: Int, path: String, timeout: Int) =
        (URL("https", ip, port, path).openConnection() as HttpsURLConnection).apply {
            sslSocketFactory = tls
            hostnameVerifier = HostnameVerifier { _, _ -> true }
            connectTimeout = 2000
            readTimeout = timeout
            useCaches = false
        }

    private fun post(ip: String, port: Int, path: String, timeout: Int, body: ByteArray) =
        connect(ip, port, path, timeout).apply {
            requestMethod = "POST"
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
            setFixedLengthStreamingMode(body.size)
            outputStream.use { it.write(body) }
        }

    private fun reach(ip: String, port: Int) = runCatching {
        val c = connect(ip, port, "$API/info", 2000)
        try {
            c.responseCode == 200
        } finally {
            c.disconnect()
        }
    }.getOrDefault(false)

    private fun knock(ip: String) = runCatching {
        Socket().use { it.connect(InetSocketAddress(ip, PORT), 400) }
        true
    }.getOrDefault(false)

    private fun scan(): Pair<String, Int>? {
        val bases = runCatching {
            NetworkInterface.getNetworkInterfaces().asSequence()
                .filter { it.isUp && !it.isLoopback }
                .flatMap { it.interfaceAddresses.asSequence() }
                .filter { it.address is Inet4Address && it.networkPrefixLength in 16..24 }
                .mapNotNull { it.address.hostAddress?.substringBeforeLast('.') }
                .distinct()
                .toList()
        }.getOrDefault(emptyList())
        if (bases.isEmpty()) return null
        val hosts = bases.flatMap { base -> (1..254).map { "$base.$it" } }
        val pool = Executors.newFixedThreadPool(64)
        try {
            val done = ExecutorCompletionService<String?>(pool)
            for (ip in hosts) done.submit(Callable { ip.takeIf { knock(it) && reach(it, PORT) } })
            repeat(hosts.size) { done.take().get()?.let { return it to PORT } }
            return null
        } finally {
            pool.shutdownNow()
        }
    }

    private fun transfer(ip: String, port: Int, items: List<Item>): Pair<String, String> {
        val ids = items.indices.map { "f$it" }
        val files = JSONObject()
        for ((i, item) in items.withIndex()) {
            files.put(
                ids[i],
                JSONObject().put("id", ids[i]).put("fileName", item.name).put("size", item.size).put("fileType", item.type)
                    .apply { item.preview?.let { put("preview", it) } },
            )
        }
        val body = JSONObject().put("info", info()).put("files", files).toString().toByteArray()
        val c = post(ip, port, "$API/prepare-upload", 120_000, body)
        val answer = try {
            when (val code = c.responseCode) {
                200 -> JSONObject(c.inputStream.bufferedReader().use { it.readText() })
                204 -> return "done" to ""
                403 -> return "declined" to ""
                409 -> return "busy" to ""
                else -> return "failed" to "HTTP $code"
            }
        } finally {
            c.disconnect()
        }
        val session = answer.getString("sessionId")
        val tokens = answer.getJSONObject("files")
        main.post { set("sending") }
        for ((i, item) in items.withIndex()) {
            val token = tokens.optString(ids[i])
            if (token.isEmpty()) continue
            try {
                upload(ip, port, "$API/upload?sessionId=$session&fileId=${ids[i]}&token=$token", item)
            } catch (e: Exception) {
                if (cancelled) runCatching { post(ip, port, "$API/cancel?sessionId=$session", 5000, ByteArray(0)).responseCode }
                throw e
            }
        }
        return "done" to ""
    }

    private fun upload(ip: String, port: Int, path: String, item: Item) {
        val c = connect(ip, port, path, 60_000)
        try {
            c.requestMethod = "POST"
            c.doOutput = true
            c.setRequestProperty("Content-Type", "application/octet-stream")
            c.setFixedLengthStreamingMode(item.size)
            c.outputStream.use { out ->
                item.open().use { input ->
                    val buf = ByteArray(65536)
                    var last = 0L
                    while (true) {
                        if (cancelled) throw IOException("cancelled")
                        val n = input.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        sent += n
                        val now = SystemClock.uptimeMillis()
                        if (now - last > 100) {
                            last = now
                            main.post { changed() }
                        }
                    }
                }
            }
            if (c.responseCode != 200) throw IOException("${item.name} refused (HTTP ${c.responseCode})")
        } finally {
            c.disconnect()
        }
    }
}
