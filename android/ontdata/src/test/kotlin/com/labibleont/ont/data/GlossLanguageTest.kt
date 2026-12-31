package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.BridgeCatalog
import com.labibleont.ont.kit.corpus.Registre
import java.io.File
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

/**
 * La glose suit la langue du pont (iOS #710, issue #709), **contre la table
 * réelle** qu'Android embarque, `Gloses.xcstrings`.
 */
class GlossLanguageTest {

    private val glosses = BridgeCatalog.parse(File("../../app/Resources/Gloses.xcstrings").readText())

    @Before
    fun poser() {
        Registre.glossNames = glosses
        Registre.bridgeLanguage = "en"
    }

    @After
    fun retirer() {
        Registre.glossNames = emptyMap()
        Registre.bridgeLanguage = null
    }

    @Test
    fun `la glose se traduit et garde l hebreu translittere`() =
        assertEquals("those who carry the davar", Registre.gloss("ceux qui portent le davar"))

    @Test
    fun `le second nom emploie la glose traduite`() =
        assertEquals("the Foundation", Registre.second(french = null, glose = "la Fondation", francaisRecu = false))

    @Test
    fun `en francais la glose reste telle quelle`() {
        Registre.bridgeLanguage = "fr"
        assertEquals("la Fondation", Registre.gloss("la Fondation"))
    }

    @Test
    fun `une glose inconnue reste en francais`() =
        assertEquals("une glose de demain", Registre.gloss("une glose de demain"))

    @Test
    fun `pas de glose pas de second nom traduit`() {
        assertNull(Registre.gloss(null))
        assertNull(Registre.gloss(" "))
    }

    /** Une langue proposée sans gloses traduites rendrait le français en silence. */
    @Test
    fun `chaque langue proposee a ses gloses`() {
        for (language in Registre.bridgeLanguages.filter { it.code != "fr" }) {
            Registre.bridgeLanguage = language.code
            assertNotEquals("« ${language.name} » sans gloses", "la Fondation", Registre.gloss("la Fondation"))
        }
    }
}
