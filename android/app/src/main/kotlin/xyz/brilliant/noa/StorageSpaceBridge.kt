package xyz.brilliant.noa

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.os.storage.StorageManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Free storage for on-device model downloads, and the system screen that
 * frees some up. No permission is needed for either.
 *
 * `freeBytes`: [StorageManager.getAllocatableBytes] for the app's own volume
 * (it counts cache files the system can clear for us, Google's recommended
 * measure), falling back to [StatFs]. Null when neither can be read. Read on
 * a worker thread: the system may take seconds to answer.
 *
 * `openManageStorage`: [StorageManager.ACTION_MANAGE_STORAGE] with the bytes
 * Noa needs, falling back to the internal storage settings screen.
 */
class StorageSpaceBridge(
    context: Context,
) {
    companion object {
        const val CHANNEL = "xyz.brilliant.noa/storage_space"
        private const val TAG = "StorageSpaceBridge"
    }

    private val appContext = context.applicationContext
    private var channel: MethodChannel? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(::onMethodCall)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
        worker.shutdown()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "freeBytes" -> worker.execute {
                val bytes = freeBytes()
                main.post { result.success(bytes) }
            }
            "openManageStorage" -> {
                val bytes = (call.argument<Number>("bytes"))?.toLong() ?: 0L
                result.success(openManageStorage(bytes))
            }
            else -> result.notImplemented()
        }
    }

    private fun freeBytes(): Long? {
        val dir = appContext.filesDir
        try {
            val storage =
                appContext.getSystemService(Context.STORAGE_SERVICE) as StorageManager
            return storage.getAllocatableBytes(storage.getUuidForPath(dir))
        } catch (e: Exception) {
            NoaLog.w(TAG, "getAllocatableBytes failed: ${e.message}")
        }
        return try {
            StatFs(dir.path).availableBytes
        } catch (e: Exception) {
            NoaLog.w(TAG, "StatFs failed: ${e.message}")
            null
        }
    }

    /** True when a storage screen opened. */
    private fun openManageStorage(bytes: Long): Boolean {
        val manage = Intent(StorageManager.ACTION_MANAGE_STORAGE)
        if (bytes > 0) {
            manage.putExtra(StorageManager.EXTRA_REQUESTED_BYTES, bytes)
        }
        for (intent in listOf(
            manage,
            Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )) {
            try {
                appContext.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (e: Exception) {
                NoaLog.w(TAG, "open ${intent.action} failed: ${e.message}")
            }
        }
        return false
    }
}
