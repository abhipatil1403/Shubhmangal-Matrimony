package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.URI
import javax.net.ssl.HttpsURLConnection

/** Password and refresh grants only. Email link handling is a separate boundary. */
internal class SupabasePasswordSessions(projectUrl: String, private val publishableKey: String) : PasswordSessionApi {
    private val project = URI(projectUrl)

    init {
        require(project.scheme == "https" && project.host != null)
        require(project.rawUserInfo == null && project.rawQuery == null && project.rawFragment == null)
        require(project.path.isEmpty() || project.path == "/")
        require(publishableKey.startsWith("sb_publishable_") && publishableKey.all { it.isLetterOrDigit() || it == '_' || it == '-' })
    }

    override fun signIn(email: String, password: String): MemberSession =
        session("token?grant_type=password", JSONObject().put("email", email).put("password", password))

    override fun refresh(token: String): MemberSession =
        session("token?grant_type=refresh_token", JSONObject().put("refresh_token", token))

    override fun signOut(accessToken: String) {
        request("logout?scope=local", JSONObject(), accessToken)
    }

    private fun session(path: String, body: JSONObject): MemberSession {
        val response = request(path, body) ?: throw IOException("Auth returned an empty session")
        return try {
            val json = JSONObject(response)
            val access = json.getString("access_token")
            val refresh = json.getString("refresh_token")
            val expiresAt = json.getLong("expires_at")
            if (access.isBlank() || refresh.isBlank() || expiresAt <= 0) throw IOException("Auth returned an invalid session")
            MemberSession(access, refresh, expiresAt)
        } catch (_: JSONException) {
            throw IOException("Auth returned an invalid session")
        }
    }

    private fun request(path: String, body: JSONObject, accessToken: String? = null): String? {
        val connection = project.resolve("/auth/v1/$path").toURL().openConnection() as HttpsURLConnection
        try {
            connection.requestMethod = "POST"
            connection.instanceFollowRedirects = false
            connection.useCaches = false
            connection.connectTimeout = 10_000
            connection.readTimeout = 15_000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("apikey", publishableKey)
            if (accessToken != null) connection.setRequestProperty("Authorization", "Bearer $accessToken")
            val payload = body.toString().encodeToByteArray()
            connection.setFixedLengthStreamingMode(payload.size)
            connection.outputStream.use { it.write(payload) }
            val status = connection.responseCode
            if (status == 204) return null
            if (status in 200..299) {
                return connection.inputStream.bufferedReader(Charsets.UTF_8).use { reader ->
                    val buffer = CharArray(16_385)
                    var length = 0
                    while (length < buffer.size) {
                        val count = reader.read(buffer, length, buffer.size - length)
                        if (count == -1) break
                        length += count
                    }
                    if (length == buffer.size) throw IOException("Auth response exceeded the session limit")
                    String(buffer, 0, length)
                }
            }
            if (status == 400 || status == 401 || status == 403) throw SessionRejected()
            throw IOException("Auth request failed with HTTP $status")
        } finally {
            connection.disconnect()
        }
    }
}
