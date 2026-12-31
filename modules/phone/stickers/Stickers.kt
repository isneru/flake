package dev.neru.stickers

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipboardManager
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.AssetFileDescriptor
import android.database.ContentObserver
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.GridLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.SocketTimeoutException
import java.security.SecureRandom
import kotlin.concurrent.thread

const val AUTHORITY = "dev.neru.stickers.provider"
const val TERMUX = "com.termux"
const val RUN_COMMAND = "$TERMUX.permission.RUN_COMMAND"
fun enable(activity: Activity, pack: Pack): String? {
    val intent = Intent("com.whatsapp.intent.action.ENABLE_STICKER_PACK")
        .putExtra("sticker_pack_id", pack.id)
        .putExtra("sticker_pack_authority", AUTHORITY)
        .putExtra("sticker_pack_name", pack.name)
        .setPackage("com.whatsapp")
    return try {
        activity.startActivityForResult(intent, 1)
        null
    } catch (e: ActivityNotFoundException) {
        "WhatsApp is not installed"
    }
}

fun enabled(data: Intent?) = data?.getStringExtra("validation_error") ?: "but WhatsApp did not take it"

class Provider : ContentProvider() {
    override fun onCreate() = true

    private fun store() = Store(requireContext())

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor? {
        val path = uri.pathSegments
        val store = store()
        return when {
            path == listOf("metadata") -> metadata(store, store.served())
            path.size == 2 && path[0] == "metadata" -> metadata(store, store.served().filter { it.id == path[1] })
            path.size == 2 && path[0] == "stickers" -> stickers(store, store.served().firstOrNull { it.id == path[1] })
            else -> null
        }
    }

    private fun metadata(store: Store, packs: List<Pack>) =
        MatrixCursor(
            arrayOf(
                "sticker_pack_identifier",
                "sticker_pack_name",
                "sticker_pack_publisher",
                "sticker_pack_icon",
                "android_play_store_link",
                "ios_app_download_link",
                "sticker_pack_publisher_email",
                "sticker_pack_publisher_website",
                "sticker_pack_privacy_policy_website",
                "sticker_pack_license_agreement_website",
                "image_data_version",
                "whatsapp_will_not_cache_stickers",
                "animated_sticker_pack",
            ),
        ).apply {
            packs.forEach { addRow(arrayOf<Any>(it.id, it.name, "neru", "tray.png", "", "", "", "", "", "", store.version(it), 0, 1)) }
        }

