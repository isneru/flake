package dev.neru.bare

import android.content.Context
import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.TimeInterpolator
import android.animation.ValueAnimator
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader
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
import java.util.Locale
import java.util.concurrent.Callable
import java.util.concurrent.ExecutorCompletionService
import java.util.concurrent.Executors
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

const val GROUP = "224.0.0.167"
const val PORT = 53317
const val API = "/api/localsend/v2"
private const val SPIN = 6000L
private const val IDLE = 50L
private const val LINGER = 4000L

private const val RIPPLE = """
uniform float time;
uniform float cell;
uniform float heat;
uniform float burst;
uniform float2 dims;
uniform float4 hole;
uniform float corner;
layout(color) uniform half4 ink;

float bayer2(float2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(float2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float field(float2 c, out float k, out float dim) {
    float tau = 6.2831853;
    float2 pc = (c + 0.5) * cell;
    float unit = cell * 25.0;
    float2 u = (pc - dims * 0.5) / unit;
    float t = time * tau * 0.5;
    float swell = sin(clamp(burst, 0.0, 1.0) * 3.14159265);
    float amp = 1.0 + 0.6 * heat + swell;
    float v = 0.0;
    k = 0.0;
    dim = 0.0;
    float2 lab = (hole.xy - dims * 0.5) / unit;
    float2 ext = hole.zw / unit;
    float e = hole.z > 0.0 ? 1.0 - smoothstep(ext.x, ext.x + 0.4, abs(u.x - lab.x)) : 0.0;
    float room = dims.y * 0.5 / unit - abs(lab.y) - ext.y - cell / unit;
    float fit = clamp((room - 0.07 * amp) / (0.39 * (1.0 + 3.0 * swell) + 0.04), 0.3, 1.0);
    for (int i = 0; i < 3; i++) {
        float f = float(i);
        float thick = (0.08 + 0.05 * sin(u.x * 2.5 + t * 0.8 + f * 1.7)) * (1.0 + 3.0 * swell);
        thick *= mix(1.0, fit, e);
        float wave = (0.09 + 0.05 * f) * amp * sin(u.x * (2.0 + f * 0.6) + t * (1.0 + 0.35 * f) + f * 2.1) + 0.02 * amp * sin(u.x * (4.0 - f * 0.5) - t * 0.7 + f);
        float side = mod(f, 2.0) * 2.0 - 1.0;
        float clear = side < 0.0 ? thick + cell / unit : 0.7 * thick;
        float part = lab.y + side * (ext.y + clear + 0.15 * (0.115 + 0.05 * f) * amp);
        float y = part * e + wave * (1.0 - e) + side * e * 0.07 * amp * (0.5 + 0.5 * sin(u.x * (2.0 + f * 0.5) + t * (0.8 + 0.3 * f) + f * 1.3));
        float d = (u.y - y) / max(thick, 0.01);
        float sheet = exp(-d * d) * 0.4;
        float line = exp(-pow((u.y - y - thick) * unit / (cell * 0.9), 2.0)) * 0.95;
        float here = max(sheet, line);
        if (here > v) {
            v = here;
            k = 0.5 + 0.5 * sin((u.x * 0.6 + f * 0.33) * tau + t * 0.3);
            dim = line > sheet ? 0.0 : 0.6;
        }
    }
    float2 q = abs(pc - dims * 0.5) - dims * 0.5 + corner;
    float edge = corner - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0);
    return v * smoothstep(0.0, 3.0 * cell, edge);
}

bool lit(float2 c) {
    float k;
    float dim;
    return field(c, k, dim) > bayer8(c) + 1.0 / 128.0;
}

half4 main(float2 p) {
    float2 c = floor(p / cell);
    float k;
    float dim;
    float v = field(c, k, dim);
    float2 inner = fract(p / cell);
    float pip = step(inner.x, 0.67) * step(inner.y, 0.67);
    float on = step(bayer8(c) + 1.0 / 128.0, v) * pip;
    if (on > 0.0) {
        float near = 0.0;
        for (int a = -2; a <= 2; a++) {
            for (int b = -2; b <= 2; b++) {
                if ((a != 0 || b != 0) && lit(c + float2(float(a), float(b))))
                    near += abs(float(a)) < 1.5 && abs(float(b)) < 1.5 ? 2.0 : 1.0;
            }
        }
        on *= step(5.0, near);
    }
    half3 tone = mix(ink.rgb * 0.5, min(ink.rgb * 1.3, half3(1.0)), half(k)) * half(mix(1.0, 0.6, dim));
    return half4(tone * ink.a, ink.a) * half(on);
}
"""

