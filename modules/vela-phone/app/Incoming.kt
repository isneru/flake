package dev.neru.vela

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import org.json.JSONObject

class Incoming : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val tab = runCatching { JSONObject(intent.getStringExtra("tab").orEmpty()) }.getOrNull() ?: return
        val url = tab.optString("url")
        if (!url.startsWith("http://") && !url.startsWith("https://")) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel("tabs", "Tabs from your PC", NotificationManager.IMPORTANCE_HIGH))
        val open = Intent(Intent.ACTION_VIEW, Uri.parse(url), context, Main::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val glyph = context.resources.getIdentifier("glyph", "drawable", context.packageName)
        val notification = Notification.Builder(context, "tabs")
            .setSmallIcon(Icon.createWithResource(context, glyph))
            .setColor(shade(theme(context), "accent", 0))
            .setContentTitle(tab.optString("title").ifBlank { Uri.parse(url).host ?: url })
            .setContentText(url)
            .setSubText("From your PC")
            .setContentIntent(PendingIntent.getActivity(context, url.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .setAutoCancel(true)
            .build()
        manager.notify(url, 0, notification)
    }
}
