package dev.neru.bare

import android.app.DownloadManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.Environment
import android.os.PowerManager
import android.os.SystemClock
import android.provider.MediaStore
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.webkit.MimeTypeMap
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.DatagramPacket
import java.net.InetAddress
import java.net.MulticastSocket
import java.net.Socket
import java.net.URL
import java.net.URLDecoder
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.Principal
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.cert.X509Certificate
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLEngine
import javax.net.ssl.SSLServerSocket
import javax.net.ssl.X509ExtendedKeyManager
import javax.security.auth.x500.X500Principal

private const val KEY = "inbox"
private const val CHANNEL = "inbox"
private const val FLOW = "inflow"
private const val NOTE = 9
private const val TEXT = 10
private const val STALE = 60_000L

private class Offer(val id: String, val name: String, val size: Long, val type: String, val preview: String?)

private class Inflow(val id: String, val files: Map<String, Offer>, val tokens: Map<String, String>) {
    val total = files.values.sumOf { it.size }
    val started = mutableSetOf<String>()
    val saved = mutableListOf<Pair<Uri, String>>()
    var name = ""

    @Volatile
    var got = 0L

    @Volatile
    var touched = SystemClock.elapsedRealtime()

    @Volatile
    var cancelled = false

    @Volatile
    var shown = 0L
}

private class Own(private val key: PrivateKey, private val chain: Array<X509Certificate>) : X509ExtendedKeyManager() {
    override fun getClientAliases(type: String?, issuers: Array<out Principal>?) = null

    override fun chooseClientAlias(type: Array<out String>?, issuers: Array<out Principal>?, socket: Socket?) = null

    override fun getServerAliases(type: String?, issuers: Array<out Principal>?) = arrayOf(KEY)

    override fun chooseServerAlias(type: String?, issuers: Array<out Principal>?, socket: Socket?) = KEY

    override fun chooseEngineServerAlias(type: String?, issuers: Array<out Principal>?, engine: SSLEngine?) = KEY

    override fun getCertificateChain(alias: String?) = chain

    override fun getPrivateKey(alias: String?) = key
}

class InboxReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val text = intent.getStringExtra("text") ?: return
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("pc", text))
        context.getSystemService(NotificationManager::class.java).cancel(TEXT)
    }
}

object Inbox {
    private lateinit var app: Context
    private var pin = ""
    private var alias = "pc"
    private var session: Inflow? = null

    @Volatile
    private var ear: MulticastSocket? = null
    private val random = SecureRandom()
    private val notes by lazy { app.getSystemService(NotificationManager::class.java) }
    private val client by lazy { SSLContext.getInstance("TLS").apply { init(null, arrayOf(Pinned(pin)), null) }.socketFactory }

