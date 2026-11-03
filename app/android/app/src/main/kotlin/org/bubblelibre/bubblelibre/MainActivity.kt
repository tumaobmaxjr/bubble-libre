package org.bubblelibre.bubblelibre

import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/feedback")
            .setMethodCallHandler { call, result ->
                if (call.method != "beep") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val check = call.arguments == "check"
                try {
                    val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 80)
                    tone.startTone(
                        if (check) ToneGenerator.TONE_PROP_BEEP2 else ToneGenerator.TONE_PROP_BEEP,
                        if (check) 300 else 120,
                    )
                    // Release once the tone has finished so no native tone generator leaks.
                    handler.postDelayed({ tone.release() }, if (check) 500L else 300L)
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("beep", e.message, null)
                }
            }
    }
}
