package com.labibleont.ont.data

import com.labibleont.ont.data.store.PreferencesFichier
import com.labibleont.ont.data.store.versDomaine
import com.labibleont.ont.data.store.versFichier
import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.kit.reader.ReadingPreferences
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Les deux réglages de l'hébreu survivent au disque, et une valeur inconnue
 * ne casse rien (iOS #796, `ReglagesQuiSurviventTests`).
 */
class PoliceDeLHebreuTest {

    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    private fun relire(texte: String): ReadingPreferences =
        json.decodeFromString(PreferencesFichier.serializer(), texte).versDomaine()

    @Test
    fun `le tour complet conserve les deux polices`() {
        val depart = ReadingPreferences(corpusHebrewFont = HebrewFont.CARDO, interfaceHebrewFont = HebrewFont.ALEF)
        assertEquals(depart, depart.versFichier().versDomaine())
    }

    @Test
    fun `une police hors liste pour le corpus retombe sur Ezra SIL, l'interface la garde`() {
        val relus = relire("""{"corpusHebrewFont":"notoSansHebrew","interfaceHebrewFont":"alef"}""")
        assertEquals(HebrewFont.EZRA_SIL, relus.corpusHebrewFont)
        assertEquals(HebrewFont.ALEF, relus.interfaceHebrewFont)
    }

    @Test
    fun `une cle inconnue retombe sur Ezra SIL sans effacer le reste`() {
        val relus = relire("""{"interfaceHebrewFont":"openSans","textSize":24}""")
        assertEquals(HebrewFont.EZRA_SIL, relus.interfaceHebrewFont)
        assertEquals(24.0, relus.textSize, 0.0)
    }

    @Test
    fun `un fichier d'avant prend Ezra SIL partout`() {
        val relus = relire("""{"textSize":21}""")
        assertEquals(HebrewFont.EZRA_SIL, relus.corpusHebrewFont)
        assertEquals(HebrewFont.EZRA_SIL, relus.interfaceHebrewFont)
    }
}
