package com.darmalton.courier

import android.util.Base64
import org.json.JSONObject
import java.io.IOException
import java.net.URL
import javax.net.ssl.HttpsURLConnection

/** One owner rotates credentials for the UI and foreground service. Only the
 * refresh credential can cross a process boundary. No board or GPS state does. */
class Session private constructor(
    val root: String,
    private var access: String,
    private var refresh: String,
    private val vault: RefreshVault
) {
    companion object {
        @Volatile var active: Session? = null
            private set

        // Keep activity re-creation ordered, without waiting for network requests.
        internal val changes = java.util.concurrent.Executors.newSingleThreadExecutor()

        @Synchronized internal fun begin(
            root: String, access: String, refresh: String, vault: RefreshVault
        ): Session? {
            val previous = active
            vault.write(root, refresh)
            active = Session(root, access, refresh, vault)
            return previous
        }

        @Synchronized internal fun resume(root: String, vault: RefreshVault): Boolean {
            active?.let { return it.root == root }
            val saved = vault.read(root) ?: return false
            // An empty access token forces server-side rotation before any private GET.
            active = Session(root, "", saved, vault)
            return true
        }

        @Synchronized internal fun forget(vault: RefreshVault): Session? {
            val previous = active
            active = null
            vault.clear()
            return previous
        }
    }

    class Ended : Exception()
    data class Reply(val status: Int, val json: JSONObject)

    private fun call(path: String, body: JSONObject?, token: String?): Reply {
        fun checkActive() {
            if (path == "auth/logout/") return
            if (active !== this) throw Ended()
            if (path.startsWith("operations/") &&
                !RoutePolicy.authorized(path, active === this, RouteService.requested)) throw Ended()
        }
        checkActive()
        val connection = URL(root + path).openConnection() as HttpsURLConnection
        try {
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = 7000
            connection.readTimeout = 7000
            connection.setRequestProperty("Accept", "application/json")
            connection.setRequestProperty("X-Darmalton-Channel", "mobile")
            connection.setRequestProperty("Cache-Control", "no-store")
            if (token != null) connection.setRequestProperty("Authorization", "Bearer $token")
            if (body != null) {
                connection.requestMethod = "POST"
                connection.doOutput = true
                connection.setRequestProperty("Content-Type","application/json")
                checkActive()
                connection.outputStream.use { checkActive(); it.write(body.toString().toByteArray()) }
            }
            val code = connection.responseCode
            if (code == 204 || code !in 200..299) return Reply(code, JSONObject())
            return Reply(code, JSONObject(connection.inputStream.bufferedReader().use { it.readText() }))
        } finally { connection.disconnect() }
    }

    @Synchronized fun token(): String {
        if (active !== this) throw Ended()
        val expiry = if (access.isEmpty()) 0L else {
            val payload = Base64.decode(access.split(".")[1], Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
            JSONObject(String(payload)).getLong("exp")
        }
        // JWT claims here schedule renewal only. Django checks all permissions.
        if (expiry <= System.currentTimeMillis()/1000 + 60) {
            val reply = call("auth/refresh/", JSONObject().put("refresh", refresh),null)
            if (reply.status in listOf(400, 401, 403)) {
                synchronized(Companion) {
                    if (active === this) forget(vault)
                }
                throw Ended()
            }
            if (reply.status != 200) throw IOException()
            val rotated = reply.json.getString("refresh")
            val nextAccess = reply.json.getString("access")
            synchronized(Companion) {
                // A late refresh may never reinstate a signed-out or replaced identity.
                if (active !== this) throw Ended()
                refresh = rotated
                vault.write(root, rotated)
                access = nextAccess
            }
        }
        if (active !== this) throw Ended()
        return access
    }

    fun request(path: String, body: JSONObject? = null): Reply {
        val reply = call("operations/deliveries/$path", body, token())
        if (reply.status in listOf(401,403,404,409) || active !== this) throw Ended()
        return reply
    }

    @Synchronized fun revoke() {
        try { call("auth/logout/",JSONObject().put("refresh",refresh),access) }
        catch (_: Exception) { /* Local session already destroyed. */ }
        finally { access = ""; refresh = "" }
    }
}
