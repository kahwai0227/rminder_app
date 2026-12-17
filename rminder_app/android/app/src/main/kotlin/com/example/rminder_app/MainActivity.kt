package com.example.rminder_app

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.example.rminder_app/notification_capture"
    private var captureChannel: MethodChannel? = null
    private var pendingLaunchDetectedId: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractDetectedIdFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val detectedId = extractDetectedIdFromIntent(intent)
        if (!detectedId.isNullOrEmpty()) {
            mainHandler.post {
                captureChannel?.invokeMethod("onOpenDetectedTransaction", detectedId)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        captureChannel = channel

        TransactionNotificationListenerService.onTransactionDetected = { itemMap ->
            mainHandler.post {
                captureChannel?.invokeMethod("onTransactionDetected", itemMap)
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isNotificationAccessGranted" -> {
                    result.success(isNotificationListenerEnabled())
                }
                "openNotificationAccessSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }
                "getSettings" -> {
                    result.success(
                        mapOf(
                            "enabled" to DetectedTransactionStore.isEnabled(this),
                            "includeSms" to DetectedTransactionStore.isIncludeSms(this)
                        )
                    )
                }
                "setSettings" -> {
                    val enabled = call.argument<Boolean>("enabled")
                    val includeSms = call.argument<Boolean>("includeSms")
                    if (enabled != null) {
                        DetectedTransactionStore.setEnabled(this, enabled)
                    }
                    if (includeSms != null) {
                        DetectedTransactionStore.setIncludeSms(this, includeSms)
                    }
                    result.success(true)
                }
                "getPendingTransactions" -> {
                    result.success(DetectedTransactionStore.getPendingList(this))
                }
                "dismissPendingTransaction" -> {
                    val id = call.argument<String>("id").orEmpty()
                    if (id.isNotEmpty()) {
                        DetectedTransactionStore.removeById(this, id)
                        cancelPromptNotification(id)
                    }
                    result.success(true)
                }
                "clearPendingTransactions" -> {
                    DetectedTransactionStore.clearPending(this)
                    result.success(true)
                }
                "consumeInitialDetectedId" -> {
                    val id = pendingLaunchDetectedId
                    pendingLaunchDetectedId = null
                    result.success(id)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        TransactionNotificationListenerService.onTransactionDetected = null
        captureChannel = null
        super.onDestroy()
    }

    private fun extractDetectedIdFromIntent(intent: Intent?): String? {
        val id = intent?.getStringExtra(
            TransactionNotificationListenerService.EXTRA_DETECTED_TRANSACTION_ID
        )
        if (!id.isNullOrEmpty()) {
            pendingLaunchDetectedId = id
        }
        return id
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        val expectedComponent = ComponentName(
            this,
            TransactionNotificationListenerService::class.java
        ).flattenToString()
        return enabledListeners.split(":").any { entry ->
            entry.equals(expectedComponent, ignoreCase = true) ||
                entry.contains(TransactionNotificationListenerService::class.java.simpleName)
        }
    }

    private fun cancelPromptNotification(id: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val notifId = 9000 + (id.hashCode() and 0x7FFF) % 500
            nm.cancel(notifId)
        } catch (_: Exception) {
        }
    }
}
