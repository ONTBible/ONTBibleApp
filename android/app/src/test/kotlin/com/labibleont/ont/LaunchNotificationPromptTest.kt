package com.labibleont.ont

import com.labibleont.ont.notifications.LaunchNotificationPrompt
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** La demande au lancement : une seule fois, jamais sous automatisation, jamais sous Android 13. */
class LaunchNotificationPromptTest {

    private fun ask(sdk: Int = 33, granted: Boolean = false, alreadyAsked: Boolean = false, automated: Boolean = false) =
        LaunchNotificationPrompt.shouldAsk(sdk, granted, alreadyAsked, automated)

    @Test
    fun `un premier lancement sur Android 13 demande`() = assertTrue(ask())

    @Test
    fun `sous Android 13 la permission est accordee d office`() = assertFalse(ask(sdk = 32))

    @Test
    fun `une permission accordee ne se redemande pas`() = assertFalse(ask(granted = true))

    /** Android reposerait la question après un refus : on retient qu'on a demandé. */
    @Test
    fun `une demande deja faite ne revient pas`() = assertFalse(ask(alreadyAsked = true))

    @Test
    fun `sous automatisation la demande se tait`() = assertFalse(ask(automated = true))
}
