package com.example.eye_manager

import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val prefs by lazy { getSharedPreferences("eye_manager", Context.MODE_PRIVATE) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "eye_manager/device").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "screenMetrics" -> {
                        val dm = resources.displayMetrics
                        result.success(mapOf("xdpi" to dm.xdpi.toDouble(), "ydpi" to dm.ydpi.toDouble()))
                    }
                    "frontCamera" -> result.success(frontCamera())
                    "setBrightness" -> {
                        val lp = window.attributes
                        lp.screenBrightness = (call.arguments as Number).toFloat()
                        window.attributes = lp
                        result.success(null)
                    }
                    "getBrightness" -> result.success(window.attributes.screenBrightness.toDouble())
                    "displayFilters" -> result.success(displayFilters())
                    "keepScreenOn" -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments as Boolean) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null)
                            )
                        )
                        result.success(null)
                    }
                    "loadFocalRatio" -> {
                        val v = prefs.getFloat("focalRatio", -1f)
                        result.success(if (v > 0) v.toDouble() else null)
                    }
                    "saveFocalRatio" -> {
                        val v = call.arguments as Number?
                        val editor = prefs.edit()
                        if (v == null) editor.remove("focalRatio") else editor.putFloat("focalRatio", v.toFloat())
                        editor.apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("device", e.message, null)
            }
        }

        EventChannel(messenger, "eye_manager/light").setStreamHandler(object : EventChannel.StreamHandler {
            private val manager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
            private var listener: SensorEventListener? = null

            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                val sensor = manager.getDefaultSensor(Sensor.TYPE_LIGHT)
                if (sensor == null) {
                    events.error("no_sensor", "El teléfono no tiene sensor de luz", null)
                    return
                }
                listener = object : SensorEventListener {
                    override fun onSensorChanged(e: SensorEvent) = events.success(e.values[0].toDouble())
                    override fun onAccuracyChanged(s: Sensor?, accuracy: Int) = Unit
                }
                manager.registerListener(listener, sensor, 200_000)
            }

            override fun onCancel(arguments: Any?) {
                listener?.let { manager.unregisterListener(it) }
                listener = null
            }
        })
    }

    /** Android puede prohibir leer estos ajustes: entonces se omiten. */
    private fun displayFilters(): List<String> {
        val found = mutableListOf<String>()
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (power.isPowerSaveMode) found.add("power_save")
        try {
            if (Settings.System.getInt(contentResolver, "blue_light_filter", 0) == 1) found.add("blue_light")
        } catch (_: Exception) {
        }
        try {
            if (Settings.Secure.getInt(contentResolver, "reduce_bright_colors_activated", 0) == 1) found.add("extra_dim")
        } catch (_: Exception) {
        }
        return found
    }

    private fun frontCamera(): Map<String, Double>? {
        val cm = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        for (id in cm.cameraIdList) {
            val c = cm.getCameraCharacteristics(id)
            if (c.get(CameraCharacteristics.LENS_FACING) != CameraCharacteristics.LENS_FACING_FRONT) continue
            val f = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: continue
            val size = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE) ?: continue
            return mapOf("focalMm" to f.toDouble(), "sensorWidthMm" to size.width.toDouble())
        }
        return null
    }
}
