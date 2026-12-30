package xyz.brilliant.noa

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Streaming NeuTTS PCM playback bridge — mirrors iOS `tts_audio_bridge` in AppDelegate.
 *
 * Protocol: `startStream`, `appendChunk`, `stopStream`, `waitForPlaybackComplete`, `teardownAudio`.
 */
class TtsAudioBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    companion object {
        private const val CHANNEL = "tts_audio_bridge"
        private const val TAG = "TtsAudioBridge"
    }

    private val channel = MethodChannel(messenger, CHANNEL)

    @Volatile
    private var track: AudioTrack? = null

    @Volatile
    private var sampleRate: Int = 16000

    @Volatile
    private var framesWritten: Long = 0

    @Volatile
    private var stopRequested: Boolean = false

    private var audioThread: HandlerThread? = null
    private var audioHandler: Handler? = null

    private var routedToEarphones: Boolean = false

    /**
     * When true (Halo companion session), never enter MODE_IN_COMMUNICATION —
     * that makes Android's LE Audio host claim Halo's microphone.
     */
    @Volatile
    private var avoidLeAudioHostClaim: Boolean = false

    private val haloOutputPhoneRoute =
        HaloOutputPhoneRoute(context, ::hasExternalOutput)

    /** AudioTrack playback head (phone speaker path). */
    fun currentPlaybackHeadPosition(): Long {
        val t = track ?: return 0L
        return try {
            t.playbackHeadPosition.toLong() and 0xffffffffL
        } catch (_: IllegalStateException) {
            0L
        }
    }

    fun register() {
        ensureAudioThread()
        channel.setMethodCallHandler(::onMethodCall)
    }

    fun unregister() {
        channel.setMethodCallHandler(null)
        haloOutputPhoneRoute.setActive(false)
        stopRequested = true
        track?.let {
            try {
                it.pause()
            } catch (_: Throwable) {
            }
            try {
                it.flush()
            } catch (_: Throwable) {
            }
        }
        audioHandler?.removeCallbacksAndMessages(null)
        postAudio { stopStreamInternal() }
        audioThread?.quitSafely()
        audioThread = null
        audioHandler = null
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startStream" -> {
                val sr = (call.arguments as? Number)?.toInt() ?: 16000
                postAudio { startStreamInternal(sr) }
                result.success(null)
            }
            "appendChunk" -> {
                val samples = extractDoubles(call.arguments)
                if (samples != null) {
                    postAudio { appendChunkInternal(samples) }
                }
                result.success(null)
            }
            "waitForPlaybackComplete" -> {
                postAudio {
                    waitForPlaybackCompleteInternal()
                    android.os.Handler(context.mainLooper).post {
                        result.success(null)
                    }
                }
            }
            "stopStream" -> {
                stopRequested = true
                track?.let {
                    try {
                        it.pause()
                    } catch (_: Throwable) {
                    }
                    try {
                        it.flush()
                    } catch (_: Throwable) {
                    }
                }
                audioHandler?.removeCallbacksAndMessages(null)
                postAudio { stopStreamInternal() }
                result.success(null)
            }
            "setTtsDuck" -> {
                val map = call.arguments as? Map<*, *>
                val gain = (map?.get("gain") as? Number)?.toFloat() ?: 1f
                val rampMs = (map?.get("rampMs") as? Number)?.toInt() ?: 80
                postAudio { setTtsDuckInternal(gain.coerceIn(0f, 1f), rampMs.coerceIn(1, 2000)) }
                result.success(null)
            }
            "teardownAudio" -> {
                stopRequested = true
                audioHandler?.removeCallbacksAndMessages(null)
                postAudio { stopStreamInternal() }
                result.success(null)
            }
            "setAvoidLeAudioHostClaim" -> {
                avoidLeAudioHostClaim = call.arguments as? Boolean ?: false
                NoaLog.i(TAG, "avoidLeAudioHostClaim=$avoidLeAudioHostClaim")
                result.success(null)
            }
            "setHaloBleAudioOutput" -> {
                haloOutputPhoneRoute.setActive(call.arguments as? Boolean ?: false)
                result.success(null)
            }
            "pausePlayback" -> {
                // Audio-focus loss (notification): pause without flush so we can resume.
                postAudio { pausePlaybackInternal() }
                result.success(null)
            }
            "resumePlayback" -> {
                postAudio { resumePlaybackInternal() }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    @Volatile
    private var duckGain: Float = 1f

    private fun setTtsDuckInternal(gain: Float, rampMs: Int) {
        duckGain = gain
        try {
            // AudioTrack volume is linear; ramp is approximated as immediate set
            // (full sample-accurate ramp lives on the iOS player path).
            track?.setVolume(gain)
        } catch (e: Throwable) {
            NoaLog.w(TAG, "setTtsDuck failed: ${e.message}")
        }
        if (rampMs > 0) {
            // Keep signature parity with iOS; AudioTrack has no per-frame ramp API.
        }
    }

    private fun ensureAudioThread() {
        if (audioThread == null) {
            audioThread = HandlerThread("noa-tts-audio").apply { start() }
            audioHandler = Handler(audioThread!!.looper)
        }
    }

    private fun postAudio(task: () -> Unit) {
        ensureAudioThread()
        audioHandler?.post(task)
    }

    private fun startStreamInternal(sampleRate: Int) {
        val existing = track
        if (existing != null &&
            !stopRequested &&
            this.sampleRate == sampleRate
        ) {
            try {
                if (existing.playState != AudioTrack.PLAYSTATE_PLAYING) {
                    existing.play()
                }
            } catch (_: Throwable) {
            }
            return
        }
        stopStreamInternal()
        stopRequested = false
        this.sampleRate = sampleRate
        framesWritten = 0
        duckGain = 1f
        routedToEarphones = hasExternalOutput()

        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        val bufSize = maxOf(minBuf * 4, sampleRate * 4 * 2)
        // USAGE_VOICE_COMMUNICATION + MODE_IN_COMMUNICATION claims Halo LE Audio mic.
        val usage = if (routedToEarphones || avoidLeAudioHostClaim) {
            AudioAttributes.USAGE_MEDIA
        } else {
            AudioAttributes.USAGE_VOICE_COMMUNICATION
        }

        try {
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(usage)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setBufferSizeInBytes(bufSize)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
                .apply {
                    play()
                    try {
                        setVolume(duckGain)
                    } catch (_: Throwable) {
                    }
                }

            if (!routedToEarphones) {
                forceSpeaker(true)
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "AudioTrack start failed: ${e.message}", e)
            track = null
        }
    }

    private fun appendChunkInternal(samples: DoubleArray) {
        if (stopRequested) {
            return
        }
        val t = track ?: return
        if (samples.isEmpty()) {
            return
        }
        val pcm = ShortArray(samples.size) { i ->
            val v = samples[i]
            val clipped = when {
                v >= 1.0 -> 32767
                v <= -1.0 -> -32768
                else -> (v * 32767.0).toInt()
            }
            clipped.toShort()
        }
        try {
            val n = t.write(pcm, 0, pcm.size)
            if (n > 0) {
                framesWritten += n.toLong()
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "AudioTrack write failed: ${e.message}", e)
        }
    }

    private fun waitForPlaybackCompleteInternal() {
        val t = track ?: return
        val total = framesWritten
        if (total <= 0) {
            return
        }
        var lastHead = 0
        var stalledMs = 0
        while (!stopRequested) {
            val head = try {
                t.playbackHeadPosition
            } catch (_: IllegalStateException) {
                return
            }
            if (head.toLong() >= total) {
                return
            }
            // Focus loss pauses the track — don't treat that as playback stall.
            val playState = try {
                t.playState
            } catch (_: IllegalStateException) {
                return
            }
            if (playState == AudioTrack.PLAYSTATE_PAUSED) {
                stalledMs = 0
                try {
                    Thread.sleep(20)
                } catch (_: InterruptedException) {
                    return
                }
                continue
            }
            if (head == lastHead) {
                stalledMs += 10
                if (stalledMs >= 5000) {
                    return
                }
            } else {
                lastHead = head
                stalledMs = 0
            }
            try {
                Thread.sleep(10)
            } catch (_: InterruptedException) {
                return
            }
        }
    }

    private fun pausePlaybackInternal() {
        val t = track ?: return
        if (stopRequested) {
            return
        }
        try {
            if (t.playState == AudioTrack.PLAYSTATE_PLAYING) {
                t.pause()
                NoaLog.i(TAG, "pausePlayback (audio focus)")
            }
        } catch (e: Throwable) {
            NoaLog.w(TAG, "pausePlayback failed: ${e.message}")
        }
    }

    private fun resumePlaybackInternal() {
        val t = track ?: return
        if (stopRequested) {
            return
        }
        try {
            if (t.playState == AudioTrack.PLAYSTATE_PAUSED) {
                t.play()
                NoaLog.i(TAG, "resumePlayback (audio focus)")
            }
        } catch (e: Throwable) {
            NoaLog.w(TAG, "resumePlayback failed: ${e.message}")
        }
    }

    private fun stopStreamInternal() {
        stopRequested = true
        try {
            track?.let {
                try {
                    it.stop()
                } catch (_: IllegalStateException) {
                }
                it.release()
            }
        } catch (_: Exception) {
        }
        track = null
        framesWritten = 0
        if (!routedToEarphones) {
            forceSpeaker(false)
        }
        routedToEarphones = false
    }

    private fun hasExternalOutput(): Boolean {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            ?: return false
        return am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { d ->
            // Halo / Frame are BLE glasses — not a phone headphone sink.
            if (isHaloOrFrameDevice(d.productName?.toString())) {
                return@any false
            }
            when (d.type) {
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET,
                AudioDeviceInfo.TYPE_USB_DEVICE,
                AudioDeviceInfo.TYPE_HEARING_AID,
                -> true
                else -> {
                    // LE Audio headset product types — still skip Halo by name above.
                    val t = d.type
                    t == 26 || t == 27 || t == 30
                }
            }
        }
    }

    private fun isHaloOrFrameDevice(name: String?): Boolean {
        val n = name?.lowercase() ?: return false
        return n.contains("halo") || n.contains("frame") || n.contains("brilliant")
    }

    private fun forceSpeaker(enable: Boolean) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            // Halo companion: never MODE_IN_COMMUNICATION (LE Audio mic takeover).
            if (avoidLeAudioHostClaim) {
                am.mode = AudioManager.MODE_NORMAL
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = enable
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !enable) {
                    am.clearCommunicationDevice()
                }
                return
            }
            if (enable) {
                am.mode = AudioManager.MODE_IN_COMMUNICATION
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (enable) {
                    // Always prefer the built-in loudspeaker — do not pick BT SCO
                    // (Halo / leftover communication devices) which leaves earpiece.
                    val speaker = am.availableCommunicationDevices.firstOrNull {
                        it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                    }
                    if (speaker != null) {
                        am.setCommunicationDevice(speaker)
                    }
                    @Suppress("DEPRECATION")
                    am.isSpeakerphoneOn = true
                } else {
                    am.clearCommunicationDevice()
                    @Suppress("DEPRECATION")
                    am.isSpeakerphoneOn = false
                }
            } else {
                @Suppress("DEPRECATION")
                am.isSpeakerphoneOn = enable
            }
            if (!enable) {
                am.mode = AudioManager.MODE_NORMAL
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "forceSpeaker($enable) failed: ${e.message}")
        }
    }

    private fun extractDoubles(raw: Any?): DoubleArray? {
        return when (raw) {
            is DoubleArray -> raw
            is FloatArray -> DoubleArray(raw.size) { raw[it].toDouble() }
            is List<*> -> DoubleArray(raw.size) { i ->
                (raw[i] as? Number)?.toDouble() ?: 0.0
            }
            else -> null
        }
    }
}
