package com.labibleont.ont.designsystem

import com.labibleont.ont.designsystem.text.prepared
import com.labibleont.ont.designsystem.text.withoutEdgeLineBreaks
import com.labibleont.ont.kit.corpus.Inline
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Le numéro d'un passage touche sa première ligne visible — pendant de
 * `NumeroDeCitationTests` d'iOS (#479), avec le même passage.
 */
class NumeroDeCitationTest {

    private val passage = listOf(
        Inline.Hebrew("בְּרֵאשִׁית"), Inline.LineBreak, Inline.LineBreak,
        Inline.Text("« Au commencement »"), Inline.LineBreak, Inline.LineBreak,
        Inline.Text("— Genèse 1:1"),
    )

    private fun rendu(nodes: List<Inline>, niveau3: Boolean): List<Inline> =
        nodes.prepared(showGloss = true, showLevel3 = niveau3).withoutEdgeLineBreaks()

    @Test
    fun `hebreu masque la phrase francaise vient en tete`() {
        assertEquals(Inline.Text("« Au commencement »"), rendu(passage, niveau3 = false).first())
    }

    @Test
    fun `hebreu affiche les sauts restent entre les lignes`() {
        val r = rendu(passage, niveau3 = true)
        assertEquals(Inline.Hebrew("בְּרֵאשִׁית"), r.first())
        assertEquals(listOf(Inline.LineBreak, Inline.LineBreak), r.subList(1, 3))
    }

    @Test
    fun `un texte ne finit pas par une ligne vide`() {
        val r = rendu(listOf(Inline.Text("fin"), Inline.LineBreak, Inline.Hebrew("א"), Inline.LineBreak), niveau3 = false)
        assertEquals(listOf(Inline.Text("fin")), r)
    }
}
