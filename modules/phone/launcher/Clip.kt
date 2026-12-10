package dev.neru.bare

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

private const val LIMIT = 32 shl 20
private val IMAGE = Regex("image/[a-z0-9.+-]+")

private class Payload(val command: String, val bytes: ByteArray?, val problem: String)

private fun take(context: Context, text: String?, uri: Uri?): Payload {
    if (uri != null) {
        val type = context.contentResolver.getType(uri)?.lowercase()
        if (type == null || !IMAGE.matches(type)) return Payload("", null, "Only text or images")
        val bytes = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readNBytes(LIMIT + 1) } }.getOrNull()
            ?: return Payload("", null, "Could not read the image")
        if (bytes.size > LIMIT) return Payload("", null, "Image too large")
        return Payload("clip $type", bytes, "")
    }
    if (text.isNullOrBlank()) return Payload("", null, "Nothing copied")
    return Payload("clip", text.toByteArray(), "")
}

private fun send(context: Context, payload: Payload): String {
    if (payload.bytes == null) return payload.problem
    return if (runCatching { Link.run(context, payload.command, payload.bytes) == "ok" }.getOrDefault(false)) "Sent" else "PC out of reach"
}

private fun item(clip: ClipData?): ClipData.Item? = clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)

class ClipTile : TileService() {
    override fun onStartListening() {
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            subtitle = status
            updateTile()
        }
    }

    override fun onClick() {
        val intent = Intent(this, Clip::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
    }

    companion object {
        var status = ""
    }
}

class Clip : Activity() {
    private var read = false

    override fun onWindowFocusChanged(focused: Boolean) {
        super.onWindowFocusChanged(focused)
        if (!focused || read) return
        read = true
        val found = item(getSystemService(ClipboardManager::class.java).primaryClip)
        val uri = found?.uri
        val text = if (uri == null) found?.coerceToText(this)?.toString() else null
        val context = applicationContext
        val payload = take(context, text, uri)
        finish()
        Thread {
            ClipTile.status = send(context, payload)
            TileService.requestListeningState(context, ComponentName(context, ClipTile::class.java))
        }.start()
    }
}

class ToClip : Activity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        val uri = intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        val context = applicationContext
        val payload = take(context, text, uri)
        finish()
        Thread {
            val result = send(context, payload)
            if (result != "Sent") {
                val notes = context.getSystemService(NotificationManager::class.java)
                notes.createNotificationChannel(NotificationChannel("link", "PC link", NotificationManager.IMPORTANCE_DEFAULT))
                notes.notify(
                    8,
                    Notification.Builder(context, "link")
                        .setSmallIcon(android.R.drawable.stat_notify_error)
                        .setContentTitle("Not copied to the PC")
                        .setContentText(result)
                        .setTimeoutAfter(10_000)
                        .build(),
                )
            }
        }.start()
    }
}
