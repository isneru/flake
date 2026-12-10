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
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.view.View
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.GridLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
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
const val PER_PACK = 30
const val MIN_PACK = 3

class Pack(val id: String, val name: String, val stickers: List<String>, val version: String, val dir: File? = null)

fun strings(array: JSONArray) = (0 until array.length()).map { array.getString(it) }

fun bundled(context: Context): List<Pack> {
    val json = runCatching { JSONObject(context.assets.open("contents.json").bufferedReader().use { it.readText() }) }.getOrNull() ?: return emptyList()
    val packs = json.getJSONArray("packs")
    return (0 until packs.length()).map { i ->
        val pack = packs.getJSONObject(i)
        Pack(pack.getString("id"), pack.getString("name"), strings(pack.getJSONArray("stickers")), json.getString("version"))
    }
}

fun linksDir(context: Context) = File(context.filesDir, "links")

fun links(context: Context): List<Pack> {
    val file = File(linksDir(context), "links.json")
    if (!file.exists()) return emptyList()
    val packs = JSONObject(file.readText()).getJSONArray("packs")
    return (0 until packs.length()).map { i ->
        val pack = packs.getJSONObject(i)
        val id = pack.getString("id")
        Pack(id, pack.getString("name"), strings(pack.getJSONArray("stickers")), pack.getString("version"), File(linksDir(context), id))
    }
}

fun load(context: Context) = bundled(context) + links(context)

fun tray(sticker: File, out: File) {
    val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(sticker)) { decoder, _, _ ->
        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        decoder.setTargetSize(96, 96)
    }
    out.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
}

fun addLinks(context: Context, files: List<File>): Pack {
    val packs = links(context).toMutableList()
    files.forEach { file ->
        val last = packs.lastOrNull()?.takeIf { it.stickers.size < PER_PACK }
        val pack = last ?: (packs.size + 1).let { Pack("links$it", "Links $it", emptyList(), "0", File(linksDir(context), "links$it")) }
        val dir = pack.dir!!.apply { mkdirs() }
        val name = "${pack.stickers.size}.webp"
        file.copyTo(File(dir, name), overwrite = true)
        if (pack.stickers.isEmpty()) tray(file, File(dir, "tray.png"))
        val updated = Pack(pack.id, pack.name, pack.stickers + name, (pack.version.toInt() + 1).toString(), dir)
        if (last == null) packs += updated else packs[packs.lastIndex] = updated
    }
    val json = JSONObject().put(
        "packs",
        JSONArray(packs.map { JSONObject().put("id", it.id).put("name", it.name).put("version", it.version).put("stickers", JSONArray(it.stickers)) }),
    )
    val part = File(linksDir(context), "links.json.part")
    part.writeText(json.toString())
    part.renameTo(File(linksDir(context), "links.json"))
    return packs.last()
}

fun inWhatsApp(context: Context, pack: Pack): Boolean =
    runCatching {
        val uri = Uri.parse("content://com.whatsapp.provider.sticker_whitelist_check/is_whitelisted?authority=$AUTHORITY&identifier=${pack.id}")
        context.contentResolver.query(uri, null, null, null, null)?.use {
            it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow("result")) == 1
        } ?: false
    }.getOrDefault(false)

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

fun enabled(result: Int, data: Intent?) =
    if (result == Activity.RESULT_OK) "added" else data?.getStringExtra("validation_error") ?: "not added"

class Provider : ContentProvider() {
    private val bundled by lazy { bundled(requireContext()) }

    override fun onCreate() = true

    private fun packs() = (bundled + links(requireContext())).filter { it.stickers.size >= MIN_PACK }

