package dev.neru.vela

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Base64

data class Entry(val title: String, val url: String, val kind: String)

data class Due(val course: String, val title: String, val at: Long)

data class Site(val host: String, val url: String)

class Engine(val name: String, val query: String, val url: String)

data class Visit(val url: String, val title: String, val atime: Long)

private const val SCORE = "visits * 1.0 / (1 + max(strftime('%s','now') - atime, 0) / 604800.0)"

fun origin(url: String): String = Uri.parse(url).let { "${it.scheme}://${it.authority}" }

private fun like(text: String) = text.replace(Regex("[\\\\%_]")) { "\\" + it.value }

class Store(private val context: Context) : SQLiteOpenHelper(context, "history.db", null, 1) {
    private val prefs = context.getSharedPreferences("vela", Context.MODE_PRIVATE)
    private val synced = File(context.filesDir, "sync.json")

    var quickmarks: List<Pair<String, String>> = emptyList()
        private set
    var bookmarks: List<Pair<String, String>> = emptyList()
        private set
    var light: Set<String> = emptySet()
        private set
    var due: List<Due> = emptyList()
        private set
    var start: Map<String, ByteArray> = emptyMap()
        private set
    var files: Map<String, ByteArray> = emptyMap()
        private set
    private var data = JSONObject()
    private val engines = context.assets.open("bindings.json").bufferedReader().use { JSONObject(it.readText()).getJSONObject("search") }
    var allowed: Set<String> = prefs.getStringSet("allowed", emptySet())!!.toSet()
        private set

    init {
        load()
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE history (url TEXT PRIMARY KEY, title TEXT NOT NULL, atime INTEGER NOT NULL, visits INTEGER NOT NULL DEFAULT 1)")
        db.execSQL("CREATE INDEX history_atime ON history (atime)")
    }

    override fun onUpgrade(db: SQLiteDatabase, old: Int, new: Int) = Unit

    fun load() {
        data = runCatching { JSONObject(synced.readText()) }.getOrNull() ?: return
        fun pairs(key: String) = data.optJSONArray(key)?.let { list ->
            (0 until list.length()).mapNotNull { list.optJSONArray(it)?.let { p -> p.optString(0) to p.optString(1) } }
        }.orEmpty()
        quickmarks = pairs("quickmarks")
        bookmarks = pairs("bookmarks")
        light = data.optJSONArray("light")?.let { list -> (0 until list.length()).map(list::optString).toSet() }.orEmpty()
        due = data.optJSONArray("deadlines")?.let { list ->
            (0 until list.length()).map { list.getJSONObject(it) }.map { Due(it.optString("course"), it.optString("title"), it.optLong("due")) }
        }.orEmpty()
        fun blobs(key: String) = data.optJSONObject(key)?.let { o -> o.keys().asSequence().associateWith { Base64.getDecoder().decode(o.getString(it)) } }.orEmpty()
        val fresh = blobs("start")
        if (fresh.keys != start.keys || fresh.any { !it.value.contentEquals(start[it.key]) }) start = fresh
        files = blobs("files")
    }

    fun save(data: JSONObject) {
        val tmp = File(synced.path + ".tmp")
        tmp.writeText(data.toString())
        tmp.renameTo(synced)
        load()
    }

    private fun keep() {
        fun pairs(list: List<Pair<String, String>>) = JSONArray(list.map { JSONArray(listOf(it.first, it.second)) })
        save(data.put("quickmarks", pairs(quickmarks)).put("bookmarks", pairs(bookmarks)).put("light", JSONArray(light.toList())))
    }

    @Synchronized
    private fun queue(change: JSONObject) {
        prefs.edit().putString("pending", JSONArray(pending().map(JSONObject::toString) + change.toString()).toString()).apply()
    }

    fun pending(): List<JSONObject> = runCatching {
        val list = JSONArray(prefs.getString("pending", "[]"))
        (0 until list.length()).map { JSONObject(list.getString(it)) }
    }.getOrDefault(emptyList())

    @Synchronized
    fun sent(count: Int) {
        prefs.edit().putString("pending", JSONArray(pending().drop(count).map(JSONObject::toString)).toString()).apply()
    }

    fun bookmarked(url: String) = bookmarks.any { it.first == url }

