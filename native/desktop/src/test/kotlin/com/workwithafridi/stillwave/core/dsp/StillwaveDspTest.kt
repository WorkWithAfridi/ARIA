package com.workwithafridi.stillwave.core.dsp

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.sin
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class StillwaveDspTest {
    private val rate = 48000.0

    /** Steady-state gain in dB of [spec] for a sine at [hz], measured on the output. */
    private fun measure(spec: DspSpec, hz: Double): Double {
        val dsp = StillwaveDsp(rate, 2)
        dsp.update(spec.copy(limiter = false))
        val frames = 48000
        val data = FloatArray(frames * 2)
        for (i in 0 until frames) {
            val v = (0.1 * sin(2 * PI * hz * i / rate)).toFloat()
            data[i * 2] = v; data[i * 2 + 1] = v
        }
        dsp.process(data, frames)
        var peak = 0.0
        for (i in frames / 2 until frames) peak = max(peak, abs(data[i * 2].toDouble()))
        return 20 * log10(peak / 0.1)
    }

    @Test
    fun peakAndShelvesMatchTheCookbookResponse() {
        val peak = DspSpec(filters = listOf(FilterSpec(FilterType.PEAK, 1000.0, 6.0, 1.41)))
        assertEquals(6.0, measure(peak, 1000.0), 0.1)
        assertEquals(0.0, measure(peak, 100.0), 0.3)
        val shelf = DspSpec(filters = listOf(FilterSpec(FilterType.LOW_SHELF, 200.0, 8.0, 0.7071)))
        assertEquals(8.0, measure(shelf, 30.0), 0.3)
        assertEquals(4.0, measure(shelf, 200.0), 0.15)
        val hp = DspSpec(filters = listOf(FilterSpec(FilterType.HIGH_PASS, 1000.0, 0.0, 0.7071)))
        assertEquals(-3.01, measure(hp, 1000.0), 0.15)
    }

    @Test
    fun gainIsApplied() {
        assertEquals(-6.0, measure(DspSpec(gainDb = -6.0), 1000.0), 0.05)
    }

    @Test
    fun limiterNeverExceedsTheCeiling() {
        val dsp = StillwaveDsp(rate, 2)
        dsp.update(DspSpec(gainDb = 12.0, filters = listOf(FilterSpec(FilterType.PEAK, 100.0, 12.0, 1.0))))
        val frames = 48000
        val data = FloatArray(frames * 2)
        for (i in 0 until frames) {
            val v = (0.9 * sin(2 * PI * 100.0 * i / rate)).toFloat()
            data[i * 2] = v; data[i * 2 + 1] = -v
        }
        dsp.process(data, frames)
        val ceiling = dsp.ceiling
        assertTrue(data.all { abs(it) <= ceiling + 1e-6 }, "limiter let a sample through")
    }

    @Test
    fun limiterHoldsASteadyGainOnALoudBassTone() {
        // A limiter that recovers within a bass cycle modulates the waveform
        // (audible distortion). On a steady 60 Hz tone 6 dB over the ceiling,
        // every cycle's peak should come out at the same level.
        val dsp = StillwaveDsp(rate, 2)
        dsp.update(DspSpec(gainDb = 6.0))
        val frames = rate.toInt() * 2
        val data = FloatArray(frames * 2)
        for (i in 0 until frames) {
            val v = (0.9 * sin(2 * PI * 60.0 * i / rate)).toFloat()
            data[i * 2] = v; data[i * 2 + 1] = v
        }
        dsp.process(data, frames)
        // Over the last half second, fit a 60 Hz sine and measure what is left:
        // total harmonic distortion plus noise.
        val from = frames - rate.toInt() / 2
        var s = 0.0; var c = 0.0
        for (i in from until frames) {
            val w = 2 * PI * 60.0 * i / rate
            s += data[i * 2] * sin(w); c += data[i * 2] * kotlin.math.cos(w)
        }
        val n = (frames - from).toDouble()
        s *= 2 / n; c *= 2 / n
        var residual = 0.0; var total = 0.0
        for (i in from until frames) {
            val w = 2 * PI * 60.0 * i / rate
            val fit = s * sin(w) + c * kotlin.math.cos(w)
            residual += (data[i * 2] - fit).let { it * it }
            total += fit * fit
        }
        val thd = kotlin.math.sqrt(residual / total)
        assertTrue(thd < 0.001, "limiter distortion ${thd * 100}%")
        assertTrue(data.all { abs(it) <= dsp.ceiling + 1e-6 })
    }

    @Test
    fun changingTheCurveWhilePlayingDoesNotClick() {
        val dsp = StillwaveDsp(rate, 2)
        dsp.update(DspSpec(limiter = false))
        val frames = 480
        var phase = 0
        var maxStep = 0.0
        var last = 0.0
        for (block in 0 until 200) {
            if (block == 100) dsp.update(DspSpec(limiter = false, filters = listOf(FilterSpec(FilterType.PEAK, 440.0, 9.0, 1.0))))
            val data = FloatArray(frames * 2)
            for (i in 0 until frames) {
                val v = (0.2 * sin(2 * PI * 440.0 * phase++ / rate)).toFloat()
                data[i * 2] = v; data[i * 2 + 1] = v
            }
            dsp.process(data, frames)
            for (i in 0 until frames) {
                val v = data[i * 2].toDouble()
                if (block > 0) maxStep = max(maxStep, abs(v - last))
                last = v
            }
        }
        // A 440 Hz sine at 0.2 * 2.8 (+9 dB) changes at most ~0.033 per sample.
        assertTrue(maxStep < 0.05, "step $maxStep")
    }

    @Test
    fun monoAndBalance() {
        val dsp = StillwaveDsp(rate, 2)
        dsp.update(DspSpec(mono = true, limiter = false))
        val data = floatArrayOf(1f, 0f)
        dsp.process(data, 1)
        assertEquals(0.5f, data[0], 1e-6f)
        assertEquals(0.5f, data[1], 1e-6f)
        val left = StillwaveDsp(rate, 2)
        left.update(DspSpec(balance = -1.0, limiter = false))
        val d2 = floatArrayOf(0.5f, 0.5f)
        left.process(d2, 1)
        assertEquals(0.5f, d2[0], 1e-6f)
        assertEquals(0f, d2[1], 1e-6f)
    }

    @Test
    fun readsTheDartMap() {
        val spec = DspSpec.fromMap(
            mapOf(
                "filters" to listOf(
                    mapOf("type" to "peak", "hz" to 1000.0, "gainDb" to 3.0, "q" to 1.0),
                    mapOf("type" to "bogus", "hz" to 1.0),
                    mapOf("type" to "lowShelf", "hz" to 105, "gainDb" to 4, "q" to 0.7, "enabled" to false),
                ),
                "stereo" to mapOf("balance" to 0.2, "width" to 1.5, "crossfeed" to 0.3, "mono" to false),
            ),
            gainDb = -3.0,
        )
        assertEquals(1, spec.filters.size)
        assertEquals(1.5, spec.width)
        assertEquals(-3.0, spec.gainDb)
    }

    @Test
    fun spectrumFindsASine() {
        val tap = SpectrumTap(2048)
        for (i in 0 until 4096) tap.write((0.5 * sin(2 * PI * 1000.0 * i / rate)).toFloat())
        val bands = tap.spectrum(rate, 64)
        val loudest = bands.indices.maxBy { bands[it] }
        val centre = 20.0 * Math.pow(1000.0, (loudest + 0.5) / 64)
        assertTrue(centre in 800.0..1250.0, "loudest band at $centre Hz")
        assertTrue(bands[loudest] > -10f, "level ${bands[loudest]}")
    }
}
