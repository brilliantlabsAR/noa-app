package xyz.brilliant.noa

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Publishes Battery Saver on/off to Flutter: the current state when Dart
 * starts listening, then every change.
 *
 * [PowerManager.ACTION_POWER_SAVE_MODE_CHANGED] is a system broadcast: it
 * needs no permission and is registered only while Dart listens (a manifest
 * receiver for it is not delivered on Android 8+).
 *
 * `openSettings` opens the system Battery Saver screen (public settings
 * action, no permission), or the main Settings screen where a phone has none.
 */
class PowerSaveMonitor(
    context: Context,
) : EventChannel.StreamHandler {
    companion object {
        const val EVENT_CHANNEL = "xyz.brilliant.noa/power_save_events"
        const val METHOD_CHANNEL = "xyz.brilliant.noa/power_save"
        private const val TAG = "PowerSaveMonitor"
    }

    private val appContext = context.applicationContext
    private val powerManager =
        appContext.getSystemService(Context.POWER_SERVICE) as PowerManager
    private var eventSink: EventChannel.EventSink? = null
    private var receiverRegistered = false
    private var channel: EventChannel? = null
    private var methodChannel: MethodChannel? = null

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                publish()
            }
        }

    fun register(messenger: BinaryMessenger) {
        channel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(::onMethodCall)
        }
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openSettings" -> result.success(openSettings())
            else -> result.notImplemented()
        }
    }

    /** True when a settings screen opened. */
    private fun openSettings(): Boolean {
        for (action in listOf(
            Settings.ACTION_BATTERY_SAVER_SETTINGS,
            Settings.ACTION_SETTINGS,
        )) {
            try {
                appContext.startActivity(
                    Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                return true
            } catch (e: Exception) {
                NoaLog.w(TAG, "open $action failed: ${e.message}")
            }
        }
        return false
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        // A Dart hot restart listens again without cancelling first.
        unregisterReceiver()
        val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                appContext.registerReceiver(
                    receiver,
                    filter,
                    Context.RECEIVER_NOT_EXPORTED,
                )
            } else {
                appContext.registerReceiver(receiver, filter)
            }
            receiverRegistered = true
        } catch (e: Exception) {
            NoaLog.w(TAG, "registerReceiver failed: ${e.message}")
        }
        publish()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        unregisterReceiver()
    }

    fun unregister() {
        onCancel(null)
        channel?.setStreamHandler(null)
        channel = null
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }

    private fun unregisterReceiver() {
        if (!receiverRegistered) {
            return
        }
        try {
            appContext.unregisterReceiver(receiver)
        } catch (e: Exception) {
            NoaLog.w(TAG, "unregisterReceiver failed: ${e.message}")
        }
        receiverRegistered = false
    }

    private fun publish() {
        val on = try {
            powerManager.isPowerSaveMode
        } catch (e: Exception) {
            NoaLog.w(TAG, "isPowerSaveMode failed: ${e.message}")
            return
        }
        eventSink?.success(hashMapOf("lowPower" to on))
    }
}
