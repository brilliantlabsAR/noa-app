package xyz.brilliant.noa

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Thin AEC preference channel.
 * Phone / glassless: platform builtin AEC (VOICE_COMMUNICATION +
 * AcousticEchoCanceler via the record plugin). Halo: firmware AEC.
 */
class AecBridge(
    messenger: BinaryMessenger,
    @Suppress("UNUSED_PARAMETER") playbackHeadProvider: (() -> Long)? = null,
) {
    companion object {
        private const val CHANNEL = "xyz.brilliant.noa/aec_bridge"
        private const val TAG = "AecBridge"
    }

    private val channel = MethodChannel(messenger, CHANNEL)

    @Volatile
    private var aecMode: String = "off"

    fun register() {
        channel.setMethodCallHandler(::onMethodCall)
    }

    fun unregister() {
        channel.setMethodCallHandler(null)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setAecMode" -> {
                setAecMode(call.arguments)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun setAecMode(args: Any?) {
        val mode = when (args) {
            is String -> args
            is Map<*, *> -> args["mode"] as? String ?: "off"
            else -> "off"
        }
        aecMode = mode
        NoaLog.i(TAG, "setAecMode mode=$aecMode")
    }
}
