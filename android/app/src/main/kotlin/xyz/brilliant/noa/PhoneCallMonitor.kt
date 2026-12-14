package xyz.brilliant.noa

import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.Executor

/**
 * Publishes cellular / system call state to Flutter without READ_PHONE_STATE.
 *
 * Uses [AudioManager.MODE_IN_CALL] and [AudioManager.MODE_RINGTONE] only —
 * not [AudioManager.MODE_IN_COMMUNICATION] (shared with Noa's own voice session
 * and many VoIP apps).
 */
class PhoneCallMonitor(
    context: Context,
) : EventChannel.StreamHandler {
    companion object {
        const val EVENT_CHANNEL = "xyz.brilliant.noa/phone_call_events"
        private const val TAG = "PhoneCallMonitor"
    }

    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var callActive = false
    private var modeListenerRegistered = false
    private var legacyPollRunning = false

    private val modeChangedListener =
        AudioManager.OnModeChangedListener { mode ->
            mainHandler.post { publishFromMode(mode, force = false) }
        }

    private val legacyPollRunnable =
        object : Runnable {
            override fun run() {
                if (!legacyPollRunning || eventSink == null) {
                    legacyPollRunning = false
                    return
                }
                publishFromMode(audioManager.mode, force = false)
                mainHandler.postDelayed(this, 750)
            }
        }

    fun register(messenger: BinaryMessenger) {
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        ensureModeListener()
        publishFromMode(audioManager.mode, force = true)
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        legacyPollRunning = false
        mainHandler.removeCallbacks(legacyPollRunnable)
    }

    fun unregister() {
        onCancel(null)
        if (modeListenerRegistered && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.removeOnModeChangedListener(modeChangedListener)
            } catch (e: Exception) {
                NoaLog.w(TAG, "removeOnModeChangedListener: ${e.message}")
            }
            modeListenerRegistered = false
        }
    }

    private fun ensureModeListener() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (modeListenerRegistered) {
                return
            }
            val executor = Executor { runnable -> mainHandler.post(runnable) }
            try {
                audioManager.addOnModeChangedListener(executor, modeChangedListener)
                modeListenerRegistered = true
                NoaLog.i(TAG, "OnModeChangedListener registered")
            } catch (e: Exception) {
                NoaLog.w(TAG, "addOnModeChangedListener failed: ${e.message}")
            }
            return
        }
        if (!legacyPollRunning) {
            legacyPollRunning = true
            mainHandler.post(legacyPollRunnable)
            NoaLog.i(TAG, "Legacy mode poll registered (API < 31)")
        }
    }

    private fun publishFromMode(mode: Int, force: Boolean) {
        val active =
            mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE
        if (!force && active == callActive) {
            return
        }
        callActive = active
        NoaLog.i(TAG, "callActive=$active mode=$mode")
        eventSink?.success(hashMapOf("active" to active))
    }
}
