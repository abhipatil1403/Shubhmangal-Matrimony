package com.shubhmangalmatrimony.app.data.auth

import java.io.IOException

internal class MemberSession(
    val accessToken: String,
    val refreshToken: String,
    val expiresAtSeconds: Long,
)

internal interface RefreshTokenStore {
    fun read(): String?
    fun replace(token: String?)
}

internal interface PasswordSessionApi {
    fun signIn(email: String, password: String): MemberSession
    fun refresh(token: String): MemberSession
    fun signOut(accessToken: String)
}

internal class SessionRejected : IOException()

/**
 * Calls perform blocking network and storage work. Invoke from an IO dispatcher.
 * Keep one instance per account client so credential changes share the same lock.
 */
internal class MemberSessions(
    private val api: PasswordSessionApi,
    private val store: RefreshTokenStore,
    private val nowSeconds: () -> Long = { System.currentTimeMillis() / 1_000 },
) {
    private var current: MemberSession? = null

    @Synchronized
    fun signIn(email: String, password: String) {
        save(api.signIn(email.trim(), password))
    }

    @Synchronized
    fun accessToken(): String? {
        current?.let { session ->
            if (session.expiresAtSeconds - nowSeconds() > 30) return session.accessToken
        }
        val refreshToken = store.read() ?: return null
        return try {
            save(api.refresh(refreshToken)).accessToken
        } catch (_: SessionRejected) {
            current = null
            store.replace(null)
            null
        }
    }

    @Synchronized
    fun signOut() {
        try {
            accessToken()?.let(api::signOut)
        } finally {
            current = null
            store.replace(null)
        }
    }

    private fun save(session: MemberSession): MemberSession {
        current = null
        try {
            store.replace(session.refreshToken)
        } catch (failure: IOException) {
            // A successful server rotation can invalidate the previous persisted token.
            try {
                store.replace(null)
            } catch (cleanupFailure: IOException) {
                failure.addSuppressed(cleanupFailure)
            }
            throw failure
        }
        current = session
        return session
    }
}
