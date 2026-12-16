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
    private val storageBase: URI?,
    private val publishableKey: String?,
    private val localCallback: URI?,
) : PasswordSessionApi {
    constructor(projectUrl: String, publishableKey: String) : this(
        project(projectUrl).resolve("/auth/v1/"),
        project(projectUrl).resolve("/rest/v1/rpc/"),
        project(projectUrl).resolve("/storage/v1/"),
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

    fun submission(token: String, profile: UUID): MemberSubmission = decode {
        MemberSubmission(JSONObject(rpc("sm_member_submission", token, JSONObject().put("p_profile", profile.toString()))))
    }

    fun communityDeclaration(token: String, profile: UUID): MemberCommunityDeclaration = decode {
        val body = JSONObject().put("p_profile", profile.toString())
        MemberCommunityDeclaration(JSONObject(rpc("sm_member_community_declaration", token, body)))
    }

    fun recordCommunityDeclaration(token: String, profile: UUID, version: Int): MemberCommunityDeclaration = decode {
        val body = JSONObject().put("p_profile", profile.toString()).put("p_declaration_version", version).put("p_declared", true)
        MemberCommunityDeclaration(JSONObject(rpc("sm_record_member_community_declaration", token, body)))
    }

    fun onboardingCatalog(token: String, query: String): OnboardingCatalog = decode {
        OnboardingCatalog(JSONObject(rpc("sm_member_onboarding_catalog", token, JSONObject().put("p_city_query", query))))
    }

    fun saveBasics(token: String, profile: UUID, version: Int, basics: OnboardingBasics) {
        rpc("sm_save_member_onboarding_basics", token, basics.request().putProfile(profile, version))
    }

    fun savePrivacy(token: String, profile: UUID, version: Int, privacy: MemberPrivacy) {
        rpc("sm_set_member_draft_privacy", token, privacy.request().putProfile(profile, version))
    }

    fun acceptPolicy(token: String, profile: UUID, policy: UUID) {
        rpc("sm_accept_member_policy", token, JSONObject().put("p_profile", profile.toString()).put("p_policy", policy.toString()))
    }

    fun submitProfile(token: String, profile: UUID, version: Int) {
        rpc("sm_submit_member_profile", token, JSONObject().putProfile(profile, version))
    }

    fun reviewOutcome(token: String): MemberReviewOutcome? = decode {
        val response = rpc("sm_member_review_outcome", token, JSONObject())
        if (response == "null") null else MemberReviewOutcome(JSONObject(response))
    }

    val photosAvailable: Boolean get() = storageBase != null

    fun discover(token: String, profile: UUID, cursor: UUID?): DiscoveryPage = decode {
        val body = JSONObject().put("p_profile", profile.toString()).put("p_after", cursor?.toString() ?: JSONObject.NULL)
        DiscoveryPage(JSONObject(rpc("sm_member_discover", token, body)))
    }

    fun interests(token: String, profile: UUID): List<MemberInterest> = decode {
        val rows = JSONArray(rpc("sm_member_interests", token, JSONObject().put("p_profile", profile.toString())))
        List(rows.length()) { MemberInterest(rows.getJSONObject(it)) }
    }

    fun sendInterest(token: String, profile: UUID, target: UUID, request: UUID) {
        val body = JSONObject().put("p_profile", profile.toString()).put("p_target", target.toString())
            .put("p_request", request.toString())
        rpc("sm_send_member_interest", token, body)
    }

    fun respondInterest(token: String, profile: UUID, interest: UUID, accept: Boolean) {
        val body = JSONObject().put("p_profile", profile.toString()).put("p_interest", interest.toString()).put("p_accept", accept)
        rpc("sm_respond_member_interest", token, body)
    }

    fun connections(token: String, profile: UUID): List<MemberConnection> = decode {
        val rows = JSONArray(rpc("sm_member_connections", token, JSONObject().put("p_profile", profile.toString())))
        List(rows.length()) { MemberConnection(rows.getJSONObject(it)) }
    }

    fun openConversation(token: String, profile: UUID, connection: UUID): UUID = decode {
        val data = JSONObject().put("p_profile", profile.toString()).put("p_connection", connection.toString())
        UUID.fromString(JSONObject(rpc("sm_open_member_conversation", token, data)).getString("conversation_id"))
    }

    fun messages(token: String, profile: UUID, conversation: UUID, cursor: MessageCursor?): MessagePage = decode {
        val data = JSONObject().put("p_profile", profile.toString()).put("p_conversation", conversation.toString())
            .put("p_before_at", cursor?.createdAt?.toString() ?: JSONObject.NULL)
            .put("p_before_id", cursor?.messageId?.toString() ?: JSONObject.NULL)
        MessagePage(JSONObject(rpc("sm_member_messages", token, data)))
    }

    fun sendMessage(token: String, profile: UUID, conversation: UUID, request: UUID, body: String): MemberMessage = decode {
        val data = JSONObject().put("p_profile", profile.toString()).put("p_conversation", conversation.toString())
            .put("p_request", request.toString()).put("p_body", body)
        MemberMessage(JSONObject(rpc("sm_send_member_message", token, data)))
    }

    fun photos(token: String, profile: UUID): List<MemberPhoto> = decode {
        val rows = JSONArray(rpc("sm_member_photos", token, JSONObject().put("p_profile", profile.toString())))
        List(rows.length()) { MemberPhoto(rows.getJSONObject(it)) }
    }

    fun uploadPhoto(token: String, profile: UUID, slot: Int, requestId: UUID, jpeg: ByteArray) {
        val body = JSONObject().put("p_profile", profile.toString()).put("p_slot", slot).put("p_request", requestId.toString())
        val reservation = decode { MemberPhotoReservation(JSONObject(rpc("sm_reserve_member_photo", token, body))) }
        val uri = checkNotNull(storageBase).resolve("object/$PROFILE_MEDIA_BUCKET/${reservation.uploadPath}")
        val upload = connection(uri)
        try {
            upload.requestMethod = "POST"
            upload.doOutput = true
            authorize(upload, token)
            upload.setRequestProperty("Content-Type", "image/jpeg")
            upload.setRequestProperty("x-upsert", "false")
            upload.setRequestProperty("Cache-Control", "no-store")
            upload.setFixedLengthStreamingMode(jpeg.size)
            upload.outputStream.use { it.write(jpeg) }
            if (upload.responseCode !in 200..299 && upload.responseCode != 409) throw BackendFailure(upload.responseCode, null)
        } finally {
            upload.disconnect()
        }
        rpc("sm_finalize_member_photo", token, JSONObject().put("p_photo", reservation.id.toString()))
    }

    fun removePhoto(token: String, photo: UUID) {
        rpc("sm_remove_member_photo", token, JSONObject().put("p_photo", photo.toString()))
    }

    fun downloadPhoto(token: String, photo: MemberPhoto): ByteArray {
        val path = photo.downloadPath ?: throw InvalidPhoto()
        val download = connection(checkNotNull(storageBase).resolve("object/authenticated/$PROFILE_MEDIA_BUCKET/$path"))
        try {
            authorize(download, token)
            if (download.responseCode != 200) throw BackendFailure(download.responseCode, null)
            if (download.contentType?.substringBefore(';') != "image/jpeg") throw InvalidPhoto()
            return download.inputStream.use { input ->
                val limit = MemberPhotoEncoding.maximumUploadBytes
                val output = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(16_384)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    if (output.size() + count > limit) throw InvalidPhoto()
                    output.write(buffer, 0, count)
                }
                output.toByteArray()
            }
        } finally {
            download.disconnect()
        }
    }

    private fun rpc(name: String, token: String, body: JSONObject): String = call(rpcBase.resolve(name), body, token)

    private fun JSONObject.putProfile(profile: UUID, version: Int) =
        put("p_profile", profile.toString()).put("p_version", version)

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
            authorize(connection, accessToken)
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

    private fun authorize(connection: HttpURLConnection, accessToken: String?) {
        publishableKey?.let { connection.setRequestProperty("apikey", it) }
        accessToken?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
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

        fun isolated(photos: Boolean = false) = SupabasePasswordSessions(
            URI("http://127.0.0.1:${if (photos) 55441 else 55431}/"),
            URI("http://127.0.0.1:${if (photos) 55446 else 55436}/rpc/"),
            if (photos) URI("http://127.0.0.1:55437/") else null,
            null, URI("http://127.0.0.1:${if (photos) 55445 else 55435}/auth/callback"),
        )
    }
}

internal class InvalidEmailLink : IOException()
