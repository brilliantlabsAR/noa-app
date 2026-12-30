package xyz.brilliant.noa

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import androidx.activity.result.contract.ActivityResultContracts
import com.google.android.play.core.aipacks.AiPackManagerFactory
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val AIPACK_CHANNEL = "app/aipack"
        private const val TAG = "MainActivity"
    }

    // Play AI-pack cellular confirmation — must be registered at Activity
    // creation. Approval resumes the paused pack fetch automatically.
    private val aiPackConfirm = registerForActivityResult(
        ActivityResultContracts.StartIntentSenderForResult(),
    ) { /* fetch resumes automatically */ }
    
    private val audioManagementBridge = AudioManagementBridge(this)
    private var aiPackMethodChannel: MethodChannel? = null
    private var ttsAudioBridge: TtsAudioBridge? = null
    private var aecBridge: AecBridge? = null
    private var haloAudioTxPacer: HaloAudioTxPacer? = null
    private var phoneCallMonitor: PhoneCallMonitor? = null
    private var powerSaveMonitor: PowerSaveMonitor? = null
    private var storageSpaceBridge: StorageSpaceBridge? = null
    private var onDeviceTranslationBridge: OnDeviceTranslationBridge? = null
    private var headingMonitor: HeadingMonitor? = null
    
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        // Create notification channel for foreground service BEFORE any service initialization
        createNotificationChannel()
        
        // Initialize audio management
        audioManagementBridge.start()
    }
    
    /**
     * Creates the notification channel required for foreground service.
     * Must be called before starting any foreground service to prevent timing issues in Release builds.
     */
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Must match the channelId used by FlutterForegroundTask.init() in
            // lib/core/utils/foreground_service.dart — a mismatch means this
            // pre-created channel is never used and release builds can race
            // channel creation on first FGS start.
            val channelId = "noa_foreground_halo_connected"
            val channelName = "Halo Connection Service"
            val channelDescription = "Maintains connection to your Halo device"
            val importance = NotificationManager.IMPORTANCE_LOW
            
            val channel = NotificationChannel(channelId, channelName, importance).apply {
                description = channelDescription
                setShowBadge(false)
                enableLights(false)
                enableVibration(false)
                setSound(null, null)
            }
            
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
            
            NoaLog.d(TAG, "Notification channel '$channelId' created for foreground service")
        }
    }
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Ensure previous channels are cleaned up
        aiPackMethodChannel?.setMethodCallHandler(null)
        
        // Set up audio management method channel
        audioManagementBridge.register(flutterEngine.dartExecutor.binaryMessenger)
        
        setupAiPackMethodChannel(flutterEngine)

        ttsAudioBridge?.unregister()
        ttsAudioBridge = TtsAudioBridge(this, flutterEngine.dartExecutor.binaryMessenger).also {
            it.register()
        }

        haloAudioTxPacer?.unregister()
        haloAudioTxPacer = HaloAudioTxPacer { flutterEngine }.also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        phoneCallMonitor?.unregister()
        phoneCallMonitor = PhoneCallMonitor(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        powerSaveMonitor?.unregister()
        powerSaveMonitor = PowerSaveMonitor(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        storageSpaceBridge?.unregister()
        storageSpaceBridge = StorageSpaceBridge(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        onDeviceTranslationBridge?.unregister()
        onDeviceTranslationBridge = OnDeviceTranslationBridge().also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        headingMonitor?.unregister()
        headingMonitor = HeadingMonitor(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        aecBridge?.unregister()
        val ttsBridge = ttsAudioBridge
        aecBridge = AecBridge(
            flutterEngine.dartExecutor.binaryMessenger,
            playbackHeadProvider = {
                ttsBridge?.currentPlaybackHeadPosition() ?: 0L
            },
        ).also {
            it.register()
        }
    }
    
    private fun setupAiPackMethodChannel(flutterEngine: FlutterEngine) {
        aiPackMethodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AIPACK_CHANNEL,
        )
        aiPackMethodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "showConfirmation" -> {
                    try {
                        val shown = AiPackManagerFactory.getInstance(this)
                            .showConfirmationDialog(aiPackConfirm)
                        result.success(shown)
                    } catch (e: Exception) {
                        NoaLog.e(TAG, "AI pack showConfirmation failed: ${e.message}", e)
                        result.error(
                            "AIPACK_CONFIRM_FAILED",
                            e.message ?: e.toString(),
                            null,
                        )
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        NoaLog.d(TAG, "AI pack method channel handler set successfully")
    }

    override fun onDestroy() {
        NoaLog.d(TAG, "Cleaning up method channels and audio management")
        audioManagementBridge.unregister()
        aiPackMethodChannel?.setMethodCallHandler(null)
        aiPackMethodChannel = null
        ttsAudioBridge?.unregister()
        ttsAudioBridge = null
        aecBridge?.unregister()
        aecBridge = null
        powerSaveMonitor?.unregister()
        powerSaveMonitor = null
        storageSpaceBridge?.unregister()
        storageSpaceBridge = null
        onDeviceTranslationBridge?.unregister()
        onDeviceTranslationBridge = null
        headingMonitor?.unregister()
        headingMonitor = null
        
        audioManagementBridge.stop()
        
        super.onDestroy()
    }
}
