package com.example.musik_player

import android.os.Handler
import android.os.Looper
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val context = applicationContext
        val main = Handler(Looper.getMainLooper())
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musik_player/decoder")
            .setMethodCallHandler { call, result ->
                if (call.method != "decode") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val source = call.argument<String>("source")!!
                val output = File(call.argument<String>("output")!!)
                val rate = call.argument<Int>("sampleRate")!!
                worker.execute {
                    try {
                        PcmDecoder.decode(context, source, output, rate)
                        main.post { result.success(null) }
                    } catch (e: Throwable) {
                        main.post { result.error("decode", e.toString(), null) }
                    }
                }
            }
    }
}
