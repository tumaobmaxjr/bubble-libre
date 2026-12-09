package org.bubblelibre.bubblelibre

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())

    private fun vibrate(pattern: LongArray) {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, -1)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            info.versionCode.toLong()
                        }
                        result.success("${info.versionName} ($code)")
                    }
                    "cameraPermission" -> result.success(
                        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) "allowed"
                        else if (shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) "ask"
                        else "settings",
                    )
                    "openSettings" -> try {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        result.error("openSettings", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/feedback")
            .setMethodCallHandler { call, result ->
                val check = call.arguments == "check"
                val moved = call.arguments == "moved"
                if (call.method == "vibrate") {
                    try {
                        vibrate(if (check) longArrayOf(0, 60, 120, 60) else if (moved) longArrayOf(0, 40, 80, 40, 80, 40) else longArrayOf(0, 60))
                        result.success(null)
                    } catch (e: RuntimeException) {
                        result.error("vibrate", e.message, null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "beep") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 80) // the notification volume (owner, 2026-12-09); Do Not Disturb silences it
                    tone.startTone(
                        if (check) ToneGenerator.TONE_PROP_BEEP2 else if (moved) ToneGenerator.TONE_PROP_ACK else ToneGenerator.TONE_PROP_BEEP,
                        if (check) 300 else if (moved) 200 else 120,
                    )
                    // Release once the tone has finished so no native tone generator leaks.
                    handler.postDelayed({ tone.release() }, if (check) 500L else if (moved) 400L else 300L)
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("beep", e.message, null)
                }
            }
    }
}
