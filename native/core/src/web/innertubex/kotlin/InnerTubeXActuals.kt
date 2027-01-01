package com.metrolist.innertubex.cipher

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers

// A page has one thread; the cipher shares it.
internal actual val cipherDispatcher: CoroutineDispatcher = Dispatchers.Default
