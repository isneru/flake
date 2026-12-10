package dev.neru.bare

import android.text.TextUtils
import android.text.format.DateFormat
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.LinearLayout
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

private fun days(due: Long) = ChronoUnit.DAYS.between(LocalDate.now(), Instant.ofEpochMilli(due).atZone(ZoneId.systemDefault()).toLocalDate())

private fun Home.dueText(due: Long, now: Long): String {
    if (due == 0L) return say("No date")
    val left = days(due)
    return when {
        due < now -> say("Overdue")
        left == 0L -> say("Today ") + DateFormat.format("HH:mm", due)
        left == 1L -> say("Tomorrow")
        left < 7 -> say(DateFormat.format("EEEE", due).toString())
        else -> say("In ${left} days")
    }
}

private fun urgency(due: Long, now: Long) = when {
    due == 0L -> "fgMuted"
    due < now || days(due) <= 1 -> "error"
    days(due) < 7 -> "accent"
    else -> "fgMuted"
}

private fun Home.kind(item: JSONObject): String {
    val parts = listOf(item.optString("course").uppercase(), cap(item.optString("kind")).toString())
    val total = item.optInt("total")
    return (parts + if (total > 0) listOf("${item.optInt("ticked")}/$total") else emptyList()).filter(String::isNotBlank).joinToString(", ")
}

private fun Home.dueRow(item: JSONObject, now: Long): LinearLayout {
    val due = item.optLong("due")
    return strip(
        column(
            line(15f, "fg", item.optString("title")).apply { typeface = heavy },
            line(12f, "fgMuted", kind(item)).below(2),
        ).apply { layoutParams = LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f) },
        text(13f, urgency(due, now), dueText(due, now)).after(12).apply { gravity = Gravity.END },
    )
}

fun Home.dueTile() {
    due.removeAllViews()
    val now = System.currentTimeMillis()
    val list = deadlineList()
    if (list.isEmpty()) {
        due.addView(strip(glyph("list-todo", "fgMuted", 18), text(14f, "fgMuted", say(if (deadlinesAt() == 0L) "Deadlines not synced yet" else "No deadlines")).after(12)))
        return
    }
    list.take(3).forEachIndexed { i, item -> due.addView(dueRow(item, now), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { if (i > 0) topMargin = dp(10) }) }
}

fun Home.deadlinesScreen(): Screen {
    val body = column()
    val reload = glyph("refresh-cw", "accent", 20)
    fun fill() {
        body.removeAllViews()
        busy(reload, syncing)
        val now = System.currentTimeMillis()
        val list = deadlineList()
        if (list.isEmpty()) {
            body.addView(empty("list-todo", say(if (deadlinesAt() == 0L) "Not synced with the PC yet" else "Nothing due")))
            return
        }
        val rows = list.map { item ->
            dueRow(item, now).apply {
                setPadding(0, dp(14), 0, dp(14))
                ((getChildAt(0) as LinearLayout).getChildAt(0) as android.widget.TextView).apply {
                    maxLines = 2
                    ellipsize = TextUtils.TruncateAt.END
                }
            }
        }
        body.addView(group(*rows.toTypedArray()).apply { layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT) })
        body.addView(
            text(12f, "fgMuted", say("Synced ") + DateFormat.format("HH:mm", deadlinesAt())).apply {
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
                setPadding(0, dp(16), 0, dp(8))
            },
        )
    }
    fill()
    return Screen("deadlines", surface(heading(say("Deadlines")), scroll(body), button(reload) { deadlines(true) }), ::fill)
}
