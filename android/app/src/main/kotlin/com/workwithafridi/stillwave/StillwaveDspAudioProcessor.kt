package com.workwithafridi.stillwave

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import com.workwithafridi.stillwave.core.dsp.DspSpec
import com.workwithafridi.stillwave.core.dsp.SpectrumTap
import com.workwithafridi.stillwave.core.dsp.StillwaveDsp
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Stillwave's DSP in the Media3 sink (docs/AUDIO.md A2). With no spec it is
 * the old mono processor, byte for byte, so the DynamicsProcessing path
 * behaves as before. With a spec it runs the shared [StillwaveDsp]: float
 * processing, limiter, and TPDF dither back to 16-bit. Float input stays
 * float.
 */
@OptIn(UnstableApi::class)
internal class StillwaveDspAudioProcessor : BaseAudioProcessor() {
    /** Legacy mode: mono downmix only. */
    @Volatile
    var mono = false

    /** Null keeps the legacy path; non-null runs the DSP. */
    @Volatile
    var spec: DspSpec? = null
        set(value) {
            field = value
            if (value != null) dsp?.update(value)
        }

    val spectrum = SpectrumTap(2048)
    @Volatile
    var sampleRate = 48000
        private set

    private var dsp: StillwaveDsp? = null
    private var scratch = FloatArray(0)
    private var encoding = C.ENCODING_INVALID
    private var channels = 0

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        val supported = (inputAudioFormat.encoding == C.ENCODING_PCM_16BIT ||
            inputAudioFormat.encoding == C.ENCODING_PCM_FLOAT) &&
            inputAudioFormat.channelCount in 1..2
        if (!supported) return AudioProcessor.AudioFormat.NOT_SET
        encoding = inputAudioFormat.encoding
        channels = inputAudioFormat.channelCount
        sampleRate = inputAudioFormat.sampleRate
        return inputAudioFormat
    }

    override fun onFlush() {
        dsp = StillwaveDsp(sampleRate.toDouble(), channels).also { d -> spec?.let { d.update(it) } }
    }

    override fun onReset() {
        dsp = null
        encoding = C.ENCODING_INVALID
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val size = inputBuffer.remaining()
        if (size == 0) return
        val current = spec
        val engine = dsp
        if (current == null || engine == null) {
            legacy(inputBuffer, size)
            return
        }
        val input = inputBuffer.order(ByteOrder.nativeOrder())
        val bytesPerSample = if (encoding == C.ENCODING_PCM_FLOAT) 4 else 2
        val samples = size / bytesPerSample
        val frames = samples / channels
        if (scratch.size < samples) scratch = FloatArray(samples)
        if (encoding == C.ENCODING_PCM_FLOAT) {
            for (i in 0 until frames * channels) scratch[i] = input.float
        } else {
            for (i in 0 until frames * channels) scratch[i] = input.short / 32768f
        }
        engine.process(scratch, frames)
        val tap = spectrum.active
        val output = replaceOutputBuffer(frames * channels * bytesPerSample)
        for (f in 0 until frames) {
            val base = f * channels
            if (tap) spectrum.write(if (channels == 2) (scratch[base] + scratch[base + 1]) / 2 else scratch[base])
            for (c in 0 until channels) {
                val v = scratch[base + c]
                if (encoding == C.ENCODING_PCM_FLOAT) output.putFloat(v) else output.putShort(engine.ditherToShort(v))
            }
        }
        // A partial frame at the end (never expected) passes through.
        while (input.hasRemaining()) output.put(input.get())
        output.flip()
    }

    /** The old StillwaveMonoAudioProcessor behaviour. */
    private fun legacy(inputBuffer: ByteBuffer, size: Int) {
        val output = replaceOutputBuffer(size)
        if (!mono || encoding != C.ENCODING_PCM_16BIT || channels != 2) {
            if (spectrum.active) tapRaw(inputBuffer)
            output.put(inputBuffer)
        } else {
            val input = inputBuffer.order(ByteOrder.nativeOrder())
            while (input.remaining() >= 4) {
                val mixed = ((input.short + input.short) / 2).toShort()
                if (spectrum.active) spectrum.write(mixed / 32768f)
                output.putShort(mixed)
                output.putShort(mixed)
            }
            while (input.hasRemaining()) output.put(input.get())
        }
        output.flip()
    }

    private fun tapRaw(buffer: ByteBuffer) {
        if (encoding != C.ENCODING_PCM_16BIT) return
        val view = buffer.duplicate().order(ByteOrder.nativeOrder())
        while (view.remaining() >= 2 * channels) {
            var sum = 0
            for (c in 0 until channels) sum += view.short
            spectrum.write(sum / channels / 32768f)
        }
    }
}
