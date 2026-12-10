package dev.neru.bare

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
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.io.InputStream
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
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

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
            public.outputStream().use { pair.writePublicKey(it, "bare@phone") }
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
        MatrixCursor(arrayOf("key")).apply { addRow(arrayOf(if (uri.lastPathSegment == "approve") Approval.publicKey() else publicKey(requireContext()))) }

    override fun getType(uri: Uri) = "text/plain"

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
}

class Pipe(val channel: ChannelExec, val input: InputStream, val output: OutputStream)

object Link {
    private var held: Session? = null
    private var closing: ScheduledFuture<*>? = null
    private val closer = Executors.newSingleThreadScheduledExecutor()
    private var streams = 0

    @Synchronized
    fun run(context: Context, command: String, input: ByteArray? = null): String {
        val reused = held?.takeIf { it.isConnected }
        try {
            return exec(reused ?: session(context).also { held = it }, command, input)
        } catch (e: Exception) {
            held?.disconnect()
            held = null
            if (reused == null) throw e
            return exec(session(context).also { held = it }, command, input)
        } finally {
            closing?.cancel(false)
            closing = closer.schedule({ drop() }, 60, TimeUnit.SECONDS)
        }
    }

    @Synchronized
    fun open(context: Context, command: String): Pipe {
        closing?.cancel(false)
        val reused = held?.takeIf { it.isConnected }
        val channel = try {
            stream(reused ?: session(context).also { held = it }, command)
        } catch (e: Exception) {
            held?.disconnect()
            held = null
            if (reused == null) throw e
            stream(session(context).also { held = it }, command)
        }
        streams++
        return channel
    }

    @Synchronized
    fun close(pipe: Pipe) {
        pipe.channel.disconnect()
        streams--
        closing?.cancel(false)
        closing = closer.schedule({ drop() }, 60, TimeUnit.SECONDS)
    }

    private fun stream(link: Session, command: String): Pipe {
        val channel = link.openChannel("exec") as ChannelExec
        channel.setCommand(command)
        val pipe = Pipe(channel, channel.inputStream, channel.outputStream)
        channel.connect(10_000)
        return pipe
    }

    @Synchronized
    private fun drop() {
        if (streams > 0) return
        held?.disconnect()
        held = null
    }

    private fun exec(link: Session, command: String, input: ByteArray?): String {
        val channel = link.openChannel("exec") as ChannelExec
        channel.setCommand(command)
        val stream = channel.inputStream
        val out = channel.outputStream
        channel.connect(10_000)
        input?.let { out.write(it) }
        out.close()
        try {
            return stream.readBytes().toString(Charsets.UTF_8).trim()
        } finally {
            channel.disconnect()
        }
    }

    private fun session(context: Context): Session {
        val jsch = JSch()
        val (private, public) = keyFiles(context)
        publicKey(context)
        jsch.addIdentity("bare", private.readBytes(), public.readBytes(), null)
        jsch.setKnownHosts(context.assets.open("known_hosts"))
        val host = tether(context)
        if (host == null && !reach("127.0.0.1", SOCKS)) throw IllegalStateException("the PC is out of reach")
        return jsch.getSession(USER, host ?: HOST, 22).apply {
            setHostKeyAlias(HOST)
            setConfig("StrictHostKeyChecking", "yes")
            setConfig("PreferredAuthentications", "publickey")
            if (host == null) setProxy(ProxySOCKS5("127.0.0.1", SOCKS))
            connect(15_000)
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