    private fun pack(id: String) = packs().firstOrNull { it.id == id }

    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?): Cursor? {
        val path = uri.pathSegments
        return when {
            path == listOf("metadata") -> metadata(packs())
            path.size == 2 && path[0] == "metadata" -> metadata(listOfNotNull(pack(path[1])))
            path.size == 2 && path[0] == "stickers" -> stickers(pack(path[1]))
            else -> null
        }
    }

    private fun metadata(packs: List<Pack>) =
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
            packs.forEach { addRow(arrayOf<Any>(it.id, it.name, "neru", "tray.png", "", "", "", "", "", "", it.version, 0, 1)) }
        }

    private fun stickers(pack: Pack?) =
        MatrixCursor(arrayOf("sticker_file_name", "sticker_emoji", "sticker_accessibility_text")).apply {
            pack?.stickers?.forEach { addRow(arrayOf<Any>(it, "⭐", "")) }
        }

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor? {
        val path = uri.pathSegments
        if (path.size != 3 || path[0] != "stickers_asset") return null
        val pack = pack(path[1]) ?: return null
        if (path[2] != "tray.png" && path[2] !in pack.stickers) return null
        val dir = pack.dir ?: return requireContext().assets.openFd("${pack.id}/${path[2]}")
        val file = ParcelFileDescriptor.open(File(dir, path[2]), ParcelFileDescriptor.MODE_READ_ONLY)
        return AssetFileDescriptor(file, 0, AssetFileDescriptor.UNKNOWN_LENGTH)
    }

    override fun getType(uri: Uri): String? {
        val path = uri.pathSegments
        return when (path.firstOrNull()) {
            "metadata" -> if (path.size == 1) "vnd.android.cursor.dir/vnd.$AUTHORITY.metadata" else "vnd.android.cursor.item/vnd.$AUTHORITY.metadata"
            "stickers" -> "vnd.android.cursor.dir/vnd.$AUTHORITY.stickers"
            "stickers_asset" -> if (path.last().endsWith(".png")) "image/png" else "image/webp"
            else -> null
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()

    override fun delete(uri: Uri, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()

    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?): Int = throw UnsupportedOperationException()
}

fun source(context: Context, pack: Pack, name: String): ImageDecoder.Source =
    pack.dir?.let { ImageDecoder.createSource(File(it, name)) } ?: ImageDecoder.createSource(context.assets, "${pack.id}/$name")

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
    private var observer: ContentObserver? = null
    private val missing = ArrayDeque<Pair<Pack, Boolean>>()
    private val sent by lazy { getSharedPreferences("whatsapp", MODE_PRIVATE) }
    private var current: Pair<Pack, Boolean>? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        observer = Look(this).follow { build() }
        thread {
            val packs = load(this).filter { it.stickers.size >= MIN_PACK }.map { it to inWhatsApp(this, it) }
                .filter { (pack, added) -> !added || sent.getString(pack.id, null) != pack.version }
            runOnUiThread {
                missing.addAll(packs)
                next()
            }
        }
    }

    private fun next() {
        val next = missing.removeFirstOrNull() ?: return
        current = next
        if (enable(this, next.first) != null) missing.clear()
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        current?.let { (pack, added) -> if (added || result == RESULT_OK) sent.edit().putString(pack.id, pack.version).apply() }
        next()
    }

    override fun onResume() {
        super.onResume()
        build()
    }

    override fun onDestroy() {
        observer?.let(contentResolver::unregisterContentObserver)
        super.onDestroy()
    }

    private fun make(text: String) {
        if (text.isNotBlank()) startActivity(Intent(this, Share::class.java).putExtra(Intent.EXTRA_TEXT, text))
    }

    private fun build() = with(Look(this)) {
        val made = links(this@Main)
        val shipped = bundled(this@Main)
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
            background = if (oneui) pill("card") else frame()
            setPadding(dp(14), 0, dp(4), 0)
        }
        val checks = HashMap<String, ImageView>()
        val body = column(bar)
        fun section(title: String, packs: List<Pack>, empty: String?) {
            body.addView(
                line(if (oneui) 14f else 12f, "fgMuted", cap(title)).below(if (oneui) 24 else 18).apply {
                    if (oneui) typeface = heavy
                    setPadding(dp(if (oneui) 18 else 2), 0, 0, dp(if (oneui) 10 else 8))
                },
            )
            if (packs.isEmpty() && empty != null) body.addView(tile(text(13f, "fgMuted", empty)))
            packs.chunked(2).forEach { pair ->
                val row = LinearLayout(this@Main).apply {
                    isBaselineAligned = false
                    setPadding(0, 0, 0, dp(8))
                }
                pair.forEachIndexed { i, pack ->
                    val tray = ImageView(this@Main).apply {
                        layoutParams = LinearLayout.LayoutParams(dp(40), dp(40))
                        if (oneui) {
                            background = pill("bgAlt").apply { cornerRadius = dp(12).toFloat() }
                            clipToOutline = true
                        } else {
                            setBackgroundColor(color("bgAlt"))
                        }
                        setPadding(dp(4), dp(4), dp(4), dp(4))
                        runCatching { ImageDecoder.decodeBitmap(source(this@Main, pack, "tray.png")) }.getOrNull()?.let(::setImageBitmap)
                    }
                    val count = pack.stickers.size
                    val detail = if (count < MIN_PACK) "$count of $MIN_PACK, ${MIN_PACK - count} to go" else "$count stickers"
                    val check = glyph("circle-check", "accent", 14).apply { visibility = View.INVISIBLE }
                    checks[pack.id] = check
                    val card = press(tile(strip(tray, column(strip(line(15f, "fg", pack.name).apply { typeface = heavy }.grow(), check.after(6)), line(12f, "fgMuted", detail)).grow().after(12))), 0.97f) {
                        startActivity(Intent(this@Main, Browse::class.java).putExtra("pack", pack.id))
                    }
                    row.addView(card, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f).apply { if (i > 0) marginStart = dp(8) })
                }
                if (pair.size == 1) row.addView(View(this@Main), LinearLayout.LayoutParams(0, 0, 1f).apply { marginStart = dp(8) })
                body.addView(row)
            }
        }
        section("made on the phone", made, cap("share a link to Make sticker, or paste one above"))
        if (shipped.isNotEmpty()) section("from the laptop", shipped, null)
        val total = (made + shipped).sumOf { it.stickers.size }
        show(surface("stickers", null, scroll(body), line(12f, "fgMuted", "$total stickers").apply { if (oneui) setPadding(0, 0, dp(12), 0) }))
        for (i in 0 until body.childCount) rise(body.getChildAt(i), i)
        thread {
            val added = (made + shipped).filter { it.stickers.size >= MIN_PACK && inWhatsApp(this@Main, it) }.map { it.id }
            runOnUiThread { added.forEach { checks[it]?.visibility = View.VISIBLE } }
        }
    }
}

