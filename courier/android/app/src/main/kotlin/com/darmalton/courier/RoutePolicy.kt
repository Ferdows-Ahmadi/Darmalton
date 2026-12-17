package com.darmalton.courier

import java.math.BigDecimal
import java.math.RoundingMode

/** Pure parts of the foreground service, also executable on the host JVM. */
internal object RoutePolicy {
    const val leaseMillis = 45_000L

    fun active(id: String, responseId: String, state: String, started: Boolean): Boolean =
        id == responseId && state == "IN_TRANSIT" && started

    fun authorized(path: String, ownsSession: Boolean, requested: String?): Boolean {
        if (!ownsSession || requested == null) return false
        val root = "operations/deliveries/$requested/"
        return path == root || path == root + "location/"
    }

    fun fresh(nowMillis: Long, timestampNanos: Long): Boolean =
        nowMillis - timestampNanos / 1_000_000L in 0..30_000

    fun usable(mock: Boolean, accuracy: Float, nanos: Long, sent: Long, pending: Long): Boolean =
        !mock && accuracy.isFinite() && accuracy in 0f..100_000f && nanos > sent && nanos > pending

    fun retryMillis(interval: Long, attempts: Int): Long? =
        if (attempts >= 12) null else (interval * attempts).coerceAtMost(60_000L)

    fun rounded(value: Double, scale: Int): String =
        BigDecimal.valueOf(value).setScale(scale, RoundingMode.HALF_UP).toPlainString()
}
