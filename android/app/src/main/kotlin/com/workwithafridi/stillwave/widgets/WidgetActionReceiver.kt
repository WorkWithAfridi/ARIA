package com.workwithafridi.stillwave.widgets

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Receives taps that go through Flutter and forwards them to the queue owner. */
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val command = intent.getStringExtra(WidgetIntents.EXTRA_COMMAND) ?: return
        val args = HashMap<String, Any?>()
        args["type"] = command
        intent.getStringExtra(WidgetIntents.EXTRA_ID)?.let { args["id"] = it }
        intent.getStringExtra(WidgetIntents.EXTRA_LIST)?.let { args["list"] = it }
        if (intent.hasExtra(WidgetIntents.EXTRA_LIKED)) {
            val liked = intent.getBooleanExtra(WidgetIntents.EXTRA_LIKED, false)
            args["liked"] = liked
            // Optimistic: the heart flips now; Flutter's next snapshot confirms or corrects it.
            WidgetStore.setLiked(context, liked)
            WidgetUpdater.refresh(context)
        }
        WidgetCommands.send(context, args)
    }
}
