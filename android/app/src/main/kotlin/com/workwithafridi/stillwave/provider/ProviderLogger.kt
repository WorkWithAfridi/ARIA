// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from the GPL-3.0 Metrolist project (https://github.com/MetrolistGroup);
// modified for Stillwave. See THIRD_PARTY_NOTICES.md.
package com.workwithafridi.stillwave.provider

import android.util.Log

internal object ProviderLogger {
    fun d(tag: String, message: String) {
        Log.d(tag, message)
    }

    fun w(tag: String, message: String) {
        Log.w(tag, message)
    }
}
