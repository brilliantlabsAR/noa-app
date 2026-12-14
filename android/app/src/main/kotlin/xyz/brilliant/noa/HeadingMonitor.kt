package xyz.brilliant.noa

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.display.DisplayManager
import android.location.Location
import android.location.LocationManager
import android.os.SystemClock
import android.view.Display
import android.view.Surface
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * Publishes the phone's compass heading to Flutter while Dart listens.
 *
 * One fused sensor, [Sensor.TYPE_ROTATION_VECTOR] (or
 * [Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR] on phones without a gyroscope),
 * at [SensorManager.SENSOR_DELAY_UI]. The sensor runs only between `onListen`
 * and `onCancel`.
 *
 * Each event is `{magnetic, declination, accuracy}`:
 * - `magnetic`: degrees from magnetic north, -180..180, where the top of the
 *   screen points; when the phone is held upright, where the back points.
 * - `declination`: [GeomagneticField] declination (degrees east) at the last
 *   known location, so Dart can turn it into true north. Null until a
 *   location is known; reading it needs the location permission the map
 *   already has, and no new fix is requested.
 * - `accuracy`: 15 / 30 / 45 degrees for high / medium / low sensor accuracy,
 *   null when unreliable or unknown.
 *
 * A phone with neither sensor gets one `UNAVAILABLE` error event.
 */
