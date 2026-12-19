package com.example.stillwave

import android.app.PendingIntent
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.media.audiofx.Equalizer
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.min
import kotlin.math.pow
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.ForwardingSimpleBasePlayer
import androidx.media3.common.SimpleBasePlayer
import androidx.media3.session.DefaultMediaNotificationProvider
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.AudioAttributes
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.MediaSource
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
    private lateinit var sessionPlayer: QueueTransportPlayer
    private var transitioning = false
    private var canNext = false
    private var canPrevious = false
    private val handler = Handler(Looper.getMainLooper())
    private val progressTick = object : Runnable {
        override fun run() {
            publishState()
            if (::player.isInitialized && player.isPlaying) handler.postDelayed(this, 500)
        }
    }

    override fun onCreate() {
        super.onCreate()
        player = ExoPlayer.Builder(this).setWakeMode(C.WAKE_MODE_NETWORK).build()
        setMediaNotificationProvider(DefaultMediaNotificationProvider.Builder(this)
            .setNotificationId(MEDIA_NOTIFICATION_ID)
            .setChannelId(BOOTSTRAP_CHANNEL_ID)
            .build().apply { setSmallIcon(R.drawable.ic_stat_stillwave) })
        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        player.setHandleAudioBecomingNoisy(true)
        player.addListener(object : Player.Listener {
            override fun onAudioSessionIdChanged(audioSessionId: Int) { applyEqualizer() }
            override fun onIsPlayingChanged(isPlaying: Boolean) = scheduleState()
            override fun onPlaybackStateChanged(playbackState: Int) = scheduleState()
            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) promoteQueuedNext()
                scheduleState()
            }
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
        sessionPlayer = QueueTransportPlayer(player)
        session = MediaSession.Builder(this, sessionPlayer)
            .apply { sessionActivity?.let(::setSessionActivity) }
            .build()
        // Flutter controls the service directly rather than binding a MediaController.
        // Explicit registration enables Media3 notification and foreground management.
        addSession(session)
        current = this
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (::player.isInitialized && (player.playWhenReady || transitioning)) return
        super.onTaskRemoved(rootIntent)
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
            ACTION_TRANSITION -> {
                transitioning = true
                clearNext()
                player.pause()
                player.stop()
                sessionPlayer.refreshCommands()
                // Retain a buffering media session while Flutter resolves the next
                // source. The controller bounds this period and stops on failure.
                publishState(status = "loading")
            }
            ACTION_PAUSE -> player.pause()
            ACTION_RESUME -> player.play()
            ACTION_SEEK -> player.seekTo(intent.getLongExtra(EXTRA_POSITION, 0L))
            ACTION_STOP -> {
                transitioning = false
                clearNext()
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
            .setSmallIcon(R.drawable.ic_stat_stillwave)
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
        transitioning = false
        configureEqualizer(intent)
        configureTransport(intent.getBooleanExtra(EXTRA_CAN_NEXT, false), intent.getBooleanExtra(EXTRA_CAN_PREVIOUS, false))
        val headers = intent.getStringArrayListExtra(EXTRA_HEADER_KEYS).orEmpty()
            .zip(intent.getStringArrayListExtra(EXTRA_HEADER_VALUES).orEmpty())
            .toMap()
        generation = intent.getLongExtra(EXTRA_GENERATION, generation)
        val (mediaSource, sabrId) = buildSource(
            url = url,
            headers = headers,
            title = intent.getStringExtra(EXTRA_TITLE),
            artist = intent.getStringExtra(EXTRA_ARTIST),
            album = intent.getStringExtra(EXTRA_ALBUM),
            artwork = intent.getStringExtra(EXTRA_ARTWORK),
            videoId = intent.getStringExtra(EXTRA_VIDEO_ID),
        )
        // setMediaSource drops anything queued behind the old song.
        releaseQueuedNext()
        val previousSabrId = activeSabrId
        player.setMediaSource(mediaSource, intent.getLongExtra(EXTRA_POSITION, 0L))
        activeSabrId = sabrId
        if (previousSabrId != sabrId) StillwaveSabrResources.release(previousSabrId)
        player.prepare()
        player.playWhenReady = true
        player.play()
        scheduleState()
    }

    private fun buildSource(
        url: String,
        headers: Map<String, String>,
        title: String?,
        artist: String?,
        album: String?,
        artwork: String?,
        videoId: String?,
    ): Pair<MediaSource, String?> {
        val uri = Uri.parse(url)
        val metadata = MediaMetadata.Builder()
            .setTitle(title.orEmpty())
            .setArtist(artist.orEmpty())
            .setAlbumTitle(album.orEmpty())
            .apply { artwork?.let { setArtworkUri(Uri.parse(it)) } }
            .build()
        val item = MediaItem.Builder()
            .setMediaId(videoId ?: url)
            .setUri(uri)
            .setMediaMetadata(metadata)
            .setRequestMetadata(MediaItem.RequestMetadata.Builder().setMediaUri(uri).build())
            .build()
        val sabrId = if (uri.scheme == "stillwave-sabr") uri.host else null
        val dataSourceFactory = if (sabrId != null) StillwaveSabrDataSourceFactory()
        else DefaultDataSource.Factory(this, DefaultHttpDataSource.Factory().setDefaultRequestProperties(headers))
        return ProgressiveMediaSource.Factory(dataSourceFactory).createMediaSource(item) to sabrId
    }

    // Gapless: Flutter resolves the next song ahead of time and queues it here,
    // so ExoPlayer moves onto it without a gap. Flutter still owns the queue;
    // at most one song is ever queued behind the current one.
    private var nextGeneration: Long? = null
    private var nextSabrId: String? = null

    internal fun enqueueNext(arguments: Map<*, *>) {
        clearNext()
        if (transitioning || player.mediaItemCount == 0) return
        val url = arguments["url"] as? String ?: return
        val headers = (arguments["headers"] as? Map<*, *>).orEmpty().entries
            .mapNotNull { (key, value) -> if (key is String && value is String) key to value else null }
            .toMap()
        val (source, sabrId) = buildSource(
            url = url,
            headers = headers,
            title = arguments["title"] as? String,
            artist = arguments["artist"] as? String,
            album = arguments["album"] as? String,
            artwork = arguments["artwork"] as? String,
            videoId = arguments["videoId"] as? String,
        )
        player.addMediaSource(source)
        nextGeneration = (arguments["generation"] as? Number)?.toLong()
        nextSabrId = sabrId
    }

    internal fun clearNext() {
        if (!::player.isInitialized) return
        val after = player.currentMediaItemIndex + 1
        if (player.mediaItemCount > after) player.removeMediaItems(after, player.mediaItemCount)
        releaseQueuedNext()
    }

    private fun releaseQueuedNext() {
        if (nextSabrId != activeSabrId) StillwaveSabrResources.release(nextSabrId)
        nextSabrId = null
        nextGeneration = null
    }

    private fun promoteQueuedNext() {
        val next = nextGeneration ?: return
        val previousSabrId = activeSabrId
        generation = next
        activeSabrId = nextSabrId
        nextGeneration = null
        nextSabrId = null
        if (previousSabrId != activeSabrId) StillwaveSabrResources.release(previousSabrId)
        // Keep the player's list to just the song now playing.
        val index = player.currentMediaItemIndex
        if (index > 0) player.removeMediaItems(0, index)
        publishState(transitioned = true)
    }

    internal fun configureTransport(next: Boolean, previous: Boolean) {
        canNext = next
        canPrevious = previous
        if (::sessionPlayer.isInitialized) sessionPlayer.refreshCommands()
    }

    private fun requestQueueCommand(command: String) {
        sendBroadcast(Intent(ACTION_STATE).setPackage(packageName).apply {
            putExtra(EXTRA_COMMAND, command)
            putExtra(EXTRA_GENERATION, generation)
        })
    }

    // Flutter owns the resolved queue. Standard media commands route back through
    // that same owner instead of skipping within ExoPlayer's single active source.
    private inner class QueueTransportPlayer(player: Player) : ForwardingSimpleBasePlayer(player) {
        fun refreshCommands() = invalidateState()
        override fun getState(): SimpleBasePlayer.State {
            val state = super.getState()
            val commands = state.availableCommands.buildUpon()
                .remove(Player.COMMAND_SEEK_TO_NEXT)
                .remove(Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
                .remove(Player.COMMAND_SEEK_TO_PREVIOUS)
                .remove(Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM)
            if (canNext) commands.add(Player.COMMAND_SEEK_TO_NEXT).add(Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
            if (canPrevious) commands.add(Player.COMMAND_SEEK_TO_PREVIOUS).add(Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM)
            val builder = state.buildUpon().setAvailableCommands(commands.build())
            if (transitioning && state.timeline.windowCount > 0) {
                builder.setPlaybackState(Player.STATE_BUFFERING)
                    .setPlayWhenReady(true, Player.PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST)
            }
            return builder.build()
        }
        override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int): ListenableFuture<*> {
            when (seekCommand) {
                Player.COMMAND_SEEK_TO_NEXT, Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM -> requestQueueCommand("next")
                Player.COMMAND_SEEK_TO_PREVIOUS, Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM -> requestQueueCommand("previous")
                else -> return super.handleSeek(mediaItemIndex, positionMs, seekCommand)
            }
            return Futures.immediateVoidFuture()
        }
    }

    private var equalizer: Equalizer? = null
    private var effectSessionId = 0
    private var eqEnabled = true
    private var eqBands = DoubleArray(5)
    private var preampDb = 0.0
    private var autoHeadroom = true
    private var eqStatus = "idle"

    internal fun configureEqualizer(intent: Intent): String {
        eqEnabled = intent.getBooleanExtra(EXTRA_EQ_ENABLED, true)
        eqBands = intent.getDoubleArrayExtra(EXTRA_EQ_BANDS)?.takeIf { it.size == 5 } ?: DoubleArray(5)
        preampDb = intent.getDoubleExtra(EXTRA_EQ_PREAMP, 0.0).coerceIn(-12.0, 0.0)
        autoHeadroom = intent.getBooleanExtra(EXTRA_EQ_HEADROOM, true)
        applyEqualizer()
        return eqStatus
    }

    private fun releaseEqualizer() {
        runCatching { equalizer?.setControlStatusListener(null) }
        runCatching { equalizer?.release() }
        equalizer = null
        effectSessionId = 0
    }

    private fun effectStatus(value: String) {
        if (eqStatus == value) return
        eqStatus = value
        publishState()
    }

    private fun applyEqualizer() {
        if (!::player.isInitialized) return
        val sessionId = player.audioSessionId
        if (effectSessionId != sessionId) releaseEqualizer()
        try {
            if (!eqEnabled) {
                equalizer?.enabled = false
                player.volume = 1f
                effectStatus("bypassed")
                return
            }
            // Session zero is the global output mix: never attach effects to it.
            if (sessionId <= 0) {
                effectStatus("idle")
                return
            }
            if (equalizer == null) {
                val effect = Equalizer(0, sessionId)
                equalizer = effect
                effectSessionId = sessionId
                effect.setControlStatusListener { _, granted ->
                    if (equalizer === effect) {
                        if (granted) applyEqualizer() else {
                            player.volume = 1f
                            effectStatus("unavailable")
                        }
                    }
                }
            }
            val effect = equalizer ?: return
            check(effect.hasControl())
            val range = effect.bandLevelRange
            val targets = doubleArrayOf(60.0, 230.0, 1000.0, 4000.0, 16000.0)
            for (index in 0 until effect.numberOfBands.toInt()) {
                val center = effect.getCenterFreq(index.toShort()) / 1000.0
                if (center <= 0) continue
                val nearest = targets.indices.minBy { abs(ln(center / targets[it])) }
                val level = (eqBands[nearest] * 100).toInt()
                    .coerceIn(range[0].toInt(), range[1].toInt()).toShort()
                effect.setBandLevel(index.toShort(), level)
            }
            effect.enabled = true
            val headroom = if (autoHeadroom) -(eqBands.maxOrNull() ?: 0.0).coerceAtLeast(0.0) else 0.0
            val gain = if (autoHeadroom) min(preampDb, headroom) else preampDb
            player.volume = 10.0.pow(gain / 20).toFloat().coerceIn(0f, 1f)
            effectStatus("active")
        } catch (_: Exception) {
            releaseEqualizer()
            player.volume = 1f
            effectStatus("unavailable")
        }
    }

    private fun scheduleState() {
        handler.removeCallbacks(progressTick)
        handler.post(progressTick)
    }

    internal fun publishState(
        status: String? = null,
        errorCode: Int? = null,
        httpStatus: Int? = null,
        transitioned: Boolean = false,
    ) {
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
            putExtra(EXTRA_EQ_STATUS, eqStatus)
            putExtra(EXTRA_POSITION, player.currentPosition)
            putExtra(EXTRA_DURATION, player.duration.coerceAtLeast(0L))
            putExtra(EXTRA_GENERATION, generation)
            errorCode?.let { putExtra(EXTRA_ERROR_CODE, it) }
            httpStatus?.let { putExtra(EXTRA_HTTP_STATUS, it) }
            if (transitioned) putExtra(EXTRA_TRANSITIONED, true)
        })
    }

    private var generation = 0L
    private var activeSabrId: String? = null

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (current === this) current = null
        releaseEqualizer()
        if (::session.isInitialized) {
            removeSession(session)
            session.release()
        }
        if (::player.isInitialized) player.release()
        releaseQueuedNext()
        StillwaveSabrResources.release(activeSabrId)
        activeSabrId = null
        super.onDestroy()
    }

    companion object {
        internal var current: StillwavePlaybackService? = null
            private set
        const val EXTRA_COMMAND = "queueCommand"
        const val EXTRA_CAN_NEXT = "canNext"
        const val EXTRA_CAN_PREVIOUS = "canPrevious"
        const val EXTRA_EQ_ENABLED = "eqEnabled"
        const val EXTRA_EQ_BANDS = "eqBands"
        const val EXTRA_EQ_PREAMP = "eqPreamp"
        const val EXTRA_EQ_HEADROOM = "eqHeadroom"
        const val EXTRA_EQ_STATUS = "eqStatus"
        private const val BOOTSTRAP_CHANNEL_ID = "stillwave_playback"
        private const val MEDIA_NOTIFICATION_ID = 1001
        const val ACTION_STATE = "com.example.stillwave.PLAYBACK_STATE"
        const val ACTION_TRANSITION = "com.example.stillwave.TRANSITION"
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
        const val EXTRA_TRANSITIONED = "transitioned"
    }
}
