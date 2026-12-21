package com.workwithafridi.stillwave.core.dsp

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Keeps the last [size] mono samples written by the audio thread and turns
 * them into a log-frequency spectrum on request. Writing is a few array
 * stores per frame; the FFT only runs when the EQ screen asks (about 30 times
 * a second), never on the audio thread.
 */
class SpectrumTap(private val size: Int = 2048) {
    init { require(size and (size - 1) == 0) { "size must be a power of two" } }

    private val ring = FloatArray(size)
    @Volatile private var pos = 0
    @Volatile var active = false

    fun write(sample: Float) {
        val p = pos
        ring[p] = sample
        pos = (p + 1) and (size - 1)
    }

    /**
     * [bands] magnitudes in dBFS (about -100..0), log-spaced from 20 Hz to
     * 20 kHz, for audio at [sampleRate].
     */
    fun spectrum(sampleRate: Double, bands: Int = 64): FloatArray {
        val re = DoubleArray(size)
        val im = DoubleArray(size)
        val start = pos
        for (i in 0 until size) {
            val window = 0.5 - 0.5 * cos(2 * PI * i / (size - 1))
            re[i] = ring[(start + i) and (size - 1)] * window
        }
        fft(re, im)
        val out = FloatArray(bands)
        val binHz = sampleRate / size
        for (b in 0 until bands) {
            val lo = 20.0 * 1000.0.pow(b.toDouble() / bands)
            val hi = 20.0 * 1000.0.pow((b + 1).toDouble() / bands)
            val from = max(1, (lo / binHz).toInt())
            val to = min(size / 2 - 1, max(from, (hi / binHz).toInt()))
            var peak = 0.0
            for (k in from..to) peak = max(peak, sqrt(re[k] * re[k] + im[k] * im[k]))
            // Hann window coherent gain is 0.5; a full-scale sine reads about 0 dB.
            val amp = peak / (size / 4.0)
            out[b] = (20 * log10(max(amp, 1e-5))).toFloat()
        }
        return out
    }

    private fun fft(re: DoubleArray, im: DoubleArray) {
        val n = re.size
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) { j = j xor bit; bit = bit shr 1 }
            j = j xor bit
            if (i < j) {
                val t = re[i]; re[i] = re[j]; re[j] = t
                val u = im[i]; im[i] = im[j]; im[j] = u
            }
        }
        var len = 2
        while (len <= n) {
            val angle = -2 * PI / len
            val wr = cos(angle); val wi = sin(angle)
            var i = 0
            while (i < n) {
                var cr = 1.0; var ci = 0.0
                for (k in 0 until len / 2) {
                    val ar = re[i + k + len / 2] * cr - im[i + k + len / 2] * ci
                    val ai = re[i + k + len / 2] * ci + im[i + k + len / 2] * cr
                    re[i + k + len / 2] = re[i + k] - ar
                    im[i + k + len / 2] = im[i + k] - ai
                    re[i + k] += ar
                    im[i + k] += ai
                    val nr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr
                    cr = nr
                }
                i += len
            }
            len = len shl 1
        }
    }
}
