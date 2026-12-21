package com.workwithafridi.stillwave.core.dsp

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Stillwave's audio processing, shared by every engine that runs Kotlin
 * (Android's Media3 sink today). Pure Kotlin: no android.* imports, so it is
 * unit-tested on the JVM. See docs/AUDIO.md.
 *
 * Chain: gain -> biquads (correction, curve, tone) -> stereo (crossfeed,
 * width, balance, mono) -> lookahead limiter. Processing is in double
 * precision on interleaved float samples.
 */
enum class FilterType { PEAK, LOW_SHELF, HIGH_SHELF, LOW_PASS, HIGH_PASS }

data class FilterSpec(val type: FilterType, val hz: Double, val gainDb: Double, val q: Double)

data class DspSpec(
    val filters: List<FilterSpec> = emptyList(),
    val gainDb: Double = 0.0,
    val balance: Double = 0.0,
    val width: Double = 1.0,
    val crossfeed: Double = 0.0,
    val mono: Boolean = false,
    /** On whenever anything can push a sample above full scale. */
    val limiter: Boolean = true,
    val ceilingDb: Double = -1.0,
) {
    companion object {
        /** Reads the map the Dart side sends (AudioEqualizerSettings.toMap). */
        fun fromMap(raw: Map<*, *>?, gainDb: Double): DspSpec {
            val filters = (raw?.get("filters") as? List<*>).orEmpty().mapNotNull { item ->
                val map = item as? Map<*, *> ?: return@mapNotNull null
                val type = when (map["type"]) {
                    "peak" -> FilterType.PEAK
                    "lowShelf" -> FilterType.LOW_SHELF
                    "highShelf" -> FilterType.HIGH_SHELF
                    "lowPass" -> FilterType.LOW_PASS
                    "highPass" -> FilterType.HIGH_PASS
                    else -> return@mapNotNull null
                }
                if (map["enabled"] == false) return@mapNotNull null
                val hz = (map["hz"] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: return@mapNotNull null
                FilterSpec(
                    type,
                    hz.coerceIn(10.0, 22000.0),
                    ((map["gainDb"] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: 0.0).coerceIn(-24.0, 24.0),
                    ((map["q"] as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: 0.7071).coerceIn(0.05, 20.0),
                )
            }.take(MAX_FILTERS)
            val stereo = raw?.get("stereo") as? Map<*, *>
            fun num(key: String, fallback: Double) =
                (stereo?.get(key) as? Number)?.toDouble()?.takeIf { it.isFinite() } ?: fallback
            return DspSpec(
                filters = filters,
                gainDb = gainDb.coerceIn(-30.0, 12.0),
                balance = num("balance", 0.0).coerceIn(-1.0, 1.0),
                width = num("width", 1.0).coerceIn(0.0, 2.0),
                crossfeed = num("crossfeed", 0.0).coerceIn(0.0, 1.0),
                mono = stereo?.get("mono") as? Boolean ?: (raw?.get("mono") as? Boolean ?: false),
            )
        }

        const val MAX_FILTERS = 48
    }
}

/** RBJ cookbook coefficients, normalised: b0, b1, b2, a1, a2. Matches EqResponse in Dart. */
fun biquadCoefficients(f: FilterSpec, sampleRate: Double): DoubleArray {
    val w0 = 2 * PI * min(f.hz, sampleRate * 0.49) / sampleRate
    val cosW = cos(w0)
    val alpha = sin(w0) / (2 * f.q)
    val a = 10.0.pow(f.gainDb / 40)
    val b0: Double; val b1: Double; val b2: Double; val a0: Double; val a1: Double; val a2: Double
    when (f.type) {
        FilterType.PEAK -> {
            b0 = 1 + alpha * a; b1 = -2 * cosW; b2 = 1 - alpha * a
            a0 = 1 + alpha / a; a1 = -2 * cosW; a2 = 1 - alpha / a
        }
        FilterType.LOW_SHELF -> {
            val s = 2 * sqrt(a) * alpha
            b0 = a * ((a + 1) - (a - 1) * cosW + s); b1 = 2 * a * ((a - 1) - (a + 1) * cosW)
            b2 = a * ((a + 1) - (a - 1) * cosW - s); a0 = (a + 1) + (a - 1) * cosW + s
            a1 = -2 * ((a - 1) + (a + 1) * cosW); a2 = (a + 1) + (a - 1) * cosW - s
        }
        FilterType.HIGH_SHELF -> {
            val s = 2 * sqrt(a) * alpha
            b0 = a * ((a + 1) + (a - 1) * cosW + s); b1 = -2 * a * ((a - 1) + (a + 1) * cosW)
            b2 = a * ((a + 1) + (a - 1) * cosW - s); a0 = (a + 1) - (a - 1) * cosW + s
            a1 = 2 * ((a - 1) - (a + 1) * cosW); a2 = (a + 1) - (a - 1) * cosW - s
        }
        FilterType.LOW_PASS -> {
            b0 = (1 - cosW) / 2; b1 = 1 - cosW; b2 = (1 - cosW) / 2
            a0 = 1 + alpha; a1 = -2 * cosW; a2 = 1 - alpha
        }
        FilterType.HIGH_PASS -> {
            b0 = (1 + cosW) / 2; b1 = -(1 + cosW); b2 = (1 + cosW) / 2
            a0 = 1 + alpha; a1 = -2 * cosW; a2 = 1 - alpha
        }
    }
    return doubleArrayOf(b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)
}

/** A chain of biquads for one layout, with per-channel state (transposed direct form II). */
private class FilterChain(spec: DspSpec, sampleRate: Double, private val channels: Int) {
    val coefficients: Array<DoubleArray> = spec.filters.map { biquadCoefficients(it, sampleRate) }.toTypedArray()
    val state = Array(channels) { DoubleArray(coefficients.size * 2) }

    fun copyStateFrom(other: FilterChain) {
        // Filters at the same index usually describe the same band, so their
        // memories carry over and the crossfade starts from a settled signal.
        for (ch in 0 until min(channels, other.channels)) {
            val n = min(state[ch].size, other.state[ch].size)
            System.arraycopy(other.state[ch], 0, state[ch], 0, n)
        }
    }

    fun process(x: Double, ch: Int): Double {
        var v = x
        val s = state[ch]
        for (i in coefficients.indices) {
            val c = coefficients[i]
            val j = i * 2
            val y = c[0] * v + s[j]
            s[j] = c[1] * v - c[3] * y + s[j + 1]
            s[j + 1] = c[2] * v - c[4] * y
            v = y
        }
        return v
    }

    fun reset() = state.forEach { it.fill(0.0) }
}

/**
 * Processes interleaved float frames in place. Not thread safe: [update] may be
 * called from any thread, it only publishes a spec; the audio thread picks it
 * up at the start of the next [process] call.
 */
class StillwaveDsp(private val sampleRate: Double, private val channels: Int) {
    @Volatile private var pending: DspSpec? = null
    private var spec = DspSpec(limiter = false)
    private var chain = FilterChain(spec, sampleRate, channels)
    private var fading: FilterChain? = null
    private var fadePos = 0
    private val fadeLength = (sampleRate * 0.02).toInt().coerceAtLeast(1)
    private var gain = 1.0
    private var targetGain = 1.0
    private val gainStep = 1.0 / (sampleRate * 0.02)

    // Crossfeed: one-pole low-pass of each channel at about 700 Hz.
    private val cfCoef = exp(-2 * PI * 700.0 / sampleRate)
    private val cfState = DoubleArray(2)

    // Limiter: 5 ms lookahead with a smooth attack across it, 250 ms release.
    // A gain that jumps, or recovers within a bass cycle, is audible distortion.
    private val look = (sampleRate * 0.005).toInt().coerceAtLeast(1)
    private val attack = 1 - exp(-5.0 / look)
    private val delay = Array(channels) { DoubleArray(look + 1) }
    private val need = DoubleArray(look + 1) { 1.0 }
    private var delayPos = 0
    private var limGain = 1.0
    private val release = 1 - exp(-1.0 / (sampleRate * 0.25))
    private var rng = 0x2545F491

    /** Highest level after the limiter, as linear amplitude. */
    var ceiling = 10.0.pow(-1.0 / 20)
        private set

    fun update(next: DspSpec) { pending = next }

    /** Latency the limiter adds, in frames. */
    val latencyFrames get() = if (spec.limiter) look else 0

    private fun adopt(next: DspSpec) {
        val old = chain
        val nextChain = FilterChain(next, sampleRate, channels).also { it.copyStateFrom(old) }
        if (spec.filters != next.filters) {
            fading = old
            fadePos = 0
        }
        chain = nextChain
        spec = next
        targetGain = 10.0.pow(next.gainDb / 20)
        ceiling = 10.0.pow(next.ceilingDb / 20)
    }

    fun reset() {
        chain.reset(); fading = null; cfState.fill(0.0)
        delay.forEach { it.fill(0.0) }; need.fill(1.0); limGain = 1.0; gain = targetGain
    }

    /** [data] holds `frames * channels` interleaved samples, full scale at 1.0. */
    fun process(data: FloatArray, frames: Int) {
        pending?.let { pending = null; adopt(it) }
        val s = spec
        val stereo = channels == 2
        val cf = if (stereo) s.crossfeed * 0.5 else 0.0
        val cfNorm = 1 / (1 + cf)
        val lGain = if (s.balance > 0) 1 - s.balance else 1.0
        val rGain = if (s.balance < 0) 1 + s.balance else 1.0
        for (frame in 0 until frames) {
            val base = frame * channels
            if (gain != targetGain) {
                gain = if (gain < targetGain) min(targetGain, gain + gainStep) else max(targetGain, gain - gainStep)
            }
            val old = fading
            val mix = if (old == null) 1.0 else (fadePos.toDouble() / fadeLength)
            var l = 0.0
            var r = 0.0
            for (ch in 0 until channels) {
                val x = data[base + ch] * gain
                var y = chain.process(x, ch)
                if (old != null) y = old.process(x, ch) * (1 - mix) + y * mix
                if (ch == 0) l = y else if (ch == 1) r = y else data[base + ch] = y.toFloat()
            }
            if (old != null && ++fadePos >= fadeLength) fading = null
            if (stereo) {
                if (cf > 0) {
                    cfState[0] = (1 - cfCoef) * l + cfCoef * cfState[0]
                    cfState[1] = (1 - cfCoef) * r + cfCoef * cfState[1]
                    val nl = (l + cf * cfState[1]) * cfNorm
                    val nr = (r + cf * cfState[0]) * cfNorm
                    l = nl; r = nr
                }
                if (s.mono) {
                    val m = (l + r) / 2; l = m; r = m
                } else if (s.width != 1.0) {
                    val m = (l + r) / 2
                    val side = (l - r) / 2 * s.width
                    l = m + side; r = m - side
                }
                l *= lGain; r *= rGain
            }
            if (s.limiter) {
                limit(data, base, l, r)
            } else {
                data[base] = l.toFloat()
                if (channels > 1) data[base + 1] = r.toFloat()
            }
        }
    }

    private fun limit(data: FloatArray, base: Int, l: Double, r: Double) {
        val peak = if (channels > 1) max(abs(l), abs(r)) else abs(l)
        val required = if (peak > ceiling) ceiling / peak else 1.0
        val write = delayPos
        delay[0][write] = l
        if (channels > 1) delay[1][write] = r
        need[write] = required
        delayPos = (delayPos + 1) % need.size
        val read = delayPos // oldest sample: `look` frames ago
        // Attack: the lowest gain any sample in the lookahead window needs.
        var lowest = 1.0
        for (v in need) if (v < lowest) lowest = v
        // Glide down over the lookahead (about 99% there when the peak plays),
        // glide back up slowly.
        limGain += (lowest - limGain) * (if (lowest < limGain) attack else release)
        // The glide can leave a sliver over the ceiling; clamp that sample only.
        val c = ceiling
        data[base] = (delay[0][read] * limGain).coerceIn(-c, c).toFloat()
        if (channels > 1) data[base + 1] = (delay[1][read] * limGain).coerceIn(-c, c).toFloat()
    }

    /** TPDF dither to 16-bit: two uniform randoms, one LSB peak. */
    fun ditherToShort(value: Float): Short {
        val d = (nextRandom() - nextRandom()) / 32768.0
        val scaled = (value + d) * 32767.0
        return scaled.coerceIn(-32768.0, 32767.0).toInt().toShort()
    }

    private fun nextRandom(): Double {
        var x = rng
        x = x xor (x shl 13); x = x xor (x ushr 17); x = x xor (x shl 5)
        rng = x
        return (x.toLong() and 0xFFFFFFFFL).toDouble() / 4294967296.0
    }
}
