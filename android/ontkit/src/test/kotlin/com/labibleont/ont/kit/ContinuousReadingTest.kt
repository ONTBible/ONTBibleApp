package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.Verse
import com.labibleont.ont.kit.corpus.continuousReadingBlocks
import com.labibleont.ont.kit.corpus.isParagraphed
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** La lecture suivie : les paragraphes du texte, ou la fusion (iOS `ContinuousReadingTests`, #659). */
class ContinuousReadingTest {

    private fun versets(numeros: IntRange) =
        Block.Verses(numeros.map { Verse(it, listOf(Inline.Text("verset $it"))) })

    private val titre = Block.Heading(2, listOf(Inline.Text("Une section")))

    private fun tailles(blocs: List<Block>) = blocs.filterIsInstance<Block.Verses>().map { it.verses.size }

    @Test
    fun uneUniteDecoupeeEnParagraphesLesGarde() {
        val blocs = listOf(versets(1..3), versets(4..4), versets(5..7), titre, versets(8..9))
        assertTrue(blocs.isParagraphed)
        assertEquals(listOf(3, 1, 3, 2), tailles(blocs.continuousReadingBlocks()))
    }

    @Test
    fun uneUnitePasEncoreDecoupeeGardeLaFusion() {
        val blocs = listOf(versets(1..1), versets(2..2), versets(3..3), titre, versets(4..4))
        assertFalse(blocs.isParagraphed)
        assertEquals(listOf(3, 1), tailles(blocs.continuousReadingBlocks()))
    }

    @Test
    fun unSeulBlocGroupeNeSuffitPas() {
        val blocs = listOf(versets(1..1), versets(2..3), versets(4..4), versets(5..5), versets(6..6))
        assertFalse(blocs.isParagraphed)
        assertEquals(listOf(6), tailles(blocs.continuousReadingBlocks()))
    }

    @Test
    fun uneUniteSansVersetNestPasDecoupee() {
        assertFalse(listOf<Block>(titre).isParagraphed)
    }
}