    private fun stickers(store: Store, pack: Pack?) =
        MatrixCursor(arrayOf("sticker_file_name", "sticker_emoji", "sticker_accessibility_text", "sticker_sound_file_name")).apply {
            pack?.stickers?.forEach { addRow(arrayOf<Any?>("$it.webp", "⭐", "", if (store.audio(it) == null) null else "$it.opus")) }
        }

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor? {
        val path = uri.pathSegments
        if (path.size != 3 || path[0] != "stickers_asset") return null
        val store = store()
        val pack = store.served().firstOrNull { it.id == path[1] } ?: return null
        val id = path[2].substringBeforeLast('.')
        val file = when {
            path[2] == "tray.png" -> store.tray(pack)
            id !in pack.stickers -> return null
            path[2] == "$id.opus" -> store.audio(id) ?: return null
            else -> store.made(id) ?: return requireContext().assets.openFd("stickers/$id.webp")
        }
        return AssetFileDescriptor(ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY), 0, AssetFileDescriptor.UNKNOWN_LENGTH)
    }

    override fun getType(uri: Uri): String? {
        val path = uri.pathSegments
        return when (path.firstOrNull()) {
            "metadata" -> if (path.size == 1) "vnd.android.cursor.dir/vnd.$AUTHORITY.metadata" else "vnd.android.cursor.item/vnd.$AUTHORITY.metadata"
            "stickers" -> "vnd.android.cursor.dir/vnd.$AUTHORITY.stickers"
            "stickers_asset" -> when (path.last().substringAfterLast('.')) {
                "png" -> "image/png"
                "opus" -> "audio/ogg"
                else -> "image/webp"
            }
            else -> null
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
}

fun Look.sticker(context: Context, source: ImageDecoder.Source, size: Int) = ImageView(context).apply {
    layoutParams = GridLayout.LayoutParams().apply {
        width = size
        height = size
        setMargins(dp(4), dp(4), dp(4), dp(4))
    }
    background = frame()
    setPadding(dp(6), dp(6), dp(6), dp(6))
    runCatching { ImageDecoder.decodeDrawable(source) }.getOrNull()?.let {
        setImageDrawable(it)
        (it as? AnimatedImageDrawable)?.start()
    }
}

fun cell(context: Context, look: Look, columns: Int) =
    (context.resources.displayMetrics.widthPixels - look.dp(24) - look.dp(8) * columns) / columns

class Main : Activity() {
    private lateinit var store: Store
    private var thumbs: Thumbs? = null
    private var observer: ContentObserver? = null
    private val queue = ArrayDeque<Pack>()

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        observer = Look(this).follow { build() }
        if (state == null && intent.getBooleanExtra("publish", false)) {
            store = Store(this)
            publish()
        }
    }

    private fun publish() {
        store.publish()
        queue.clear()
        queue += store.pending(store.served())
        next()
    }

    private fun next() {
        val pack = queue.firstOrNull() ?: return
        if (enable(this, pack) != null) queue.clear()
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        val pack = queue.removeFirstOrNull() ?: return
        if (result != RESULT_OK && !pack.retired) {
            store.refused(pack)
            return queue.clear()
        }
        if (!pack.retired) store.accepted(pack)
        next()
    }

    override fun onResume() {
        super.onResume()
        if (queue.isEmpty()) build()
    }

    override fun onDestroy() {
        observer?.let(contentResolver::unregisterContentObserver)
        thumbs?.close()
        super.onDestroy()
    }

    private fun make(text: String) {
        if (text.isNotBlank()) startActivity(Intent(this, Share::class.java).putExtra(Intent.EXTRA_TEXT, text))
    }

    private fun build() = with(Look(this)) {
        val current = Store(this@Main).also { store = it }
        thumbs?.close()
        val images = Thumbs(this@Main, current, dp(48)).also { thumbs = it }
        val link = field(cap("paste a link"))
        val go = {
            make(link.text.toString())
            link.text.clear()
        }
        link.setOnEditorActionListener { _, _, _ ->
            go()
            true
        }
        val paste = {
            val clip = getSystemService(ClipboardManager::class.java).primaryClip?.getItemAt(0)?.coerceToText(this@Main)?.toString().orEmpty()
            if (Regex("https?://").containsMatchIn(clip)) make(clip) else link.setText(clip)
        }
        val bar = strip(
            glyph("link", "fgMuted", 16),
            link.grow(),
            button(glyph("clipboard-paste", "fgMuted", 18)) { paste() },
            button(glyph("arrow-right", "accent", 20)) { go() },
        ).apply {
            background = pill("card")
            setPadding(dp(14), 0, dp(4), 0)
            layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
        }
        val checks = HashMap<String, ImageView>()
        val body = column()
        (listOf(NONE) + current.names).chunked(2).forEach { pair ->
            val row = LinearLayout(this@Main).apply {
                isBaselineAligned = false
                setPadding(0, 0, 0, dp(8))
            }
            pair.forEachIndexed { i, category ->
                val stickers = current.within(category)
                val cover = if (stickers.isEmpty()) glyph("sticker", "bgAlt", 48) else ImageView(this@Main).apply {
                    layoutParams = LinearLayout.LayoutParams(dp(48), dp(48))
                    images.into(this, stickers.first())
                }
                val count = stickers.size
                val detail = when {
                    count == 0 -> "Empty"
                    count < MIN_PACK -> "$count of $MIN_PACK, ${MIN_PACK - count} to go"
                    else -> "$count stickers"
                }
                val check = glyph("circle-check", "accent", 14).apply { visibility = View.INVISIBLE }
                checks[category] = check
                val card = press(
                    tile(
                        strip(cover, View(this@Main).grow(), check).apply { gravity = Gravity.TOP },
                        line(16f, "fg", label(category)).apply { typeface = heavy }.below(12),
                        line(13f, "kind", detail).below(1),
                    ),
                    0.97f,
                ) { startActivity(Intent(this@Main, Sort::class.java).putExtra("category", category)) }
                row.addView(card, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { if (i > 0) marginStart = dp(8) })
            }
            if (pair.size == 1) row.addView(View(this@Main), LinearLayout.LayoutParams(0, 0, 1f).apply { marginStart = dp(8) })
            body.addView(row)
        }
        val waiting = line(14f, "accent").apply { typeface = heavy }
        val update = press(strip(waiting).apply {
            background = pill("accent").apply { setColor(fill("accent", 0x26)) }
            setPadding(dp(16), dp(9), dp(16), dp(9))
            visibility = View.GONE
        }, 0.94f) { publish() }
        show(surface("stickers", null, scroll(body), update, foot = bar))
        for (i in 0 until body.childCount) rise(body.getChildAt(i))
        val packs = current.planned()
        thread {
            val pending = current.pending(packs)
            runOnUiThread {
                val behind = pending.mapTo(HashSet()) { if (it.retired) null else it.category }
                packs.filter { !it.retired && it.category !in behind }.forEach { checks[it.category]?.visibility = View.VISIBLE }
                if (pending.isNotEmpty()) {
                    waiting.text = "Update WhatsApp"
                    update.visibility = View.VISIBLE
                    rise(update)
                }
            }
        }
    }
}

