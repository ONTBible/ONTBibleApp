package com.labibleont.ont.features

import com.labibleont.ont.features.reading.SuiviDeLecture
import com.labibleont.ont.features.reading.SuiviDeLecture.Place
import com.labibleont.ont.features.reading.scrollToRestore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Le suivi de lecture — ce qui décide de la place où l'on reprend : le verset
 * du milieu de l'écran, et où la ligne de lecture y tombe (iOS #1277).
 */
class SuiviDeLectureTest {

    private fun SuiviDeLecture.place(atTop: Boolean = false): Place? =
        aRetenir(fenetreHaut = 0f, fenetreBas = 1000f, line = 450f, atTop = atTop, firstPlace = 1)

    private fun scrolled() = SuiviDeLecture().apply { defile() }

    @Test
    fun `sans defilement, rien n'est retenu`() {
        val suivi = SuiviDeLecture()
        suivi.situer(4, 100f, 600f)

        // Ouvrir une unité, la lire sans bouger et la quitter ne doit pas
        // déplacer la reprise : elle reste où la restauration l'avait posée.
        assertNull(suivi.place())
    }

    @Test
    fun `le verset que traverse la ligne de lecture est retenu, avec sa profondeur`() {
        val suivi = scrolled()
        suivi.situer(7, 0f, 400f)
        suivi.situer(8, 400f, 600f)

        assertEquals(Place(8, 0.25), suivi.place())
    }

    @Test
    fun `entre deux versets, le plus proche`() {
        val suivi = scrolled()
        suivi.situer(7, 0f, 300f)
        suivi.situer(8, 470f, 800f)

        assertEquals(Place(8, 0.0), suivi.place())
    }

    @Test
    fun `un verset plus haut que l'ecran est retenu`() {
        val suivi = scrolled()
        suivi.situer(3, -1550f, 2450f)

        assertEquals(Place(3, 0.5), suivi.place())
    }

    @Test
    fun `une page restee en haut garde sa premiere place, sans profondeur`() {
        val suivi = scrolled()
        suivi.situer(1, 200f, 300f)
        suivi.situer(4, 400f, 600f)

        assertEquals(Place(1, null), suivi.place(atTop = true))
    }

    @Test
    fun `un verset hors champ ne compte pas`() {
        val suivi = scrolled()
        suivi.situer(2, -3000f, -2000f)

        assertNull(suivi.place())
    }

    @Test
    fun `un verset oublie ne gagne plus`() {
        val suivi = scrolled()
        suivi.situer(1, 400f, 500f)
        suivi.situer(9, 500f, 800f)
        assertEquals(1, suivi.place()?.verse)

        // Le 1 quitte l'écran : la liste met son bloc au rebut. Sans cet oubli
        // ses bornes resteraient figées sur la ligne de lecture.
        suivi.oublier(listOf(1))

        assertEquals(9, suivi.place()?.verse)
    }

    @Test
    fun `changer d'unite remet la garde`() {
        val suivi = scrolled()
        suivi.situer(5, 100f, 600f)
        suivi.recommence()

        assertNull(suivi.place())
    }

    @Test
    fun `une borne vide est ecartee`() {
        val suivi = scrolled()
        // Une mise en page pas encore faite rend une hauteur nulle : elle ne
        // doit ni gagner ni faire tomber le calcul.
        suivi.situer(1, 450f, 450f)
        suivi.situer(4, 200f, 500f)

        assertEquals(4, suivi.place()?.verse)
    }

    @Test
    fun `la profondeur revient sur la ligne de lecture`() {
        // Le point à mi-verset est à 1000 ; il doit descendre de 550 pour la ligne.
        assertEquals(550f, scrollToRestore(top = 900f, height = 200f, windowTop = 0f, line = 450f, depth = 0.5))
    }

    @Test
    fun `sans profondeur, le verset se centre ou montre son debut`() {
        assertEquals(550f, scrollToRestore(top = 900f, height = 200f, windowTop = 100f, line = 450f, depth = null))
        assertEquals(800f, scrollToRestore(top = 900f, height = 2000f, windowTop = 100f, line = 450f, depth = null))
    }
}
