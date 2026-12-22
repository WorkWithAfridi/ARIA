package com.workwithafridi.stillwave

import android.content.Context
import android.content.Intent
import android.os.Bundle
import com.workwithafridi.stillwave.widgets.WidgetCommands
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var backupFiles: StillwaveBackupFiles? = null
    private var permissions: StillwavePermissions? = null
    private var updater: StillwaveUpdater? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        (application as StillwaveApplication).playbackEngine

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        backupFiles?.dispose()
        backupFiles = StillwaveBackupFiles(this, flutterEngine.dartExecutor.binaryMessenger)
        permissions?.dispose()
        permissions = StillwavePermissions(this, flutterEngine.dartExecutor.binaryMessenger)
        updater?.dispose()
        updater = StillwaveUpdater(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (this.permissions?.onRequestPermissionsResult(requestCode, grantResults) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        backupFiles?.dispose()
        backupFiles = null
        permissions?.dispose()
        permissions = null
        updater?.dispose()
        updater = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Activity result API is not available to FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (backupFiles?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A launch from a recents/history entry replays the old intent; only act on a fresh one.
        if (savedInstanceState == null) forwardWidgetTarget(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        forwardWidgetTarget(intent)
    }

    /** A tap on a widget that opens a place in the app: hand it to Flutter. */
    private fun forwardWidgetTarget(intent: Intent?) {
        // Home screen shortcuts can also start a command (shuffle liked) instead of opening a page.
        val command = intent?.getStringExtra("command")?.takeIf { it.isNotBlank() }
        if (command != null) {
            intent.removeExtra("command")
            WidgetCommands.send(this, mapOf("type" to command))
        }
        val target = intent?.getStringExtra("open")?.takeIf { it.isNotBlank() } ?: return
        intent.removeExtra("open")
        WidgetCommands.send(this, mapOf("type" to "open", "target" to target))
    }
}
