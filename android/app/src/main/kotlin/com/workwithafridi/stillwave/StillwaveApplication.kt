package com.workwithafridi.stillwave

import android.app.Application
import com.workwithafridi.stillwave.widgets.StillwaveWidgetBridge
import com.workwithafridi.stillwave.widgets.WidgetStore
import com.workwithafridi.stillwave.widgets.WidgetUpdater
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** Keeps queue orchestration and provider resolution alive while the activity is detached. */
class StillwaveApplication : Application() {
    private var metrolistBridge: MetrolistBridge? = null
    private var downloads: StillwaveDownloads? = null
    private var media3Bridge: StillwaveMedia3Bridge? = null
    private var widgetBridge: StillwaveWidgetBridge? = null
    private var previewPlayer: StillwavePreviewPlayer? = null

    override fun onCreate() {
        super.onCreate()
        // A new process cannot be playing, whatever the widgets last saw.
        WidgetStore.markStopped(this)
        WidgetUpdater.publishPreviews(this)
    }

    val playbackEngine: FlutterEngine by lazy {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(this)
        loader.ensureInitializationComplete(this, null)
        FlutterEngine(this).also { engine ->
            metrolistBridge = MetrolistBridge(this, engine)
            media3Bridge = StillwaveMedia3Bridge(this, engine)
            downloads = StillwaveDownloads(this, engine)
            widgetBridge = StillwaveWidgetBridge(this, engine)
            previewPlayer = StillwavePreviewPlayer(this, engine)
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        }
    }
}
