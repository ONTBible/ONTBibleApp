package com.labibleont.ont.features.reading

import androidx.compose.ui.text.SpanStyle
import java.text.Bidi
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * #830 : le nom hébreu de l'en-tête de chapitre ne doit pas entraîner la plage
 * de versets dans le sens droite-à-gauche.
 *
 * L'instrument est l'algorithme bidi de Java (`java.text.Bidi`), qui traite les
 * isolats comme celui d'Android. Un niveau pair (0) se lit de gauche à droite ;
 * un niveau impair, ou un niveau 2 entouré de 1, est réordonné à l'écran.
 */
class SousTitreDuChapitreTest {

    private val hebreu = "בְּרֵאשִׁית"
    private val plage = "1:1 — 2:3"

    private fun niveauxDeLaPlage(texte: String): List<Int> {
        val bidi = Bidi(texte, Bidi.DIRECTION_DEFAULT_LEFT_TO_RIGHT)
        val debut = texte.indexOf(plage)
        assertTrue("la plage manque dans « $texte »", debut >= 0)
        return (debut until debut + plage.length).map(bidi::getLevelAt)
    }

    @Test
    fun `la plage qui suit le nom hebreu se lit de gauche a droite`() {
        val texte = sousTitreDuChapitre("Bə-řéʾshīth", SpanStyle(), hebreu, SpanStyle(), plage).text
        assertEquals(List(plage.length) { 0 }, niveauxDeLaPlage(texte))
    }

    /** Le témoin : sans isolation, le même instrument voit le défaut. */
    @Test
    fun `sans isolation l'instrument voit la plage inversee`() {
        val texte = "Bə-řéʾshīth $hebreu $plage"
        assertTrue(niveauxDeLaPlage(texte).any { it != 0 })
    }

    @Test
    fun `sans nom hebreu ni plage, aucune marque d'isolation ne reste`() {
        val texte = sousTitreDuChapitre("Genèse", SpanStyle(), "", SpanStyle(), null).text
        assertEquals("Genèse", texte)
    }
}
