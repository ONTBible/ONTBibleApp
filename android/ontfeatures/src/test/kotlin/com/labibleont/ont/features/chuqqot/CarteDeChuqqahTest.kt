package com.labibleont.ont.features.chuqqot

import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.corpus.Inline
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Ce qu'une carte de ḥuqqah lit de son texte. Exemples fictifs. */
class CarteDeChuqqahTest {

    private fun para(t: String) = Block.Paragraph(listOf(Inline.Text(t)))
    private fun titre(t: String) = Block.Heading(2, listOf(Inline.Text(t)))
    private fun chuqqah(vararg blocs: Block) = Chuqqah("essai", "Essai", 1, blocs.toList())

    @Test
    fun `l'attaque est le premier paragraphe sous un intertitre, pas la note d'avant`() {
        val c = chuqqah(para("Note sur la série."), titre("Énoncé"), para(""), para("Le propos."))
        assertEquals("Le propos.", attaque(c))
    }

    @Test
    fun `sans intertitre, pas d'attaque`() {
        assertNull(attaque(chuqqah(para("Seulement une note."))))
    }

    @Test
    fun `le titre brut perd ses marques d'hébreu`() {
        assertEquals("La maqom demeure", titreBrut("La **maqom** demeure"))
    }

    @Test
    fun `l'emphase simple et l'hebreu double passent tous deux en italique`() {
        assertEquals(
            listOf("Ce qui " to false, "est" to true, " le " to false, "davar" to true),
            morceauxDuTitre("Ce qui *est* le **davar**"),
        )
    }

    @Test
    fun `une etoile orpheline reste du texte`() {
        assertEquals(listOf("Trois * deux" to false), morceauxDuTitre("Trois * deux"))
        assertEquals("Ce qui est le davar", titreBrut("Ce qui *est* le **davar**"))
    }
}
