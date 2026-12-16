package com.shubhmangalmatrimony.app.data.auth

import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.junit.Assert.*
import org.junit.Test

class MemberSessionsTest {
    private class Store(var token: String? = "seed") : RefreshTokenStore {
        override fun read() = token
        override fun replace(token: String?) { this.token = token }
    }

    private class Api : PasswordSessionApi {
        var refreshes = 0
        var rejected = false
        var offline = false
        var logoutToken: String? = null
        override fun signIn(email: String, password: String) = MemberSession("signed-in", "new", 500)
        override fun refresh(token: String): MemberSession {
            refreshes++
            if (rejected) throw SessionRejected()
            if (offline) throw IOException("offline")
            return MemberSession("access-$token", "rotated", 500)
        }
        override fun signOut(accessToken: String) {
            logoutToken = accessToken
            if (offline) throw IOException("offline")
        }
    }

    @Test
    fun parallelRestoreUsesOneRefreshAndPersistsRotation() {
        val store = Store()
        val api = Api()
        val sessions = MemberSessions(api, store) { 100 }
        val pool = Executors.newFixedThreadPool(4)
        val start = CountDownLatch(1)
        try {
            val results = (1..4).map {
                pool.submit<String?> {
                    check(start.await(5, TimeUnit.SECONDS))
                    sessions.accessToken()
                }
            }
            start.countDown()
            results.forEach { assertEquals("access-seed", it.get(5, TimeUnit.SECONDS)) }
            assertEquals(1, api.refreshes)
            assertEquals("rotated", store.token)
            assertEquals("access-rotated", MemberSessions(api, store) { 100 }.accessToken())
        } finally {
            pool.shutdownNow()
        }
    }

    @Test
    fun temporaryFailureKeepsRotationStateAndRevocationClearsIt() {
        val store = Store()
        val api = Api()
        val sessions = MemberSessions(api, store) { 100 }
        api.offline = true
        assertThrows(IOException::class.java) { sessions.accessToken() }
        assertEquals("seed", store.token)
        api.offline = false
        api.rejected = true
        assertNull(sessions.accessToken())
        assertNull(store.token)
        assertNull(sessions.accessToken())
        assertEquals(2, api.refreshes)
    }

    @Test
    fun logoutClearsLocalCredentialsEvenWhenRemoteLogoutFails() {
        val api = Api()
        val store = Store(null)
        val sessions = MemberSessions(api, store) { 100 }
        sessions.signIn("member@example.test", "local-fixture-password")
        api.offline = true
        assertThrows(IOException::class.java) { sessions.signOut() }
        assertEquals("signed-in", api.logoutToken)
        assertNull(store.token)
        assertNull(sessions.accessToken())
    }
}
