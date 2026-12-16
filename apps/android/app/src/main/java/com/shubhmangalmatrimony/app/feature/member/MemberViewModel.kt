package com.shubhmangalmatrimony.app.feature.member

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.data.auth.BackendFailure
import com.shubhmangalmatrimony.app.data.auth.DiscoveryProfile
import com.shubhmangalmatrimony.app.data.auth.InvalidEmailLink
import com.shubhmangalmatrimony.app.data.auth.InvalidPhoto
import com.shubhmangalmatrimony.app.data.auth.MemberAccessDenied
import com.shubhmangalmatrimony.app.data.auth.MemberAccount
import com.shubhmangalmatrimony.app.data.auth.MemberCommunityDeclaration
import com.shubhmangalmatrimony.app.data.auth.MemberConnection
import com.shubhmangalmatrimony.app.data.auth.MemberDraft
import com.shubhmangalmatrimony.app.data.auth.MemberInterest
import com.shubhmangalmatrimony.app.data.auth.MemberMessage
import com.shubhmangalmatrimony.app.data.auth.MemberPolicy
import com.shubhmangalmatrimony.app.data.auth.MemberPhoto
import com.shubhmangalmatrimony.app.data.auth.MemberPhotoEncoding
import com.shubhmangalmatrimony.app.data.auth.MemberPrivacy
import com.shubhmangalmatrimony.app.data.auth.MemberReviewOutcome
import com.shubhmangalmatrimony.app.data.auth.MemberSession
import com.shubhmangalmatrimony.app.data.auth.MemberSessions
import com.shubhmangalmatrimony.app.data.auth.MemberSubmission
import com.shubhmangalmatrimony.app.data.auth.MessageCursor
import com.shubhmangalmatrimony.app.data.auth.OnboardingBasics
import com.shubhmangalmatrimony.app.data.auth.OnboardingCatalog
import com.shubhmangalmatrimony.app.data.auth.SupabasePasswordSessions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.retryWhen
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.LocalDate
import java.util.UUID

internal enum class MemberPage {
    Restore, Welcome, SignIn, SignUp, Recover, ConfirmLink, RecoveryLink, NewPassword, Restricted, Drafts, EditDraft,
    Setup, SetupBasics, SetupDeclaration, SetupPrivacy, SetupPolicy, SetupPhotos, Discover, Interests, Connections, Conversation,
}

internal data class MemberUiState(
    val page: MemberPage = MemberPage.Restore,
    val busy: Boolean = false,
    val message: Int? = null,
    val account: MemberAccount? = null,
    val drafts: List<MemberDraft> = emptyList(),
    val editing: MemberDraft? = null,
    val submission: MemberSubmission? = null,
    val declaration: MemberCommunityDeclaration? = null,
    val outcome: MemberReviewOutcome? = null,
    val catalog: OnboardingCatalog? = null,
    val searched: Boolean = false,
    val policy: MemberPolicy? = null,
    val photos: List<MemberPhoto> = emptyList(),
    val photoPreview: Bitmap? = null,
    val canRetryUpload: Boolean = false,
    val discoverProfiles: List<DiscoveryProfile> = emptyList(),
    val discoverCursor: UUID? = null,
    val interests: List<MemberInterest> = emptyList(),
    val connections: List<MemberConnection> = emptyList(),
    val contact: MemberConnection? = null,
    val conversationId: UUID? = null,
    val messages: List<MemberMessage> = emptyList(),
    val messageCursor: MessageCursor? = null,
    val lastSentMessage: UUID? = null,
)

