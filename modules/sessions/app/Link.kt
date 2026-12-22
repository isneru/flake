package dev.neru.sessions

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Color
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.jcraft.jsch.ChannelExec
import com.jcraft.jsch.JSch
import com.jcraft.jsch.JSchException
import com.jcraft.jsch.KeyPair
import com.jcraft.jsch.ProxySOCKS5
import com.jcraft.jsch.Session
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.io.OutputStream
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.security.SecureRandom
import java.util.Base64
import java.util.concurrent.Callable
import java.util.concurrent.ExecutorCompletionService
import java.util.concurrent.Executors
import kotlin.concurrent.thread

private const val HOST = "victus"
private const val USER = "neru"
private const val SOCKS = 1055
private val TETHER = Regex("^(rndis|usb|ncm)")

fun keyFiles(context: Context): Pair<File, File> = File(context.filesDir, "id") to File(context.filesDir, "id.pub")

fun publicKey(context: Context): String {
    val (private, public) = keyFiles(context)
    synchronized(Link) {
        if (!private.exists() || !public.exists()) {
            val pair = KeyPair.genKeyPair(JSch(), KeyPair.ED25519)
            private.writeBytes(openssh(pair))
            private.setReadable(false, false)
            private.setReadable(true, true)
            public.outputStream().use { pair.writePublicKey(it, "sessions@phone") }
            pair.dispose()
        }
    }
    return public.readText().trim()
}

private fun DataOutputStream.string(bytes: ByteArray) {
    writeInt(bytes.size)
    write(bytes)
}

private fun openssh(pair: KeyPair): ByteArray {
    val secret = ByteArrayOutputStream()
    DataOutputStream(secret).apply {
        val check = SecureRandom().nextInt()
        writeInt(check)
        writeInt(check)
        write(pair.forSSHAgent())
        var pad = 1
        while (secret.size() % 8 != 0) writeByte(pad++)
    }
    val body = ByteArrayOutputStream()
    DataOutputStream(body).apply {
        write("openssh-key-v1\u0000".toByteArray())
        string("none".toByteArray())
        string("none".toByteArray())
        string(ByteArray(0))
        writeInt(1)
        string(pair.publicKeyBlob)
        string(secret.toByteArray())
    }
    val text = Base64.getMimeEncoder(70, "\n".toByteArray()).encodeToString(body.toByteArray())
    return "-----BEGIN OPENSSH PRIVATE KEY-----\n$text\n-----END OPENSSH PRIVATE KEY-----\n".toByteArray()
}

class Key : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor =
        MatrixCursor(arrayOf("key")).apply { addRow(arrayOf(publicKey(requireContext()))) }

    override fun getType(uri: Uri) = "text/plain"

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
}

object Link {
    private val main = Handler(Looper.getMainLooper())
    private val writer = Executors.newSingleThreadExecutor()
    private val listeners = mutableSetOf<(JSONObject) -> Unit>()
    private var app: Context? = null
    private var running = false
    private var generation = 0
    private var session: Session? = null
    private var out: OutputStream? = null

    var route = ""
        private set
    var state = "connecting"
        private set
    var rows: List<JSONObject> = emptyList()
        private set
    var ended: List<JSONObject> = emptyList()
        private set
    var reason = ""
        private set
    var last = ""
        private set
    var since = 0L
        private set
    var usage: JSONObject? = null
        private set
    var viewing: String? = null

    fun listen(listener: (JSONObject) -> Unit) = listeners.add(listener)

    fun unlisten(listener: (JSONObject) -> Unit) = listeners.remove(listener)

    fun start(context: Context) {
        if (running) return
        app = context.applicationContext
        since = SystemClock.elapsedRealtime()
        running = true
        val mine = ++generation
        thread(name = "link") { loop(mine) }
    }

