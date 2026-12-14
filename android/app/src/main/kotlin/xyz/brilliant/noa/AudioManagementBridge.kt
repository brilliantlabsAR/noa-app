package xyz.brilliant.noa

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHeadset
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The `xyz.brilliant.noa/audio_management` channel (output devices, speaker
 * or Bluetooth routing, SCO / A2DP state) and the Bluetooth headset and
 * adapter broadcasts that report device changes back to Dart. iOS has the
 * same channel in `AudioManagementPlugin.swift`.
 *
 * [start] runs from the activity's onCreate, [register] when the Flutter
 * engine is configured, [unregister] and [stop] from onDestroy.
 */
class AudioManagementBridge(private val context: Context) {
    companion object {
        private const val AUDIO_CHANNEL = "xyz.brilliant.noa/audio_management"
        // Logs keep MainActivity's tag so existing logcat filters still match.
        private const val TAG = "MainActivity"
    }

    private var audioMethodChannel: MethodChannel? = null
    private lateinit var audioManager: AudioManager
    private var bluetoothHeadset: BluetoothHeadset? = null
    private var bluetoothAdapter: BluetoothAdapter? = null
    
    // Bluetooth state receiver
    private val bluetoothReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                BluetoothHeadset.ACTION_CONNECTION_STATE_CHANGED -> {
                    handleBluetoothHeadsetConnectionChange(intent)
                }
                BluetoothHeadset.ACTION_AUDIO_STATE_CHANGED -> {
                    handleBluetoothAudioStateChange(intent)
                }
                AudioManager.ACTION_SCO_AUDIO_STATE_UPDATED -> {
                    handleScoAudioStateChange(intent)
                }
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    handleBluetoothAdapterStateChange(intent)
                }
            }
        }
    }
    
    fun start() {
        audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        bluetoothAdapter = BluetoothAdapter.getDefaultAdapter()
        
        // Register Bluetooth state receivers
        val intentFilter = IntentFilter().apply {
            addAction(BluetoothHeadset.ACTION_CONNECTION_STATE_CHANGED)
            addAction(BluetoothHeadset.ACTION_AUDIO_STATE_CHANGED)
            addAction(AudioManager.ACTION_SCO_AUDIO_STATE_UPDATED)
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
        }
        context.registerReceiver(bluetoothReceiver, intentFilter)
        
        // Initialize Bluetooth headset profile
        bluetoothAdapter?.getProfileProxy(context, object : BluetoothProfile.ServiceListener {
            override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
                if (profile == BluetoothProfile.HEADSET) {
                    bluetoothHeadset = proxy as BluetoothHeadset
                    NoaLog.d(TAG, "Bluetooth headset profile connected")
                }
            }
            
            override fun onServiceDisconnected(profile: Int) {
                if (profile == BluetoothProfile.HEADSET) {
                    bluetoothHeadset = null
                    NoaLog.d(TAG, "Bluetooth headset profile disconnected")
                }
            }
        }, BluetoothProfile.HEADSET)
        
        NoaLog.d(TAG, "Audio management initialized")
    }

    fun register(messenger: BinaryMessenger) {
        audioMethodChannel?.setMethodCallHandler(null)
        audioMethodChannel = MethodChannel(messenger, AUDIO_CHANNEL)
        NoaLog.d(TAG, "Audio method channel created and setting handler")
        setupAudioMethodChannel()
    }

    fun unregister() {
        audioMethodChannel?.setMethodCallHandler(null)
        audioMethodChannel = null
    }

    fun stop() {
        // Clean up Bluetooth resources
        try {
            context.unregisterReceiver(bluetoothReceiver)
        } catch (e: IllegalArgumentException) {
            NoaLog.w(TAG, "Bluetooth receiver was not registered")
        }
        
        bluetoothAdapter?.closeProfileProxy(BluetoothProfile.HEADSET, bluetoothHeadset)
        bluetoothHeadset = null
    }

    private fun setupAudioMethodChannel() {
        audioMethodChannel?.setMethodCallHandler { call, result ->
            NoaLog.d(TAG, "Audio method called: ${call.method}")
            when (call.method) {
                "getAvailableAudioDevices" -> {
                    val devices = getAvailableAudioDevices()
                    result.success(devices)
                }
                "getCurrentAudioDevice" -> {
                    val currentDevice = getCurrentAudioDevice()
                    result.success(currentDevice)
                }
                "setAudioDevice" -> {
                    val deviceType = call.argument<String>("deviceType")
                    if (deviceType != null) {
                        val success = setAudioDevice(deviceType)
                        result.success(success)
                    } else {
                        result.error("INVALID_ARGS", "Device type required", null)
                    }
                }
                "isBluetoothA2dpConnected" -> {
                    val isConnected = isBluetoothA2dpConnected()
                    result.success(isConnected)
                }
                "preventBluetoothScoMode" -> {
                    val prevented = preventBluetoothScoMode()
                    result.success(prevented)
                }
                "optimizeForBluetoothHeadphones" -> {
                    val optimized = optimizeForBluetoothHeadphones()
                    result.success(optimized)
                }
                "getBluetoothAudioState" -> {
                    val state = getBluetoothAudioState()
                    result.success(state)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        NoaLog.d(TAG, "Audio method channel handler set successfully")
    }
    
    // Audio Management Methods
    
    private fun getAvailableAudioDevices(): List<Map<String, Any>> {
        val devices = mutableListOf<Map<String, Any>>()
        
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val audioDevices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                for (device in audioDevices) {
                    val deviceMap = mapOf(
                        "id" to device.id,
                        "name" to (device.productName?.toString() ?: "Unknown Device"),
                        "type" to getDeviceTypeString(device.type),
                        "isSource" to device.isSource,
                        "isSink" to device.isSink
                    )
                    devices.add(deviceMap)
                }
            } else {
                // Fallback for older Android versions
                devices.add(mapOf(
                    "id" to 0,
                    "name" to "Built-in Speaker",
                    "type" to "speaker",
                    "isSource" to false,
                    "isSink" to true
                ))
                
                if (audioManager.isBluetoothScoAvailableOffCall) {
                    devices.add(mapOf(
                        "id" to 1,
                        "name" to "Bluetooth Device",
                        "type" to "bluetooth",
                        "isSource" to false,
                        "isSink" to true
                    ))
                }
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error getting available audio devices: ${e.message}")
        }
        
        return devices
    }
    
    private fun getCurrentAudioDevice(): Map<String, Any> {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                val currentDevice = devices.firstOrNull { device ->
                    // Check if this device is currently being used for audio output
                    when (device.type) {
                        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> audioManager.isBluetoothA2dpOn
                        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> audioManager.isBluetoothScoOn
                        AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET -> audioManager.isWiredHeadsetOn
                        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> audioManager.isSpeakerphoneOn
                        else -> false
                    }
                }
                
                return if (currentDevice != null) {
                    mapOf(
                        "id" to currentDevice.id,
                        "name" to (currentDevice.productName?.toString() ?: "Current Device"),
                        "type" to getDeviceTypeString(currentDevice.type),
                        "isActive" to true
                    )
                } else {
                    mapOf(
                        "id" to -1,
                        "name" to "Unknown",
                        "type" to "unknown",
                        "isActive" to false
                    )
                }
            } else {
                // Fallback for older versions
                return when {
                    audioManager.isBluetoothA2dpOn -> mapOf("type" to "bluetooth_a2dp", "name" to "Bluetooth A2DP")
                    audioManager.isBluetoothScoOn -> mapOf("type" to "bluetooth_sco", "name" to "Bluetooth SCO")
                    audioManager.isWiredHeadsetOn -> mapOf("type" to "wired_headset", "name" to "Wired Headset")
                    audioManager.isSpeakerphoneOn -> mapOf("type" to "speaker", "name" to "Speaker")
                    else -> mapOf("type" to "unknown", "name" to "Unknown")
                }
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error getting current audio device: ${e.message}")
            return mapOf("type" to "error", "name" to "Error getting device")
        }
    }
    
    private fun setAudioDevice(deviceType: String): Boolean {
        return try {
            when (deviceType) {
                "speaker" -> {
                    // Match TtsAudioBridge.forceSpeaker: API 31+ must set
                    // BUILTIN_SPEAKER as the communication device or LiveKit
                    // MODE_IN_COMMUNICATION leaves Phone hybrid on earpiece.
                    audioManager.isBluetoothScoOn = false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val speaker = audioManager.availableCommunicationDevices
                            .firstOrNull {
                                it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                            }
                        if (speaker != null) {
                            audioManager.setCommunicationDevice(speaker)
                        }
                    }
                    @Suppress("DEPRECATION")
                    audioManager.isSpeakerphoneOn = true
                    true
                }
                "bluetooth" -> {
                    if (isBluetoothA2dpConnected()) {
                        // For A2DP devices, avoid SCO mode
                        audioManager.isSpeakerphoneOn = false
                        audioManager.isBluetoothScoOn = false
                        true
                    } else if (audioManager.isBluetoothScoAvailableOffCall) {
                        audioManager.isBluetoothScoOn = true
                        audioManager.isSpeakerphoneOn = false
                        true
                    } else {
                        NoaLog.w(TAG, "Bluetooth audio not available")
                        false
                    }
                }
                "earpiece" -> {
                    audioManager.isSpeakerphoneOn = false
                    audioManager.isBluetoothScoOn = false
                    true
                }
                else -> {
                    NoaLog.w(TAG, "Unknown device type: $deviceType")
                    false
                }
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error setting audio device: ${e.message}")
            false
        }
    }
    
    private fun isBluetoothA2dpConnected(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                devices.any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP }
            } else {
                // Fallback: Check if Bluetooth A2DP is on
                audioManager.isBluetoothA2dpOn
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error checking Bluetooth A2DP connection: ${e.message}")
            false
        }
    }
    
    private fun preventBluetoothScoMode(): Boolean {
        return try {
            // Disable SCO mode to prevent conflicts with A2DP
            if (audioManager.isBluetoothScoOn) {
                audioManager.stopBluetoothSco()
                audioManager.isBluetoothScoOn = false
                NoaLog.d(TAG, "Bluetooth SCO mode disabled to prevent A2DP conflicts")
                true
            } else {
                NoaLog.d(TAG, "Bluetooth SCO mode was already disabled")
                true
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error preventing Bluetooth SCO mode: ${e.message}")
            false
        }
    }
    
    private fun optimizeForBluetoothHeadphones(): Boolean {
        return try {
            if (isBluetoothA2dpConnected()) {
                // For A2DP devices (like Pixel Buds), ensure we don't use SCO mode
                preventBluetoothScoMode()
                
                // Set appropriate audio mode for voice communication over A2DP
                audioManager.mode = AudioManager.MODE_NORMAL
                
                // Ensure speakerphone is off so audio goes to Bluetooth device
                audioManager.isSpeakerphoneOn = false
                
                NoaLog.d(TAG, "Audio optimized for Bluetooth A2DP headphones")
                true
            } else {
                NoaLog.d(TAG, "No Bluetooth A2DP device connected")
                false
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error optimizing for Bluetooth headphones: ${e.message}")
            false
        }
    }
    
    private fun getBluetoothAudioState(): Map<String, Any> {
        return try {
            mapOf(
                "isA2dpConnected" to isBluetoothA2dpConnected(),
                "isScoOn" to audioManager.isBluetoothScoOn,
                "isScoAvailable" to audioManager.isBluetoothScoAvailableOffCall,
                "audioMode" to audioManager.mode,
                "isSpeakerOn" to audioManager.isSpeakerphoneOn,
                "connectedDevices" to getConnectedBluetoothDevices()
            )
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error getting Bluetooth audio state: ${e.message}")
            mapOf("error" to (e.message ?: e.toString()))
        }
    }
    
    private fun getConnectedBluetoothDevices(): List<Map<String, String>> {
        val devices = mutableListOf<Map<String, String>>()
        
        try {
            bluetoothHeadset?.connectedDevices?.forEach { device ->
                devices.add(mapOf(
                    "name" to (device.name ?: "Unknown"),
                    "address" to device.address,
                    "type" to "headset"
                ))
            }
        } catch (e: Exception) {
            NoaLog.e(TAG, "Error getting connected Bluetooth devices: ${e.message}")
        }
        
        return devices
    }
    
    private fun getDeviceTypeString(type: Int): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return when (type) {
                AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "earpiece"
                AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
                AudioDeviceInfo.TYPE_WIRED_HEADSET -> "wired_headset"
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "wired_headphones"
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "bluetooth_sco"
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "bluetooth_a2dp"
                AudioDeviceInfo.TYPE_USB_DEVICE -> "usb"
                AudioDeviceInfo.TYPE_USB_HEADSET -> "usb_headset"
                else -> "unknown"
            }
        }
        return "unknown"
    }
    
    // Bluetooth Event Handlers
    
    private fun handleBluetoothHeadsetConnectionChange(intent: Intent) {
        val state = intent.getIntExtra(BluetoothProfile.EXTRA_STATE, BluetoothProfile.STATE_DISCONNECTED)
        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
        
        when (state) {
            BluetoothProfile.STATE_CONNECTED -> {
                NoaLog.d(TAG, "Bluetooth headset connected: ${device?.name}")
                // Notify Flutter about the connection
                audioMethodChannel?.invokeMethod("onBluetoothDeviceConnected", mapOf(
                    "name" to (device?.name ?: "Unknown"),
                    "address" to (device?.address ?: "Unknown"),
                    "type" to "headset"
                ))
            }
            BluetoothProfile.STATE_DISCONNECTED -> {
                NoaLog.d(TAG, "Bluetooth headset disconnected: ${device?.name}")
                // Notify Flutter about the disconnection
                audioMethodChannel?.invokeMethod("onBluetoothDeviceDisconnected", mapOf(
                    "name" to (device?.name ?: "Unknown"),
                    "address" to (device?.address ?: "Unknown"),
                    "type" to "headset"
                ))
            }
        }
    }
    
    private fun handleBluetoothAudioStateChange(intent: Intent) {
        val state = intent.getIntExtra(BluetoothProfile.EXTRA_STATE, BluetoothHeadset.STATE_AUDIO_DISCONNECTED)
        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
        
        when (state) {
            BluetoothHeadset.STATE_AUDIO_CONNECTED -> {
                NoaLog.d(TAG, "Bluetooth audio connected: ${device?.name}")
                // If this is an A2DP device, optimize for it
                if (isBluetoothA2dpConnected()) {
                    optimizeForBluetoothHeadphones()
                }
            }
            BluetoothHeadset.STATE_AUDIO_DISCONNECTED -> {
                NoaLog.d(TAG, "Bluetooth audio disconnected: ${device?.name}")
            }
        }
    }
    
    private fun handleScoAudioStateChange(intent: Intent) {
        val state = intent.getIntExtra(AudioManager.EXTRA_SCO_AUDIO_STATE, AudioManager.SCO_AUDIO_STATE_DISCONNECTED)
        
        when (state) {
            AudioManager.SCO_AUDIO_STATE_CONNECTED -> {
                NoaLog.d(TAG, "SCO audio connected")
                // If we have A2DP devices, we might want to prevent SCO mode
                if (isBluetoothA2dpConnected()) {
                    NoaLog.w(TAG, "SCO connected while A2DP device present - this may cause audio issues")
                }
            }
            AudioManager.SCO_AUDIO_STATE_DISCONNECTED -> {
                NoaLog.d(TAG, "SCO audio disconnected")
            }
            AudioManager.SCO_AUDIO_STATE_ERROR -> {
                NoaLog.e(TAG, "SCO audio error")
            }
        }
    }
    
    private fun handleBluetoothAdapterStateChange(intent: Intent) {
        val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
        
        when (state) {
            BluetoothAdapter.STATE_ON -> {
                NoaLog.d(TAG, "Bluetooth adapter enabled")
            }
            BluetoothAdapter.STATE_OFF -> {
                NoaLog.d(TAG, "Bluetooth adapter disabled")
                // Clean up audio routing when Bluetooth is disabled
                audioManager.isSpeakerphoneOn = true
                audioManager.isBluetoothScoOn = false
            }
        }
    }
}
