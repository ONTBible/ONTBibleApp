package com.labibleont.ont.designsystem.text

import com.labibleont.ont.kit.corpus.Inline
import org.junit.Assert.assertEquals
import org.junit.Test

/** Niveau 3 éteint, « basar (בָּשָׂר) » ne doit pas laisser « basar () ». */
class ParenthesesVideesTest {

    private val noeuds = listOf(Inline.Text("le basar ("), Inline.Hebrew("בָּשָׂר"), Inline.Text(") demeure"))

    private fun texte(l: List<Inline>) = l.joinToString("") {
        when (it) {
            is Inline.Text -> it.value
            is Inline.Hebrew -> it.value
            else -> ""
        }
    }

    @Test
    fun `niveau 3 eteint, la parenthese videe part avec l'hebreu`() {
        assertEquals("le basar demeure", texte(noeuds.prepared(showGloss = true, showLevel3 = false)))
    }

    @Test
    fun `niveau 3 allume, rien ne change`() {
        assertEquals("le basar (בָּשָׂר) demeure", texte(noeuds.prepared(showGloss = true, showLevel3 = true)))
    }

    @Test
    fun `une parenthese qui garde du texte reste`() {
        val l = listOf(Inline.Text("le basar (chair "), Inline.Hebrew("בָּשָׂר"), Inline.Text(")"))
        assertEquals("le basar (chair )", texte(l.prepared(showGloss = true, showLevel3 = false)))
    }
}
