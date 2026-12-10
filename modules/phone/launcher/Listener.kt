package dev.neru.bare

import android.app.Notification
import android.app.NotificationManager
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject
import java.util.concurrent.Executors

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
        if (title.isBlank() && text.isBlank()) return
        val now = System.currentTimeMillis()
        val id = "${sbn.key}\n$title\n$text"
        synchronized(seen) {
            seen.entries.removeIf { now - it.value > 600_000 }
            if (seen.put(id, now) != null) return
        }
        val app = runCatching { packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString() }.getOrDefault(sbn.packageName)
        val body = JSONObject().put("pkg", sbn.packageName).put("app", app).put("title", title.take(200)).put("text", text.take(1000))
        val context = applicationContext
        sender.execute { runCatching { Link.run(context, "notify", body.toString().toByteArray()) } }
    }

    companion object {
        var changed: (() -> Unit)? = null
        private val sender = Executors.newSingleThreadExecutor()
    }
}