internal class MemberViewModel(
    private val api: SupabasePasswordSessions,
    private val sessions: MemberSessions,
    private val messageSignals: MemberChatSignals? = null,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MemberUiState())
    val state = mutableState.asStateFlow()
    private var verifier: String? = null
    private var recovery: MemberSession? = null
    val photosAvailable = api.photosAvailable
    private var pendingPhoto: PendingPhoto? = null
    private val interestRequests = mutableMapOf<UUID, UUID>()
    private var pendingMessage: PendingMessage? = null
    private var refreshAfterOperation = false

    init { restore() }

    fun restore() = submit(MemberPage.Restore) { profileState() }

    fun navigate(page: MemberPage) {
        if (state.value.busy) return
        val current = state.value
        if ((current.account != null) != (page in MEMBER_PAGES)) return
        if (current.page == MemberPage.SetupPhotos) clearPendingPhoto()
        if (page == MemberPage.Drafts && current.page == MemberPage.Setup) {
            submit(current.page) { profileState() }
            return
        }
        if (page == MemberPage.SetupBasics) {
            if (current.page != MemberPage.Setup || current.submission == null) return
            submit(current.page) {
                val token = requireMemberToken()
                current.copy(page = page, message = null, catalog = api.onboardingCatalog(token, ""), searched = false)
            }
            return
        }
        if (page in setOf(MemberPage.Setup, MemberPage.SetupDeclaration, MemberPage.SetupPrivacy, MemberPage.SetupPolicy) &&
            current.submission == null) return
        verifier = null
        recovery = null
        mutableState.value = current.copy(page = page, message = null, editing = current.editing.takeUnless { page == MemberPage.Drafts },
            photoPreview = null, canRetryUpload = false)
    }

    fun signIn(email: String, password: String) = submit(MemberPage.SignIn) {
        sessions.signIn(email, password)
        profileState()
    }

    fun requestEmail(email: String, password: String?) {
        val page = if (password == null) MemberPage.Recover else MemberPage.SignUp
        val next = if (password == null) MemberPage.RecoveryLink else MemberPage.ConfirmLink
        submit(page) {
            verifier = null
            val bytes = ByteArray(32).also(SecureRandom()::nextBytes)
            val proof = encode(bytes)
            val challenge = encode(MessageDigest.getInstance("SHA-256").digest(proof.encodeToByteArray()))
            try {
                api.requestEmail(email.trim(), password, challenge)
            } catch (failure: BackendFailure) {
                if (failure.reason !in setOf("user_already_exists", "email_exists")) throw failure
            }
            verifier = proof
            MemberUiState(page = next)
        }
    }

    fun submitLink(link: String) {
        val page = state.value.page
        if (page !in setOf(MemberPage.ConfirmLink, MemberPage.RecoveryLink)) return
        submit(page) {
            val proof = verifier ?: throw InvalidEmailLink()
            val confirming = page == MemberPage.ConfirmLink
            val emailSession = api.exchangeLocalLink(link, if (confirming) "signup" else "recovery", proof)
            verifier = null
            if (confirming) {
                revokeEmailSession(emailSession)
                MemberUiState(page = MemberPage.SignIn, message = R.string.member_email_confirmed)
            } else {
                recovery = emailSession
                MemberUiState(page = MemberPage.NewPassword)
            }
        }
    }

    fun resetPassword(password: String) = submit(MemberPage.NewPassword) {
        val token = recovery ?: throw InvalidEmailLink()
        api.replacePassword(password, token)
        recovery = null
        revokeEmailSession(token)
        MemberUiState(page = MemberPage.SignIn, message = R.string.member_password_changed)
    }

    fun edit(draft: MemberDraft?) {
        val current = state.value
        if (!current.busy && current.page == MemberPage.Drafts) {
            mutableState.value = current.copy(page = MemberPage.EditDraft, editing = draft, message = null)
        }
    }

    fun save(name: String, birthDate: LocalDate, about: String) {
        val draft = state.value.editing
        submit(MemberPage.EditDraft) {
            val token = sessions.accessToken() ?: return@submit MemberUiState(page = MemberPage.SignIn, message = R.string.member_session_ended)
            api.member(token)
            api.saveDraft(token, draft, name.trim(), birthDate, about.trim())
            profileState().copy(message = R.string.member_draft_saved)
        }
    }

    fun reloadDrafts() = submit(MemberPage.Drafts) { profileState() }

    fun discover(reload: Boolean = true) {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (!photosAvailable || current.page !in setOf(MemberPage.Drafts, MemberPage.Discover)) return
        val cursor = if (reload) null else current.discoverCursor ?: return
        submit(current.page) {
            val token = requireMemberToken()
            val results = api.discover(token, profile.profileId, cursor)
            val profiles = if (reload) results.profiles else (current.discoverProfiles + results.profiles).distinctBy { it.id }
            val interests = if (reload) api.interests(token, profile.profileId) else current.interests
            current.copy(page = MemberPage.Discover, discoverProfiles = profiles, discoverCursor = results.cursor,
                interests = interests, message = null)
        }
    }

    fun openInterests() {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (!photosAvailable || current.page !in setOf(MemberPage.Drafts, MemberPage.Interests)) return
        submit(current.page) {
            current.copy(page = MemberPage.Interests, interests = api.interests(requireMemberToken(), profile.profileId), message = null)
        }
    }

    fun sendInterest(target: DiscoveryProfile) {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (target !in current.discoverProfiles) return
        submit(MemberPage.Discover) {
            val token = requireMemberToken()
            val request = interestRequests.getOrPut(target.id, UUID::randomUUID)
            api.sendInterest(token, profile.profileId, target.id, request)
            val interests = api.interests(token, profile.profileId)
            interestRequests.remove(target.id)
            current.copy(interests = interests, message = R.string.member_interest_sent)
        }
    }

    fun respondInterest(interest: MemberInterest, accept: Boolean) {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (interest !in current.interests || interest.direction != "received" || interest.status != "pending") return
        submit(MemberPage.Interests) {
            val token = requireMemberToken()
            api.respondInterest(token, profile.profileId, interest.id, accept)
            current.copy(interests = api.interests(token, profile.profileId), message = if (accept)
                R.string.member_interest_accepted else R.string.member_interest_declined)
        }
    }

    fun openConnections() {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (!photosAvailable || current.page !in setOf(MemberPage.Drafts, MemberPage.Connections, MemberPage.Conversation)) return
        submit(current.page) {
            pendingMessage = null
            current.copy(page = MemberPage.Connections, connections = api.connections(requireMemberToken(), profile.profileId),
                contact = null, conversationId = null, messages = emptyList(), messageCursor = null, message = null)
        }
    }

    fun openConversation(connection: MemberConnection) {
        val current = state.value
        val profile = current.outcome?.takeIf { it.status == "active" } ?: return
        if (connection !in current.connections) return
        submit(MemberPage.Connections) {
            val token = requireMemberToken()
            val conversation = api.openConversation(token, profile.profileId, connection.id)
            val results = api.messages(token, profile.profileId, conversation, null)
            current.copy(page = MemberPage.Conversation, contact = connection, conversationId = conversation,
                messages = results.messages, messageCursor = results.cursor, lastSentMessage = null, message = null)
        }
    }

    fun refreshMessages(older: Boolean = false) {
        val current = state.value
        val profile = current.outcome?.profileId ?: return
        val conversation = current.conversationId ?: return
        val cursor = if (older) current.messageCursor ?: return else null
        submit(MemberPage.Conversation) {
            val results = api.messages(requireMemberToken(), profile, conversation, cursor)
            current.copy(messages = if (older) (current.messages + results.messages).distinctBy { it.id } else results.messages,
                messageCursor = results.cursor, message = null)
        }
    }

    fun watchMessageSignals(): Flow<Unit> {
        val account = state.value.account ?: return emptyFlow()
        val signals = messageSignals ?: return emptyFlow()
        return flow {
            val token = withContext(Dispatchers.IO) { requireMemberToken() }
            emitAll(signals.events(account.id, token))
        }.retryWhen { failure, attempt ->
            if (failure !is ChatSignalTransportFailure || attempt >= 3) return@retryWhen false
            delay(1_000L * (1L shl attempt.toInt()))
            true
        }.catch { failure ->
            if (failure !is IOException) throw failure
        }
    }

    fun onMessageSignal() {
        val current = state.value
        if (current.page != MemberPage.Conversation) return
        if (current.busy) refreshAfterOperation = true else refreshMessages()
    }

    fun sendMessage(value: String) {
        val current = state.value
        val profile = current.outcome?.profileId ?: return
        val conversation = current.conversationId ?: return
        val body = value.trim()
        if (body.isEmpty() || body.codePointCount(0, body.length) > 4_000) return
        submit(MemberPage.Conversation) {
            val token = requireMemberToken()
            val pending = pendingMessage?.takeIf { it.conversation == conversation && it.body == body }
                ?: PendingMessage(conversation, UUID.randomUUID(), body)
            pendingMessage = pending
            val sent = api.sendMessage(token, profile, conversation, pending.requestId, body)
            pendingMessage = null
            current.copy(messages = (listOf(sent) + current.messages).distinctBy { it.id }, lastSentMessage = sent.id, message = null)
        }
    }

    fun openSetup() {
        val current = state.value
        val draft = current.editing ?: return
        submit(MemberPage.EditDraft) {
            val token = requireMemberToken()
            current.copy(page = MemberPage.Setup, message = null, submission = api.submission(token, draft.id),
                declaration = api.communityDeclaration(token, draft.id))
        }
    }

    fun recordDeclaration() {
        val current = state.value
        val profile = current.editing ?: return
        val declaration = current.declaration?.takeUnless { it.declared } ?: return
        submit(MemberPage.SetupDeclaration) {
            val recorded = api.recordCommunityDeclaration(requireMemberToken(), profile.id, declaration.version)
            current.copy(page = MemberPage.Setup, message = R.string.member_declaration_done, declaration = recorded)
        }
    }

    fun searchCities(query: String) {
        val current = state.value
        submit(MemberPage.SetupBasics) {
            val token = requireMemberToken()
            current.copy(catalog = api.onboardingCatalog(token, query), searched = true, message = null)
        }
    }

    fun saveBasics(basics: OnboardingBasics) = updateSetup(MemberPage.SetupBasics) { token, profile, submission ->
        api.saveBasics(token, profile.id, submission.version, basics)
    }

    fun savePrivacy(privacy: MemberPrivacy) = updateSetup(MemberPage.SetupPrivacy) { token, profile, submission ->
        api.savePrivacy(token, profile.id, submission.version, privacy)
    }

    fun readPolicy(policy: MemberPolicy) {
        val current = state.value
        if (!current.busy && current.page == MemberPage.Setup && current.submission?.policies?.contains(policy) == true) {
            mutableState.value = current.copy(page = MemberPage.SetupPolicy, policy = policy, message = null)
        }
    }

    fun acceptPolicy() {
        val policy = state.value.policy?.takeIf { it.fixtureDocument() != null } ?: return
        updateSetup(MemberPage.SetupPolicy) { token, profile, _ -> api.acceptPolicy(token, profile.id, policy.id) }
    }

    fun submitProfile() {
        val current = state.value
        val profile = current.editing ?: return
        val submission = current.submission ?: return
        if (current.declaration?.declared != true) return
        submit(MemberPage.Setup) {
            api.submitProfile(requireMemberToken(), profile.id, submission.version)
            profileState().copy(message = R.string.member_submitted)
        }
    }

    fun openPhotos() {
        val current = state.value
        val profile = current.editing ?: return
        if (!photosAvailable) return
        submit(MemberPage.Setup) {
            val photos = api.photos(requireMemberToken(), profile.id)
            current.copy(page = MemberPage.SetupPhotos, photos = photos, photoPreview = null, message = null)
        }
    }

    fun reloadPhotos() = photoAction { _, _ -> Unit }

    fun selectPhoto(resolver: ContentResolver, uri: Uri) {
        val state = state.value
        val slot = (0..5).firstOrNull { position -> state.photos.none { it.slot == position } } ?: return
        photoAction { token, profile ->
            val jpeg = try {
                MemberPhotoEncoding.normalize(resolver, uri)
            } catch (_: SecurityException) {
                throw InvalidPhoto()
            } catch (_: IllegalArgumentException) {
                throw InvalidPhoto()
            }
            val photo = PendingPhoto(slot, UUID.randomUUID(), jpeg)
            pendingPhoto = photo
            uploadPhoto(token, profile, photo)
        }
    }

    fun retryPhoto() {
        val photo = pendingPhoto ?: return
        photoAction { token, profile -> uploadPhoto(token, profile, photo) }
    }

    private fun uploadPhoto(token: String, profile: UUID, photo: PendingPhoto) {
        api.uploadPhoto(token, profile, photo.slot, photo.requestId, photo.jpeg)
        clearPendingPhoto()
    }

    fun removePhoto(photo: MemberPhoto) = photoAction { token, _ ->
        api.removePhoto(token, photo.id)
        clearPendingPhoto()
    }

    fun viewPhoto(photo: MemberPhoto) {
        val state = state.value
        if (photo !in state.photos || photo.downloadPath == null) return
        submit(MemberPage.SetupPhotos) {
            val bytes = api.downloadPhoto(requireMemberToken(), photo)
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: throw InvalidPhoto()
            state.copy(photoPreview = bitmap, message = null)
        }
    }

    fun closePhotoPreview() {
        val current = state.value
        if (!current.busy) mutableState.value = current.copy(photoPreview = null)
    }

    private fun photoAction(action: (String, UUID) -> Unit) {
        val current = state.value
        val profile = current.editing ?: return
        submit(MemberPage.SetupPhotos) {
            val token = requireMemberToken()
            action(token, profile.id)
            current.copy(photos = api.photos(token, profile.id), photoPreview = null, canRetryUpload = false, message = null)
        }
    }

    private fun updateSetup(page: MemberPage, action: (String, MemberDraft, MemberSubmission) -> Unit) {
        val current = state.value
        val profile = current.editing ?: return
        val submission = current.submission ?: return
        submit(page) {
            val token = requireMemberToken()
            action(token, profile, submission)
            current.copy(page = MemberPage.Setup, submission = api.submission(token, profile.id),
                policy = null, message = R.string.member_setup_updated)
        }
    }

    fun signOut() {
        val page = state.value.page
        submit(page) {
            clearPendingPhoto()
            interestRequests.clear()
            pendingMessage = null
            try {
                sessions.signOut()
                MemberUiState(page = MemberPage.Welcome)
            } catch (_: IOException) {
                MemberUiState(page = MemberPage.SignIn, message = R.string.member_logout_warning)
            }
        }
    }

    private fun submit(page: MemberPage, action: () -> MemberUiState) {
        val previous = mutableState.value
        if (previous.busy || previous.page != page) return
        mutableState.value = previous.copy(busy = true, message = null)
        viewModelScope.launch {
            mutableState.value = withContext(Dispatchers.IO) {
                try {
                    action()
                } catch (_: MemberAccessDenied) {
                    clearPendingPhoto()
                    interestRequests.clear()
                    pendingMessage = null
                    try { sessions.signOut() } catch (_: IOException) { /* Local session is cleared in finally. */ }
                    MemberUiState(page = MemberPage.Restricted)
                } catch (_: InvalidEmailLink) {
                    previous.copy(busy = false, message = R.string.member_invalid_link)
                } catch (_: InvalidPhoto) {
                    previous.copy(busy = false, message = R.string.member_photo_invalid)
                } catch (failure: BackendFailure) {
                    val interestAction = page == MemberPage.Discover || page == MemberPage.Interests
                    val conversationAction = page == MemberPage.Connections || page == MemberPage.Conversation
                    val message = when {
                        failure.reason == "email_not_confirmed" -> R.string.member_confirm_first
                        failure.reason == "invalid_credentials" -> R.string.member_bad_credentials
                        failure.reason in setOf("bad_code_verifier", "flow_state_not_found", "flow_state_expired", "otp_expired") -> R.string.member_invalid_link
                        failure.reason == "same_password" -> R.string.member_same_password
                        failure.reason == "40001" && interestAction -> R.string.member_interest_changed
                        failure.reason == "42501" && interestAction -> R.string.member_interest_unavailable
                        failure.reason == "40001" && conversationAction -> R.string.member_message_conflict
                        failure.reason == "42501" && conversationAction -> R.string.member_conversation_unavailable
                        failure.reason in setOf("40001", "23505") -> R.string.member_edit_conflict
                        failure.reason == "55000" && page == MemberPage.SetupPhotos -> R.string.member_photo_unavailable
                        failure.reason == "55000" -> R.string.member_policy_unavailable
                        failure.status == 429 -> R.string.member_wait_retry
                        else -> R.string.member_retry
                    }
                    if (conversationAction && failure.reason == "42501") {
                        pendingMessage = null
                        previous.copy(page = MemberPage.Connections, busy = false, message = message, connections = emptyList(),
                            contact = null, conversationId = null, messages = emptyList(), messageCursor = null)
                    } else if (conversationAction && failure.reason == "40001") {
                        previous.copy(busy = false, message = message)
                    } else if (interestAction && failure.reason == "42501") {
                        previous.copy(busy = false, message = message, interests = emptyList(),
                            discoverProfiles = emptyList(), discoverCursor = null)
                    } else if (interestAction && failure.reason == "40001") {
                        previous.copy(busy = false, message = message)
                    } else if (failure.reason == "40001" || failure.reason == "23505") {
                        clearPendingPhoto()
                        previous.copy(page = MemberPage.Drafts, busy = false, message = message, photoPreview = null,
                            canRetryUpload = false)
                    } else if (failure.status in setOf(401, 403) && previous.account != null) {
                        clearPendingPhoto()
                        interestRequests.clear()
                        pendingMessage = null
                        try { sessions.signOut() } catch (_: IOException) { /* Local session is cleared in finally. */ }
                        MemberUiState(page = MemberPage.SignIn, message = R.string.member_session_ended)
                    } else previous.copy(busy = false, message = message, canRetryUpload = pendingPhoto != null)
                } catch (_: IOException) {
                    previous.copy(busy = false, message = R.string.member_retry, canRetryUpload = pendingPhoto != null)
                }
            }
            if (refreshAfterOperation) {
                refreshAfterOperation = false
                if (state.value.page == MemberPage.Conversation) refreshMessages()
            }
        }
    }

    private fun profileState(): MemberUiState {
        val token = sessions.accessToken() ?: return MemberUiState(page = MemberPage.Welcome)
        return MemberUiState(page = MemberPage.Drafts, account = api.member(token), drafts = api.drafts(token),
            outcome = api.reviewOutcome(token))
    }

    private fun requireMemberToken(): String {
        val token = sessions.accessToken() ?: throw BackendFailure(401, "session_expired")
        api.member(token)
        return token
    }

    private fun revokeEmailSession(session: MemberSession) {
        try { api.signOut(session.accessToken) } catch (_: IOException) { /* Never save an email-flow session. */ }
    }

    private fun encode(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.NO_WRAP or Base64.NO_PADDING or Base64.URL_SAFE)

    private fun clearPendingPhoto() {
        pendingPhoto?.jpeg?.fill(0)
        pendingPhoto = null
    }

    private data class PendingPhoto(val slot: Int, val requestId: UUID, val jpeg: ByteArray)
    private data class PendingMessage(val conversation: UUID, val requestId: UUID, val body: String)

    private companion object {
        val MEMBER_PAGES = setOf(MemberPage.Drafts, MemberPage.EditDraft, MemberPage.Setup,
            MemberPage.SetupBasics, MemberPage.SetupDeclaration, MemberPage.SetupPrivacy, MemberPage.SetupPolicy, MemberPage.SetupPhotos,
            MemberPage.Discover, MemberPage.Interests, MemberPage.Connections, MemberPage.Conversation)
    }
}
