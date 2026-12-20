package com.workwithafridi.stillwave

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Library backup files through the system file picker (Storage Access
 * Framework): no storage permission, and Drive or any other document
 * provider can be the destination. Channel `stillwave/backup`.
 */
internal class StillwaveBackupFiles(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val io = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var pendingText: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.success(null)
        pending = null
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "save" -> {
                val name = call.argument<String>("name") ?: "stillwave-backup.json"
                val text = call.argument<String>("text")
                if (text == null) return result.error("args", "No backup text", null)
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/json")
                    .putExtra(Intent.EXTRA_TITLE, name)
                start(intent, REQUEST_SAVE, result, text)
            }
            "open" -> {
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*")
                    .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream"))
                start(intent, REQUEST_OPEN, result, null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(intent: Intent, code: Int, result: MethodChannel.Result, text: String?) {
        if (pending != null) return result.error("busy", "A file picker is already open", null)
        pending = result
        pendingText = text
        try {
            activity.startActivityForResult(intent, code)
        } catch (error: Exception) {
            pending = null
            pendingText = null
            result.error("unavailable", "No file picker on this device", null)
        }
    }

    /** Returns true when the result was one of ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_SAVE && requestCode != REQUEST_OPEN) return false
        val result = pending ?: return true
        val text = pendingText
        pending = null
        pendingText = null
        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        val resolver = activity.contentResolver
        io.execute {
            val outcome = runCatching {
                if (requestCode == REQUEST_SAVE) {
                    resolver.openOutputStream(uri, "wt")!!.use { it.write(text!!.toByteArray()) }
                    "saved"
                } else {
                    resolver.openInputStream(uri)!!.use { input ->
                        val bytes = input.readBytes()
                        if (bytes.size > MAX_BYTES) error("too large")
                        String(bytes)
                    }
                }
            }
            activity.runOnUiThread {
                outcome.fold(
                    { result.success(it) },
                    { result.error("io", it.message ?: "Could not use that file", null) },
                )
            }
        }
        return true
    }

    private companion object {
        const val CHANNEL = "stillwave/backup"
        const val REQUEST_SAVE = 7301
        const val REQUEST_OPEN = 7302
        const val MAX_BYTES = 32 * 1024 * 1024
    }
}