private const val WAVE = """
uniform shader content;
uniform shader old;
uniform float progress;
uniform float cell;
uniform float2 dims;
uniform float2 was;
uniform float2 origin;
layout(color) uniform half4 c0;
layout(color) uniform half4 c1;
layout(color) uniform half4 c2;
layout(color) uniform half4 c3;
layout(color) uniform half4 c4;
layout(color) uniform half4 c5;

float bayer2(float2 a) {
    a = floor(a);
    return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float bayer8(float2 a) {
    return bayer2(0.25 * a) * 0.0625 + bayer2(0.5 * a) * 0.25 + bayer2(a);
}

float hash(float2 p) {
    return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453);
}

half4 tone(float h) {
    float x = clamp(h, 0.0, 1.0) * 5.0;
    half4 c = mix(c0, c1, clamp(x, 0.0, 1.0));
    c = mix(c, c2, clamp(x - 1.0, 0.0, 1.0));
    c = mix(c, c3, clamp(x - 2.0, 0.0, 1.0));
    c = mix(c, c4, clamp(x - 3.0, 0.0, 1.0));
    return mix(c, c5, clamp(x - 4.0, 0.0, 1.0));
}

half4 fresh(float2 p) {
    if (p.x < 0.0 || p.y < 0.0 || p.x > dims.x || p.y > dims.y) return half4(0.0);
    return content.eval(p);
}

half4 stale(float2 p) {
    if (p.x < 0.0 || p.y < 0.0 || p.x > was.x || p.y > was.y) return half4(0.0);
    return old.eval(p);
}

half4 pick(bool now, float2 p) {
    return now ? fresh(p) : stale(p);
}

half4 main(float2 p) {
    float2 c = floor(p / cell);
    float2 pc = (c + 0.5) * cell;
    float2 o = origin * dims;
    float far = max(max(length(o), length(o - float2(dims.x, 0.0))), max(length(o - float2(0.0, dims.y)), length(o - dims)));
    far = max(far, 1.0);
    float near = length(max(max(-o, o - dims), float2(0.0))) / far;
    float s = length(pc - o) / far;
    float band = 0.42;
    float x = (mix(near + band * 0.15, 1.0 + band * 1.2, progress) - s) / band;

    float v = smoothstep(-0.06, 0.04, x) * (1.0 - smoothstep(0.04, 0.8, x));
    float2 inner = fract(p / cell);
    float pip = step(inner.x, 0.67) * step(inner.y, 0.67);
    float on = step(bayer8(c) + 1.0 / 128.0, v * 0.8) * pip;
    float tick = floor(progress * 30.0);
    float2 sparse = mod(c, 3.0);
    float lead = smoothstep(-0.55, 0.0, x) * step(x, 0.0) * 0.55;
    on = max(on, step(sparse.x + sparse.y, 0.5) * step(hash(c + tick), lead) * pip);

    float unit = cell / 4.0;
    float live = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.85, 1.0, progress));
    float g = exp(-pow((x - 0.1) / 0.6, 2.0)) * live;
    float row = floor(p.y / (cell * 3.0));
    float jit = (hash(float2(row, tick)) - 0.5) * 8.0 * g * step(0.6, hash(float2(row + 7.0, tick)));
    float2 dir = normalize(p - o + float2(0.0, 0.001));
    float2 q = p + float2(jit * unit, 0.0);
    float push = 7.0 * g * unit;
    float k = 4.0 * g * unit;
    bool now = x > 0.55;
    half4 body = half4(0.0);
    for (int i = 0; i < 4; i++) {
        float w = 1.0 - float(i) * 0.18;
        float2 b = q - dir * push * float(i);
        half4 r = pick(now, b - dir * k);
        half4 m = pick(now, b);
        half4 u = pick(now, b + dir * k);
        body = max(body, half4(r.r, m.g, u.b, max(max(r.a, m.a), u.a)) * half(w));
    }
    body *= half(1.0 - 0.7 * v);

    float2 toward = normalize(dims * 0.5 - o);
    float2 d = normalize(pc - o);
    float a = atan(toward.x * d.y - toward.y * d.x, dot(toward, d)) / 3.14159265 + 0.5;
    half4 ink = tone(fract(clamp((a - 0.2) / 0.6, 0.0, 1.0) * 0.8 + 0.3 * x));
    ink = half4(ink.rgb * half(mix(1.0, 0.45, smoothstep(0.1, 0.8, x))), 1.0);
    return mix(body, ink, half(on));
}
"""