    fun restore(context: Context) {
        if (rows.isNotEmpty()) return
        val saved = context.getSharedPreferences("link", Context.MODE_PRIVATE)
        last = saved.getString("route", "").orEmpty()
        runCatching {
            val list = JSONArray(saved.getString("rows", "[]"))
            rows = (0 until list.length()).map { list.getJSONObject(it) }
            val past = JSONArray(saved.getString("ended", "[]"))
            ended = (0 until past.length()).map { past.getJSONObject(it) }
            usage = saved.getString("usage", null)?.let(::JSONObject)
        }
    }

    private val release = Runnable { stop() }

    fun hold(context: Context) {
        main.removeCallbacks(release)
        start(context)
    }

    fun letGo() {
        main.removeCallbacks(release)
        main.postDelayed(release, 20_000)
    }

    fun stop() {
        running = false
        writer.execute { runCatching { session?.disconnect() } }
        status("connecting", "")
    }

    fun send(message: JSONObject) {
        writer.execute {
            val stream = out ?: return@execute
            runCatching {
                stream.write((message.toString() + "\n").toByteArray())
                stream.flush()
            }
        }
    }

    fun open(key: String) = send(JSONObject().put("t", "open").put("key", key))

    fun text(key: String, text: String) = send(JSONObject().put("t", "send").put("key", key).put("text", text))

    fun image(key: String, id: String) = send(JSONObject().put("t", "image").put("key", key).put("id", id))

    fun keys(key: String, vararg names: String) = send(JSONObject().put("t", "keys").put("key", key).put("keys", JSONArray(names.toList())))

    private fun post(message: JSONObject) = main.post {
        if (message.optString("t") == "sessions") {
            val list = message.getJSONArray("list")
            rows = (0 until list.length()).map { list.getJSONObject(it) }
            keep("rows", list.toString())
            val past = message.optJSONArray("ended") ?: JSONArray()
            ended = (0 until past.length()).map { past.getJSONObject(it) }
            keep("ended", past.toString())
        }
        if (message.optString("t") == "usage") {
            usage = message
            keep("usage", message.toString())
        }
        listeners.toList().forEach { it(message) }
    }

    private fun keep(name: String, value: String) {
        app?.getSharedPreferences("link", Context.MODE_PRIVATE)?.edit()?.putString(name, value)?.apply()
    }

    private fun status(value: String, via: String = route) = main.post {
        state = value
        route = via
        if (value == "connected") {
            last = via
            keep("route", via)
        }
        listeners.toList().forEach { it(JSONObject().put("t", "state")) }
    }

    private fun live(mine: Int) = running && mine == generation

    private fun loop(mine: Int) {
        var wait = 2000L
        while (live(mine)) {
            val context = app ?: return
            val result = runCatching { connect(context) }
            val error = result.exceptionOrNull()
            if (!live(mine)) return
            val text = error?.message.orEmpty()
            main.post {
                reason = when {
                    error == null -> "the PC closed the connection"
                    "HostKey" in text -> "the PC's host key does not match the one in the app"
                    "Auth fail" in text -> ""
                    else -> text
                }
            }
            if (error is JSchException && text.contains("Auth fail")) {
                status("unauthorized", "")
                wait = 30_000L
            } else {
                if (result.isSuccess) wait = 2000L
                status("offline", "")
            }
            Thread.sleep(wait)
            wait = minOf(wait * 2, 30_000L)
        }
    }

