package xyz.brilliant.noa

import android.util.Log

/**
 * Debug-only logcat helper. Store/release builds (`BuildConfig.DEBUG == false`)
 * drop every call so first-party logs do not appear in production.
 */
internal object NoaLog {
    fun d(tag: String, msg: String, tr: Throwable? = null) {
        if (!BuildConfig.DEBUG) {
            return
        }
        if (tr != null) {
            Log.d(tag, msg, tr)
        } else {
            Log.d(tag, msg)
        }
    }

    fun i(tag: String, msg: String, tr: Throwable? = null) {
        if (!BuildConfig.DEBUG) {
            return
        }
        if (tr != null) {
            Log.i(tag, msg, tr)
        } else {
            Log.i(tag, msg)
        }
    }

    fun w(tag: String, msg: String, tr: Throwable? = null) {
        if (!BuildConfig.DEBUG) {
            return
        }
        if (tr != null) {
            Log.w(tag, msg, tr)
        } else {
            Log.w(tag, msg)
        }
    }

    fun e(tag: String, msg: String, tr: Throwable? = null) {
        if (!BuildConfig.DEBUG) {
            return
        }
        if (tr != null) {
            Log.e(tag, msg, tr)
        } else {
            Log.e(tag, msg)
        }
    }
}
