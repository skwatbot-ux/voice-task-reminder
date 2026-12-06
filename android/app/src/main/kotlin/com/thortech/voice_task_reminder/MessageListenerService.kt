package com.thortech.voice_task_reminder

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/**
 * Reads incoming WhatsApp and email notifications (after the person grants
 * "Notification access") and keeps the ones that look like a schedule, so the
 * app can suggest reminders. Also tells the app whether navigation is running.
 *
 * Nothing leaves the phone: messages are stored locally and parsed by the app.
 */
class MessageListenerService : NotificationListenerService() {

    companion object {
        const val PREFS = "message_listener"
        const val KEY_PENDING = "pending"
        const val KEY_SEEN = "seen"
        const val CHANNEL = "suggestions"
        const val EXTRA_OPEN_SUGGESTIONS = "openSuggestions"

        @Volatile
        var instance: MessageListenerService? = null

        val SOURCES = mapOf(
            "com.whatsapp" to "WhatsApp",
            "com.whatsapp.w4b" to "WhatsApp Business",
            "com.google.android.gm" to "Gmail",
            "com.microsoft.office.outlook" to "Outlook",
            "com.yahoo.mobile.client.android.mail" to "Yahoo Mail",
            "com.samsung.android.email.provider" to "Email",
            "com.google.android.apps.messaging" to "Messages",
            "com.samsung.android.messaging" to "Messages",
            "org.telegram.messenger" to "Telegram",
            "com.facebook.orca" to "Messenger",
        )

        val NAVIGATION_APPS = setOf(
            "com.google.android.apps.maps",
            "com.google.android.apps.mapslite",
            "com.waze",
            "com.here.app.maps",
            "com.sygic.aura",
            "net.osmand",
            "com.mapswithme.maps.pro",
            "app.organicmaps",
        )

        // A message is kept only if it mentions a time, a date or a typical
        // schedule word (English or Bengali).
        private val SCHEDULE_HINT = Regex(
            "(?i)(\\b\\d{1,2}([:.]\\d{2})?\\s?(am|pm|a\\.m\\.|p\\.m\\.)|\\b\\d{1,2}:\\d{2}\\b|" +
                "\\btoday\\b|\\btonight\\b|\\btomorrow\\b|\\bmonday\\b|\\btuesday\\b|\\bwednesday\\b|" +
                "\\bthursday\\b|\\bfriday\\b|\\bsaturday\\b|\\bsunday\\b|\\bmeeting\\b|\\bappointment\\b|" +
                "\\bdeadline\\b|\\bdue\\b|\\bexam\\b|\\binterview\\b|\\bclass\\b|\\bpay(ment)?\\b|" +
                "\\binvitation\\b|\\bschedule[d]?\\b|\\breminder\\b|\\bwebinar\\b|\\bflight\\b|" +
                "\\b\\d{1,2}(st|nd|rd|th)\\b|\\b\\d{1,2}/\\d{1,2}\\b|\\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\\s\\d{1,2}\\b|" +
                "\\b\\d{1,2}\\s(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)|" +
                "আজ|আগামীকাল|কাল|পরশু|মিটিং|সভা|তারিখ|সময়|টায়|টার|পরীক্ষা|ক্লাস|বেতন|ফি)"
        )

        fun looksLikeSchedule(text: String) = SCHEDULE_HINT.containsMatchIn(text)

        /** True when a navigation app has an active (ongoing) notification. */
        fun isNavigating(): Boolean {
            val svc = instance ?: return false
            return try {
                svc.activeNotifications.any { sbn ->
                    val n = sbn.notification
                    n.category == Notification.CATEGORY_NAVIGATION ||
                        (sbn.packageName in NAVIGATION_APPS && sbn.isOngoing)
                }
            } catch (e: Exception) {
                false
            }
        }

        fun takePending(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val arr = JSONArray(prefs.getString(KEY_PENDING, "[]"))
            prefs.edit().putString(KEY_PENDING, "[]").apply()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                mapOf(
                    "source" to o.optString("source"),
                    "sender" to o.optString("sender"),
                    "text" to o.optString("text"),
                    "time" to o.optLong("time"),
                )
            }
        }
    }

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val source = SOURCES[sbn.packageName] ?: return
        val n = sbn.notification
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = n.extras ?: return
        val sender = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val texts = mutableListOf<String>()
        // Chat apps put each message in EXTRA_MESSAGES; keep only the newest.
        val messages = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        if (messages != null && messages.isNotEmpty()) {
            val last = messages.last() as? Bundle
            last?.getCharSequence("text")?.let { texts.add(it.toString()) }
        }
        if (texts.isEmpty()) {
            val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            val small = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            (big ?: small)?.let { texts.add(it) }
        }
        val text = texts.joinToString("\n").trim()
        if (text.isEmpty() || !looksLikeSchedule(text)) return
        if (Regex("^\\d+ new messages?$").matches(text)) return
        store(source, sender, text)
    }

    private fun store(source: String, sender: String, text: String) {
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val key = (source + sender + text).hashCode().toString()
        val seen = JSONArray(prefs.getString(KEY_SEEN, "[]"))
        for (i in 0 until seen.length()) if (seen.getString(i) == key) return
        seen.put(key)
        while (seen.length() > 300) seen.remove(0)

        val pending = JSONArray(prefs.getString(KEY_PENDING, "[]"))
        pending.put(JSONObject().apply {
            put("source", source)
            put("sender", sender)
            put("text", text)
            put("time", System.currentTimeMillis())
        })
        while (pending.length() > 50) pending.remove(0)
        prefs.edit()
            .putString(KEY_PENDING, pending.toString())
            .putString(KEY_SEEN, seen.toString())
            .apply()
        notifySuggestion(source, sender, text)
    }

    private fun notifySuggestion(source: String, sender: String, text: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Reminder suggestions", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val open = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_OPEN_SUGGESTIONS, true)
        }
        val pi = PendingIntent.getActivity(
            this, 7001, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(this, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(this)
        val who = if (sender.isBlank()) source else "$sender ($source)"
        val n = builder
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("Add a reminder? From $who")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify(7001, n)
    }
}
