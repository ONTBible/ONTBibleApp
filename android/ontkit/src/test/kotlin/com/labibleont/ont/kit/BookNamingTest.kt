package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.BookNaming
import com.labibleont.ont.kit.corpus.BookNumbering
import org.junit.Assert.assertEquals
import org.junit.Test

/** Le nom des livres — court ou complet, Alef ou 1 (iOS `BookNamingTests`, #674). */
class BookNamingTest {

    @Test
    fun parDefautLeNomCourtEtLeNumeroEnHebreu() {
        val naming = BookNaming.STANDARD
        assertEquals("Titos", naming.name("El Titos", "Titos"))
        assertEquals("Yohanan Alef", naming.name("Igeret Yohanan Alef", "Yohanan Alef"))
    }

    @Test
    fun unLivreSansNomCourtGardeSonTitre() {
        assertEquals("Bereshit", BookNaming.STANDARD.name("Bereshit", null))
        assertEquals("Bereshit", BookNaming.STANDARD.name("Bereshit", ""))
    }

    @Test
    fun nomsCompletsLeTitreMemeAvecUnNomCourt() {
        assertEquals("El Titos", BookNaming(full = true).name("El Titos", "Titos"))
    }

    @Test
    fun enChiffresLeNumeroFinalPasseDevant() {
        val court = BookNaming(numbering = BookNumbering.DIGITS)
        assertEquals("2 Qorintiyim", court.name("El ha-Qorintiyim Bet", "Qorintiyim Bet"))
        assertEquals("3 Yohanan", court.name("Igeret Yohanan Gimel", "Yohanan Gimel"))
        val complet = BookNaming(full = true, numbering = BookNumbering.DIGITS)
        assertEquals("1 El ha-Qorintiyim", complet.name("El ha-Qorintiyim Alef", "Qorintiyim Alef"))
    }

    @Test
    fun laMinusculeCompte() {
        val naming = BookNaming(full = true, numbering = BookNumbering.DIGITS)
        assertEquals("1 El Timotiyos", naming.name("El Timotiyos alef", null))
    }

    @Test
    fun seulUnNumeroFinalBouge() {
        val naming = BookNaming(numbering = BookNumbering.DIGITS)
        assertEquals("Marqus", naming.name("Marqus", null))
        assertEquals("Divrei Hayamim", naming.name("Divrei Hayamim", null))
        assertEquals("Alef", naming.name("Alef", null))
        assertEquals("Shir Hashirim", naming.name("Shir Hashirim", null))
    }
}
