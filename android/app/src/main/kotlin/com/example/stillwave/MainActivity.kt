package com.example.stillwave

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var metrolistBridge: MetrolistBridge? = null
    private var media3Bridge: StillwaveMedia3Bridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        metrolistBridge = MetrolistBridge(applicationContext, flutterEngine)
        media3Bridge = StillwaveMedia3Bridge(applicationContext, flutterEngine)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        metrolistBridge?.close()
        media3Bridge?.close()
        metrolistBridge = null
        media3Bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