class Share : Activity() {
    private lateinit var look: Look
    private lateinit var state: ImageView
    private lateinit var status: TextView
    private lateinit var grid: GridLayout
    private lateinit var add: TextView
    private lateinit var toggle: LinearLayout
    private lateinit var speaker: ImageView
    private lateinit var sound: TextView
    private var audible = true
    private lateinit var choice: LinearLayout
    private lateinit var picker: Picker
    private lateinit var store: Store
    private val queue = ArrayDeque<Pack>()
    private lateinit var incoming: File
    private var server: ServerSocket? = null
    private val received = mutableListOf<File>()
    private val chosen = mutableSetOf<File>()
    private var url: String? = null
    private var failed = false
    private var size = 0

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        url = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.let { Regex("https?://\\S+").find(it)?.value }
        look = Look(this)
        store = Store(this)
        with(look) {
            state = glyph("sticker", "accent", 18)
            status = line(14f, "fg")
            size = cell(this@Share, this, 3)
            grid = GridLayout(this@Share).apply { columnCount = 3 }
            speaker = glyph("volume-2", "accent", 20)
            sound = line(15f, "fg")
            toggle = press(strip(speaker, sound.after(10)).apply { setPadding(dp(16), dp(14), dp(16), dp(14)) }) {
                audible = !audible
                offer()
            }
            add = press(
                text(15f, "bgDim", cap("add")).apply {
                    typeface = heavy
                    background = pill("accent")
                    setPadding(dp(24), dp(10), dp(24), dp(10))
                },
            ) { keep(chosen.sortedBy { received.indexOf(it) }) }
            choice = strip(toggle.grow(), add).apply {
                background = pill("card")
                setPadding(0, 0, dp(6), 0)
                layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
                visibility = View.GONE
            }
            picker = Picker(this@Share, this, store, true, { picker.show(it) }) { _, name ->
                if (name !in store.names) store.names += name
                store.save()
                picker.show(name)
            }
            picker.layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
            picker.show(NONE)
            offer()
            val head = tile(strip(state, status.grow().after(10)), line(12f, "named", url ?: "").apply { ellipsize = android.text.TextUtils.TruncateAt.MIDDLE }.below(6))
            show(surface("make sticker", "x", scroll(column(head, grid.below(4))), foot = column(picker, choice)))
            rise(head)
        }
        incoming = File(cacheDir, "incoming").apply {
            deleteRecursively()
            mkdirs()
        }
        when {
            url == null -> say("no link in what was shared", "triangle-alert", "error")
            checkSelfPermission(RUN_COMMAND) == PackageManager.PERMISSION_GRANTED -> start()
            else -> requestPermissions(arrayOf(RUN_COMMAND), 2)
        }
    }

    private fun say(text: String, icon: String = "sticker", key: String = "accent", working: Boolean = false) {
        status.text = look.cap(text)
        look.mark(state, icon, key)
        look.busy(state, working)
    }

    override fun onRequestPermissionsResult(request: Int, permissions: Array<String>, results: IntArray) {
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) start() else say("needs the permission to run Termux", "triangle-alert", "error")
    }

    private fun start() {
        val link = url ?: return
        val token = ByteArray(16).also { SecureRandom().nextBytes(it) }.joinToString("") { "%02x".format(it) }
        val socket = ServerSocket(0, 8, InetAddress.getByName("127.0.0.1"))
        server = socket
        thread { listen(socket, token) }
        val script = assets.open("sticker-link.sh").bufferedReader().use { it.readText() }
        val run = Intent("com.termux.RUN_COMMAND")
            .setClassName(TERMUX, "$TERMUX.app.RunCommandService")
            .putExtra("$TERMUX.RUN_COMMAND_PATH", "/data/data/$TERMUX/files/usr/bin/bash")
            .putExtra("$TERMUX.RUN_COMMAND_ARGUMENTS", arrayOf("-c", script, "sticker-link", socket.localPort.toString(), token, link))
            .putExtra("$TERMUX.RUN_COMMAND_BACKGROUND", true)
        say("starting Termux", working = true)
        runCatching { startForegroundService(run) }.onFailure { say("could not start Termux: ${it.message}", "triangle-alert", "error") }
    }

    private fun listen(socket: ServerSocket, token: String) {
        var heard = false
        try {
            while (true) {
                socket.soTimeout = if (heard) 300_000 else 20_000
                val message = socket.accept().use { read(it.getInputStream(), token) } ?: continue
                heard = true
                runOnUiThread { handle(message.first, message.second) }
                if (message.first == "done") break
            }
        } catch (e: SocketTimeoutException) {
            runOnUiThread { say(if (heard) "Termux stopped answering" else "Termux did not answer, is allow-external-apps on?", "triangle-alert", "error") }
        } catch (e: IOException) {
        } finally {
            socket.close()
        }
    }

    private fun read(input: InputStream, token: String): Pair<String, String>? {
        val header = StringBuilder()
        while (header.length < 512) {
            val byte = input.read()
            if (byte < 0 || byte == '\n'.code) break
            header.append(byte.toChar())
        }
        val parts = header.toString().split(" ", limit = 2)
        if (parts.size < 2 || parts[0] != token) return null
        val kind = parts[1].substringBefore(" ")
        val rest = parts[1].substringAfter(" ", "")
        if (kind != "sticker" && kind != "sound") return kind to rest
        val index = rest.toIntOrNull() ?: return null
        val file = File(incoming, if (kind == "sound") "$index.opus" else "$index.webp")
        file.outputStream().use { input.copyTo(it) }
        return if (file.length() in 1..(512L shl 10)) kind to file.path else null
    }

    private fun handle(kind: String, text: String) {
        when (kind) {
            "status" -> say(text, working = true)
            "fail" -> {
                failed = true
                say(text, "triangle-alert", "error")
            }
            "sticker" -> show(File(text))
            "done" -> when {
                received.size == 1 -> {
                    chosen += received
                    grid.getChildAt(0).isClickable = false
                    say(if (sound(received[0]).exists()) "keep the sound?" else "ready")
                    offer()
                    choice.visibility = View.VISIBLE
                    look.rise(choice)
                }
                received.size > 1 -> {
                    say("pick the ones to keep")
                    choice.visibility = View.VISIBLE
                    look.rise(choice)
                }
                !failed -> say("nothing animated came out of that link", "triangle-alert", "error")
            }
        }
    }

    private fun show(file: File) = with(look) {
        received += file
        val view = sticker(this@Share, ImageDecoder.createSource(file), size)
        press(view, 0.94f) {
            if (!chosen.remove(file)) chosen += file
            view.background = if (file in chosen) marked() else frame()
            offer()
        }
        grid.addView(view)
        rise(view)
        say("${received.size} ready", working = true)
    }

    private fun offer() {
        val choosable = chosen.any { sound(it).exists() }
        toggle.isClickable = choosable
        speaker.visibility = if (choosable) View.VISIBLE else View.GONE
        look.mark(speaker, if (audible) "volume-2" else "volume-x", if (audible) "accent" else "fgMuted")
        sound.text = look.cap(if (!choosable) (if (received.size > 1) "${chosen.size} picked" else "") else if (audible) "sound on" else "sound off")
        sound.setTextColor(look.color(if (choosable && audible) "fg" else "fgMuted"))
        add.isEnabled = chosen.isNotEmpty()
        add.alpha = if (chosen.isEmpty()) 0.4f else 1f
    }

    private fun keep(files: List<File>) {
        listOf(add, toggle).forEach {
            it.isEnabled = false
            it.alpha = 0.4f
        }
        for (i in 0 until grid.childCount) grid.getChildAt(i).isClickable = false
        picker.shut()
        picker.visibility = View.GONE
        val category = picker.picked ?: NONE
        val ids = store.add(files, audible, category)
        store.publish()
        val packs = store.served().filter { pack -> !pack.retired && pack.stickers.any { it in ids } }
        queue += store.pending(packs)
        val count = store.within(category).size
        if (count < MIN_PACK) say("saved to ${label(category)}, ${MIN_PACK - count} more before WhatsApp takes it", "circle-check", "success") else next()
    }

    private fun next() {
        val pack = queue.firstOrNull() ?: return say("added to ${label(picker.picked ?: NONE)}", "circle-check", "success")
        enable(this, pack)?.let { say(it, "triangle-alert", "error") } ?: say("asking WhatsApp to add ${pack.name}")
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        val pack = queue.removeFirstOrNull() ?: return
        if (result == RESULT_OK) {
            store.accepted(pack)
            next()
        } else {
            store.refused(pack)
            queue.clear()
            say("saved, ${enabled(data)}", "triangle-alert", "error")
        }
    }

    override fun onDestroy() {
        server?.close()
        super.onDestroy()
    }
}
