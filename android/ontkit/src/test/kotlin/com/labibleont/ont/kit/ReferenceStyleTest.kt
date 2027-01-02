package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.reader.VerseRange
import org.junit.Assert.assertEquals
import org.junit.Test

class ReferenceStyleTest {

    @Test
    fun `a l ecran les deux-points prennent une espace fine insecable de chaque cote`() {
        assertEquals("\u2066Genèse 1\u202F:\u202F6\u2069", ReferenceStyle.chapterVerse("Genèse 1", "6"))
    }

    /** Le partage, lui, garde « 1:6 » : c'est la forme que les autres outils relisent. */
    @Test
    fun `le texte partage garde les deux-points serres`() {
        assertEquals("Genèse 1:6", VerseRange.reference(setOf(6), "Genèse 1"))
    }
}
