package dev.neru.vela

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

private const val KEEP = 30 * 86_400_000L

class Shots(context: Context) {
    private val pages = File(context.cacheDir, "thumbs").apply { mkdirs() }
    private val icons = File(context.cacheDir, "icons").apply { mkdirs() }
    private val cache = LruCache<String, Bitmap>(96)
    private val main = Handler(Looper.getMainLooper())
    private val disk = Executors.newSingleThreadExecutor()

    init {
        disk.execute {
            val old = System.currentTimeMillis() - KEEP
            listOf(pages, icons).flatMap { it.listFiles().orEmpty().toList() }.filter { it.lastModified() < old }.forEach(File::delete)
        }
    }

    private fun name(key: String) = MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).take(16).joinToString("") { "%02x".format(it) }

    private fun page(url: String) = File(pages, name(url))

    private fun icon(url: String) = File(icons, name(Adblock.host(url)))

    private fun keep(file: File, image: Bitmap, format: Bitmap.CompressFormat) {
        cache.put(file.path, image)
        disk.execute {
            val tmp = File(file.path + ".part")
            tmp.outputStream().use { image.compress(format, 80, it) }
            tmp.renameTo(file)
        }
    }

    private fun load(file: File, show: (Bitmap) -> Unit) {
        cache.get(file.path)?.let { return show(it) }
        disk.execute {
            val image = BitmapFactory.decodeFile(file.path) ?: return@execute
            main.post {
                cache.put(file.path, image)
                show(image)
            }
        }
    }

    fun keepPage(url: String, image: Bitmap) = keep(page(url), image, Bitmap.CompressFormat.JPEG)

    fun keepIcon(url: String, image: Bitmap) {
        if (Adblock.host(url).isNotEmpty()) keep(icon(url), image, Bitmap.CompressFormat.PNG)
    }

    fun loadPage(url: String, show: (Bitmap) -> Unit) = load(page(url), show)

    fun loadIcon(url: String, show: (Bitmap) -> Unit) = load(icon(url), show)

    fun pageFile(url: String) = page(url).takeIf(File::exists)

    fun iconFile(url: String) = icon(url).takeIf(File::exists)

    fun forget(url: String) {
        val file = page(url)
        cache.remove(file.path)
        disk.execute { file.delete() }
    }

    fun clear(since: Long) {
        cache.evictAll()
        disk.execute {
            listOf(pages, icons).flatMap { it.listFiles().orEmpty().toList() }.filter { it.lastModified() >= since }.forEach(File::delete)
        }
    }
}
