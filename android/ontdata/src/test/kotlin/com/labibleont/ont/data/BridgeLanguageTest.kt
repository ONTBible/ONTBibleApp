package com.labibleont.ont.data

import com.labibleont.ont.data.bundle.BridgeCatalog
import com.labibleont.ont.kit.corpus.Registre
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Le nom reçu suit la langue choisie — pendant de `BridgeLanguageTests` d'iOS
 * (#587), mêmes cas, **contre la table réelle** qu'Android embarque.
 */
class BridgeLanguageTest {

    private val names = BridgeCatalog.parse(File("../../app/Resources/Ponts.xcstrings").readText())

    private fun bridge(french: String?, language: String?) = Registre.bridge(french, language, names)

    @Test
    fun `chaque langue rend son nom recu`() {
        assertEquals("the Law", bridge("la Loi", "en"))
        assertEquals("das Gesetz", bridge("la Loi", "de"))
        assertEquals("罗马书", bridge("Romains", "zh-Hans"))
        assertEquals("חזון יוחנן", bridge("Apocalypse", "he"))
    }

    @Test
    fun `le francais rend le pont du corpus tel quel`() = assertEquals("la Loi", bridge("la Loi", "fr"))

    @Test
    fun `un pont inconnu reste en francais`() =
        assertEquals("Un livre de demain", bridge("Un livre de demain", "en"))

    @Test
    fun `pas de pont pas de nom`() {
        assertNull(bridge(null, "en"))
        assertNull(bridge("  ", "en"))
    }

    /** Une langue proposée sans traduction rendrait le français en silence. */
    @Test
    fun `chaque langue proposee a sa table`() {
        for (language in Registre.bridgeLanguages.filter { it.code != "fr" }) {
            assertNotEquals("« ${language.name} » est proposée sans noms traduits", "la Loi", bridge("la Loi", language.code))
        }
    }

    /** « Chapitre 7 » est un nom reçu ; « Parashah 7 » reste le registre ONT. */
    @Test
    fun `le rang suit la langue du nom recu`() {
        assertEquals("Chapter 7", Registre.chapterLabel(7, "en"))
        assertEquals("第7章", Registre.chapterLabel(7, "ja"))
        assertEquals("Chapitre 7", Registre.chapterLabel(7, "fr"))
    }

    @Test
    fun `la langue d interface se lit dans la locale Android`() {
        assertEquals("he", Registre.interfaceLanguageOf("iw", "", "IL"))
        assertEquals("zh-Hans", Registre.interfaceLanguageOf("zh", "", "CN"))
        assertEquals("en", Registre.interfaceLanguageOf("zh", "Hant", "TW"))
        assertEquals("en", Registre.interfaceLanguageOf("it", "", "IT"))
        assertEquals("fr", Registre.interfaceLanguageOf("fr", "", "CA"))
    }
}