class Browse : Activity() {
    private lateinit var look: Look
    private lateinit var pack: Pack
    private lateinit var status: TextView
    private lateinit var badge: ImageView
    private lateinit var label: TextView

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        pack = load(this).firstOrNull { it.id == intent.getStringExtra("pack") } ?: return finish()
        look = Look(this)
        with(look) {
            status = text(13f, "fgMuted").apply { setPadding(dp(2), 0, dp(2), dp(8)) }
            badge = glyph("plus", "accent", 16)
            label = text(14f, "accent", if (oneui) "WhatsApp" else "whatsapp").after(6)
            val action = press(strip(badge, label).apply { if (oneui) { setPadding(dp(14), dp(8), dp(16), dp(8)); background = pill("accent").apply { setColor(fill("accent", 0x26)) } } else setPadding(dp(12), dp(10), dp(4), dp(10)) }, 0.9f) {
                enable(this@Browse, pack)?.let(::say)
            }
            if (pack.stickers.size < MIN_PACK) {
                action.visibility = View.GONE
                say("WhatsApp takes a pack at $MIN_PACK stickers, this one has ${pack.stickers.size}")
            } else {
                status.visibility = View.GONE
            }
            val size = cell(this@Browse, this, 4)
            val grid = GridLayout(this@Browse).apply { columnCount = 4 }
            pack.stickers.forEachIndexed { i, name ->
                grid.addView(sticker(this@Browse, source(this@Browse, pack, name), size).also { rise(it, i) })
            }
            show(surface(pack.name, "arrow-left", scroll(column(status, grid)), action))
            thread {
                val added = pack.stickers.size >= MIN_PACK && inWhatsApp(this@Browse, pack)
                runOnUiThread { if (added) added() }
            }
        }
    }

    private fun say(text: String) {
        status.visibility = View.VISIBLE
        status.text = look.cap(text)
    }

    private fun added() {
        look.mark(badge, "circle-check", "accent")
        label.text = look.cap("added")
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        if (result == RESULT_OK) {
            added()
            status.visibility = View.GONE
        } else {
            say(enabled(result, data))
        }
    }
}

