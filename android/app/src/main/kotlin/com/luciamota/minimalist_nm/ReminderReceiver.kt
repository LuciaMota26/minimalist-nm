package com.luciamota.minimalist_nm

import android.Manifest
import android.app.*
import android.content.*
import android.os.Build
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.plugin.common.MethodChannel
import java.time.*

private const val CHANNEL = "daily_logs"
private const val FIRE = "com.luciamota.minimalist_nm.LOG_REMINDER"
private val slots = mapOf("weight" to 380, "breakfast" to 400, "brunch" to 440, "lunch" to 900, "dinner" to 1260)

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val alarms = DailyAlarms(context)
        if (intent.action == FIRE) {
            val slot = intent.getStringExtra("slot") ?: return
            if (slot in slots) alarms.deliver(slot, intent.getStringExtra("day"))
        } else alarms.refresh(force = true)
    }
}

private class DailyAlarms(private val context: Context) {
    private val prefs = context.getSharedPreferences("daily_logs", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    init {
        notifications.createNotificationChannel(NotificationChannel(
            CHANNEL, "Weight and meals", NotificationManager.IMPORTANCE_DEFAULT
        ))
    }
    private fun allowed() = notifications.areNotificationsEnabled() &&
        notifications.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE

    private fun enabled(slot: String) = prefs.getBoolean("enabled.$slot", true)
    private fun minute(slot: String) = prefs.getInt("time.$slot", slots.getValue(slot))
    private fun complete(slot: String, date: LocalDate) = prefs.getBoolean("done.$date.$slot", false)
    private fun id(slot: String) = 1500 + slots.keys.indexOf(slot)
    private fun alarm(slot: String, day: String) = PendingIntent.getBroadcast(
        context, id(slot), Intent(context, ReminderReceiver::class.java)
            .setAction(FIRE).putExtra("slot", slot).putExtra("day", day),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    fun state(): Map<String, Any> = mapOf(
        "allowed" to allowed(), "started" to prefs.getBoolean("started", false),
        "times" to slots.keys.associateWith { minute(it) },
        "enabled" to slots.keys.associateWith { enabled(it) }
    )

    fun start() {
        prefs.edit().putBoolean("started", true).apply()
        refresh()
    }

    fun configure(slot: String, time: Int, active: Boolean) {
        require(slot in slots && time in 0..1439)
        prefs.edit().putInt("time.$slot", time).putBoolean("enabled.$slot", active).apply()
        schedule(slot, true)
    }

    fun update(day: String, flags: Map<String, Boolean>) {
        val date = LocalDate.parse(day)
        val today = LocalDate.now()
        if (date.isBefore(today.minusDays(2)) || date.isAfter(today.plusDays(2))) return
        for ((slot, value) in flags) {
            if (slot !in slots || complete(slot, date) == value) continue
            prefs.edit().putBoolean("done.$day.$slot", value).apply()
            if (value) notifications.cancel(day, id(slot))
            if (date == today || date == today.plusDays(1)) schedule(slot, false)
        }
    }

    fun refresh(force: Boolean = false) {
        val oldest = LocalDate.now().minusDays(2).toString()
        val editor = prefs.edit()
        for (key in prefs.all.keys) {
            if (key.startsWith("done.") && key.substringAfter('.').substringBefore('.') < oldest) editor.remove(key)
        }
        editor.apply()
        for (slot in slots.keys) schedule(slot, force)
    }

    private fun schedule(slot: String, force: Boolean) {
        val now = ZonedDateTime.now()
        val today = now.toLocalDate()
        val key = "due.$slot"
        val previous = prefs.getLong(key, 0)
        if (!prefs.getBoolean("started", false) || !allowed() || !enabled(slot)) {
            manager.cancel(alarm(slot, ""))
            prefs.edit().remove(key).apply()
            notifications.cancel(today.toString(), id(slot))
            return
        }
        // Keep an inexact alarm awaiting delivery when returning to the app.
        if (!force && previous > 0 && previous <= now.toInstant().toEpochMilli() &&
            Instant.ofEpochMilli(previous).atZone(now.zone).toLocalDate() == today &&
            !complete(slot, today) && prefs.getString("sent.$slot", null) != today.toString()) return

        var date = today
        val time = LocalTime.ofSecondOfDay(minute(slot) * 60L)
        while (complete(slot, date) || prefs.getString("sent.$slot", null) == date.toString() ||
            !date.atTime(time).atZone(now.zone).isAfter(now)) date = date.plusDays(1)
        val due = date.atTime(time).atZone(now.zone).toInstant().toEpochMilli()
        manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, due, alarm(slot, date.toString()))
        prefs.edit().putLong(key, due).apply()
    }

    fun deliver(slot: String, day: String?) {
        val now = LocalDate.now()
        val due = prefs.getLong("due.$slot", 0)
        if (due == 0L || due > System.currentTimeMillis()) return
        prefs.edit().remove("due.$slot").apply()
        if (day == now.toString() && enabled(slot) && allowed() &&
            !complete(slot, now) && prefs.getString("sent.$slot", null) != day) {
            val open = PendingIntent.getActivity(context, id(slot),
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val note = Notification.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle(if (slot == "weight") "Log your weight" else "Log your $slot")
                .setContentText("NutriMate Minimalist")
                .setContentIntent(open).setAutoCancel(true).build()
            try {
                notifications.notify(day, id(slot), note)
                prefs.edit().putString("sent.$slot", day).apply()
            } catch (_: SecurityException) {
                // Permission may have been revoked since the channel check.
            }
        }
        schedule(slot, true)
    }
}

class ReminderChannel(private val activity: MainActivity) {
    private val alarms by lazy { DailyAlarms(activity) }
    private var waiting: MethodChannel.Result? = null
    private val permission = activity.registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        alarms.refresh()
        waiting?.success(alarms.state())
        waiting = null
    }
    fun bind(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "refresh" -> alarms.refresh()
                    "start" -> {
                        alarms.start()
                        if (Build.VERSION.SDK_INT >= 33 && alarms.state()["allowed"] == false && waiting == null) {
                            waiting = result
                            permission.launch(Manifest.permission.POST_NOTIFICATIONS)
                            return@setMethodCallHandler
                        }
                    }
                    "settings" -> activity.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName))
                    "set" -> alarms.configure(call.argument<String>("slot")!!,
                        call.argument<Int>("minute")!!, call.argument<Boolean>("enabled")!!)
                    "update" -> alarms.update(call.argument<String>("day")!!, call.argument<Map<String, Boolean>>("flags")!!)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(alarms.state())
            } catch (e: Exception) {
                if (waiting == result) waiting = null
                result.error("reminders", e.javaClass.simpleName, null)
            }
        }
    }
}
