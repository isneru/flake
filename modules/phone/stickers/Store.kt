package dev.neru.stickers

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

fun strings(array: JSONArray) = (0 until array.length()).map { array.getString(it) }

fun sound(sticker: File) = File(sticker.parentFile, sticker.name.removeSuffix(".webp") + ".opus")

class Store(private val context: Context) {
    private val dir = File(context.filesDir, "stickers")
    private val file = File(context.filesDir, "store.json")
    private val sent = context.getSharedPreferences("whatsapp", Context.MODE_PRIVATE)
    private val refused = context.getSharedPreferences("refused", Context.MODE_PRIVATE)
    private val bundled = runCatching {
        strings(JSONObject(context.assets.open("contents.json").bufferedReader().use { it.readText() }).getJSONArray("stickers"))
    }.getOrDefault(emptyList())
    private val made = mutableListOf<String>()
    val names = mutableListOf<String>()
    val of = mutableMapOf<String, String>()
    var layout = listOf<Pack>()
        private set

    val all get() = made.asReversed() + bundled

    init {
        if (file.exists()) restore(file.readText()) else migrate()
    }

    fun snapshot(): String = JSONObject()
        .put("categories", JSONArray(names))
        .put("of", JSONObject(of.toMap()))
        .put("made", JSONArray(made))
        .put(
            "layout",
            JSONArray(layout.map { JSONObject().put("id", it.id).put("category", it.category).put("number", it.number).put("retired", it.retired).put("stickers", JSONArray(it.stickers)) }),
        ).toString()

    fun restore(text: String) {
        val json = JSONObject(text)
        names.clear()
        names += strings(json.getJSONArray("categories"))
        made.clear()
        made += strings(json.getJSONArray("made"))
        of.clear()
        json.getJSONObject("of").let { map -> map.keys().forEach { of[it] = map.getString(it) } }
        val packs = json.getJSONArray("layout")
        layout = (0 until packs.length()).map { i ->
            val pack = packs.getJSONObject(i)
            Pack(pack.getString("id"), pack.getString("category"), pack.getInt("number"), strings(pack.getJSONArray("stickers")), pack.getBoolean("retired"))
        }
    }

    fun save() {
        val part = File(context.filesDir, "store.json.part")
        part.writeText(snapshot())
        part.renameTo(file)
    }

    private fun migrate() {
        val links = File(context.filesDir, "links")
        val index = File(links, "links.json")
        if (index.exists()) {
            val packs = JSONObject(index.readText()).getJSONArray("packs")
            for (i in 0 until packs.length()) {
                val pack = packs.getJSONObject(i)
                strings(pack.getJSONArray("stickers")).forEach { take(File(File(links, pack.getString("id")), it), true) }
            }
        }
        layout = sent.all.keys.filter { inWhatsApp(it) }.map { Pack(it, NONE, 0, emptyList(), true) }
        save()
    }

    private fun take(sticker: File, audible: Boolean): String {
        dir.mkdirs()
        val id = digest(sticker.readBytes())
        sticker.copyTo(File(dir, "$id.webp"), overwrite = true)
        if (audible && sound(sticker).exists()) sound(sticker).copyTo(File(dir, "$id.opus"), overwrite = true)
        if (id !in made) made += id
        return id
    }

    fun add(files: List<File>, audible: Boolean, category: String): List<String> {
        val ids = files.map { take(it, audible) }
        ids.forEach { put(it, category) }
        save()
        return ids
    }

    fun put(id: String, category: String) {
        if (category == NONE) of.remove(id) else of[id] = category
    }

    fun within(category: String) = all.filter { (of[it] ?: NONE) == category }

    fun rename(from: String, to: String) {
        names[names.indexOf(from)] = to
        of.replaceAll { _, category -> if (category == from) to else category }
        layout = layout.map { if (it.category == from) it.copy(category = to) else it }
    }

    fun delete(category: String) {
        names -= category
        of.values.removeAll { it == category }
    }

    fun made(id: String) = File(dir, "$id.webp").takeIf { it.exists() }

    fun audio(id: String) = File(dir, "$id.opus").takeIf { it.exists() }

    fun source(id: String): ImageDecoder.Source =
        made(id)?.let { ImageDecoder.createSource(it) } ?: ImageDecoder.createSource(context.assets, "stickers/$id.webp")

    fun tray(pack: Pack) = File(context.filesDir, "trays/${pack.id}.png")

    fun version(pack: Pack) = digest((listOf(pack.name, refused.getInt(pack.id, 0)) + pack.stickers.map { if (audio(it) == null) it else "$it+" }).joinToString("\n").toByteArray())

    fun served(): List<Pack> {
        val known = all.toSet()
        return layout.map { pack -> pack.copy(stickers = pack.stickers.filter { it in known }) }.filter { it.stickers.size >= MIN_PACK }
    }

    fun planned() = plan(all, of, names, layout)

    fun pending(packs: List<Pack>) = packs.filter { pack ->
        val there = inWhatsApp(pack.id)
        if (pack.retired) there else !there || sent.getString(pack.id, null) != version(pack)
    }

    fun publish() {
        layout = planned().filter { !it.retired || inWhatsApp(it.id) }
        layout.forEach { pack ->
            val bitmap = ImageDecoder.decodeBitmap(source(pack.stickers.first())) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSize(96, 96)
            }
            tray(pack).apply { parentFile?.mkdirs() }.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        save()
    }

    fun accepted(pack: Pack) = sent.edit().putString(pack.id, version(pack)).apply()

    fun refused(pack: Pack) = refused.edit().putInt(pack.id, refused.getInt(pack.id, 0) + 1).apply()

    private fun inWhatsApp(id: String): Boolean =
        runCatching {
            val uri = Uri.parse("content://com.whatsapp.provider.sticker_whitelist_check/is_whitelisted?authority=$AUTHORITY&identifier=$id")
            context.contentResolver.query(uri, null, null, null, null)?.use {
                it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow("result")) == 1
            } ?: false
        }.getOrDefault(false)
}