class Share : Activity() {
    private lateinit var look: Look
    private lateinit var state: ImageView
    private lateinit var status: TextView
    private lateinit var grid: GridLayout
    private lateinit var add: TextView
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
        with(look) {
            state = glyph("sticker", "accent", 18)
            status = line(14f, "fg")
            size = cell(this@Share, this, 3)
            grid = GridLayout(this@Share).apply { columnCount = 3 }
            add = text(15f, if (oneui) "bgDim" else "accent", cap("add")).apply {
                gravity = android.view.Gravity.CENTER
                background = if (oneui) pill("accent") else frame()
                if (oneui) typeface = heavy
                setPadding(dp(14), dp(14), dp(14), dp(14))
                visibility = View.GONE
                alpha = 0.4f
                isEnabled = false
            }
            press(add, 0.97f) { keep(chosen.sortedBy { received.indexOf(it) }) }
            val head = tile(strip(state, status.grow().after(10)), line(12f, "fgMuted", url ?: "").apply { ellipsize = android.text.TextUtils.TruncateAt.MIDDLE }.below(6))
            show(surface("make sticker", "x", scroll(column(head, grid.below(4), add.below(if (oneui) 16 else 8)))))
            rise(head, 0)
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
        if (kind != "sticker") return kind to parts[1].substringAfter(" ", "")
        val file = File(incoming, "${System.nanoTime()}.webp")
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
                received.size == 1 -> keep(received)
                received.size > 1 -> {
                    say("pick the ones to keep")
                    add.visibility = View.VISIBLE
                    look.rise(add, 0)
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
            add.isEnabled = chosen.isNotEmpty()
            add.alpha = if (chosen.isEmpty()) 0.4f else 1f
            add.text = cap(if (chosen.isEmpty()) "add" else "add ${chosen.size}")
        }
        grid.addView(view)
        rise(view, 0)
        say("${received.size} ready", working = true)
    }

    private fun keep(files: List<File>) {
        add.isEnabled = false
        add.alpha = 0.4f
        for (i in 0 until grid.childCount) grid.getChildAt(i).isClickable = false
        val pack = addLinks(this, files)
        when {
            pack.stickers.size < MIN_PACK -> say("saved to ${pack.name}, ${MIN_PACK - pack.stickers.size} more before WhatsApp takes it", "circle-check", "success")
            inWhatsApp(this, pack) -> say("added to ${pack.name}", "circle-check", "success")
            else -> enable(this, pack)?.let { say(it, "triangle-alert", "error") } ?: say("asking WhatsApp to add ${pack.name}")
        }
    }

    override fun onActivityResult(request: Int, result: Int, data: Intent?) {
        if (result == RESULT_OK) say("added to WhatsApp", "circle-check", "success") else say(enabled(result, data), "triangle-alert", "error")
    }

    override fun onDestroy() {
        server?.close()
        super.onDestroy()
    }
}