class HeadingMonitor(
    context: Context,
) : EventChannel.StreamHandler, SensorEventListener {
    companion object {
        const val EVENT_CHANNEL = "xyz.brilliant.noa/heading_events"
        private const val TAG = "HeadingMonitor"

        /** How often a missing declination is looked up again. */
        private const val DECLINATION_RETRY_MS = 10_000L
    }

    private val appContext = context.applicationContext
    private val sensorManager =
        appContext.getSystemService(Context.SENSOR_SERVICE) as SensorManager?
    private val display: Display? =
        (appContext.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager?)
            ?.getDisplay(Display.DEFAULT_DISPLAY)

    private var channel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var sensor: Sensor? = null
    private var accuracyStatus = -1
    private var declination: Float? = null
    private var declinationTriedAt = 0L

    private val rotationVector = FloatArray(4)
    private val rotationMatrix = FloatArray(9)
    private val remapped = FloatArray(9)
    private val orientation = FloatArray(3)

    fun register(messenger: BinaryMessenger) {
        channel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    fun unregister() {
        onCancel(null)
        channel?.setStreamHandler(null)
        channel = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        // A Dart hot restart listens again without cancelling first.
        stopSensor()
        eventSink = events
        val manager = sensorManager
        val found = manager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: manager?.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)
        if (manager == null || found == null) {
            NoaLog.w(TAG, "no rotation vector sensor")
            events?.error("UNAVAILABLE", "No heading sensor on this phone", null)
            return
        }
        accuracyStatus = -1
        declination = null
        declinationTriedAt = 0L
        sensor = found
        manager.registerListener(this, found, SensorManager.SENSOR_DELAY_UI)
    }

    override fun onCancel(arguments: Any?) {
        stopSensor()
        eventSink = null
    }

    private fun stopSensor() {
        if (sensor != null) {
            sensorManager?.unregisterListener(this)
        }
        sensor = null
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        accuracyStatus = accuracy
    }

    override fun onSensorChanged(event: SensorEvent) {
        val sink = eventSink ?: return
        accuracyStatus = event.accuracy
        // Some phones send 5 values; getRotationMatrixFromVector needs at most 4.
        val values = if (event.values.size > 4) {
            System.arraycopy(event.values, 0, rotationVector, 0, 4)
            rotationVector
        } else {
            event.values
        }
        SensorManager.getRotationMatrixFromVector(rotationMatrix, values)
        val azimuth = azimuthDegrees()
        sink.success(
            hashMapOf(
                "magnetic" to azimuth,
                "declination" to currentDeclination()?.toDouble(),
                "accuracy" to accuracyDegrees(),
            ),
        )
    }

    /**
     * Azimuth of the screen's up direction, corrected for display rotation.
     * When the phone is tilted past 45 degrees (held upright or face down),
     * the axes are remapped so the heading follows the back of the phone.
     */
    private fun azimuthDegrees(): Double {
        val rotation = display?.rotation ?: Surface.ROTATION_0
        var axes = flatAxes(rotation)
        SensorManager.remapCoordinateSystem(rotationMatrix, axes.first, axes.second, remapped)
        SensorManager.getOrientation(remapped, orientation)
        val pitch = orientation[1]
        val roll = orientation[2]
        axes = when {
            pitch < -Math.PI / 4 -> uprightAxes(rotation)
            pitch > Math.PI / 4 -> upsideDownAxes(rotation)
            Math.abs(roll) > Math.PI / 2 -> faceDownAxes(rotation)
            else -> axes
        }
        SensorManager.remapCoordinateSystem(rotationMatrix, axes.first, axes.second, remapped)
        SensorManager.getOrientation(remapped, orientation)
        return Math.toDegrees(orientation[0].toDouble())
    }

    private fun flatAxes(rotation: Int): Pair<Int, Int> = when (rotation) {
        Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
        Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
        Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
        else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
    }

    private fun uprightAxes(rotation: Int): Pair<Int, Int> = when (rotation) {
        Surface.ROTATION_90 -> SensorManager.AXIS_Z to SensorManager.AXIS_MINUS_X
        Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Z
        Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Z to SensorManager.AXIS_X
        else -> SensorManager.AXIS_X to SensorManager.AXIS_Z
    }

    private fun upsideDownAxes(rotation: Int): Pair<Int, Int> = when (rotation) {
        Surface.ROTATION_90 -> SensorManager.AXIS_MINUS_Z to SensorManager.AXIS_MINUS_X
        Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_Z
        Surface.ROTATION_270 -> SensorManager.AXIS_Z to SensorManager.AXIS_X
        else -> SensorManager.AXIS_X to SensorManager.AXIS_MINUS_Z
    }

    private fun faceDownAxes(rotation: Int): Pair<Int, Int> = when (rotation) {
        Surface.ROTATION_90 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_MINUS_X
        Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_Y
        Surface.ROTATION_270 -> SensorManager.AXIS_Y to SensorManager.AXIS_X
        else -> SensorManager.AXIS_X to SensorManager.AXIS_MINUS_Y
    }

    private fun accuracyDegrees(): Double? = when (accuracyStatus) {
        SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> 15.0
        SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> 30.0
        SensorManager.SENSOR_STATUS_ACCURACY_LOW -> 45.0
        else -> null
    }

    /** Declination at the last known location, looked up at most every 10 s until found. */
    private fun currentDeclination(): Float? {
        declination?.let { return it }
        val now = SystemClock.elapsedRealtime()
        if (declinationTriedAt != 0L && now - declinationTriedAt < DECLINATION_RETRY_MS) {
            return null
        }
        declinationTriedAt = now
        val location = lastKnownLocation() ?: return null
        val field = GeomagneticField(
            location.latitude.toFloat(),
            location.longitude.toFloat(),
            location.altitude.toFloat(),
            System.currentTimeMillis(),
        )
        declination = field.declination
        NoaLog.d(TAG, "declination ${field.declination}")
        return declination
    }

    /** Newest cached fix from any enabled provider; never starts a new fix. */
    private fun lastKnownLocation(): Location? {
        val manager =
            appContext.getSystemService(Context.LOCATION_SERVICE) as LocationManager?
                ?: return null
        return try {
            manager.getProviders(true)
                .mapNotNull { manager.getLastKnownLocation(it) }
                .maxByOrNull { it.elapsedRealtimeNanos }
        } catch (e: SecurityException) {
            NoaLog.d(TAG, "no location permission for declination")
            null
        } catch (e: Exception) {
            NoaLog.w(TAG, "last known location failed: ${e.message}")
            null
        }
    }
}
