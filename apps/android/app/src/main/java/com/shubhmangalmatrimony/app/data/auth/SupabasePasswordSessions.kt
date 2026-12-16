package com.shubhmangalmatrimony.app.data.auth

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.Proxy
import java.net.URI
import java.net.URLDecoder
import java.net.URLEncoder
import java.time.LocalDate
import java.util.UUID

internal data class MemberAccount(val id: UUID, val displayName: String?)
internal data class MemberDraft(
    val id: UUID,
    val name: String,
    val birthDate: LocalDate,
    val about: String,
    val version: Int,
    val status: String,
)

internal class BackendFailure(val status: Int, val reason: String?) : IOException()
internal class MemberAccessDenied : IOException()

internal class SupabasePasswordSessions private constructor(
    private val authBase: URI,
    private val rpcBase: URI,
    private val publishableKey: String?,
    private val localCallback: URI?,
) : PasswordSessionApi {
    constructor(projectUrl: String, publishableKey: String) : this(
        project(projectUrl).resolve("/auth/v1/"),
        project(projectUrl).resolve("/rest/v1/rpc/"),
        publishableKey,
        null,
    ) {
        require(publishableKey.startsWith("sb_publishable_") && publishableKey.all { it.isLetterOrDigit() || it == '_' || it == '-' })
    }

    override fun signIn(email: String, password: String): MemberSession =
        parseSession(call(authBase.resolve("token?grant_type=password"), JSONObject().put("email", email).put("password", password)))

    override fun refresh(token: String): MemberSession = try {
        parseSession(call(authBase.resolve("token?grant_type=refresh_token"), JSONObject().put("refresh_token", token)))
    } catch (error: BackendFailure) {
        if (error.status in setOf(400, 401, 403) && error.reason in INVALID_REFRESH) throw SessionRejected()
        throw error
    }

    override fun signOut(accessToken: String) {
        call(authBase.resolve("logout?scope=local"), JSONObject(), accessToken)
    }

    fun requestEmail(email: String, password: String?, challenge: String) {
        val body = JSONObject().put("email", email)
            .put("code_challenge", challenge).put("code_challenge_method", "s256")
        if (password != null) body.put("password", password)
        val route = if (password == null) "recover" else "signup"
        val callback = encode(checkNotNull(localCallback).toString())
        call(authBase.resolve("$route?redirect_to=$callback"), body)
    }

    /**
     * The isolated review app accepts a copied Mailpit verification link. Use a verified
     * HTTPS App Link handler for hosted deployment. Never follow arbitrary redirects.
     */
    fun exchangeLocalLink(link: String, type: String, verifier: String): MemberSession {
        val uri = runCatching { URI(link.trim()) }.getOrNull() ?: throw InvalidEmailLink()
        if (link.length > 2_048 || !sameEndpoint(uri, authBase.resolve("verify")) || uri.rawFragment != null) {
            throw InvalidEmailLink()
        }
        val query = parameters(uri.rawQuery)
        if (query["type"] != type || query["token"].isNullOrBlank() ||
            query["redirect_to"] != localCallback.toString()
        ) throw InvalidEmailLink()
        val verify = connection(uri)
        val destination = try {
            if (verify.responseCode !in 300..399) throw InvalidEmailLink()
            val location = verify.getHeaderField("Location") ?: throw InvalidEmailLink()
            runCatching { URI(location) }.getOrNull() ?: throw InvalidEmailLink()
        } finally {
            verify.disconnect()
        }
        if (!sameEndpoint(destination, checkNotNull(localCallback)) || destination.rawFragment != null) {
            throw InvalidEmailLink()
        }
        val code = parameters(destination.rawQuery)["code"]?.takeIf(String::isNotBlank) ?: throw InvalidEmailLink()
        return parseSession(call(authBase.resolve("token?grant_type=pkce"),
            JSONObject().put("auth_code", code).put("code_verifier", verifier)))
    }

    fun replacePassword(password: String, recovery: MemberSession) {
        call(authBase.resolve("user"), JSONObject().put("password", password), recovery.accessToken, "PUT")
    }

    fun member(accessToken: String): MemberAccount = decode {
        val rows = JSONArray(call(rpcBase.resolve("sm_member_entry"), JSONObject(), accessToken))
        if (rows.length() == 0) throw MemberAccessDenied()
        if (rows.length() != 1) throw IOException("Invalid member response")
        val row = rows.getJSONObject(0)
        MemberAccount(UUID.fromString(row.getString("account_id")), row.nullableString("display_name"))
    }

    fun drafts(accessToken: String): List<MemberDraft> = decode {
        val rows = JSONArray(call(rpcBase.resolve("sm_member_drafts"), JSONObject(), accessToken))
        List(rows.length()) { index ->
            val row = rows.getJSONObject(index)
            MemberDraft(
                UUID.fromString(row.getString("profile_id")),
                row.getString("display_name"),
                LocalDate.parse(row.getString("birth_date")),
                row.nullableString("about_me").orEmpty(),
                row.getInt("profile_version"),
                row.getString("profile_status"),
            )
        }
    }

    fun saveDraft(accessToken: String, draft: MemberDraft?, name: String, birthDate: LocalDate, about: String) {
        val body = JSONObject()
            .put("p_profile", draft?.id?.toString() ?: JSONObject.NULL)
            .put("p_version", draft?.version ?: JSONObject.NULL)
            .put("p_display_name", name)
            .put("p_birth_date", birthDate.toString())
            .put("p_about", about)
        call(rpcBase.resolve("sm_save_member_draft"), body, accessToken)
    }

    private fun parseSession(response: String): MemberSession = decode {
        val json = JSONObject(response)
        val access = json.getString("access_token")
        val refresh = json.getString("refresh_token")
        val expiresAt = json.getLong("expires_at")
        if (access.isBlank() || refresh.isBlank() || expiresAt <= 0) throw IOException("Invalid Auth session")
        MemberSession(access, refresh, expiresAt)
    }

    private fun connection(uri: URI): HttpURLConnection {
        val url = uri.toURL()
        return ((if (localCallback == null) url.openConnection() else url.openConnection(Proxy.NO_PROXY)) as HttpURLConnection)
            .apply {
                instanceFollowRedirects = false
                useCaches = false
                connectTimeout = 8_000
                readTimeout = 12_000
            }
    }

    private fun call(uri: URI, body: JSONObject, accessToken: String? = null, method: String = "POST"): String {
        val connection = connection(uri)
        try {
            connection.requestMethod = method
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            publishableKey?.let { connection.setRequestProperty("apikey", it) }
            accessToken?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
            val payload = body.toString().encodeToByteArray()
            connection.setFixedLengthStreamingMode(payload.size)
            connection.outputStream.use { it.write(payload) }
            val status = connection.responseCode
            if (status == 204) return ""
            if (status in 200..299) return connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readLimited() }
            val reason = runCatching {
                val json = JSONObject(connection.errorStream?.bufferedReader(Charsets.UTF_8)?.use { it.readLimited() }.orEmpty())
                (json.nullableString("error_code") ?: json.nullableString("code"))
                    ?.takeIf { it.length <= 80 && it.all { char -> char.isLetterOrDigit() || char == '_' } }
            }.getOrNull()
            throw BackendFailure(status, reason)
        } finally {
            connection.disconnect()
        }
    }

    private fun java.io.Reader.readLimited(): String {
        val buffer = CharArray(32_769)
        var length = 0
        while (length < buffer.size) {
            val count = read(buffer, length, buffer.size - length)
            if (count == -1) return String(buffer, 0, length)
            length += count
        }
        throw IOException("Session or member response exceeded its limit")
    }

    private inline fun <T> decode(block: () -> T): T = try {
        block()
    } catch (_: JSONException) {
        throw IOException("Invalid server response")
    } catch (_: IllegalArgumentException) {
        throw IOException("Invalid server response")
    } catch (_: java.time.DateTimeException) {
        throw IOException("Invalid server response")
    }

    private fun JSONObject.nullableString(key: String) = if (isNull(key)) null else getString(key)

    private fun sameEndpoint(actual: URI, expected: URI) =
        actual.scheme == expected.scheme && actual.rawAuthority == expected.rawAuthority && actual.rawPath == expected.rawPath

    private fun parameters(raw: String?): Map<String, String> {
        if (raw.isNullOrEmpty()) throw InvalidEmailLink()
        val values = mutableMapOf<String, String>()
        for (parameter in raw.split('&')) {
            val pair = parameter.split('=', limit = 2)
            if (pair.size != 2) throw InvalidEmailLink()
            val key = runCatching { URLDecoder.decode(pair[0], "UTF-8") }.getOrNull() ?: throw InvalidEmailLink()
            val value = runCatching { URLDecoder.decode(pair[1], "UTF-8") }.getOrNull() ?: throw InvalidEmailLink()
            if (values.put(key, value) != null) throw InvalidEmailLink()
        }
        return values
    }

    private fun encode(value: String) = URLEncoder.encode(value, "UTF-8")

    companion object {
        private val INVALID_REFRESH = setOf(
            "refresh_token_not_found", "refresh_token_already_used", "session_not_found", "session_expired", "user_not_found",
        )

        private fun project(url: String) = URI(url).apply {
            require(scheme == "https" && host != null)
            require(rawUserInfo == null && rawQuery == null && rawFragment == null)
            require(path.isEmpty() || path == "/")
        }

        fun isolated() = SupabasePasswordSessions(
            URI("http://127.0.0.1:55431/"), URI("http://127.0.0.1:55436/rpc/"),
            null, URI("http://127.0.0.1:55435/auth/callback"),
        )
    }
}

internal class InvalidEmailLink : IOException()
