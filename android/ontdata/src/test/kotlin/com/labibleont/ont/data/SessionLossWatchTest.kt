package com.labibleont.ont.data

import com.labibleont.ont.data.account.ExpectedSessionStore
import com.labibleont.ont.data.account.SessionLossWatch
import com.labibleont.ont.kit.account.Session
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Une session attendue et absente est perdue, et seulement elle (iOS #1068, #1062). */
class SessionLossWatchTest {

    private class MemoryStore(override var expectsSession: Boolean = false) : ExpectedSessionStore

    private val aSession = Session("access", "refresh", expiration = 1L, creation = false)

    private fun watch(store: ExpectedSessionStore, readable: Boolean = true, session: () -> Session?) =
        SessionLossWatch(store, vaultReadable = { readable }, session = session)

    @Test
    fun `a launch with a session announces nothing and sets the mark`() {
        val store = MemoryStore()
        assertFalse(watch(store) { aSession }.atLaunch())
        // Les lecteurs déjà connectés sont couverts dès la mise à jour.
        assertTrue(store.expectsSession)
    }

    @Test
    fun `an expected session that is gone is announced at launch`() {
        assertTrue(watch(MemoryStore(expectsSession = true)) { null }.atLaunch())
    }

    @Test
    fun `a reader who never signed in hears nothing`() {
        assertFalse(watch(MemoryStore()) { null }.atLaunch())
    }

    @Test
    fun `an unreadable vault concludes nothing`() {
        assertFalse(watch(MemoryStore(expectsSession = true), readable = false) { null }.atLaunch())
        assertFalse(watch(MemoryStore(expectsSession = true), readable = false) { null }.afterSync())
    }

    @Test
    fun `the announcement does not come back once answered`() {
        val store = MemoryStore(expectsSession = true)
        val w = watch(store) { null }
        assertTrue(w.atLaunch())
        w.acknowledged()
        assertFalse(w.atLaunch())
    }

    @Test
    fun `leaving on purpose is not a loss`() {
        val store = MemoryStore()
        var session: Session? = aSession
        val w = watch(store) { session }
        w.signedIn()
        session = null
        w.leftOnPurpose()
        assertFalse(w.atLaunch())
        assertFalse(w.afterSync())
    }

    @Test
    fun `a sync that ends on an erased session announces at once`() {
        val store = MemoryStore()
        var session: Session? = aSession
        val w = watch(store) { session }
        assertFalse(w.atLaunch())
        assertFalse(w.afterSync())
        // Le serveur refuse le renouvellement pendant l'échange : le coffre est vidé.
        session = null
        assertTrue(w.afterSync())
    }
}
