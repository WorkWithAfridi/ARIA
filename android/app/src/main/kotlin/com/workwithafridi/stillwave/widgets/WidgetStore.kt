package com.workwithafridi.stillwave.widgets

import android.content.Context
import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject

/** One song as the widgets show it. Every field except [id] can be blank. */
internal data class WidgetSong(
    val id: String,
    val title: String,
    val artist: String,
    val artworkUrl: String?,
)

internal data class WidgetNowPlaying(
    val song: WidgetSong,
    val liked: Boolean,
    val durationMs: Long,
    val playable: Boolean,
)

/** A tile of the Start listening widget: a song, the mix, a collection or Resume. */
internal data class WidgetPick(
    val kind: String,
    val id: String,
    val title: String,
    val subtitle: String,
    val artworkUrl: String?,
)

/** Everything a widget needs to draw itself, read from disk so it works with the app closed. */
internal data class WidgetState(
    val nowPlaying: WidgetNowPlaying?,
    val upNext: List<WidgetSong>,
    val picks: List<WidgetPick>,
    /** What Start listening shows when set to a source other than "home": liked, downloads, playlists. */
    val sources: Map<String, List<WidgetPick>>,
    val offline: Boolean,
    val seedColor: Int?,
    val playing: Boolean,
    /** Elapsed time that the chronometer counts up from, as an elapsedRealtime base. */
    val chronometerBase: Long,
)

/** Per-widget choices made in [WidgetConfigActivity]. */
internal data class WidgetConfig(
    /** Start listening: home (for you), liked, downloads or playlists. */
    val source: String = "home",
    /** Now playing: tint the play button with the artwork colour instead of the system accent. */
    val artworkColor: Boolean = true,
)

/**
 * The last snapshot Flutter pushed, plus play state and position reported by the
 * playback service. Held in its own preferences file so widgets render after a
 * reboot or while the process is gone, and Flutter's own storage is untouched.
 */
internal object WidgetStore {
    private const val FILE = "stillwave_widgets"
    private const val SNAPSHOT = "snapshot"
    private const val PLAYING = "playing"
    private const val POSITION = "positionMs"
    private const val POSITION_AT = "positionAt"
    private const val TRACK = "trackId"
    // A position is considered unchanged if it matches the extrapolated one this closely.
    private const val DRIFT_MS = 2_000L

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    /** Stores a snapshot from Flutter. Returns false when nothing visible changed. */
    @Synchronized
    fun applySnapshot(context: Context, json: String): Boolean {
        val parsed = runCatching { JSONObject(json) }.getOrNull() ?: return false
        val prefs = prefs(context)
        if (prefs.getString(SNAPSHOT, null) == json) return false
        val edit = prefs.edit().putString(SNAPSHOT, json)
        val now = parsed.optJSONObject("nowPlaying")
        val id = now?.optString("id").orEmpty()
        if (id != prefs.getString(TRACK, "")) {
            // A new song starts from the resume point Flutter knows (0 unless restored).
            edit.putString(TRACK, id)
                .putLong(POSITION, now?.optLong("positionMs") ?: 0L)
                .putLong(POSITION_AT, System.currentTimeMillis())
        }
        edit.apply()
        return true
    }

    /**
     * Records play state and position from the service. Returns true if the
     * widgets need to redraw.
     */
    @Synchronized
    fun setPlayback(context: Context, playing: Boolean, positionMs: Long): Boolean {
        val prefs = prefs(context)
        val wasPlaying = prefs.getBoolean(PLAYING, false)
        val expected = expectedPosition(prefs, wasPlaying)
        if (wasPlaying == playing && kotlin.math.abs(expected - positionMs) < DRIFT_MS) return false
        prefs.edit()
            .putBoolean(PLAYING, playing)
            .putLong(POSITION, positionMs.coerceAtLeast(0L))
            .putLong(POSITION_AT, System.currentTimeMillis())
            .apply()
        return true
    }

