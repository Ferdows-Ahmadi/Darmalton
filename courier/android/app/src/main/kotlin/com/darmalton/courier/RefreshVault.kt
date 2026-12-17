package com.darmalton.courier

import android.content.Context
import java.security.GeneralSecurityException

/** One encrypted refresh token for this app and HTTPS service. No access token or password. */
internal class RefreshVault(context: Context) {
    private val sealed = RecoveryStore(context.applicationContext, "courier_refresh_v1")
    private val prefix = context.packageName + "|courier-android-refresh-v1|"

    fun read(root: String): String? {
        val value = try {
            sealed.update(prefix + root, null, true)
        } catch (_: GeneralSecurityException) {
            clear()
            return null
        } catch (_: IllegalArgumentException) {
            clear()
            return null
        } ?: return null
        if (!valid(value)) {
            clear()
            return null
        }
        return value
    }

    fun write(root: String, token: String) {
        require(valid(token))
        sealed.update(prefix + root, token, false)
    }

    fun clear() = sealed.erase()

    private fun valid(token: String) =
        token.length in 30..8192 && token.matches(Regex("[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+"))
}
