package dev.neru.bare

import android.app.Notification
import android.app.NotificationManager
import android.graphics.Color
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Base64
import org.json.JSONObject
import java.util.concurrent.Executors

private val DIGITS = Regex("[0-9]{4}|[0-9]{3}[- ][0-9]{3}")

class Listener : NotificationListenerService() {
    private val seen = LinkedHashMap<String, Long>()

    override fun onListenerConnected() {
        Inbox.start(this)
        changed?.invoke()
    }

    override fun onListenerDisconnected() {
        changed?.invoke()
    }

    override fun onNotificationPosted(notification: StatusBarNotification?) {
        changed?.invoke()
        notification?.let(::forward)
    }

    override fun onNotificationRemoved(notification: StatusBarNotification?) {
        changed?.invoke()
    }

    private fun forward(sbn: StatusBarNotification) {
        val note = sbn.notification
        if (sbn.isOngoing || !sbn.isClearable || note.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (sbn.packageName == packageName || sbn.packageName.startsWith("dev.neru.")) return
        if (note.category == Notification.CATEGORY_PROGRESS || note.category == Notification.CATEGORY_TRANSPORT) return
        val ranking = Ranking()
        if (currentRanking?.getRanking(sbn.key, ranking) == true && ranking.importance < NotificationManager.IMPORTANCE_DEFAULT) return
        val extras = note.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (!DIGITS.containsMatchIn(title) && !DIGITS.containsMatchIn(text)) return
        val now = System.currentTimeMillis()
        val id = "${sbn.key}\n$title\n$text"
        synchronized(seen) {
            seen.entries.removeIf { now - it.value > 600_000 }
            if (seen.put(id, now) != null) return
        }
        val app = runCatching { packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString() }.getOrDefault(sbn.packageName)
        val body = JSONObject().put("pkg", sbn.packageName).put("app", app).put("title", title.take(200)).put("text", text.take(1000))
        val context = applicationContext
        sender.execute {
            runCatching { body.put("icon", mask(sbn.packageName)) }
            runCatching { Link.run(context, "notify", body.toString().toByteArray()) }
        }
    }

    private fun mask(pkg: String): String {
        val icon = packageManager.getLaunchIntentForPackage(pkg)?.let(packageManager::getActivityIcon) ?: packageManager.getApplicationIcon(pkg)
        val map = pixels(icon)
        val bits = ByteArray(map.width * map.height / 8)
        for (i in 0 until map.width * map.height) {
            if (Color.alpha(map.getPixel(i % map.width, i / map.width)) > 0) bits[i / 8] = (bits[i / 8].toInt() or (128 shr i % 8)).toByte()
        }
        return Base64.encodeToString(bits, Base64.NO_WRAP)
    }

    companion object {
        var changed: (() -> Unit)? = null
        private val sender = Executors.newSingleThreadExecutor()
    }
}
