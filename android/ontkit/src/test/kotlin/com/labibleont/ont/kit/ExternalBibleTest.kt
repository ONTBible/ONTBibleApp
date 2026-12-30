package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.PorteeDeLaReference
import com.labibleont.ont.kit.reader.ExternalBible
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.urlIn
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Les adresses sont celles d'iOS (`ExternalBibleTests`), au caractère près. */
class ExternalBibleTest {

    private val chapter = PorteeDeLaReference.Chapitre

    @Test
    fun `YouVersion takes the code in capitals`() {
        val bible = ExternalBible.YOU_VERSION
        assertEquals("https://www.bible.com/bible/93/PSA.16.7", bible.url("PSA", 16, PorteeDeLaReference.Verset(7)))
        assertEquals("https://www.bible.com/bible/93/JHN.3.16-18", bible.url("JHN", 3, PorteeDeLaReference.Plage(16, 18)))
        assertEquals("https://www.bible.com/bible/93/GEN.1", bible.url("GEN", 1, chapter))
    }

    @Test
    fun `Bible Strong takes it in small letters`() {
        val bible = ExternalBible.BIBLE_STRONG
        assertEquals("https://bible-strong.app/bible/lsg/psa/16/7", bible.url("PSA", 16, PorteeDeLaReference.Verset(7)))
        assertEquals("https://bible-strong.app/bible/lsg/jhn/3/16-18", bible.url("JHN", 3, PorteeDeLaReference.Plage(16, 18)))
        assertEquals("https://bible-strong.app/bible/lsg/1co/13", bible.url("1CO", 13, chapter))
    }

    @Test
    fun `a malformed reference gives no address`() {
        assertNull(ExternalBible.YOU_VERSION.url("", 1, chapter))
        assertNull(ExternalBible.BIBLE_STRONG.url("PSAUMES", 1, chapter))
        assertNull(ExternalBible.YOU_VERSION.url("PSA", 0, chapter))
        assertNull(ExternalBible.YOU_VERSION.url("PSA", 1, PorteeDeLaReference.Verset(0)))
    }

    @Test
    fun `a reference without a book code opens nowhere`() {
        val reference = Inline.Reference("Siracide 1:1", "Siracide", "recu", 1, PorteeDeLaReference.Verset(1))
        assertNull(reference.urlIn(ExternalBible.YOU_VERSION))
        assertEquals(
            "https://www.bible.com/bible/93/PSA.1.1",
            reference.copy(usfm = "PSA").urlIn(ExternalBible.YOU_VERSION),
        )
    }

    @Test
    fun `resetting the display keeps the external Bible`() {
        val reset = ReadingPreferences(
            textSize = 30.0,
            externalBible = ExternalBible.BIBLE_STRONG,
            opensMissingVersesExternally = true,
        ).resettingDisplay()
        assertEquals(ExternalBible.BIBLE_STRONG, reset.externalBible)
        assertEquals(true, reset.opensMissingVersesExternally)
        assertEquals(ReadingPreferences.DEFAUT.textSize, reset.textSize, 0.0)
    }
}
