package com.workwithafridi.stillwave

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Mixes stereo 16-bit PCM down to the same signal in both ears when [enabled].
 * It stays configured for every stereo stream, so the toggle applies live
 * without rebuilding the audio pipeline.
 */
@OptIn(UnstableApi::class)
internal class StillwaveMonoAudioProcessor : BaseAudioProcessor() {
    @Volatile
    var enabled = false

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat =
        if (inputAudioFormat.encoding == C.ENCODING_PCM_16BIT && inputAudioFormat.channelCount == 2) {
            inputAudioFormat
        } else {
            AudioProcessor.AudioFormat.NOT_SET
        }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val size = inputBuffer.remaining()
        if (size == 0) return
        val output = replaceOutputBuffer(size)
        if (!enabled) {
            output.put(inputBuffer)
        } else {
            val input = inputBuffer.order(ByteOrder.nativeOrder())
            while (input.remaining() >= 4) {
                val mixed = ((input.short + input.short) / 2).toShort()
                output.putShort(mixed)
                output.putShort(mixed)
            }
            while (input.hasRemaining()) output.put(input.get())
        }
        output.flip()
    }
}
