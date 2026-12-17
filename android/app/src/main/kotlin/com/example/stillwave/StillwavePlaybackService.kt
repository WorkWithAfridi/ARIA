package com.example.stillwave

import android.app.PendingIntent
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.AudioAttributes
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.core.app.NotificationCompat
import com.example.stillwave.sabr.StillwaveSabrDataSourceFactory
import com.example.stillwave.sabr.StillwaveSabrResources

/** Service-owned Media3 player and session for playback that survives the Flutter UI. */
class StillwavePlaybackService : MediaSessionService() {
    private lateinit var player: ExoPlayer
    private lateinit var session: MediaSession
    private val handler = Handler(Looper.getMainLooper())
    private val progressTick = object : Runnable {
        override fun run() {
            publishState()
            if (::player.isInitialized && player.isPlaying) handler.postDelayed(this, 500)
        }
    }

    override fun onCreate() {
        super.onCreate()
        player = ExoPlayer.Builder(this).build()
        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        player.setHandleAudioBecomingNoisy(true)
        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) = scheduleState()
            override fun onPlaybackStateChanged(playbackState: Int) = scheduleState()
            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) = scheduleState()
            override fun onPlayerError(error: PlaybackException) {
                var cause: Throwable? = error
                var httpStatus: Int? = null
                repeat(8) {
                    if (cause is HttpDataSource.InvalidResponseCodeException) {
                        httpStatus = (cause as HttpDataSource.InvalidResponseCodeException).responseCode
                        return@repeat
                    }
                    cause = cause?.cause
                }
                publishState(status = "error", errorCode = error.errorCode, httpStatus = httpStatus)
            }
        })
        val activityIntent = packageManager.getLaunchIntentForPackage(packageName)
            ?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val sessionActivity = activityIntent?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        session = MediaSession.Builder(this, player)
            .apply { sessionActivity?.let(::setSessionActivity) }
            .build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession = session

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // A Flutter startForegroundService call must be promoted immediately. The
        // Media3 session notification is only produced after playback preparation,
        // which can take longer than Android's foreground-service startup deadline.
        if (intent?.action == ACTION_PLAY) promoteToForeground(intent)
        super.onStartCommand(intent, flags, startId)
        when (intent?.action) {
            ACTION_PLAY -> play(intent)
            ACTION_PAUSE -> player.pause()
            ACTION_RESUME -> player.play()
            ACTION_SEEK -> player.seekTo(intent.getLongExtra(EXTRA_POSITION, 0L))
            ACTION_STOP -> {
                player.stop()
                StillwaveSabrResources.release(activeSabrId)
                activeSabrId = null
                @Suppress("DEPRECATION")
                stopForeground(true)
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    private fun promoteToForeground(intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            if (manager.getNotificationChannel(BOOTSTRAP_CHANNEL_ID) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        BOOTSTRAP_CHANNEL_ID,
                        "Playback",
                        NotificationManager.IMPORTANCE_LOW,
                    ),
                )
            }
        }
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentIntent = launchIntent?.let {
            PendingIntent.getActivity(
                this,
                0,
                it.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
        val notification = NotificationCompat.Builder(this, BOOTSTRAP_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(intent.getStringExtra(EXTRA_TITLE).orEmpty().ifBlank { "Stillwave" })
            .setContentText(intent.getStringExtra(EXTRA_ARTIST).orEmpty().ifBlank { "Starting playback" })
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setContentIntent(contentIntent)
            .build()
        // 1001 is Media3's default notification ID, so its full media notification
        // replaces this startup notification as soon as the session publishes one.
        startForeground(MEDIA_NOTIFICATION_ID, notification)
    }

    private fun play(intent: Intent) {
        val url = intent.getStringExtra(EXTRA_URL) ?: return
        val headers = intent.getStringArrayListExtra(EXTRA_HEADER_KEYS).orEmpty()
            .zip(intent.getStringArrayListExtra(EXTRA_HEADER_VALUES).orEmpty())
            .toMap()
        generation = intent.getLongExtra(EXTRA_GENERATION, generation)
        val metadata = MediaMetadata.Builder()
            .setTitle(intent.getStringExtra(EXTRA_TITLE).orEmpty())
            .setArtist(intent.getStringExtra(EXTRA_ARTIST).orEmpty())
            .setAlbumTitle(intent.getStringExtra(EXTRA_ALBUM).orEmpty())
            .apply {
                intent.getStringExtra(EXTRA_ARTWORK)?.let { setArtworkUri(Uri.parse(it)) }
            }
            .build()
        val item = MediaItem.Builder()
            .setMediaId(intent.getStringExtra(EXTRA_VIDEO_ID) ?: url)
            .setUri(Uri.parse(url))
            .setMediaMetadata(metadata)
            .setRequestMetadata(MediaItem.RequestMetadata.Builder().setMediaUri(Uri.parse(url)).build())
            .build()
        val httpFactory = DefaultHttpDataSource.Factory().setDefaultRequestProperties(headers)
        val uri = Uri.parse(url)
        val nextSabrId = if (uri.scheme == "stillwave-sabr") uri.host else null
        val previousSabrId = activeSabrId
        val dataSourceFactory = if (nextSabrId != null) StillwaveSabrDataSourceFactory()
        else DefaultDataSource.Factory(this, httpFactory)
        val mediaSource = ProgressiveMediaSource.Factory(dataSourceFactory).createMediaSource(item)
        player.setMediaSource(mediaSource, intent.getLongExtra(EXTRA_POSITION, 0L))
        activeSabrId = nextSabrId
        if (previousSabrId != nextSabrId) StillwaveSabrResources.release(previousSabrId)
        player.prepare()
        player.playWhenReady = true
        player.play()
        scheduleState()
    }

    private fun scheduleState() {
        handler.removeCallbacks(progressTick)
        handler.post(progressTick)
    }

    private fun publishState(status: String? = null, errorCode: Int? = null, httpStatus: Int? = null) {
        if (!::player.isInitialized) return
        activeSabrId?.let { id -> StillwaveSabrResources.get(id)?.stream?.updatePlaybackPosition(player.currentPosition) }
        val resolvedStatus = status ?: when {
            player.playerError != null -> "error"
            player.isPlaying -> "playing"
            player.playbackState == Player.STATE_BUFFERING -> "buffering"
            player.playbackState == Player.STATE_ENDED -> "ended"
            player.playbackState == Player.STATE_READY -> "paused"
            else -> "loading"
        }
        sendBroadcast(Intent(ACTION_STATE).setPackage(packageName).apply {
            putExtra(EXTRA_STATUS, resolvedStatus)
            putExtra(EXTRA_POSITION, player.currentPosition)
            putExtra(EXTRA_DURATION, player.duration.coerceAtLeast(0L))
            putExtra(EXTRA_GENERATION, generation)
            errorCode?.let { putExtra(EXTRA_ERROR_CODE, it) }
            httpStatus?.let { putExtra(EXTRA_HTTP_STATUS, it) }
        })
    }

    private var generation = 0L
    private var activeSabrId: String? = null

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (::session.isInitialized) session.release()
        if (::player.isInitialized) player.release()
        StillwaveSabrResources.release(activeSabrId)
        activeSabrId = null
        super.onDestroy()
    }

    companion object {
        private const val BOOTSTRAP_CHANNEL_ID = "stillwave_playback"
        private const val MEDIA_NOTIFICATION_ID = 1001
        const val ACTION_STATE = "com.example.stillwave.PLAYBACK_STATE"
        const val ACTION_PLAY = "com.example.stillwave.PLAY"
        const val ACTION_PAUSE = "com.example.stillwave.PAUSE"
        const val ACTION_RESUME = "com.example.stillwave.RESUME"
        const val ACTION_SEEK = "com.example.stillwave.SEEK"
        const val ACTION_STOP = "com.example.stillwave.STOP"
        const val EXTRA_URL = "url"
        const val EXTRA_TITLE = "title"
        const val EXTRA_ARTIST = "artist"
        const val EXTRA_ALBUM = "album"
        const val EXTRA_ARTWORK = "artwork"
        const val EXTRA_VIDEO_ID = "videoId"
        const val EXTRA_POSITION = "position"
        const val EXTRA_STATUS = "status"
        const val EXTRA_DURATION = "duration"
        const val EXTRA_ERROR_CODE = "errorCode"
        const val EXTRA_HTTP_STATUS = "httpStatus"
        const val EXTRA_HEADER_KEYS = "headerKeys"
        const val EXTRA_HEADER_VALUES = "headerValues"
        const val EXTRA_GENERATION = "generation"
    }
}
