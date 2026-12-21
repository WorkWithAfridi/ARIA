package com.workwithafridi.stillwave

import android.app.PendingIntent
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.content.Context
import android.media.audiofx.AudioEffect
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import com.workwithafridi.stillwave.core.dsp.DspSpec
import com.workwithafridi.stillwave.core.dsp.FilterSpec
import com.workwithafridi.stillwave.core.dsp.FilterType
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
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.core.app.NotificationCompat
import com.workwithafridi.stillwave.sabr.StillwaveSabrDataSourceFactory
import com.workwithafridi.stillwave.sabr.StillwaveSabrResources
import com.workwithafridi.stillwave.widgets.WidgetCommands
import com.workwithafridi.stillwave.widgets.WidgetStore
import com.workwithafridi.stillwave.widgets.WidgetUpdater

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
        val renderers = object : DefaultRenderersFactory(this) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioTrackPlaybackParams: Boolean,
            ): AudioSink = DefaultAudioSink.Builder(context)
                .setEnableFloatOutput(enableFloatOutput)
                .setEnableAudioTrackPlaybackParams(enableAudioTrackPlaybackParams)
                .setAudioProcessors(arrayOf(dspProcessor))
                .build()
        }
        player = ExoPlayer.Builder(this, renderers).setWakeMode(C.WAKE_MODE_NETWORK).build()
        setMediaNotificationProvider(DefaultMediaNotificationProvider.Builder(this)
            .setNotificationId(MEDIA_NOTIFICATION_ID)
            .setChannelId(BOOTSTRAP_CHANNEL_ID)
            .build().apply { setSmallIcon(R.drawable.ic_stat_stillwave) })
        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        player.setHandleAudioBecomingNoisy(true)
        player.addListener(object : Player.Listener {
            override fun onAudioSessionIdChanged(audioSessionId: Int) { applyEqualizer() }
            override fun onIsPlayingChanged(isPlaying: Boolean) { scheduleState(); syncWidgets() }
            override fun onPlaybackStateChanged(playbackState: Int) { scheduleState(); syncWidgets() }
            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int,
            ) = syncWidgets()
            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) promoteQueuedNext()
                scheduleState()
                syncWidgets()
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
        if (intent?.action?.let { it in FOREGROUND_ACTIONS } == true) promoteToForeground(intent)
        super.onStartCommand(intent, flags, startId)
        when (intent?.action) {
            ACTION_PREPARE -> watchForNoSource()
            ACTION_WIDGET_TOGGLE -> widgetToggle(onlyPlay = intent.getBooleanExtra(EXTRA_ONLY_PLAY, false))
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

    /**
     * Play/pause from a home screen widget. With a song loaded the player acts at
     * once; otherwise Flutter is asked to resume the last song, which may need
     * the process to boot first.
     */
    private fun widgetToggle(onlyPlay: Boolean) {
        if (transitioning) return
        val loaded = player.mediaItemCount > 0 &&
            player.playbackState != Player.STATE_IDLE && player.playbackState != Player.STATE_ENDED
        if (loaded) {
            if (player.playWhenReady && !onlyPlay) player.pause() else player.play()
            return
        }
        WidgetCommands.send(this, mapOf("type" to "resume"))
        watchForNoSource()
    }

    /** Stops the startup notification if Flutter never supplies a source to play. */
    private fun watchForNoSource() {
        handler.removeCallbacks(noSourceCheck)
        handler.postDelayed(noSourceCheck, NO_SOURCE_TIMEOUT_MS)
    }

    private val noSourceCheck = Runnable {
        if (::player.isInitialized && player.mediaItemCount == 0 && !transitioning) {
            @Suppress("DEPRECATION")
            stopForeground(true)
            stopSelf()
        }
    }

    /** Tells the widgets whether sound is playing and where, without polling. */
    private fun syncWidgets() {
        if (!::player.isInitialized || transitioning) return
        val playing = player.isPlaying || (player.playWhenReady && player.playbackState == Player.STATE_BUFFERING)
        if (WidgetStore.setPlayback(this, playing, player.currentPosition)) WidgetUpdater.refresh(this)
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
        loudnessDb = intent.getDoubleExtra(EXTRA_LOUDNESS, Double.NaN)
        applyEqualizer()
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
    private var nextLoudnessDb = Double.NaN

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
        nextLoudnessDb = (arguments["loudnessDb"] as? Number)?.toDouble() ?: Double.NaN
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
        nextLoudnessDb = Double.NaN
    }

    private fun promoteQueuedNext() {
        val next = nextGeneration ?: return
        val previousSabrId = activeSabrId
        generation = next
        activeSabrId = nextSabrId
        loudnessDb = nextLoudnessDb
        applyEqualizer()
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

    /** Mono in the legacy path; the whole chain when [dspMode] is on (docs/AUDIO.md A2). */
    internal val dspProcessor = StillwaveDspAudioProcessor()
    private var dspMode = false
    private var dspFilters: List<FilterSpec> = emptyList()
    private var dspStereo = doubleArrayOf(0.0, 1.0, 0.0)
    private var dspPreampDb = 0.0
    private var monoAudio = false
    private var dynamics: DynamicsProcessing? = null
    private var dynamicsFailed = false
    private var equalizer: Equalizer? = null
    private var effectSessionId = 0
    private var eqEnabled = true
    private var eqBands = DoubleArray(BAND_COUNT)
    private var preampDb = 0.0
    private var autoHeadroom = true
    private var normalize = true
    private var loudnessDb = Double.NaN
    private var eqStatus = "idle"

    internal fun configureEqualizer(intent: Intent): String {
        eqEnabled = intent.getBooleanExtra(EXTRA_EQ_ENABLED, true)
        eqBands = intent.getDoubleArrayExtra(EXTRA_EQ_BANDS)?.takeIf { it.size == BAND_COUNT } ?: DoubleArray(BAND_COUNT)
        preampDb = intent.getDoubleExtra(EXTRA_EQ_PREAMP, 0.0).coerceIn(-12.0, MAX_PREAMP_DB)
        autoHeadroom = intent.getBooleanExtra(EXTRA_EQ_HEADROOM, true)
        normalize = intent.getBooleanExtra(EXTRA_NORMALIZE, true)
        monoAudio = intent.getBooleanExtra(EXTRA_MONO, false)
        dspProcessor.mono = monoAudio
        dspMode = intent.getBooleanExtra(EXTRA_DSP, false)
        dspFilters = decodeFilters(intent.getDoubleArrayExtra(EXTRA_DSP_FILTERS))
        dspStereo = intent.getDoubleArrayExtra(EXTRA_DSP_STEREO)?.takeIf { it.size == 3 } ?: doubleArrayOf(0.0, 1.0, 0.0)
        dspPreampDb = intent.getDoubleExtra(EXTRA_DSP_PREAMP, 0.0).coerceIn(-30.0, MAX_PREAMP_DB)
        applyEqualizer()
        return eqStatus
    }

    private fun releaseEqualizer() {
        runCatching { dynamics?.setControlStatusListener(null) }
        runCatching { dynamics?.release() }
        dynamics = null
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

    /** Track loudness, then the EQ preamp: one gain stage, so they never stack into clipping. */
    private fun totalGainDb(): Double {
        val level = if (normalize && loudnessDb.isFinite()) (-loudnessDb).coerceIn(-12.0, MAX_PREAMP_DB) else 0.0
        if (!eqEnabled) return level
        val headroom = -(eqBands.maxOrNull() ?: 0.0).coerceAtLeast(0.0)
        return level + if (autoHeadroom) min(preampDb, headroom) else preampDb
    }

    private fun volumeFor(gainDb: Double) = 10.0.pow(min(gainDb, 0.0) / 20).toFloat().coerceIn(0f, 1f)

    private fun <T : AudioEffect> watchControl(effect: T) {
        effect.setControlStatusListener { _, granted ->
            if (effect === dynamics || effect === equalizer) {
                if (granted) applyEqualizer() else {
                    player.volume = volumeFor(totalGainDb())
                    effectStatus("unavailable")
                }
            }
        }
    }

    private fun applyEqualizer() {
        if (!::player.isInitialized) return
        if (dspMode) {
            applyDsp()
            return
        }
        dspProcessor.spec = null
        val sessionId = player.audioSessionId
        if (effectSessionId != sessionId) releaseEqualizer()
        val gain = totalGainDb()
        // Session zero is the global output mix: never attach effects to it.
        if (sessionId <= 0) {
            player.volume = volumeFor(gain)
            effectStatus(if (eqEnabled) "idle" else "bypassed")
            return
        }
        // Nothing to process: leave the signal untouched.
        if (!eqEnabled && gain <= 0.0) {
            runCatching { dynamics?.enabled = false }
            runCatching { equalizer?.enabled = false }
            player.volume = volumeFor(gain)
            effectStatus("bypassed")
            return
        }
        if (applyDynamics(sessionId, gain)) return
        applyLegacyEqualizer(sessionId, gain)
    }

    /**
     * Stillwave's own DSP: the platform effects are released and the sink
     * processor runs the shared chain with the gain, curve, stereo and limiter.
     */
    private fun applyDsp() {
        if (dynamics != null || equalizer != null) releaseEqualizer()
        val level = if (normalize && loudnessDb.isFinite()) (-loudnessDb).coerceIn(-12.0, MAX_PREAMP_DB) else 0.0
        dspProcessor.spec = DspSpec(
            filters = if (eqEnabled) dspFilters else emptyList(),
            gainDb = level + if (eqEnabled) dspPreampDb else 0.0,
            // Compare and EQ off bypass the stereo controls too (mono stays,
            // it is an accessibility setting).
            balance = if (eqEnabled) dspStereo[0] else 0.0,
            width = if (eqEnabled) dspStereo[1] else 1.0,
            crossfeed = if (eqEnabled) dspStereo[2] else 0.0,
            mono = monoAudio,
        )
        player.volume = 1f
        effectStatus(if (eqEnabled) "active" else "bypassed")
    }

    private fun decodeFilters(raw: DoubleArray?): List<FilterSpec> {
        if (raw == null) return emptyList()
        val types = FilterType.values()
        return (0 until raw.size / 4).mapNotNull { i ->
            val type = types.getOrNull(raw[i * 4].toInt()) ?: return@mapNotNull null
            FilterSpec(type, raw[i * 4 + 1], raw[i * 4 + 2], raw[i * 4 + 3])
        }
    }

    /** Android 9+: ten fixed bands, a pre-gain that can boost, and a limiter at -1 dBFS. */
    private fun applyDynamics(sessionId: Int, gainDb: Double): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || dynamicsFailed) return false
        return try {
            val effect = dynamics ?: DynamicsProcessing(
                0,
                sessionId,
                DynamicsProcessing.Config.Builder(
                    DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                    2, true, BAND_COUNT, false, 0, false, 0, true,
                ).build(),
            ).also {
                runCatching { equalizer?.release() }
                equalizer = null
                dynamics = it
                effectSessionId = sessionId
                watchControl(it)
            }
            check(effect.hasControl())
            val eq = DynamicsProcessing.Eq(true, true, BAND_COUNT)
            for (index in 0 until BAND_COUNT) {
                val level = if (eqEnabled) eqBands[index].toFloat() else 0f
                eq.setBand(index, DynamicsProcessing.EqBand(true, BAND_CUTOFFS[index], level))
            }
            effect.setPreEqAllChannelsTo(eq)
            effect.setLimiterAllChannelsTo(
                DynamicsProcessing.Limiter(true, true, 0, 1f, 60f, 10f, -1f, 0f),
            )
            effect.setInputGainAllChannelsTo(gainDb.coerceIn(-24.0, MAX_PREAMP_DB * 2).toFloat())
            effect.enabled = true
            player.volume = 1f
            effectStatus(if (eqEnabled) "active" else "bypassed")
            true
        } catch (_: Exception) {
            dynamicsFailed = true
            runCatching { dynamics?.release() }
            dynamics = null
            effectSessionId = 0
            false
        }
    }

    /** Older devices: the device's own bands, gains read off the ten-band curve; volume can only cut. */
    private fun applyLegacyEqualizer(sessionId: Int, gainDb: Double) {
        try {
            if (!eqEnabled) {
                equalizer?.enabled = false
                player.volume = volumeFor(gainDb)
                effectStatus("bypassed")
                return
            }
            val effect = equalizer ?: Equalizer(0, sessionId).also {
                equalizer = it
                effectSessionId = sessionId
                watchControl(it)
            }
            check(effect.hasControl())
            val range = effect.bandLevelRange
            for (index in 0 until effect.numberOfBands.toInt()) {
                val center = effect.getCenterFreq(index.toShort()) / 1000.0
                if (center <= 0) continue
                val level = (gainAt(center) * 100).toInt()
                    .coerceIn(range[0].toInt(), range[1].toInt()).toShort()
                effect.setBandLevel(index.toShort(), level)
            }
            effect.enabled = true
            player.volume = volumeFor(gainDb)
            effectStatus("active")
        } catch (_: Exception) {
            releaseEqualizer()
            player.volume = volumeFor(gainDb)
            effectStatus("unavailable")
        }
    }

    /** The ten-band curve at [hz], interpolated on a log-frequency scale. */
    private fun gainAt(hz: Double): Double {
        if (hz <= BAND_CENTERS.first()) return eqBands.first()
        if (hz >= BAND_CENTERS.last()) return eqBands.last()
        for (index in 1 until BAND_COUNT) {
            if (hz > BAND_CENTERS[index]) continue
            val t = ln(hz / BAND_CENTERS[index - 1]) / ln(BAND_CENTERS[index] / BAND_CENTERS[index - 1])
            return eqBands[index - 1] + (eqBands[index] - eqBands[index - 1]) * t
        }
        return eqBands.last()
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
        // Widgets must not keep showing a playing song once nothing can play it.
        if (::player.isInitialized && WidgetStore.setPlayback(this, false, player.currentPosition)) WidgetUpdater.refresh(this)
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
        const val ACTION_STATE = "com.workwithafridi.stillwave.PLAYBACK_STATE"
        const val ACTION_TRANSITION = "com.workwithafridi.stillwave.TRANSITION"
        const val ACTION_PLAY = "com.workwithafridi.stillwave.PLAY"
        const val ACTION_PAUSE = "com.workwithafridi.stillwave.PAUSE"
        const val ACTION_RESUME = "com.workwithafridi.stillwave.RESUME"
        const val ACTION_SEEK = "com.workwithafridi.stillwave.SEEK"
        const val ACTION_STOP = "com.workwithafridi.stillwave.STOP"
        /** Starts the foreground notification while Flutter boots to supply a song. */
        const val ACTION_PREPARE = "com.workwithafridi.stillwave.PREPARE"
        const val ACTION_WIDGET_TOGGLE = "com.workwithafridi.stillwave.WIDGET_TOGGLE"
        const val EXTRA_ONLY_PLAY = "onlyPlay"
        private const val NO_SOURCE_TIMEOUT_MS = 30_000L
        private val FOREGROUND_ACTIONS = setOf(ACTION_PLAY, ACTION_PREPARE, ACTION_WIDGET_TOGGLE)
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
        const val EXTRA_LOUDNESS = "loudnessDb"
        const val EXTRA_NORMALIZE = "normalize"
        const val EXTRA_MONO = "mono"
        const val EXTRA_DSP = "dsp"
        const val EXTRA_DSP_FILTERS = "dspFilters"
        const val EXTRA_DSP_STEREO = "dspStereo"
        const val EXTRA_DSP_PREAMP = "dspPreamp"
        const val BAND_COUNT = 10
        const val MAX_PREAMP_DB = 6.0
        private val BAND_CENTERS = doubleArrayOf(31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0)

        /** Upper edge of each band: halfway (on a log scale) to the next centre. */
        private val BAND_CUTOFFS = floatArrayOf(44f, 88f, 177f, 354f, 707f, 1414f, 2828f, 5657f, 11314f, 20000f)
    }
}
