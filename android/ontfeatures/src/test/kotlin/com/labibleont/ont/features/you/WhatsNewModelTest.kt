package com.labibleont.ont.features.you

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * L'écran « Nouveautés » paraît une fois par version, et jamais à qui vient
 * d'installer l'app (les épreuves d'iOS, #1195).
 */
class WhatsNewModelTest {
    private val memory = object : LastSeenRelease {
        override var version: String? = null
    }

    private fun launch(version: String = "1.1.0", hasReadBefore: Boolean = true, mayInterrupt: Boolean = true) =
        WhatsNewModel(version, hasReadBefore, mayInterrupt, memory)

    @Test
    fun `une mise à jour les montre une fois`() {
        val first = launch()
        assertEquals("1.1.0", first.pending?.version)
        assertTrue(first.showIfPending())
        first.close()
        assertFalse(first.isShown)
        assertFalse(first.showIfPending())
        assertNull(launch().pending)
    }

    @Test
    fun `quittée avant « Continuer », l'app les montre encore`() {
        launch()
        assertNotNull(launch().pending)
    }

    @Test
    fun `une installation neuve ne les montre pas, ni ensuite`() {
        assertNull(launch(hasReadBefore = false).pending)
        assertNull(launch(hasReadBefore = true).pending)
    }

    @Test
    fun `une version sans nouveautés n'en montre pas d'anciennes`() {
        launch().close()
        assertNull(launch("0.0.1").pending)
        assertNotNull(launch("1.1.0").pending)
    }

    @Test
    fun `la page des mises à jour suit la langue de l'app`() {
        assertEquals("https://ontbible.com/he/updates", updatesAddress(listOf("iw")))
        assertEquals("https://ontbible.com/zh/updates", updatesAddress(listOf("zh")))
        assertEquals("https://ontbible.com/fr/updates", updatesAddress(listOf("it", "fr")))
        assertEquals("https://ontbible.com/en/updates", updatesAddress(listOf("it")))
    }

    @Test
    fun `une capture ne montre rien et ne retient rien`() {
        assertNull(launch(mayInterrupt = false).pending)
        assertNull(memory.version)
        assertNotNull(launch().pending)
    }
}
