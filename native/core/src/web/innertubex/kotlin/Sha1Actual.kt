package com.metrolist.innertubex.utils

// SubtleCrypto is asynchronous and this is not, so SHA-1 (FIPS 180-4) is
// written out. InnerTube uses it only for its signed-in header.
public actual fun sha1(input: String): String {
    val bytes = input.encodeToByteArray()
    val padded = ByteArray((bytes.size + 8) / 64 * 64 + 64)
    bytes.copyInto(padded)
    padded[bytes.size] = 0x80.toByte()
    val bits = bytes.size.toLong() * 8
    for (i in 0 until 8) padded[padded.size - 1 - i] = (bits ushr (8 * i)).toByte()

    val h = intArrayOf(0x67452301, 0xEFCDAB89.toInt(), 0x98BADCFE.toInt(), 0x10325476, 0xC3D2E1F0.toInt())
    val w = IntArray(80)
    for (block in padded.indices step 64) {
        for (i in 0 until 16) {
            val at = block + i * 4
            w[i] = (padded[at].toInt() and 0xFF shl 24) or (padded[at + 1].toInt() and 0xFF shl 16) or
                (padded[at + 2].toInt() and 0xFF shl 8) or (padded[at + 3].toInt() and 0xFF)
        }
        for (i in 16 until 80) w[i] = (w[i - 3] xor w[i - 8] xor w[i - 14] xor w[i - 16]).rotateLeft(1)
        var (a, b, c, d, e) = h
        for (i in 0 until 80) {
            val (f, k) = when {
                i < 20 -> (b and c or (b.inv() and d)) to 0x5A827999
                i < 40 -> (b xor c xor d) to 0x6ED9EBA1
                i < 60 -> (b and c or (b and d) or (c and d)) to 0x8F1BBCDC.toInt()
                else -> (b xor c xor d) to 0xCA62C1D6.toInt()
            }
            val next = a.rotateLeft(5) + f + e + k + w[i]
            e = d; d = c; c = b.rotateLeft(30); b = a; a = next
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e
    }
    return h.joinToString("") { it.toUInt().toString(16).padStart(8, '0') }
}
