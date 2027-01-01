package com.kharcha.kharcha

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject

/**
 * Bill reminders. The app hands over the whole list each time it changes; it is
 * kept here so that reminders still come when the app is not running. Only one
 * alarm is ever set, for the earliest one left.
 */
object Reminders {
    const val OPENED = "opened_bill"
    private const val CHANNEL = "bills"
    private const val LIST = "list"

    private fun store(context: Context) =
        context.getSharedPreferences("bill_reminders", Context.MODE_PRIVATE)

    private fun load(context: Context): List<JSONObject> {
        val all = JSONArray(store(context).getString(LIST, "[]"))
        return List(all.length()) { all.getJSONObject(it) }
    }

    private fun save(context: Context, list: List<JSONObject>) =
        store(context).edit().putString(LIST, JSONArray(list).toString()).commit()

    /** Replaces the list. Whatever is showing was just seen in the app, or is out of date. */
    fun set(context: Context, list: List<Map<String, Any>>) {
        save(context, list.map { JSONObject(it) })
        NotificationManagerCompat.from(context).cancelAll()
        arm(context)
    }

    /** Shows what has come due, drops it, and sets the alarm for the next. */
    fun catchUp(context: Context) {
        val now = System.currentTimeMillis()
        val (due, ahead) = load(context).partition { it.getLong("at") <= now }
        due.filter { now < it.getLong("until") }.forEach { show(context, it) }
        save(context, ahead)
        arm(context)
    }

    private fun arm(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val intent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val next = load(context).minOfOrNull { it.getLong("at") }
        if (next == null) {
            alarms.cancel(intent)
        } else {
            // May come up to an hour late. Exact alarms need a permission that
            // bills do not justify.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
        }
    }

    private fun show(context: Context, reminder: JSONObject) {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    "Bill reminders",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val billId = reminder.getString("billId")
        val open = PendingIntent.getActivity(
            context,
            // Android tells two of these apart by this number, not by the extra.
            billId.hashCode(),
            Intent(context, MainActivity::class.java)
                .putExtra(OPENED, billId)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // Tagged by bill, so "due today" takes the place of "due tomorrow".
        manager.notify(
            billId,
            0,
            NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setColor(0xFF3B40F2.toInt())
                .setContentTitle(reminder.getString("title"))
                .setContentText(reminder.getString("body"))
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
    }
}

/** Runs at each alarm, and after a restart or an update, which both clear alarms. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Reminders.catchUp(context)
}
