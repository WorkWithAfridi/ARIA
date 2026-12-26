package com.workwithafridi.aria

import android.app.Application
import com.workwithafridi.aria.widgets.AriaWidgetBridge
import com.workwithafridi.aria.widgets.WidgetStore
import com.workwithafridi.aria.widgets.WidgetUpdater
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** Keeps queue orchestration and provider resolution alive while the activity is detached. */
class AriaApplication : Application() {
    private var catalogBridge: CatalogBridge? = null
    private var downloads: AriaDownloads? = null
    private var media3Bridge: AriaMedia3Bridge? = null
    private var widgetBridge: AriaWidgetBridge? = null
    private var previewPlayer: AriaPreviewPlayer? = null
    /** The `aria/tv` channel; the activity attaches itself for voice and the screen. */
    var tv: AriaTv? = null
        private set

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
            catalogBridge = CatalogBridge(this, engine)
            media3Bridge = AriaMedia3Bridge(this, engine)
            downloads = AriaDownloads(this, engine)
            widgetBridge = AriaWidgetBridge(this, engine)
            previewPlayer = AriaPreviewPlayer(this, engine)
            // Before the entrypoint: main() asks whether this is a TV first.
            tv = AriaTv(this, engine.dartExecutor.binaryMessenger)
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        }
    }
}
