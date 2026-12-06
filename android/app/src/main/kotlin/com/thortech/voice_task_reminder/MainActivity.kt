package com.thortech.voice_task_reminder

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingShare: String? = null
    private var pendingOpenSuggestions = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        readIntent(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/native").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasNotificationAccess" -> result.success(hasNotificationAccess())
                    "openNotificationAccess" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    }
                    "takePendingMessages" -> result.success(MessageListenerService.takePending(this@MainActivity))
                    "isInCall" -> result.success(isInCall())
                    "isNavigating" -> result.success(MessageListenerService.isNavigating())
                    "takeLaunchAction" -> {
                        val share = pendingShare
                        val open = pendingOpenSuggestions
                        pendingShare = null
                        pendingOpenSuggestions = false
                        result.success(mapOf("sharedText" to share, "openSuggestions" to open))
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readIntent(intent)
        channel?.invokeMethod("launchAction", null)
    }

    private fun readIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
            pendingShare = intent.getStringExtra(Intent.EXTRA_TEXT)
        }
        if (intent.getBooleanExtra(MessageListenerService.EXTRA_OPEN_SUGGESTIONS, false)) {
            pendingOpenSuggestions = true
        }
    }

    private fun hasNotificationAccess(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val me = ComponentName(this, MessageListenerService::class.java).flattenToString()
        return enabled.split(":").any { it == me }
    }

    private fun isInCall(): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_IN_COMMUNICATION
    }
}
