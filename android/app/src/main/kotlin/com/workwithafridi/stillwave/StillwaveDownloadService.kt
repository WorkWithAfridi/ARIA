package com.workwithafridi.stillwave

import android.app.*
import android.content.Intent
import android.os.IBinder
import android.os.Build

/** Keeps an active user-requested audio transfer alive when the activity is hidden. */
class StillwaveDownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel("stillwave_downloads", "Audio downloads", NotificationManager.IMPORTANCE_LOW))
        }
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val notification = Notification.Builder(this, "stillwave_downloads")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Downloading audio")
            .setContentText("Saving to Music/Stillwave. Open Library → Downloads for progress.")
            .setOngoing(true)
            .setContentIntent(PendingIntent.getActivity(this, 0, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .build()
        startForeground(1002, notification)
        return START_NOT_STICKY
    }
    override fun onTimeout(startId: Int, fgsType: Int) { stopSelf() }
}
