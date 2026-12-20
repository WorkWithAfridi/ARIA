package com.workwithafridi.stillwave.widgets

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.workwithafridi.stillwave.MainActivity
import com.workwithafridi.stillwave.StillwavePlaybackService

/** The PendingIntents behind every tap on a widget. */
internal object WidgetIntents {
    private const val FLAGS = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    const val ACTION_OPEN_PREFIX = "com.workwithafridi.stillwave.OPEN."
    const val ACTION_COMMAND_PREFIX = "com.workwithafridi.stillwave.WIDGET_COMMAND."
    const val EXTRA_OPEN = "open"
    const val EXTRA_COMMAND = "command"
    const val EXTRA_ID = "id"
    const val EXTRA_LIKED = "liked"
    const val EXTRA_LIST = "list"

    /** Play/pause goes straight to the service, so it works instantly with no Flutter. */
    fun toggle(context: Context, onlyPlay: Boolean = false): PendingIntent {
        val intent = Intent(context, StillwavePlaybackService::class.java)
            .setAction(StillwavePlaybackService.ACTION_WIDGET_TOGGLE)
            .putExtra(StillwavePlaybackService.EXTRA_ONLY_PLAY, onlyPlay)
        val code = if (onlyPlay) 2 else 1
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            PendingIntent.getForegroundService(context, code, intent, FLAGS)
        } else {
            PendingIntent.getService(context, code, intent, FLAGS)
        }
    }

    /** next, previous, like, playSong, playMix, shuffleLiked: run through Flutter, which owns the queue. */
    fun command(context: Context, command: String, id: String? = null, liked: Boolean? = null, list: String? = null): PendingIntent {
        val action = ACTION_COMMAND_PREFIX + command + (list?.let { ".$it" } ?: "") + (id?.let { ".$it" } ?: "")
        val intent = Intent(context, WidgetActionReceiver::class.java)
            .setAction(action)
            .putExtra(EXTRA_COMMAND, command)
        id?.let { intent.putExtra(EXTRA_ID, it) }
        liked?.let { intent.putExtra(EXTRA_LIKED, it) }
        list?.let { intent.putExtra(EXTRA_LIST, it) }
        return PendingIntent.getBroadcast(context, action.hashCode(), intent, FLAGS)
    }

    /** Opens the app on `player`, `search`, `downloads` or `collection:<id>`. */
    fun open(context: Context, target: String): PendingIntent {
        val action = ACTION_OPEN_PREFIX + target
        val intent = Intent(context, MainActivity::class.java)
            // A distinct action per target keeps their PendingIntents apart.
            .setAction(action)
            .putExtra(EXTRA_OPEN, target)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(context, action.hashCode(), intent, FLAGS)
    }
}