    fun toggleBookmark(url: String, title: String): Boolean {
        val adding = !bookmarked(url)
        bookmarks = bookmarks.filter { it.first != url } + if (adding) listOf(url to title) else emptyList()
        keep()
        queue(JSONObject().put("kind", "bookmark").put("op", if (adding) "add" else "remove").put("url", url).put("title", title))
        return adding
    }

    fun setQuickmark(name: String, url: String) {
        quickmarks = quickmarks.filter { it.first != name } + (name to url)
        keep()
        queue(JSONObject().put("kind", "quickmark").put("op", "add").put("name", name).put("url", url))
    }

    fun dropQuickmark(name: String) {
        val url = mark(name) ?: return
        quickmarks = quickmarks.filter { it.first != name }
        keep()
        queue(JSONObject().put("kind", "quickmark").put("op", "remove").put("name", name).put("url", url))
    }

    var stamp: Long
        get() = prefs.getLong("adblock", 0)
        set(value) = prefs.edit().putLong("adblock", value).apply()

    var syncedAt: Long
        get() = prefs.getLong("synced", 0)
        set(value) = prefs.edit().putLong("synced", value).apply()

    fun toggleAllowed(host: String) {
        allowed = if (host in allowed) allowed - host else allowed + host
        prefs.edit().putStringSet("allowed", allowed).apply()
    }

    fun toggleLight(host: String) {
        val adding = host !in light
        light = if (adding) light + host else light - host
        keep()
        queue(JSONObject().put("kind", "light").put("op", if (adding) "add" else "remove").put("url", host))
    }

    private fun json(key: String) = runCatching { JSONObject(prefs.getString(key, null)!!) }.getOrDefault(JSONObject())

    private fun list(key: String) = runCatching { JSONArray(prefs.getString(key, null)!!) }.getOrDefault(JSONArray())

    private fun put(key: String, value: Any) = prefs.edit().putString(key, value.toString()).apply()

    fun zoom(host: String) = json("zooms").optInt(host, 100)

    fun zoom(host: String, percent: Int) = put("zooms", json("zooms").apply { if (percent == 100) remove(host) else put(host, percent) })

    fun permissions(origin: String): Map<String, Boolean> {
        val site = json("permissions").optJSONObject(origin) ?: return emptyMap()
        return site.keys().asSequence().associateWith(site::getBoolean)
    }

    fun remember(origin: String, kind: String, answer: Boolean?) = put("permissions", json("permissions").apply {
        val site = optJSONObject(origin) ?: JSONObject()
        if (answer == null) site.remove(kind) else site.put(kind, answer)
        if (site.length() == 0) remove(origin) else put(origin, site)
    })

    fun closed(): List<Pair<String, String>> = list("closed").let { l -> (0 until l.length()).map { l.getJSONArray(it) }.map { it.getString(0) to it.getString(1) } }

    private fun closed(rows: List<Pair<String, String>>) = put("closed", JSONArray(rows.take(12).map { JSONArray(listOf(it.first, it.second)) }))

    fun addClosed(title: String, url: String) {
        if (url.startsWith("http")) closed(listOf(title to url) + closed().filter { it.second != url })
    }

    fun dropClosed(at: Int) = closed(closed().filterIndexed { i, _ -> i != at })

    fun dropClosed() = closed(emptyList())

    var adopted: Boolean
        get() = prefs.getBoolean("adopted", false)
        set(value) = prefs.edit().putBoolean("adopted", value).apply()

    fun engine(text: String): Engine? {
        val match = Regex("^(\\S+)\\s+(\\S.*)$").find(text.trim()) ?: return null
        val entry = engines.optString(match.groupValues[1]).ifEmpty { return null }
        val query = match.groupValues[2]
        return Engine(entry.substringBeforeLast(' '), query, entry.substringAfterLast(' ') + Uri.encode(query))
    }

    private fun sites(where: String, vararg args: String): List<Site> {
        val scores = mutableMapOf<Site, Double>()
        readableDatabase.rawQuery("SELECT url, $SCORE AS score FROM history WHERE $where ORDER BY score DESC LIMIT 600", args).use {
            while (it.moveToNext()) {
                val url = Uri.parse(it.getString(0))
                val host = url.host ?: continue
                scores.merge(Site(host.removePrefix("www."), "${url.scheme}://${url.authority}/"), it.getDouble(1), Double::plus)
            }
        }
        return scores.entries.sortedByDescending { it.value }.map { it.key }.distinctBy { it.host }
    }

