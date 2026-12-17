package com.darmalton.pharmacy

import org.junit.Assert.*
import org.junit.Test

class PushEnvelopeTest {
    private val id = "10000000-0000-4000-8000-000000000001"
    private val data = mapOf("notification_id" to id, "binding" to "session-current")
    @Test fun signedOutAndPreviousAccountAreRejectedBeforeDisplay() {
        assertFalse(PushEnvelope.accepts(data, null, emptyList()))
        assertFalse(PushEnvelope.accepts(data, "session-new-account", emptyList()))
        assertTrue(PushEnvelope.accepts(data, "session-current", emptyList()))
    }
    @Test fun retriesDoNotProduceRepeatedVisibleAlerts() {
        assertFalse(PushEnvelope.accepts(data, "session-current", listOf(id)))
    }
    @Test fun arbitraryRoutesAndMalformedIdsAreRejected() {
        assertFalse(PushEnvelope.accepts(data + ("notification_id" to "https://evil.test"), "session-current", emptyList()))
        assertFalse(PushEnvelope.accepts(data + ("notification_id" to "1-1-1-1-1"), "session-current", emptyList()))
    }
    @Test fun channelIsAllowlistedAndCannotBecomeAnAlarmOrMarketingChannel() {
        assertEquals("darmalton_updates", PushEnvelope.channel(data + ("channel" to "promotions")))
        assertEquals("darmalton_attention", PushEnvelope.channel(data + ("channel" to "darmalton_attention")))
    }
    @Test fun notificationCopyIsGenericAndLocalizedWithoutServerPrivateText() {
        assertEquals("Darmalton update", PushEnvelope.privacyCopy("en").first)
        assertEquals("به‌روزرسانی درملتون", PushEnvelope.privacyCopy("fa").first)
        assertFalse(PushEnvelope.privacyCopy("en").second.contains("medicine"))
    }
}