private fun shade(color: Int, factor: Float): Int {
    val hsv = FloatArray(3)
    Color.colorToHSV(color, hsv)
    val v = hsv[2] * factor
    if (v > 1f) hsv[1] = (hsv[1] - (v - 1f)).coerceAtLeast(0f)
    hsv[2] = v.coerceAtMost(1f)
    return Color.HSVToColor(hsv)
}

class Sweep(private val view: View) {
    private val shader = runCatching { RuntimeShader(WAVE) }.getOrNull()
    private var run: ValueAnimator? = null
    private var edge = 0
    val ready get() = shader != null

    fun stop() {
        run?.cancel()
        run = null
        view.setRenderEffect(null)
    }

    val running get() = run != null

    fun start(old: Bitmap, accent: Int, cell: Float, done: () -> Unit) {
        val shader = shader ?: return
        stop()
        shader.setInputShader("old", BitmapShader(old, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP))
        shader.setFloatUniform("cell", cell)
        shader.setFloatUniform("was", old.width.toFloat(), old.height.toFloat())
        edge = (edge + 1 + (0..2).random()) % 4
        val along = 0.15f + Math.random().toFloat() * 0.7f
        when (edge) {
            0 -> shader.setFloatUniform("origin", along, 1.12f)
            1 -> shader.setFloatUniform("origin", 1.08f, along)
            2 -> shader.setFloatUniform("origin", along, -0.12f)
            else -> shader.setFloatUniform("origin", -0.08f, along)
        }
        val tones = listOf(shade(accent, 1.15f), shade(accent, 1 / 1.6f), accent, shade(accent, 1 / 2.2f), shade(accent, 1.08f), shade(accent, 1 / 1.35f))
        for ((i, c) in tones.withIndex()) shader.setColorUniform("c$i", c)
        run = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 850
            interpolator = TimeInterpolator { kotlin.math.sin(Math.PI.toFloat() * it / 2f) }
            addUpdateListener {
                shader.setFloatUniform("progress", it.animatedValue as Float)
                shader.setFloatUniform("dims", view.width.toFloat(), view.height.toFloat())
                view.setRenderEffect(RenderEffect.createRuntimeShaderEffect(shader, "content"))
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    if (run === animation) {
                        run = null
                        view.setRenderEffect(null)
                        done()
                    }
                }
            })
            start()
        }
    }
}

class Ripple(context: Context) : View(context) {
    private val shader = runCatching { RuntimeShader(RIPPLE) }.getOrNull()
    private val paint = Paint().apply { shader = this@Ripple.shader }
    private val tick = Runnable { invalidate() }
    var cell = 3f
    var corner = 0f
    var hole: View? = null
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
    private var heat = 0f
    var fast = false
        set(value) {
            field = value
            invalidate()
        }

