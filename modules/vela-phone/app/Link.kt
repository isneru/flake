package dev.neru.vela

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import com.jcraft.jsch.ChannelExec
import com.jcraft.jsch.JSch
import com.jcraft.jsch.KeyPair
import com.jcraft.jsch.ProxySOCKS5
import com.jcraft.jsch.Session
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.security.SecureRandom
import java.util.Base64
import java.util.concurrent.Callable
import java.util.concurrent.ExecutorCompletionService
import java.util.concurrent.Executors

private const val HOST = "victus"
private const val USER = "neru"
private const val SOCKS = 1055
private val TETHER = Regex("^(rndis|usb|ncm)")

private fun keyFiles(context: Context) = File(context.filesDir, "id") to File(context.filesDir, "id.pub")

fun publicKey(context: Context): String {
    val (private, public) = keyFiles(context)
    synchronized(Link) {
        if (!private.exists() || !public.exists()) {
            val pair = KeyPair.genKeyPair(JSch(), KeyPair.ED25519)
            private.writeBytes(openssh(pair))
            private.setReadable(false, false)
            private.setReadable(true, true)
            public.outputStream().use { pair.writePublicKey(it, "vela@phone") }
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

class Unauthorized : Exception("the PC has not authorized this phone's key yet")

object Link {
    private fun session(context: Context): Session {
        val jsch = JSch()
        val (private, public) = keyFiles(context)
        publicKey(context)
        jsch.addIdentity("vela", private.readBytes(), public.readBytes(), null)
        jsch.setKnownHosts(context.assets.open("known_hosts"))
        val host = tether(context)
        if (host == null && !reach("127.0.0.1", SOCKS)) {
            throw IllegalStateException("the PC is out of reach: no USB tether, and Termux's tailscaled is not running")
        }
        return jsch.getSession(USER, host ?: HOST, 22).apply {
            setHostKeyAlias(HOST)
            setConfig("StrictHostKeyChecking", "yes")
            setConfig("PreferredAuthentications", "publickey")
            if (host == null) setProxy(ProxySOCKS5("127.0.0.1", SOCKS))
            runCatching { connect(15_000) }.onFailure {
                throw if ("Auth fail" in it.message.orEmpty()) Unauthorized() else it
            }
        }
    }

    private fun <T> exec(link: Session, command: String, input: ByteArray? = null, read: (java.io.InputStream) -> T): T {
        val channel = link.openChannel("exec") as ChannelExec
        channel.setCommand(command)
        val stream = channel.inputStream
        val out = channel.outputStream
        channel.connect(10_000)
        input?.let { out.write(it) }
        out.close()
        try {
            return read(stream)
        } finally {
            channel.disconnect()
        }
    }

    fun sync(context: Context, store: Store, dir: File): Boolean {
        val link = session(context)
        try {
            val pending = store.pending()
            pending.forEach { change ->
                val reply = exec(link, "mark", change.toString().toByteArray()) { it.readBytes().toString(Charsets.UTF_8).trim() }
                if (reply != "ok") throw IllegalStateException("the PC did not save a ${change.optString("kind")}")
                store.sent(1)
            }
            val data = JSONObject(exec(link, "sync") { it.readBytes().toString(Charsets.UTF_8) })
            store.save(data)
            store.syncedAt = System.currentTimeMillis()
            val login = exec(link, "login") { it.readBytes().toString(Charsets.UTF_8) }.split('\n')
            if (login.size >= 2 && login[0].isNotEmpty() && login[1].isNotEmpty()) Login.save(context, login[0], login[1])
            val stamp = data.optLong("adblock")
            if (stamp == 0L || stamp == store.stamp) return false
            val files = Adblock.files(dir)
            dir.mkdirs()
            for ((name, file) in files) {
                val tmp = File(file.path + ".part")
                exec(link, "get $name") { input -> tmp.outputStream().use { input.copyTo(it) } }
                if (tmp.length() == 0L) throw IllegalStateException("the PC sent an empty $name")
            }
            for (file in files.values) File(file.path + ".part").renameTo(file)
            store.stamp = stamp
            return true
        } finally {
            link.disconnect()
        }
    }

    fun open(context: Context, url: String): String {
        val link = session(context)
        try {
            return exec(link, "open", url.toByteArray()) { it.readBytes().toString(Charsets.UTF_8).trim() }
        } finally {
            link.disconnect()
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