    @Synchronized
    fun start(context: Context) {
        if (pin.isNotEmpty()) return
        app = context.applicationContext
        val json = runCatching { JSONObject(app.assets.open("localsend.json").bufferedReader().use { it.readText() }) }.getOrNull() ?: return
        alias = json.optString("alias").ifEmpty { "pc" }
        pin = json.optString("fingerprint").uppercase()
        if (pin.isEmpty()) return
        notes.createNotificationChannel(NotificationChannel(CHANNEL, "From PC", NotificationManager.IMPORTANCE_DEFAULT))
        notes.createNotificationChannel(NotificationChannel(FLOW, "Receiving from PC", NotificationManager.IMPORTANCE_LOW))
        Thread(::serve).start()
        Thread(::hear).start()
        app.getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(
            object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    ear?.close()
                }
            },
        )
    }

    private fun tls(): SSLContext {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (!store.containsAlias(KEY)) {
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").apply {
                initialize(
                    KeyGenParameterSpec.Builder(KEY, KeyProperties.PURPOSE_SIGN)
                        .setDigests(KeyProperties.DIGEST_NONE, KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_SHA384, KeyProperties.DIGEST_SHA512)
                        .setCertificateSubject(X500Principal("CN=LocalSend User"))
                        .build(),
                )
            }.generateKeyPair()
        }
        val own = Own(store.getKey(KEY, null) as PrivateKey, arrayOf(store.getCertificate(KEY) as X509Certificate))
        return SSLContext.getInstance("TLS").apply { init(arrayOf(own), arrayOf(Pinned(pin)), null) }
    }

    private fun serve() {
        val context = runCatching { tls() }.getOrNull() ?: return
        while (true) {
            val server = runCatching { (context.serverSocketFactory.createServerSocket(PORT) as SSLServerSocket).apply { needClientAuth = true } }.getOrNull()
            if (server == null) {
                Thread.sleep(30_000)
                continue
            }
            runCatching {
                while (true) {
                    val socket = server.accept()
                    Thread { handle(socket) }.start()
                }
            }
            server.close()
        }
    }

    private fun hear() {
        while (true) {
            val socket = runCatching { MulticastSocket(PORT).also { it.joinGroup(InetAddress.getByName(GROUP)) } }.getOrNull()
            if (socket == null) {
                Thread.sleep(5000)
                continue
            }
            ear = socket
            runCatching {
                val hello = portalInfo(app).put("announce", true).toString().toByteArray()
                socket.send(DatagramPacket(hello, hello.size, InetAddress.getByName(GROUP), PORT))
                val known = app.getSharedPreferences("portal", Context.MODE_PRIVATE)
                known.getString("ip", null)?.let { ip -> Thread { register(ip, known.getInt("port", PORT)) }.start() }
                val buf = ByteArray(65536)
                while (true) {
                    val packet = DatagramPacket(buf, buf.size)
                    socket.receive(packet)
                    val msg = runCatching { JSONObject(String(packet.data, 0, packet.length)) }.getOrNull() ?: continue
                    if (!msg.optString("fingerprint").equals(pin, true)) continue
                    val ip = packet.address.hostAddress ?: continue
                    val port = msg.optInt("port", PORT)
                    remember(ip, port)
                    if (msg.optBoolean("announce")) Thread { register(ip, port) }.start()
                }
            }
            socket.close()
            Thread.sleep(1000)
        }
    }

    private fun remember(ip: String, port: Int) {
        app.getSharedPreferences("portal", Context.MODE_PRIVATE).edit().putString("ip", ip).putInt("port", port).apply()
    }

    private fun register(ip: String, port: Int) = runCatching {
        val body = portalInfo(app).toString().toByteArray()
        val c = (URL("https", ip, port, "$API/register").openConnection() as HttpsURLConnection).apply {
            sslSocketFactory = client
            hostnameVerifier = HostnameVerifier { _, _ -> true }
            connectTimeout = 5000
            readTimeout = 5000
            requestMethod = "POST"
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
            setFixedLengthStreamingMode(body.size)
        }
        try {
            c.outputStream.use { it.write(body) }
            c.responseCode
        } finally {
            c.disconnect()
        }
    }

    private fun handle(socket: Socket) = socket.use {
        runCatching {
            it.soTimeout = 60_000
            val input = BufferedInputStream(it.getInputStream())
            val lines = head(input)?.split("\r\n") ?: return@runCatching
            val target = lines.first().split(" ").getOrNull(1) ?: return@runCatching
            val headers = lines.drop(1).filter { h -> ':' in h }.associate { h -> h.substringBefore(':').trim().lowercase() to h.substringAfter(':').trim() }
            val length = headers["content-length"]?.toLongOrNull() ?: 0L
            val path = target.substringBefore('?')
            val query = target.substringAfter('?', "").split('&').filter { q -> '=' in q }
                .associate { q -> q.substringBefore('=') to URLDecoder.decode(q.substringAfter('='), "UTF-8") }
            val (code, body) = if (!path.startsWith("$API/")) 404 to null else when (path.removePrefix("$API/").trimEnd('/')) {
                "info" -> 200 to portalInfo(app)
                "register" -> {
                    val port = read(input, length)?.let { b -> runCatching { JSONObject(String(b)).optInt("port", PORT) }.getOrNull() } ?: PORT
                    it.inetAddress.hostAddress?.let { ip -> remember(ip, port) }
                    200 to portalInfo(app)
                }
                "prepare-upload" -> prepare(read(input, length))
                "upload" -> upload(query, input, length)
                "cancel" -> cancel(query["sessionId"])
                else -> 404 to null
            }
            reply(it.getOutputStream(), code, body)
        }
    }

    private fun head(input: InputStream): String? {
        val out = ByteArrayOutputStream()
        var tail = 0
        while (out.size() < 16384) {
            val b = input.read()
            if (b < 0) return null
            out.write(b)
            tail = (tail shl 8) or b
            if (tail == 0x0D0A0D0A) return out.toString("ISO-8859-1").trimEnd()
        }
        return null
    }

    private fun read(input: InputStream, length: Long): ByteArray? =
        if (length <= 0 || length > 4 shl 20) null else input.readNBytes(length.toInt()).takeIf { it.size.toLong() == length }

    private fun reply(out: OutputStream, code: Int, body: JSONObject?) {
        val bytes = body?.toString()?.toByteArray() ?: ByteArray(0)
        val type = if (body != null) "Content-Type: application/json\r\n" else ""
        out.write("HTTP/1.1 $code ${if (code < 300) "OK" else "Error"}\r\n${type}Content-Length: ${bytes.size}\r\nConnection: close\r\n\r\n".toByteArray())
        out.write(bytes)
        out.flush()
    }

    private fun token() = ByteArray(16).also(random::nextBytes).hex().lowercase()

    private fun clean(raw: String): String? {
        val name = raw.replace('\\', '/').substringAfterLast('/').replace("\u0000", "").trim()
        return if (name.isEmpty() || name == "." || name == "..") null else name.take(200)
    }

    private fun prepare(raw: ByteArray?): Pair<Int, JSONObject?> {
        val data = raw?.let { runCatching { JSONObject(String(it)) }.getOrNull() } ?: return 400 to null
        val files = data.optJSONObject("files") ?: return 400 to null
        val offers = files.keys().asSequence().mapNotNull { id ->
            val f = files.optJSONObject(id) ?: return@mapNotNull null
            val name = clean(f.optString("fileName")) ?: return@mapNotNull null
            Offer(id, name, f.optLong("size", -1), f.optString("fileType"), if (f.isNull("preview")) null else f.optString("preview"))
        }.toList()
        if (offers.isEmpty() || offers.size != files.length() || offers.any { it.size < 0 }) return 400 to null
        offers.singleOrNull()?.takeIf { it.type.startsWith("text/") }?.preview?.let {
            message(it)
            return 204 to null
        }
        synchronized(this) {
            val now = session
            if (now != null && SystemClock.elapsedRealtime() - now.touched < STALE) return 409 to null
            now?.cancelled = true
            val next = Inflow(token(), offers.associateBy { it.id }, offers.associate { it.id to token() })
            session = next
            next.name = offers.first().name
            progress(next)
            return 200 to JSONObject().put("sessionId", next.id).put("files", JSONObject(next.tokens))
        }
    }

    private fun upload(query: Map<String, String>, input: InputStream, length: Long): Pair<Int, JSONObject?> {
        val s = synchronized(this) { session }?.takeIf { it.id == query["sessionId"] } ?: return 403 to null
        val id = query["fileId"] ?: return 400 to null
        val offer = s.files[id]
        if (offer == null || s.tokens[id] != query["token"]) return 403 to null
        if (length != offer.size) return 400 to null
        synchronized(s) {
            if (id in s.started) return 409 to null
            s.started += id
        }
        s.name = offer.name
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(offer.name.substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"
        val resolver = app.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, offer.name)
            put(MediaStore.Downloads.MIME_TYPE, mime)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return 500 to null
        val wake = app.getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "bare:inbox")
        wake.acquire(10 * 60_000L)
        val ok = try {
            runCatching {
                resolver.openOutputStream(uri)!!.use { out ->
                    val buf = ByteArray(65536)
                    var left = length
                    while (left > 0) {
                        if (s.cancelled) throw IOException("cancelled")
                        val n = input.read(buf, 0, minOf(buf.size.toLong(), left).toInt())
                        if (n < 0) throw IOException("short body")
                        out.write(buf, 0, n)
                        left -= n
                        s.got += n
                        s.touched = SystemClock.elapsedRealtime()
                        if (s.touched - s.shown > 500) {
                            s.shown = s.touched
                            progress(s)
                        }
                    }
                }
            }.isSuccess && !s.cancelled
        } finally {
            wake.release()
        }
        if (!ok) {
            resolver.delete(uri, null, null)
            end(s, if (s.cancelled) null else "Could not receive ${offer.name}")
            return 500 to null
        }
        resolver.update(uri, ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }, null, null)
        val done = synchronized(s) {
            s.saved += uri to mime
            s.saved.size == s.files.size
        }
        if (done) end(s, null)
        return 200 to null
    }

    private fun cancel(id: String?): Pair<Int, JSONObject?> {
        val s = synchronized(this) { session }?.takeIf { it.id == id } ?: return 200 to null
        s.cancelled = true
        end(s, null)
        return 200 to null
    }

    private fun end(s: Inflow, error: String?) {
        synchronized(this) {
            if (session !== s) return
            session = null
        }
        val note = Notification.Builder(app, CHANNEL).setAutoCancel(true)
        when {
            error != null -> note.setSmallIcon(android.R.drawable.stat_notify_error).setContentTitle(error).setContentText("from $alias")
            s.cancelled -> note.setSmallIcon(android.R.drawable.stat_notify_error).setContentTitle("$alias cancelled the transfer").setTimeoutAfter(10_000)
            else -> {
                val single = s.saved.singleOrNull()
                val open = if (single != null) {
                    Intent(Intent.ACTION_VIEW).setDataAndType(single.first, single.second).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                } else {
                    Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)
                }
                note.setSmallIcon(android.R.drawable.stat_sys_download_done)
                    .setContentTitle(if (single != null) "Received ${s.name}" else "Received ${s.saved.size} files")
                    .setContentText("from $alias, in Download")
                    .setContentIntent(PendingIntent.getActivity(app, NOTE, open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            }
        }
        notes.notify(NOTE, note.build())
    }

    private fun progress(s: Inflow) {
        if (s.cancelled) return
        val count = s.files.size
        val at = (s.started.size).coerceIn(1, count)
        notes.notify(
            NOTE,
            Notification.Builder(app, FLOW)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setContentTitle("Receiving from $alias")
                .setContentText(if (count == 1) s.name else "${s.name} ($at of $count)")
                .setProgress(1000, if (s.total > 0) (s.got * 1000 / s.total).toInt() else 0, false)
                .setCategory(Notification.CATEGORY_PROGRESS)
                .setOngoing(true)
                .build(),
        )
    }

    private fun message(text: String) {
        val link = text.trim().takeIf { Regex("https?://\\S+").matches(it) }
        val tap = if (link != null) {
            PendingIntent.getActivity(app, TEXT, Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        } else {
            PendingIntent.getBroadcast(app, TEXT, Intent(app, InboxReceiver::class.java).putExtra("text", text), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }
        notes.notify(
            TEXT,
            Notification.Builder(app, CHANNEL)
                .setSmallIcon(android.R.drawable.ic_menu_edit)
                .setContentTitle(if (link != null) "Link from $alias, tap to open" else "Text from $alias, tap to copy")
                .setContentText(text.take(200))
                .setStyle(Notification.BigTextStyle().bigText(text.take(4096)))
                .setAutoCancel(true)
                .setContentIntent(tap)
                .build(),
        )
    }
}
