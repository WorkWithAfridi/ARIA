package com.workwithafridi.stillwave

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * In-app updates (docs/UPDATES.md). Channel `stillwave/updates`.
 *
 * Downloads the release APK that Dart picked, checks its SHA-256 and that it
 * carries the same signing certificate as the installed app, and installs it
 * through a PackageInstaller session. Android shows its own confirmation.
 */
internal class StillwaveUpdater(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private val context get() = activity.applicationContext

    @Volatile private var cancelled = false
    @Volatile private var downloading = false
    private var pendingInstall: MethodChannel.Result? = null

    private val statusReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = onInstallStatus(intent)
    }

    init {
        channel.setMethodCallHandler(this)
        val filter = IntentFilter(ACTION_STATUS)
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(statusReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(statusReceiver, filter)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        cancelled = true
        runCatching { context.unregisterReceiver(statusReceiver) }
        pendingInstall = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "info" -> result.success(info())
            "download" -> download(call, result)
            "cancel" -> {
                cancelled = true
                result.success(null)
            }
            "canInstall" -> result.success(canInstall())
            "openInstallSettings" -> {
                openInstallSettings()
                result.success(null)
            }
            "install" -> install(call.argument<String>("path"), result)
            "openUrl" -> {
                openUrl(call.argument<String>("url"))
                result.success(null)
            }
            "cleanup" -> {
                if (!downloading) updatesDir().listFiles()?.forEach { it.delete() }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // --- build facts --------------------------------------------------------

    private fun installedInfo(): PackageInfo = signingInfo(context.packageName)!!

    @Suppress("DEPRECATION")
    private fun signingInfo(packageName: String): PackageInfo? = try {
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES
        context.packageManager.getPackageInfo(packageName, flags)
    } catch (_: Exception) {
        null
    }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val signatures = if (Build.VERSION.SDK_INT >= 28) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        } ?: return emptySet()
        return signatures.map { sha256(it.toByteArray()) }.toSet()
    }

    private fun info(): Map<String, Any?> {
        val info = installedInfo()
        return mapOf(
            "versionName" to info.versionName,
            "versionCode" to versionCode(info),
            // Only builds signed with the release key can take the official update.
            "releaseSigned" to signers(info).contains(RELEASE_CERT_SHA256),
        )
    }

    // --- download -----------------------------------------------------------

    private fun updatesDir(): File = File(context.cacheDir, "updates").apply { mkdirs() }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        val sha = call.argument<String>("sha256")?.lowercase()
        val size = call.argument<Number>("size")?.toLong() ?: 0L
        val name = File(call.argument<String>("name") ?: "update.apk").name
        val wifiOnly = call.argument<Boolean>("wifiOnly") ?: true
        if (url == null || !url.startsWith("https://") || sha == null || !name.endsWith(".apk")) {
            return result.error("bad_request", "The update is not available as an APK.", null)
        }
        if (downloading) return result.error("busy", "A download is already running.", null)
        if (wifiOnly && isMetered()) {
            return result.error(
                "metered",
                "You are on mobile data and Wi-Fi only is on in Settings.",
                null,
            )
        }
        cancelled = false
        downloading = true
        Thread {
            try {
                val file = fetch(url, sha, size, name)
                main.post { result.success(file.absolutePath) }
            } catch (e: UpdateError) {
                main.post { result.error(e.code, e.message, null) }
            } catch (e: Exception) {
                main.post { result.error("failed", e.message ?: "The download failed.", null) }
            } finally {
                downloading = false
            }
        }.start()
    }

    private class UpdateError(val code: String, message: String) : Exception(message)

    private fun isMetered(): Boolean {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return manager.isActiveNetworkMetered
    }

    private fun fetch(url: String, sha: String, size: Long, name: String): File {
        val dir = updatesDir()
        // Older updates are of no use once a new one is wanted.
        dir.listFiles()?.filter { it.name != name && it.name != "$name.part" }?.forEach { it.delete() }
        val target = File(dir, name)
        val part = File(dir, "$name.part")
        if (target.exists()) {
            if (sha256(target) == sha) return checked(target)
            target.delete()
        }
        var have = if (part.exists()) part.length() else 0L
        if (size > 0 && have > size) {
            part.delete()
            have = 0
        }
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 20_000
            connection.readTimeout = 30_000
            connection.instanceFollowRedirects = true
            if (have > 0) connection.setRequestProperty("Range", "bytes=$have-")
            val code = connection.responseCode
            if (code != 200 && code != 206) {
                throw UpdateError("http", "The download server answered $code.")
            }
            // A server that ignores Range sends the whole file again.
            val append = code == 206 && have > 0
            if (!append) have = 0
            var received = have
            val total = if (size > 0) size else have + connection.contentLengthLong.coerceAtLeast(0)
            var lastReport = 0L
            connection.inputStream.use { input ->
                FileOutputStream(part, append).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelled) throw UpdateError("cancelled", "Download cancelled.")
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        received += read
                        val now = System.currentTimeMillis()
                        if (now - lastReport >= 150) {
                            lastReport = now
                            reportProgress(received, total)
                        }
                    }
                }
            }
            reportProgress(received, total)
        } finally {
            connection.disconnect()
        }
        if ((size > 0 && part.length() != size) || sha256(part) != sha) {
            part.delete()
            throw UpdateError("checksum", "The download is damaged. Try again.")
        }
        if (!part.renameTo(target)) throw UpdateError("failed", "Could not save the update.")
        return checked(target)
    }

    /** Refuses an APK that another key signed or that is not newer. */
    private fun checked(file: File): File {
        val archive = context.packageManager.let { manager ->
            @Suppress("DEPRECATION")
            val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
            else PackageManager.GET_SIGNATURES
            manager.getPackageArchiveInfo(file.absolutePath, flags)
        } ?: run {
            file.delete()
            throw UpdateError("invalid", "The downloaded file is not an app package.")
        }
        archive.applicationInfo?.let {
            it.sourceDir = file.absolutePath
            it.publicSourceDir = file.absolutePath
        }
        val installed = installedInfo()
        if (archive.packageName != context.packageName || signers(archive) != signers(installed)) {
            file.delete()
            throw UpdateError("signature", "The update is not signed with this app's key.")
        }
        if (versionCode(archive) <= versionCode(installed)) {
            file.delete()
            throw UpdateError("older", "This version is already installed.")
        }
        return file
    }

    private fun reportProgress(received: Long, total: Long) {
        main.post { channel.invokeMethod("progress", mapOf("received" to received, "total" to total)) }
    }

    // --- install ------------------------------------------------------------

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < 26 || context.packageManager.canRequestPackageInstalls()

    private fun openInstallSettings() {
        if (Build.VERSION.SDK_INT < 26) return
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
    }

    private fun install(path: String?, result: MethodChannel.Result) {
        val file = path?.let { File(it) }
        if (file == null || !file.exists() || file.parentFile?.canonicalPath != updatesDir().canonicalPath) {
            return result.error("missing", "The downloaded update is gone. Download it again.", null)
        }
        if (!canInstall()) return result.error("permission", "Allow Stillwave to install updates first.", null)
        if (pendingInstall != null) return result.error("busy", "An install is already running.", null)
        try {
            val installer = context.packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            params.setAppPackageName(context.packageName)
            if (Build.VERSION.SDK_INT >= 31) {
                params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            }
            if (Build.VERSION.SDK_INT >= 34) params.setRequestUpdateOwnership(true)
            val id = installer.createSession(params)
            installer.openSession(id).use { session ->
                FileInputStream(file).use { input ->
                    session.openWrite("stillwave", 0, file.length()).use { output ->
                        input.copyTo(output)
                        session.fsync(output)
                    }
                }
                val intent = Intent(ACTION_STATUS).setPackage(context.packageName)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                val pending = PendingIntent.getBroadcast(context, id, intent, flags)
                pendingInstall = result
                session.commit(pending.intentSender)
            }
        } catch (e: Exception) {
            pendingInstall = null
            result.error("failed", e.message ?: "Android could not start the install.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun onInstallStatus(intent: Intent) {
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    activity.startActivity(confirm)
                }
                pendingInstall?.success(null)
                pendingInstall = null
            }
            PackageInstaller.STATUS_SUCCESS -> {
                pendingInstall?.success(null)
                pendingInstall = null
            }
            else -> {
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                    ?: "Android could not install the update."
                val code = if (status == PackageInstaller.STATUS_FAILURE_ABORTED) "aborted" else "failed"
                val waiting = pendingInstall
                pendingInstall = null
                if (waiting != null) waiting.error(code, message, null)
                else channel.invokeMethod("installFailed", mapOf("code" to code, "message" to message))
            }
        }
    }

    private fun openUrl(url: String?) {
        if (url == null || !url.startsWith("https://")) return
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { activity.startActivity(intent) }
    }

    private fun sha256(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private companion object {
        const val CHANNEL = "stillwave/updates"
        const val ACTION_STATUS = "com.workwithafridi.stillwave.UPDATE_STATUS"

        /** SHA-256 of the release signing certificate (docs/RELEASE.md). */
        const val RELEASE_CERT_SHA256 = "88bbf5887250938ccbbd63e3b8b2f38e9707efb7c0589ec3c5cfd143624679b4"
    }
}
