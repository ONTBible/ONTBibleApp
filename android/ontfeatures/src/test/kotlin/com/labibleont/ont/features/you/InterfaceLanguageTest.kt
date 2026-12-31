package com.labibleont.ont.features.you

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

/** La rangée « Langue » du Compte nomme la langue de l'interface (#1099). */
class InterfaceLanguageTest {

    private fun resolved(vararg tags: String): String =
        interfaceLocale(tags.map(Locale::forLanguageTag)) { if (it.country == "TW") "Hant" else "Hans" }.toLanguageTag()

    @Test
    fun `each language is written in itself, with a capital`() {
        val names = mapOf("fr" to "Français", "en" to "English", "es" to "Español", "de" to "Deutsch", "ja" to "日本語", "he" to "עברית")
        for ((tag, name) in names) assertEquals(name, selfName(Locale.forLanguageTag(tag)))
    }

    @Test
    fun `it names the language the app shows, not the first of the phone`() {
        assertEquals("fr", resolved("fr-CA"))
        assertEquals("de", resolved("it-IT", "de-CH"))
        assertEquals("en", resolved("it-IT"))
        assertEquals("zh-Hans", resolved("zh-CN"))
        assertEquals("en", resolved("zh-TW"))
    }
}
