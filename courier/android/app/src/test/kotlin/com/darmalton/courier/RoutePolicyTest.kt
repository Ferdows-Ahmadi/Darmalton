package com.darmalton.courier

import org.junit.Assert.*
import org.junit.Test

class RoutePolicyTest {
    @Test fun logoutStopsAllRouteCallsIncludingLateCallbacks() {
        val path = "operations/deliveries/test/location/"
        assertTrue(RoutePolicy.authorized(path, true, "test"))
        assertFalse(RoutePolicy.authorized(path, false, "test"))
        assertFalse(RoutePolicy.authorized(path, true, null))
        assertFalse(RoutePolicy.authorized(path, true, "other"))
        assertFalse(RoutePolicy.authorized("operations/deliveries/test/event/", true, "test"))
    }
    @Test fun serverMustConfirmCorrectActiveStartedTrip() {
        assertTrue(RoutePolicy.active("1", "1", "IN_TRANSIT", true))
        assertFalse(RoutePolicy.active("1", "2", "IN_TRANSIT", true))
        assertFalse(RoutePolicy.active("1", "1", "IN_TRANSIT", false))
        for (state in listOf("CANCELLED", "DELIVERED", "REFUSED", "ASSIGNED", "FAILED")) {
            assertFalse(RoutePolicy.active("1", "1", state, true))
        }
    }
    @Test fun staleAndFutureFixesAreDroppedInsteadOfReplayed() {
        assertTrue(RoutePolicy.fresh(55_000L, 26_000_000_000L))
        assertFalse(RoutePolicy.fresh(55_000L, 24_000_000_000L))
        assertFalse(RoutePolicy.fresh(55_000L, 56_000_000_000L))
    }
    @Test fun duplicateOutOfOrderMockAndInvalidAccuracyAreDropped() {
        assertTrue(RoutePolicy.usable(false, 12.1f, 3, 1, 2))
        assertFalse(RoutePolicy.usable(false, 12.1f, 2, 1, 2))
        assertFalse(RoutePolicy.usable(false, 12.1f, 1, 2, 0))
        assertFalse(RoutePolicy.usable(true, 12.1f, 3, 1, 2))
        assertFalse(RoutePolicy.usable(false, Float.NaN, 3, 1, 2))
    }
    @Test fun offlineChecksBackOffAndEventuallyTerminate() {
        assertEquals(12_000L, RoutePolicy.retryMillis(12_000L, 1))
        assertEquals(60_000L, RoutePolicy.retryMillis(12_000L, 8))
        assertNull(RoutePolicy.retryMillis(12_000L, 12))
    }
    @Test fun djangoDecimalPrecisionIsExplicit() {
        assertEquals("34.500001", RoutePolicy.rounded(34.5000005, 6))
        assertEquals("12.0", RoutePolicy.rounded(12.01, 1))
    }
}
