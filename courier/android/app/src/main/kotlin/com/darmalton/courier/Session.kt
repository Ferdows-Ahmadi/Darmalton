package com.darmalton.courier

import android.util.Base64
import org.json.JSONObject
import java.io.IOException
import java.net.URL
import javax.net.ssl.HttpsURLConnection

/** A single owner rotates the refresh token for foreground UI and route service.
 * Deliberately memory-only. Process death requires another courier sign-in. */
class Session(val root: String, private var access: String, private var refresh: String) {
    companion object {
        @Volatile var active: Session? = null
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
        val payload = Base64.decode(access.split(".")[1], Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
        val expiry = JSONObject(String(payload)).getLong("exp")
        // JWT claims here schedule renewal only. Django checks all permissions.
        if (expiry <= System.currentTimeMillis()/1000 + 60) {
            val reply = call("auth/refresh/", JSONObject().put("refresh", refresh),null)
            if (reply.status == 429 || reply.status >= 500) throw IOException()
            if (reply.status != 200) throw Ended()
            refresh = reply.json.getString("refresh")
            access = reply.json.getString("access")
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
