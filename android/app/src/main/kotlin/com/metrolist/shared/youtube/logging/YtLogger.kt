package com.metrolist.shared.youtube.logging

import android.util.Log

internal object YtLogger {
    fun d(tag: String, message: String) {
        Log.d(tag, message)
    }

    fun w(tag: String, message: String) {
        Log.w(tag, message)
    }
}
