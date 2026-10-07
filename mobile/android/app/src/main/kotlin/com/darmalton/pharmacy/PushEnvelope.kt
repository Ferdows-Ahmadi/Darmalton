package com.darmalton.pharmacy

import java.util.UUID

object PushEnvelope {
    fun accepts(data: Map<String, String>, binding: String?, seen: List<String>): Boolean {
        if (binding == null || data["binding"] != binding) return false
        val id = data["notification_id"] ?: return false
        if (!id.matches(Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"))) return false
        try { UUID.fromString(id) } catch (_: Exception) { return false }
        return !seen.contains(id)
    }
    fun channel(data: Map<String, String>): String =
        if (data["channel"] == "darmalton_attention") "darmalton_attention" else "darmalton_updates"
    fun privacyCopy(language: String?): Pair<String, String> = if (language == "en")
        Pair("Darmalton update", "Open Darmalton to view the update.")
    else Pair("به‌روزرسانی درملتون", "برای مشاهده جزئیات، درملتون را باز کنید.")
}