    private fun connect(context: Context) {
        val jsch = JSch()
        val (private, public) = keyFiles(context)
        publicKey(context)
        jsch.addIdentity("sessions", private.readBytes(), public.readBytes(), null)
        jsch.setKnownHosts(context.assets.open("known_hosts"))
        status("connecting", "")
        val (host, via) = tether(context)?.let { it to "tether" } ?: (HOST to "tailnet")
        if (via == "tailnet" && !reach("127.0.0.1", SOCKS)) {
            throw IllegalStateException("no USB tether, and nothing answers on localhost:$SOCKS (Termux's tailscaled proxy). Update the launcher, then go to the home screen so it restarts tailscaled.")
        }
        val link = jsch.getSession(USER, host, 22).apply {
            setHostKeyAlias(HOST)
            setConfig("StrictHostKeyChecking", "yes")
            setConfig("PreferredAuthentications", "publickey")
            setServerAliveInterval(20_000)
            setServerAliveCountMax(3)
            if (via == "tailnet") setProxy(ProxySOCKS5("127.0.0.1", SOCKS))
        }
        link.connect(15_000)
        session = link
        val channel = link.openChannel("exec") as ChannelExec
        channel.setCommand("serve")
        val input = channel.inputStream
        out = channel.outputStream
        channel.connect(10_000)
        status("connected", via)
        viewing?.let(::open)
        try {
            val line = ByteArrayOutputStream()
            val chunk = ByteArray(65536)
            while (running) {
                val count = input.read(chunk)
                if (count < 0) break
                var start = 0
                for (i in 0 until count) {
                    if (chunk[i] == '\n'.code.toByte()) {
                        line.write(chunk, start, i - start)
                        runCatching { JSONObject(line.toString(Charsets.UTF_8)) }.getOrNull()?.let(::post)
                        line.reset()
                        start = i + 1
                    }
                }
                line.write(chunk, start, count - start)
            }
        } finally {
            out = null
            runCatching { channel.disconnect() }
            runCatching { link.disconnect() }
            session = null
        }
    }

    private fun tether(context: Context): String? {
        val nets = runCatching {
            NetworkInterface.getNetworkInterfaces().toList()
                .filter { it.isUp && TETHER.containsMatchIn(it.name) }
                .flatMap { it.interfaceAddresses }
                .mapNotNull { (it.address as? Inet4Address)?.hostAddress?.substringBeforeLast('.') }
        }.getOrDefault(emptyList())
        if (nets.isEmpty()) return null
        val prefs = context.getSharedPreferences("link", Context.MODE_PRIVATE)
        val cached = prefs.getString("host", null)
        if (cached != null && cached.substringBeforeLast('.') in nets && reach(cached)) return cached
        val pool = Executors.newFixedThreadPool(64)
        try {
            for (net in nets) {
                val done = ExecutorCompletionService<String?>(pool)
                for (i in 1..254) done.submit(Callable { "$net.$i".takeIf { reach(it) } })
                repeat(254) {
                    val hit = done.take().get()
                    if (hit != null) {
                        prefs.edit().putString("host", hit).apply()
                        return hit
                    }
                }
            }
        } finally {
            pool.shutdownNow()
        }
        return null
    }

    private fun reach(host: String, port: Int = 22) = runCatching { Socket().use { it.connect(InetSocketAddress(host, port), 1000) } }.isSuccess
}

private const val ASK = "ask"
private const val REPLY = "reply"

fun icon(context: Context): Icon =
    Icon.createWithResource(context, context.resources.getIdentifier("glyph", "drawable", context.packageName))

class Ping : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val note = runCatching { JSONObject(intent.getStringExtra("note").orEmpty()) }.getOrNull() ?: return
        val key = note.optString("key")
        if (key.isEmpty() || !key.all(Char::isDigit) || key == Link.viewing) return
        val manager = context.getSystemService(NotificationManager::class.java)
        for (old in listOf("link", "attention", "done")) manager.deleteNotificationChannel(old)
        manager.createNotificationChannel(NotificationChannel(ASK, "asks for you", NotificationManager.IMPORTANCE_HIGH))
        manager.createNotificationChannel(NotificationChannel(REPLY, "waiting for your reply", NotificationManager.IMPORTANCE_DEFAULT))
        val kind = note.optString("kind")
        val what = when (kind) {
            "permission" -> "needs permission"
            "question" -> "has a question"
            else -> "is waiting for your reply"
        }
        val text = note.optString("text")
        val open = Intent(context, Main::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("key", key)
        val notification = Notification.Builder(context, if (kind == "finished") REPLY else ASK)
            .setSmallIcon(icon(context))
            .setColor(shade(theme(context), "bgDim", Color.BLACK))
            .setContentTitle("${note.optString("name")} $what")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(PendingIntent.getActivity(context, key.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .setAutoCancel(true)
            .build()
        manager.notify(key, 0, notification)
    }
}