    override fun onDraw(canvas: Canvas) {
        val shader = shader ?: return
        heat += ((if (fast) 1f else 0f) - heat) * 0.15f
        shader.setFloatUniform("time", (SystemClock.uptimeMillis() % (SPIN * 1000)) / SPIN.toFloat())
        shader.setFloatUniform("heat", heat)
        shader.setFloatUniform("burst", (surge / 2f).coerceIn(0f, 1f))
        shader.setFloatUniform("cell", cell)
        shader.setFloatUniform("corner", corner)
        shader.setFloatUniform("dims", width.toFloat(), height.toFloat())
        shader.setColorUniform("ink", ink)
        val gap = hole?.takeIf { it.visibility == VISIBLE && it.width > 0 }
        if (gap == null) shader.setFloatUniform("hole", 0f, 0f, 0f, 0f)
        else shader.setFloatUniform("hole", gap.x - x + gap.width / 2f, gap.y - y + gap.height / 2f, gap.width / 2f + cell, gap.height / 2f)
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

fun ByteArray.hex() = joinToString("") { "%02X".format(it) }

class Pinned(val fingerprint: String) : X509TrustManager {
    override fun checkClientTrusted(chain: Array<out X509Certificate>?, type: String?) = checkServerTrusted(chain, type)

    override fun checkServerTrusted(chain: Array<out X509Certificate>?, type: String?) {
        val leaf = chain?.firstOrNull() ?: throw CertificateException()
        if (MessageDigest.getInstance("SHA-256").digest(leaf.encoded).hex() != fingerprint) throw CertificateException()
    }

    override fun getAcceptedIssuers() = arrayOf<X509Certificate>()
}

fun portalInfo(context: Context): JSONObject {
    val prefs = context.getSharedPreferences("portal", Context.MODE_PRIVATE)
    val self = synchronized(Pinned::class) {
        prefs.getString("self", null) ?: ByteArray(32).also(SecureRandom()::nextBytes).hex().also { prefs.edit().putString("self", it).commit() }
    }
    return JSONObject()
        .put("alias", Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL)
        .put("version", "2.1")
        .put("deviceModel", Build.MODEL)
        .put("deviceType", "mobile")
        .put("fingerprint", self)
        .put("port", PORT)
        .put("protocol", "https")
        .put("download", false)
}

class Beam(private val context: Context, pin: JSONObject) {
    val alias: String = pin.optString("alias").ifEmpty { "pc" }
    private val fingerprint = pin.optString("fingerprint").uppercase()
    private val prefs = context.getSharedPreferences("portal", Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())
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

    val card get() = phase in setOf("sending", "done", "declined", "busy", "cancelled", "failed")
    val bad get() = phase in setOf("declined", "busy", "cancelled", "failed")

    fun title() = when (phase) {
        "sending" -> "sending $what to $alias"
        "done" -> "sent $what to $alias"
        "declined" -> "$alias declined $what"
        "busy" -> "$alias is busy"
        "cancelled" -> "cancelled $what"
        "failed" -> "failed: $error"
        else -> line()
    }

    fun hero(): Pair<String, String>? = when (phase) {
        "sending" -> "${(fraction() * 100).toInt()}%" to "${size(sent)} of ${size(total)}"
        "done" -> size(total).split(" ").let { it[0] to it.getOrElse(1) { "" } }
        else -> null
    }

    private fun size(n: Long): String {
        if (n <= 0) return "0 B"
        val units = listOf("B", "KB", "MB", "GB", "TB")
        var v = n.toDouble()
        var i = 0
        while (v >= 1024 && i < units.size - 1) {
            v /= 1024
            i++
        }
        return if (i == 0) "$n B" else String.format(Locale.ROOT, if (v < 10) "%.1f %s" else "%.0f %s", v, units[i])
    }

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

    private fun info() = portalInfo(context)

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