    fun topSites(limit: Int) = sites("1").take(limit)

    fun siteFor(text: String): Site? {
        val start = text.lowercase().removePrefix("www.")
        if (start.length < 2 || start.contains(Regex("\\s"))) return null
        return sites("url LIKE ? ESCAPE '\\' OR url LIKE ? ESCAPE '\\'", "http%://${like(start)}%", "http%://www.${like(start)}%").firstOrNull { it.host.startsWith(start) }
    }

    fun mark(name: String) = quickmarks.firstOrNull { it.first == name }?.second

    fun visit(url: String, title: String) {
        if (!url.startsWith("http")) return
        val db = writableDatabase
        val values = ContentValues().apply {
            put("url", url)
            put("title", title)
            put("atime", System.currentTimeMillis() / 1000)
        }
        if (db.insertWithOnConflict("history", null, values, SQLiteDatabase.CONFLICT_IGNORE) == -1L) {
            db.execSQL("UPDATE history SET title = CASE WHEN ? = '' THEN title ELSE ? END, atime = ?, visits = visits + 1 WHERE url = ?", arrayOf(title, title, values.getAsLong("atime"), url))
        }
    }

    fun title(url: String, title: String) {
        if (title.isBlank()) return
        writableDatabase.execSQL("UPDATE history SET title = ? WHERE url = ?", arrayOf(title, url))
    }

    fun suggest(text: String, limit: Int = 8): List<Entry> {
        val query = text.trim().lowercase()
        val out = mutableListOf<Entry>()
        val words = query.split(Regex("\\s+")).filter(String::isNotEmpty)
        fun hits(vararg fields: String) = words.all { word -> fields.any { it.lowercase().contains(word) } }
        quickmarks.filter { it.second.startsWith("http") }.filter { query.isEmpty() || it.first.startsWith(query) || hits(it.first, it.second) }
            .forEach { out += Entry(it.first, it.second, "quickmark") }
        bookmarks.filter { query.isNotEmpty() && hits(it.first, it.second) }.take(4)
            .forEach { out += Entry(it.second.ifEmpty { it.first }, it.first, "bookmark") }
        if (query.isNotEmpty()) {
            val clause = words.joinToString(" AND ") { "(url LIKE ? OR title LIKE ?)" }
            val args = words.flatMap { listOf("%$it%", "%$it%") }.toTypedArray()
            readableDatabase.rawQuery("SELECT url, title FROM history WHERE $clause ORDER BY $SCORE DESC LIMIT $limit", args).use {
                while (it.moveToNext()) out += Entry(it.getString(1), it.getString(0), "history")
            }
        }
        return out.distinctBy { it.url.trimEnd('/') }.take(limit + 4)
    }

    fun history(text: String, limit: Int = 300): List<Visit> {
        val words = text.trim().lowercase().split(Regex("\\s+")).filter(String::isNotEmpty)
        val clause = words.joinToString(" AND ") { "(url LIKE ? OR title LIKE ?)" }.ifEmpty { "1" }
        val args = words.flatMap { listOf("%$it%", "%$it%") }.toTypedArray()
        val out = mutableListOf<Visit>()
        readableDatabase.rawQuery("SELECT url, title, atime FROM history WHERE $clause ORDER BY atime DESC LIMIT $limit", args).use {
            while (it.moveToNext()) out += Visit(it.getString(0), it.getString(1), it.getLong(2))
        }
        return out
    }

    fun forget(url: String) {
        writableDatabase.delete("history", "url = ?", arrayOf(url))
    }

    fun clear(since: Long) {
        writableDatabase.delete("history", "atime >= ?", arrayOf(since.toString()))
    }

    fun session(): JSONObject? = runCatching { JSONObject(prefs.getString("session", null)!!) }.getOrNull()

    fun session(tabs: JSONArray, current: Int) {
        prefs.edit().putString("session", JSONObject().put("tabs", tabs).put("current", current).toString()).apply()
    }
}
