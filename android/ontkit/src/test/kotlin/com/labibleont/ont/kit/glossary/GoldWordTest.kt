package com.labibleont.ont.kit.glossary

import org.junit.Assert.assertEquals
import org.junit.Test

class GoldWordTest {

    /** *Yāh* sortait à l'encre parmi les noms dorés, sur iOS (#1212). */
    @Test
    fun `un nom de YHWH est doré, balisé dans le texte ou non`() {
        assertEquals(true, entry(tagged = true, nature = WordNature.DIVINE_NAME).isGold)
        assertEquals(true, entry(tagged = false, nature = WordNature.DIVINE_NAME).isGold)
        assertEquals(true, entry(tagged = true, nature = WordNature.WORD).isGold)
        assertEquals(false, entry(tagged = false, nature = WordNature.WORD).isGold)
    }

    private fun entry(tagged: Boolean, nature: WordNature) = GlossaryEntry(
        lemma = "x", title = "x", tagged = tagged, forms = emptyList(), hebrew = null,
        rendering = null, definition = null, taggingNote = null, firstUse = null,
        sourceSection = null, count = 0, bodyCount = 0, glossCount = 0, nature = nature,
    )
}