    /** Flips the heart at once; Flutter's next snapshot confirms or corrects it. */
    @Synchronized
    fun setLiked(context: Context, liked: Boolean) {
        val prefs = prefs(context)
        val json = runCatching { JSONObject(prefs.getString(SNAPSHOT, null) ?: return) }.getOrNull() ?: return
        json.optJSONObject("nowPlaying")?.put("liked", liked) ?: return
        prefs.edit().putString(SNAPSHOT, json.toString()).apply()
    }

    @Synchronized
    fun config(context: Context, id: Int): WidgetConfig {
        val prefs = prefs(context)
        return WidgetConfig(
            source = prefs.getString("config_${id}_source", "home") ?: "home",
            artworkColor = prefs.getBoolean("config_${id}_art", true),
        )
    }

    @Synchronized
    fun setConfig(context: Context, id: Int, config: WidgetConfig) {
        prefs(context).edit()
            .putString("config_${id}_source", config.source)
            .putBoolean("config_${id}_art", config.artworkColor)
            .apply()
    }

    @Synchronized
    fun deleteConfig(context: Context, ids: IntArray) {
        val edit = prefs(context).edit()
        for (id in ids) edit.remove("config_${id}_source").remove("config_${id}_art")
        edit.apply()
    }

    /** True after a new process: nothing can be playing yet. */
    @Synchronized
    fun markStopped(context: Context) {
        prefs(context).edit().putBoolean(PLAYING, false).apply()
    }

    @Synchronized
    fun isPlaying(context: Context): Boolean = prefs(context).getBoolean(PLAYING, false)

    private fun expectedPosition(prefs: android.content.SharedPreferences, playing: Boolean): Long {
        val position = prefs.getLong(POSITION, 0L)
        if (!playing) return position
        return position + (System.currentTimeMillis() - prefs.getLong(POSITION_AT, 0L)).coerceAtLeast(0L)
    }

    @Synchronized
    fun read(context: Context): WidgetState {
        val prefs = prefs(context)
        val json = runCatching { JSONObject(prefs.getString(SNAPSHOT, null) ?: "{}") }.getOrDefault(JSONObject())
        val playing = prefs.getBoolean(PLAYING, false)
        val position = expectedPosition(prefs, playing)
        return WidgetState(
            nowPlaying = json.optJSONObject("nowPlaying")?.let { now ->
                val song = song(now) ?: return@let null
                WidgetNowPlaying(
                    song = song,
                    liked = now.optBoolean("liked"),
                    durationMs = now.optLong("durationMs"),
                    playable = now.optBoolean("playable", true),
                )
            },
            upNext = json.optJSONArray("upNext").objects().mapNotNull(::song),
            picks = picks(json.optJSONArray("picks")),
            sources = json.optJSONObject("sources")?.let { all ->
                all.keys().asSequence().associateWith { picks(all.optJSONArray(it)) }
            } ?: emptyMap(),
            offline = json.optBoolean("offline"),
            seedColor = if (json.isNull("seedColor") || !json.has("seedColor")) null else json.optLong("seedColor").toInt(),
            playing = playing,
            chronometerBase = SystemClock.elapsedRealtime() - position,
        )
    }

    private fun picks(rows: JSONArray?): List<WidgetPick> = rows.objects().mapNotNull { row ->
        val id = row.optString("id")
        val title = row.optString("title")
        if (id.isBlank() || title.isBlank()) return@mapNotNull null
        WidgetPick(
            kind = row.optString("kind"),
            id = id,
            title = title,
            subtitle = row.optString("subtitle"),
            artworkUrl = row.optNullable("artworkUrl"),
        )
    }

    private fun song(row: JSONObject): WidgetSong? {
        val id = row.optString("id")
        if (id.isBlank()) return null
        return WidgetSong(
            id = id,
            title = row.optString("title"),
            artist = row.optString("artist"),
            artworkUrl = row.optNullable("artworkUrl"),
        )
    }

    private fun JSONObject.optNullable(key: String): String? =
        if (isNull(key)) null else optString(key).takeIf { it.isNotBlank() }

    private fun JSONArray?.objects(): List<JSONObject> =
        if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }
}
