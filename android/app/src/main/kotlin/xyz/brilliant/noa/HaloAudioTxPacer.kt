package xyz.brilliant.noa

import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.ArrayDeque
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Native 10ms LC3 Audio TX pacer — keeps Halo speaker timing off the Flutter UI isolate.
 *
 * Writes the same FBP-owned [BluetoothGatt] (no second connection) via reflection
 * into flutter_blue_plus's connected-device map.
 *
 * Watermark + underrun grace absorb encode/IPC stalls. Late ticks catch up with
 * multi-frame N×40 GATT writes; empty grace replays a cached comfort LC3 frame.
 */
class HaloAudioTxPacer(
    private val flutterEngineProvider: () -> FlutterEngine?,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    companion object {
        private const val TAG = "HaloAudioTxPacer"
        const val METHOD_CHANNEL = "xyz.brilliant.noa/halo_audio_tx"
        const val EVENT_CHANNEL = "xyz.brilliant.noa/halo_audio_tx_events"
        private const val INTERVAL_MS = 10L
        /** Retry sooner than full cadence when GATT rejects a write as busy. */
        private const val BUSY_RETRY_MS = 3L
        /** ~5s of LC3 @ 10ms/frame. Prefer headroom + drop-oldest over wipe. */
        private const val MAX_FRAMES = 500
        private const val MAX_CONSECUTIVE_FAILURES = 200
        private const val BUSY_LOG_EVERY = 200
        private const val UNDERRUN_LOG_EVERY = 50
        private const val DROP_LOG_EVERY = 100
        private const val START_WATERMARK_FRAMES = 50 // ~500ms
        private const val START_FORCE_MS = 700L
        private const val UNDERRUN_GRACE_TICKS = 80 // ~800ms comfort
        private const val HEALTHY_DEPTH_FRAMES = 35
        private const val MAX_CATCH_UP_FRAMES = 4
        private const val LC3_FRAME_BYTES = 40
        private const val MAX_FRAMES_PER_GATT_WRITE = 12 // ≤480B N×40
        private val SERVICE_UUID: UUID =
            UUID.fromString("7a230001-5475-a6a4-654c-8431f6ad49c4")
        private val AUDIO_TX_UUID: UUID =
            UUID.fromString("7a230005-5475-a6a4-654c-8431f6ad49c4")
    }

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    private var thread: HandlerThread? = null
    private var handler: Handler? = null

    private val queue = ArrayDeque<ByteArray>()
    private val pacing = AtomicBoolean(false)
    private var remoteId: String? = null
    private var gatt: BluetoothGatt? = null
    private var characteristic: BluetoothGattCharacteristic? = null
    private var reportEmpty = false
    private var dropLogCounter = 0
    private var busyLogCounter = 0
    private var underrunLogCounter = 0
    private var consecutiveFailures = 0
    private var consecutiveBusyRetries = 0
    private var underrunGraceRemaining = 0
    private var streamStarted = false
    /** No more audio is coming: play out the queue, then stop without grace. */
    private var finishing = false
    private var firstEnqueueUptimeMs = 0L
    private var highWater = 0
    private val underrunSkips = AtomicInteger(0)
    private val busyRetries = AtomicInteger(0)
    private val drops = AtomicInteger(0)
    private val catchUpWrites = AtomicInteger(0)
    private val comfortWrites = AtomicInteger(0)
    private var comfortFrame: ByteArray? = null
    private var nextDeadlineUptimeMs = 0L
    /** Next tick delay suggested by the last [tickOnce] (10ms cadence or busy retry). */
    private var nextDelayMs = INTERVAL_MS
    /** Send trace (logs only): when frames actually go out to Halo. */
    private var lastWriteUptimeMs = 0L
    private var traceSpeechSent = 0
    private var traceComfortSent = 0
    private var traceStreamStartMs = 0L

    private val tickRunnable =
        object : Runnable {
            override fun run() {
                val h = handler ?: return
                val start = SystemClock.uptimeMillis()
                nextDelayMs = INTERVAL_MS
                tickOnce()
                if (pacing.get()) {
                    val next = start + nextDelayMs
                    h.postAtTime(this, next)
                }
            }
        }

    fun register(messenger: io.flutter.plugin.common.BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
        ensureThread()
        NoaLog.i(TAG, "registered")
    }

    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        eventSink = null
        // Stop on the HandlerThread to avoid racing queue/GATT clears with tick.
        val h = handler
        if (h != null) {
            h.post {
                stopInternal()
                thread?.quitSafely()
                thread = null
                handler = null
            }
        } else {
            stopInternal()
            thread?.quitSafely()
            thread = null
            handler = null
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "bind" -> {
                val id = call.argument<String>("remoteId")
                if (id.isNullOrBlank()) {
                    result.success(false)
                    return
                }
                post {
                    val ok = bindInternal(id)
                    Handler(android.os.Looper.getMainLooper()).post {
                        result.success(ok)
                    }
                }
            }
            "enqueue" -> {
                val bytes = call.arguments as? ByteArray
                if (bytes != null) {
                    post { enqueueInternal(bytes) }
                }
                result.success(null)
            }
            "enqueueBatch" -> {
                val list = call.arguments as? List<*>
                if (list != null && list.isNotEmpty()) {
                    post {
                        for (item in list) {
                            val bytes = item as? ByteArray ?: continue
                            enqueueInternal(bytes)
                        }
                    }
                }
                // ACK immediately — Dart fire-and-forgets; work runs on pacer thread.
                result.success(null)
            }
            "clear" -> {
                post {
                    // Report what was discarded so Dart can log it (clip trace).
                    val n = synchronized(queue) { queue.size }
                    val started = streamStarted
                    val sent = traceSpeechSent
                    val sinceWrite =
                        if (lastWriteUptimeMs == 0L) -1L
                        else SystemClock.uptimeMillis() - lastWriteUptimeMs
                    // Stop pacing too: with an empty queue and no started
                    // stream, tickOnce() returns at the start watermark and
                    // never clears it, so isTransmitting stays true and
                    // display/photo traffic keeps yielding.
                    pacing.set(false)
                    handler?.removeCallbacks(tickRunnable)
                    clearInternal()
                    Handler(android.os.Looper.getMainLooper()).post {
                        result.success(
                            mapOf(
                                "frames" to n,
                                "started" to started,
                                "sentSpeech" to sent,
                                "sinceWriteMs" to sinceWrite,
                            ),
                        )
                    }
                }
            }
            "finish" -> {
                post {
                    val n = synchronized(queue) { queue.size }
                    // The next tick stops the stream once the queue is empty.
                    finishing = pacing.get()
                    Handler(android.os.Looper.getMainLooper()).post {
                        result.success(n)
                    }
                }
            }
            "stop" -> {
                post { stopInternal() }
                result.success(null)
            }
            "armEmpty" -> {
                post { reportEmpty = true }
                result.success(null)
            }
            "bufferedFrames" -> {
                post {
                    val n: Int
                    val transmitting: Boolean
                    synchronized(queue) {
                        n = queue.size
                        transmitting = isTransmittingLocked(n)
                    }
                    Handler(android.os.Looper.getMainLooper()).post {
                        // Map so Dart can keep soft-yield during underrun grace.
                        result.success(
                            hashMapOf<String, Any>(
                                "depth" to n,
                                "transmitting" to transmitting,
                            ),
                        )
                    }
                }
            }
            "txStats" -> {
                post {
                    val depth: Int
                    val transmitting: Boolean
                    synchronized(queue) {
                        depth = queue.size
                        transmitting = isTransmittingLocked(depth)
                    }
                    val map =
                        hashMapOf<String, Any>(
                            "depth" to depth,
                            "transmitting" to transmitting,
                            "highWater" to highWater,
                            "underrunSkips" to underrunSkips.get(),
                            "busyRetries" to busyRetries.get(),
                            "drops" to drops.get(),
                            "catchUpWrites" to catchUpWrites.get(),
                            "comfortWrites" to comfortWrites.get(),
                            "healthy" to (depth >= HEALTHY_DEPTH_FRAMES),
                        )
                    Handler(android.os.Looper.getMainLooper()).post {
                        result.success(map)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    @Synchronized
    private fun ensureThread() {
        if (thread != null && handler != null) {
            return
        }
        // URGENT_AUDIO keeps 10ms ticks on schedule even when VAD/WW inference
        // is saturating the CPU (default-priority threads get starved there).
        val t =
            HandlerThread(
                "HaloAudioTxPacer",
                android.os.Process.THREAD_PRIORITY_URGENT_AUDIO,
            ).also { it.start() }
        thread = t
        handler = Handler(t.looper)
    }

    private fun post(block: () -> Unit) {
        ensureThread()
        val h = handler
        if (h == null) {
            // Should be unreachable after synchronized ensureThread.
            NoaLog.w(TAG, "post: handler null after ensureThread — running inline")
            block()
        } else {
            h.post(block)
        }
    }

    private fun bindInternal(id: String): Boolean {
        remoteId = id
        val resolved = resolveGatt(id)
        if (resolved == null) {
            NoaLog.w(TAG, "bind: no FBP GATT for $id")
            gatt = null
            characteristic = null
            return false
        }
        val (g, c) = resolved
        gatt = g
        characteristic = c
        NoaLog.i(TAG, "bind ok remoteId=$id char=${c.uuid}")
        return true
    }

    private fun enqueueInternal(frame: ByteArray) {
        if (characteristic == null || gatt == null) {
            return
        }
        synchronized(queue) {
            if (queue.size >= MAX_FRAMES) {
                // Drop oldest only — clearing the whole queue deleted seconds of
                // already-encoded speech ("eating" words mid-utterance).
                val removeCount = queue.size - MAX_FRAMES + 1
                repeat(removeCount.coerceAtLeast(1)) {
                    if (queue.isNotEmpty()) {
                        queue.removeFirst()
                    }
                }
                drops.incrementAndGet()
                dropLogCounter++
                if (dropLogCounter % DROP_LOG_EVERY == 0) {
                    NoaLog.w(
                        TAG,
                        "[HALO_BACKPRESSURE] Buffer full — dropped $removeCount oldest " +
                            "(max=$MAX_FRAMES depth=${queue.size})",
                    )
                }
            }
            if (comfortFrame == null && frame.size == LC3_FRAME_BYTES) {
                comfortFrame = frame.copyOf()
            }
            if (queue.isEmpty() && !streamStarted) {
                firstEnqueueUptimeMs = SystemClock.uptimeMillis()
            }
            queue.addLast(frame)
            if (queue.size > highWater) {
                highWater = queue.size
            }
            // Fresh frames cancel underrun grace.
            underrunGraceRemaining = 0
            finishing = false
        }
        startPacingIfNeeded()
    }

    private fun clearInternal() {
        synchronized(queue) {
            queue.clear()
        }
        reportEmpty = false
        underrunGraceRemaining = 0
        finishing = false
        streamStarted = false
        firstEnqueueUptimeMs = 0L
        nextDeadlineUptimeMs = 0L
        // Retain comfortFrame across mid-utterance clear(); cleared in stopInternal.
    }

    private fun stopInternal(emitLost: Boolean = false, reason: String = "stopped") {
        val hadLink = gatt != null || characteristic != null
        pacing.set(false)
        handler?.removeCallbacks(tickRunnable)
        clearInternal()
        consecutiveFailures = 0
        consecutiveBusyRetries = 0
        busyLogCounter = 0
        underrunLogCounter = 0
        comfortFrame = null
        catchUpWrites.set(0)
        comfortWrites.set(0)
        gatt = null
        characteristic = null
        remoteId = null
        if (emitLost && hadLink) {
            emitLinkLost(reason)
        }
    }

    private fun startPacingIfNeeded() {
        if (pacing.compareAndSet(false, true)) {
            handler?.post(tickRunnable)
        }
    }

    /** Caller must hold [queue] lock when passing [depth]. */
    private fun isTransmittingLocked(depth: Int): Boolean {
        return depth > 0 || underrunGraceRemaining > 0 || pacing.get()
    }

    private fun framesBehindSchedule(now: Long): Int {
        if (nextDeadlineUptimeMs == 0L) {
            return 1
        }
        if (now <= nextDeadlineUptimeMs) {
            return 1
        }
        val lateMs = now - nextDeadlineUptimeMs
        val extra = (lateMs / INTERVAL_MS).toInt()
        return minOf(MAX_CATCH_UP_FRAMES, 1 + extra)
    }

    private fun advanceDeadline(wroteFrames: Int, now: Long) {
        if (wroteFrames <= 0) {
            return
        }
        val step = INTERVAL_MS * wroteFrames
        if (nextDeadlineUptimeMs == 0L) {
            nextDeadlineUptimeMs = now + step
            return
        }
        nextDeadlineUptimeMs += step
        // Resync deadline after long stalls.
        if (nextDeadlineUptimeMs + 50L < now) {
            nextDeadlineUptimeMs = now + INTERVAL_MS
        }
    }

    /** Writes whole LC3 frames as one N×40 payload. Returns accepted count (0 if busy). */
    private fun writeLc3Batch(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        frames: List<ByteArray>,
    ): Int {
        if (frames.isEmpty()) {
            return 0
        }
        val payload =
            if (frames.size == 1) {
                frames[0]
            } else {
                val out = ByteArray(frames.size * LC3_FRAME_BYTES)
                var off = 0
                for (f in frames) {
                    if (f.size != LC3_FRAME_BYTES) {
                        // Non-40B frame in batch — write first frame only.
                        return if (writeFrame(gatt, characteristic, frames[0])) 1 else 0
                    }
                    System.arraycopy(f, 0, out, off, LC3_FRAME_BYTES)
                    off += LC3_FRAME_BYTES
                }
                out
            }
        return if (writeFrame(gatt, characteristic, payload)) frames.size else 0
    }

    private fun tickOnce() {
        val g = gatt
        val c = characteristic
        if (g == null || c == null) {
            pacing.set(false)
            if (remoteId != null) {
                emitLinkLost("gatt_null")
                remoteId = null
            }
            return
        }

        val depth: Int
        synchronized(queue) {
            depth = queue.size
        }

        if (!streamStarted) {
            val waited =
                if (firstEnqueueUptimeMs == 0L) {
                    0L
                } else {
                    SystemClock.uptimeMillis() - firstEnqueueUptimeMs
                }
            if (!finishing && depth < START_WATERMARK_FRAMES && waited < START_FORCE_MS) {
                return
            }
            streamStarted = true
            nextDeadlineUptimeMs = SystemClock.uptimeMillis()
            NoaLog.i(
                TAG,
                "[HALO_TX] stream start depth=$depth waitedMs=$waited",
            )
            val startMs = SystemClock.uptimeMillis()
            val pause = if (lastWriteUptimeMs == 0L) -1L else startMs - lastWriteUptimeMs
            emitTrace(
                mapOf(
                    "kind" to "start",
                    "depth" to depth,
                    "waitedMs" to waited,
                    "pauseMs" to pause,
                    "prevSpeech" to traceSpeechSent,
                    "prevComfort" to traceComfortSent,
                ),
            )
            traceSpeechSent = 0
            traceComfortSent = 0
            traceStreamStartMs = startMs
            lastWriteUptimeMs = startMs
        }

        val now = SystemClock.uptimeMillis()
        var toWrite = framesBehindSchedule(now)
        var wroteFrames = 0

        while (wroteFrames < toWrite) {
            val batch: MutableList<ByteArray> = ArrayList()
            var comfort = false
            synchronized(queue) {
                if (queue.isEmpty()) {
                    underrunGraceRemaining--
                    if (underrunGraceRemaining >= 0 && !finishing) {
                        underrunSkips.incrementAndGet()
                        underrunLogCounter++
                        if (underrunLogCounter % UNDERRUN_LOG_EVERY == 0) {
                            NoaLog.w(
                                TAG,
                                "[HALO_TX][UNDERRUN] grace comfort remaining=$underrunGraceRemaining hasPad=${comfortFrame != null}",
                            )
                        }
                        val pad = comfortFrame
                        if (pad != null) {
                            batch.add(pad)
                            comfort = true
                        }
                    } else {
                        pacing.set(false)
                        finishing = false
                        streamStarted = false
                        firstEnqueueUptimeMs = 0L
                        nextDeadlineUptimeMs = 0L
                        emitTrace(
                            mapOf(
                                "kind" to "end",
                                "speech" to traceSpeechSent,
                                "comfort" to traceComfortSent,
                                "durMs" to SystemClock.uptimeMillis() - traceStreamStartMs,
                            ),
                        )
                        emitEmpty()
                        return
                    }
                } else {
                    val remaining = toWrite - wroteFrames
                    val n =
                        minOf(
                            remaining,
                            MAX_FRAMES_PER_GATT_WRITE,
                            queue.size,
                        )
                    repeat(n) {
                        batch.add(queue.removeFirst())
                    }
                }
            }

            if (batch.isEmpty()) {
                // Grace without comfort pad: skip this 10ms slot.
                wroteFrames += 1
                continue
            }

            val accepted = writeLc3Batch(g, c, batch)
            if (accepted == 0) {
                consecutiveFailures++
                consecutiveBusyRetries++
                busyRetries.incrementAndGet()
                if (!comfort) {
                    synchronized(queue) {
                        // Re-queue failed frames at head (reverse pop order).
                        for (i in batch.indices.reversed()) {
                            queue.addFirst(batch[i])
                        }
                    }
                }
                if (consecutiveFailures >= MAX_CONSECUTIVE_FAILURES) {
                    NoaLog.w(TAG, "GATT write failing persistently, stopping pacer")
                    stopInternal(emitLost = true, reason = "gatt_write_failures")
                    return
                }
                nextDelayMs = BUSY_RETRY_MS
                busyLogCounter++
                if (busyLogCounter % BUSY_LOG_EVERY == 0) {
                    NoaLog.w(
                        TAG,
                        "[HALO_TX][GATT_BUSY] retried=$busyLogCounter consecutive=$consecutiveBusyRetries",
                    )
                }
                break
            }

            consecutiveFailures = 0
            consecutiveBusyRetries = 0
            noteWrite(if (comfort) 0 else accepted, if (comfort) accepted else 0)
            if (comfort) {
                comfortWrites.addAndGet(accepted)
            } else if (accepted > 1 || wroteFrames > 0) {
                catchUpWrites.incrementAndGet()
            }
            wroteFrames += accepted

            synchronized(queue) {
                if (queue.isEmpty() && !comfort) {
                    underrunGraceRemaining = UNDERRUN_GRACE_TICKS
                }
            }
        }

        advanceDeadline(maxOf(wroteFrames, 1), now)
    }

    /** Logs a mid-stream pause of 100 ms or more between writes to Halo. */
    private fun noteWrite(speech: Int, comfort: Int) {
        val now = SystemClock.uptimeMillis()
        if (streamStarted && lastWriteUptimeMs != 0L && now - lastWriteUptimeMs >= 100L) {
            val depth = synchronized(queue) { queue.size }
            emitTrace(
                mapOf(
                    "kind" to "gap",
                    "pauseMs" to (now - lastWriteUptimeMs),
                    "speechBefore" to traceSpeechSent,
                    "depth" to depth,
                ),
            )
        }
        lastWriteUptimeMs = now
        traceSpeechSent += speech
        traceComfortSent += comfort
    }

    private fun emitTrace(fields: Map<String, Any>) {
        val sink = eventSink ?: return
        val map = HashMap<String, Any>(fields)
        map["event"] = "tx_trace"
        Handler(android.os.Looper.getMainLooper()).post {
            try {
                sink.success(map)
            } catch (e: Throwable) {
                NoaLog.w(TAG, "emitTrace failed: $e")
            }
        }
    }

    private fun emitEmpty() {
        reportEmpty = false
        underrunGraceRemaining = 0
        val sink = eventSink ?: return
        Handler(android.os.Looper.getMainLooper()).post {
            try {
                sink.success("empty")
            } catch (e: Throwable) {
                NoaLog.w(TAG, "emitEmpty failed: $e")
            }
        }
    }

    private fun emitLinkLost(reason: String) {
        val sink = eventSink ?: return
        Handler(android.os.Looper.getMainLooper()).post {
            try {
                sink.success(mapOf("event" to "link_lost", "reason" to reason))
            } catch (e: Throwable) {
                NoaLog.w(TAG, "emitLinkLost failed: $e")
            }
        }
    }

    /** Returns true when the stack accepted the write; false means retry later. */
    private fun writeFrame(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        frame: ByteArray,
    ): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val rv =
                    gatt.writeCharacteristic(
                        characteristic,
                        frame,
                        BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE,
                    )
                rv == BluetoothGatt.GATT_SUCCESS
            } else {
                @Suppress("DEPRECATION")
                characteristic.writeType =
                    BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                @Suppress("DEPRECATION")
                characteristic.value = frame
                @Suppress("DEPRECATION")
                gatt.writeCharacteristic(characteristic)
            }
        } catch (e: Throwable) {
            NoaLog.w(TAG, "write failed: $e")
            false
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun resolveGatt(remoteId: String): Pair<BluetoothGatt, BluetoothGattCharacteristic>? {
        val engine = flutterEngineProvider() ?: return null
        try {
            val pluginClass =
                Class.forName("com.lib.flutter_blue_plus.FlutterBluePlusPlugin")
            val plugin = engine.plugins.get(pluginClass as Class<out io.flutter.embedding.engine.plugins.FlutterPlugin>)
                ?: return null
            val field = pluginClass.getDeclaredField("mConnectedDevices")
            field.isAccessible = true
            val map = field.get(plugin) as? Map<*, *> ?: return null
            // FBP keys are typically uppercase MAC / remote id strings
            var gatt: BluetoothGatt? = map[remoteId] as? BluetoothGatt
            if (gatt == null) {
                val upper = remoteId.uppercase()
                gatt = map[upper] as? BluetoothGatt
            }
            if (gatt == null) {
                for ((k, v) in map) {
                    if (k.toString().equals(remoteId, ignoreCase = true)) {
                        gatt = v as? BluetoothGatt
                        break
                    }
                }
            }
            val g = gatt ?: return null
            val service = g.getService(SERVICE_UUID) ?: return null
            val ch = service.getCharacteristic(AUDIO_TX_UUID) ?: return null
            return g to ch
        } catch (e: Throwable) {
            NoaLog.w(TAG, "resolveGatt reflection failed: $e")
            return null
        }
    }

    /** Arm empty event after producer finishes enqueueing (optional). */
    fun armEmptyReport() {
        post { reportEmpty = true }
    }
}
