package xyz.brilliant.noa

import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi

/**
 * Keeps other apps' sound on the phone's loudspeaker while Noa speaks through
 * Halo.
 *
 * WebRTC still plays the agent on the phone at volume 0, because the Halo tap
 * reads that stream. It is a voice-call stream, which Android sends to the
 * earpiece when no communication device is chosen, and some phones move the
 * media output there with it. Choosing the loudspeaker keeps both on it. With
 * headphones connected nothing is chosen, so they keep the route.
 *
 * Main thread only.
 */
class HaloOutputPhoneRoute(
    context: Context,
    private val hasExternalOutput: () -> Boolean,
) {
    companion object {
        private const val TAG = "HaloOutputPhoneRoute"
    }

    private val audioManager =
        context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val mainExecutor = context.mainExecutor

    private var active = false
    private var holdsSpeaker = false

    /** LiveKit and the route code clear the device on their own threads. */
    private var communicationListener: Any? = null

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
            applyRoute()
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
            applyRoute()
        }
    }

    fun setActive(value: Boolean) {
        val am = audioManager ?: return
        if (active != value) {
            active = value
            NoaLog.i(TAG, "active=$value")
            if (value) {
                am.registerAudioDeviceCallback(deviceCallback, mainHandler)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    addCommunicationListener(am)
                }
            } else {
                am.unregisterAudioDeviceCallback(deviceCallback)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    removeCommunicationListener(am)
                }
            }
        }
        applyRoute()
    }

    private fun applyRoute() {
        val am = audioManager ?: return
        try {
            if (active && !hasExternalOutput()) {
                chooseSpeaker(am)
            } else if (holdsSpeaker) {
                releaseSpeaker(am)
            }
        } catch (e: Exception) {
            NoaLog.w(TAG, "apply failed: ${e.message}")
        }
    }

    private fun chooseSpeaker(am: AudioManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val speaker = am.availableCommunicationDevices.firstOrNull {
                it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            } ?: return
            holdsSpeaker = am.setCommunicationDevice(speaker)
        } else {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = true
            holdsSpeaker = true
        }
    }

    private fun releaseSpeaker(am: AudioManager) {
        holdsSpeaker = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            am.isSpeakerphoneOn = false
        }
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun addCommunicationListener(am: AudioManager) {
        val listener = AudioManager.OnCommunicationDeviceChangedListener { device ->
            if (active && device?.type != AudioDeviceInfo.TYPE_BUILTIN_SPEAKER) {
                applyRoute()
            }
        }
        am.addOnCommunicationDeviceChangedListener(mainExecutor, listener)
        communicationListener = listener
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun removeCommunicationListener(am: AudioManager) {
        val listener =
            communicationListener as? AudioManager.OnCommunicationDeviceChangedListener
                ?: return
        am.removeOnCommunicationDeviceChangedListener(listener)
        communicationListener = null
    }
}
