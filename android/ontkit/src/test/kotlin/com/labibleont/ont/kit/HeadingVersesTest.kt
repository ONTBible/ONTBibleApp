package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.ChapterKind
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.Verse
import com.labibleont.ont.kit.search.HeadingVerses
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Un titre trouvé mène au premier verset qui le suit — iOS #608, mêmes règles. */
class HeadingVersesTest {

    private fun titre(t: String) = Block.Heading(2, listOf(Inline.Text(t)))
    private fun versets(vararg n: Int) = Block.Verses(n.map { Verse(it, listOf(Inline.Text("v$it"))) })
    private fun unite(vararg blocs: Block) = Chapter(
        id = "bereshit-1", bookId = "bereshit", kind = ChapterKind.entries.first(), n = 1,
        title = "Bereshit 1", blocks = blocs.toList(),
    )

    @Test
    fun `un titre ouvre le premier verset qui le suit, retrouve par son texte plie`() {
        val ouverts = HeadingVerses.openedBy(
            unite(titre("L'état sans ordre"), versets(1, 2), titre("Jour-Un — La Lumière"), versets(3, 4, 5)),
        )
        assertEquals(1, ouverts["l'etat sans ordre"])
        // Le tiret entre deux lettres tombe au repli (iOS #805) — et la
        // recherche relit la clé par le même repli (`hit.record.t`).
        assertEquals(3, ouverts["jourun — la lumiere"])
    }

    /** Deux titres de suite ouvrent le même verset. */
    @Test
    fun `deux titres consecutifs ouvrent le meme verset`() {
        val ouverts = HeadingVerses.openedBy(unite(titre("A"), titre("B"), versets(7)))
        assertEquals(7, ouverts["a"])
        assertEquals(7, ouverts["b"])
    }

    /** Un titre sans verset après lui — de la prose — n'en reçoit pas. */
    @Test
    fun `un titre suivi de prose seule n a pas de verset`() {
        val ouverts = HeadingVerses.openedBy(unite(titre("Prologue"), Block.Paragraph(listOf(Inline.Text("…")))))
        assertNull(ouverts["prologue"])
    }
}
