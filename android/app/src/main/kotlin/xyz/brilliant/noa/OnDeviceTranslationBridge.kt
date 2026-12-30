package xyz.brilliant.noa

import com.google.android.gms.tasks.Tasks
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.TranslateRemoteModel
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * On-phone translation for the Live Translator MiniApp step (Google ML Kit).
 * Text never leaves the phone; ML Kit downloads one language model (~30 MB)
 * per language the first time it is needed.
 *
 * `status {source, target}` → "installed" | "downloadable" | "unsupported".
 * `download {source, target, wifiOnly}` → true when both models are ready.
 * `translate {source, target, text}` → the translation.
 * `close` → releases the translators.
 *
 * Languages are BCP-47 codes ("en", "es"); ML Kit's own codes match for the
 * languages Noa offers.
 */
class OnDeviceTranslationBridge {
    companion object {
        const val CHANNEL = "xyz.brilliant.noa/on_device_translation"
        private const val TAG = "OnDeviceTranslation"
    }

    private var channel: MethodChannel? = null
    private val translators = mutableMapOf<String, Translator>()

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(::onMethodCall)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
        closeAll()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "close") {
            closeAll()
            result.success(null)
            return
        }
        val source = TranslateLanguage.fromLanguageTag(call.argument<String>("source") ?: "")
        val target = TranslateLanguage.fromLanguageTag(call.argument<String>("target") ?: "")
        if (source == null || target == null) {
            if (call.method == "status") {
                result.success("unsupported")
            } else {
                result.error("unsupported", "Language pair not supported on this phone", null)
            }
            return
        }
        when (call.method) {
            "status" -> status(source, target, result)
            "download" -> download(source, target, call.argument<Boolean>("wifiOnly") ?: true, result)
            "translate" -> translate(source, target, call.argument<String>("text") ?: "", result)
            else -> result.notImplemented()
        }
    }

    private fun status(source: String, target: String, result: MethodChannel.Result) {
        RemoteModelManager.getInstance()
            .getDownloadedModels(TranslateRemoteModel::class.java)
            .addOnSuccessListener { models ->
                val have = models.map { it.language }.toSet()
                // Not in the list (English included): "downloadable", and
                // `download` returns at once when ML Kit already has it.
                val ready = source in have && target in have
                result.success(if (ready) "installed" else "downloadable")
            }
            .addOnFailureListener { e ->
                NoaLog.w(TAG, "status failed: ${e.message}")
                result.success("downloadable")
            }
    }

    private fun download(
        source: String,
        target: String,
        wifiOnly: Boolean,
        result: MethodChannel.Result,
    ) {
        val conditions = DownloadConditions.Builder().apply {
            if (wifiOnly) {
                requireWifi()
            }
        }.build()
        // Through the model manager, not a Translator: closing the step's
        // translators must not cancel a download that is still running.
        val manager = RemoteModelManager.getInstance()
        val downloads = listOf(source, target).distinct().map {
            manager.download(TranslateRemoteModel.Builder(it).build(), conditions)
        }
        Tasks.whenAll(downloads)
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { e ->
                NoaLog.w(TAG, "download $source→$target failed: ${e.message}")
                result.success(false)
            }
    }

    private fun translate(
        source: String,
        target: String,
        text: String,
        result: MethodChannel.Result,
    ) {
        translator(source, target)
            .translate(text)
            .addOnSuccessListener { result.success(it) }
            .addOnFailureListener { e ->
                result.error("translate_failed", e.message, null)
            }
    }

    private fun translator(source: String, target: String): Translator {
        val key = "$source|$target"
        return translators.getOrPut(key) {
            Translation.getClient(
                TranslatorOptions.Builder()
                    .setSourceLanguage(source)
                    .setTargetLanguage(target)
                    .build(),
            )
        }
    }

    private fun closeAll() {
        translators.values.forEach { it.close() }
        translators.clear()
    }
}
