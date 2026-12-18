package com.example.stillwave

import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.sqrt

/** Reads decoded playback PCM without changing the audio sent to the output. */
@UnstableApi
internal class PlaybackWaveformAudioProcessor : BaseAudioProcessor() {
    private val history = FloatArray(BAR_COUNT)
    private var nextBar = 0
    private var sampleRate = 0
    private var channelCount = 0
    private var encoding = C.ENCODING_INVALID
    private var framesPerBar = 1
    private var framesInBar = 0
    private var squareSum = 0.0
    private var sampleCount = 0

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT &&
            inputAudioFormat.encoding != C.ENCODING_PCM_FLOAT
        ) {
            return AudioProcessor.AudioFormat.NOT_SET
        }
        if (inputAudioFormat.sampleRate <= 0 || inputAudioFormat.channelCount <= 0) {
            return AudioProcessor.AudioFormat.NOT_SET
        }
        sampleRate = inputAudioFormat.sampleRate
        channelCount = inputAudioFormat.channelCount
        encoding = inputAudioFormat.encoding
        framesPerBar = (sampleRate * BAR_WINDOW_SECONDS).toInt().coerceAtLeast(1)
        return inputAudioFormat
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val samples = inputBuffer.duplicate().order(ByteOrder.nativeOrder())
        synchronized(history) {
            while (samples.remaining() >= bytesPerFrame()) {
                var frameSquares = 0.0
                repeat(channelCount) {
                    val sample = if (encoding == C.ENCODING_PCM_16BIT) {
                        samples.short / 32768.0
                    } else {
                        samples.float.toDouble()
                    }
                    frameSquares += sample * sample
                }
                squareSum += frameSquares / channelCount
                sampleCount++
                framesInBar++
                if (framesInBar >= framesPerBar) publishBar()
            }
        }

        val outputBuffer = replaceOutputBuffer(inputBuffer.remaining())
        outputBuffer.put(inputBuffer)
        outputBuffer.flip()
    }

    private fun bytesPerFrame(): Int =
        channelCount * if (encoding == C.ENCODING_PCM_16BIT) 2 else 4

    private fun publishBar() {
        val rms = if (sampleCount == 0) 0.0 else sqrt(squareSum / sampleCount)
        history[nextBar] = sqrt(rms).toFloat().coerceIn(0f, 1f)
        nextBar = (nextBar + 1) % history.size
        framesInBar = 0
        squareSum = 0.0
        sampleCount = 0
    }

    @Synchronized
    internal fun clearHistory() {
        synchronized(history) {
            history.fill(0f)
            nextBar = 0
            framesInBar = 0
            squareSum = 0.0
            sampleCount = 0
        }
    }

    internal fun snapshot(): FloatArray = synchronized(history) {
        FloatArray(history.size) { index -> history[(nextBar + index) % history.size] }
    }

    @Suppress("DEPRECATION")
    override fun onFlush() {
        clearHistory()
    }

    override fun onReset() {
        clearHistory()
        sampleRate = 0
        channelCount = 0
        encoding = C.ENCODING_INVALID
    }

    private companion object {
        const val BAR_COUNT = 68
        const val BAR_WINDOW_SECONDS = 0.03
    }
}
