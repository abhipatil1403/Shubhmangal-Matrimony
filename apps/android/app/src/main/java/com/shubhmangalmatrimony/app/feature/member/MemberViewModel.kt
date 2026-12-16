package com.shubhmangalmatrimony.app.feature.member

import android.util.Base64
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.shubhmangalmatrimony.app.R
import com.shubhmangalmatrimony.app.data.auth.BackendFailure
import com.shubhmangalmatrimony.app.data.auth.InvalidEmailLink
import com.shubhmangalmatrimony.app.data.auth.MemberAccessDenied
import com.shubhmangalmatrimony.app.data.auth.MemberAccount
import com.shubhmangalmatrimony.app.data.auth.MemberDraft
import com.shubhmangalmatrimony.app.data.auth.MemberSession
import com.shubhmangalmatrimony.app.data.auth.MemberSessions
import com.shubhmangalmatrimony.app.data.auth.SupabasePasswordSessions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.LocalDate

internal enum class MemberPage {
    Restore, Welcome, SignIn, SignUp, Recover, ConfirmLink, RecoveryLink, NewPassword, Restricted, Drafts, EditDraft,
}

internal data class MemberUiState(
    val page: MemberPage = MemberPage.Restore,
    val busy: Boolean = false,
    val message: Int? = null,
    val account: MemberAccount? = null,
    val drafts: List<MemberDraft> = emptyList(),
    val editing: MemberDraft? = null,
)

internal class MemberViewModel(
    private val api: SupabasePasswordSessions,
    private val sessions: MemberSessions,
) : ViewModel() {
    private val mutableState = MutableStateFlow(MemberUiState())
    val state = mutableState.asStateFlow()
    private var verifier: String? = null
    private var recovery: MemberSession? = null

    init { restore() }

    fun restore() = submit(MemberPage.Restore) { profileState() }

    fun navigate(page: MemberPage) {
        if (state.value.busy) return
        val current = state.value
        if (current.account != null && page !in setOf(MemberPage.Drafts, MemberPage.EditDraft)) return
        if (current.account == null && page in setOf(MemberPage.Drafts, MemberPage.EditDraft)) return
        verifier = null
        recovery = null
        mutableState.value = current.copy(page = page, message = null, editing = null)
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

    fun signOut() {
        val page = state.value.page
        submit(page) {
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
                    try { sessions.signOut() } catch (_: IOException) { /* Local session is cleared in finally. */ }
                    MemberUiState(page = MemberPage.Restricted)
                } catch (_: InvalidEmailLink) {
                    previous.copy(busy = false, message = R.string.member_invalid_link)
                } catch (failure: BackendFailure) {
                    val message = when {
                        failure.reason == "email_not_confirmed" -> R.string.member_confirm_first
                        failure.reason == "invalid_credentials" -> R.string.member_bad_credentials
                        failure.reason in setOf("bad_code_verifier", "flow_state_not_found", "flow_state_expired", "otp_expired") -> R.string.member_invalid_link
                        failure.reason == "same_password" -> R.string.member_same_password
                        failure.reason in setOf("40001", "23505") -> R.string.member_edit_conflict
                        failure.status == 429 -> R.string.member_wait_retry
                        else -> R.string.member_retry
                    }
                    if (failure.reason == "40001" || failure.reason == "23505") {
                        previous.copy(page = MemberPage.Drafts, busy = false, message = message)
                    } else if (failure.status in setOf(401, 403) && previous.account != null) {
                        try { sessions.signOut() } catch (_: IOException) { /* Local session is cleared in finally. */ }
                        MemberUiState(page = MemberPage.SignIn, message = R.string.member_session_ended)
                    } else previous.copy(busy = false, message = message)
                } catch (_: IOException) {
                    previous.copy(busy = false, message = R.string.member_retry)
                }
            }
        }
    }

    private fun profileState(): MemberUiState {
        val token = sessions.accessToken() ?: return MemberUiState(page = MemberPage.Welcome)
        return MemberUiState(page = MemberPage.Drafts, account = api.member(token), drafts = api.drafts(token))
    }

    private fun revokeEmailSession(session: MemberSession) {
        try { api.signOut(session.accessToken) } catch (_: IOException) { /* Never save an email-flow session. */ }
    }

    private fun encode(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.NO_WRAP or Base64.NO_PADDING or Base64.URL_SAFE)
}
