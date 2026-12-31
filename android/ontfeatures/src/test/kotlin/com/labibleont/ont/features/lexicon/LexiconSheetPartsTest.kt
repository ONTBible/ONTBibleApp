package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.glossary.OccurrenceLevel
import com.labibleont.ont.kit.reader.ReferenceStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LexiconSheetPartsTest {

    private fun passage(chapter: String, verse: Int?, level: OccurrenceLevel) =
        Occurrence("bereshit", chapter, verse, "ʿĀdāh", level, "…")

    private val sep = ReferenceStyle.CHAPTER_VERSE_SEPARATOR

    @Test
    fun `the meaning title gives way to a body that opens with its own`() {
        val heading = Block.Heading(2, listOf(Inline.Text("Prononciation")))
        val paragraph = Block.Paragraph(listOf(Inline.Text("Le règne.")))
        assertEquals(false, needsMeaningTitle(listOf(heading, paragraph)))
        assertEquals(true, needsMeaningTitle(listOf(paragraph, heading)))
        assertEquals(true, needsMeaningTitle(emptyList()))
    }

    @Test
    fun `une reference d'unite et de verset`() {
        assertEquals("bereshit 4${sep}19", referenceOf(passage("bereshit-4", 19, OccurrenceLevel.BODY)))
    }

    @Test
    fun `une introduction se nomme intro et n'a pas de verset`() {
        assertEquals("bereshit — intro", referenceOf(passage("bereshit-0-intro", null, OccurrenceLevel.BODY)))
    }

    @Test
    fun `le premier emploi saute les gloses et les passages sans verset`() {
        val passages = listOf(
            passage("bereshit-0-intro", null, OccurrenceLevel.BODY),
            passage("bereshit-4", 18, OccurrenceLevel.GLOSS),
            passage("bereshit-4", 19, OccurrenceLevel.BODY),
            passage("bereshit-4", 20, OccurrenceLevel.BODY),
        )
        assertEquals("bereshit 4${sep}19", firstUseOf(passages))
    }

    @Test
    fun `sans passage du corps, pas de premier emploi`() {
        assertNull(firstUseOf(listOf(passage("bereshit-4", 18, OccurrenceLevel.GLOSS))))
        assertNull(firstUseOf(emptyList()))
    }
}
