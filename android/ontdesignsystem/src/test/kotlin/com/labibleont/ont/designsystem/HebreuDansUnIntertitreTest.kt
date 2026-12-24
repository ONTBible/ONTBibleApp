package com.labibleont.ont.designsystem

import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.kit.reader.ReadingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/**
 * Un intraduisible ou un Shem prend la taille du texte qui l'entoure (iOS #848).
 *
 * Dans un intertitre, `enIntertitre()` change le texte ordinaire en titre ; le
 * terme, lui, gardait la taille du corps et sortait plus petit que les mots
 * autour de lui.
 */
class HebreuDansUnIntertitreTest {

    private val typo = ONTTypography(size = 18f, theme = ReadingTheme.MYSTIQUE)

    @Test
    fun `dans un intertitre le terme et le Shem prennent la taille du titre`() {
        val titre = typo.enIntertitre()
        assertEquals(titre.heading.fontSize, titre.term.fontSize)
        assertEquals(titre.heading.fontSize, titre.shem.fontSize)
    }

    @Test
    fun `dans un sous-titre ils prennent celle du sous-titre`() {
        val sousTitre = typo.enSousTitre()
        assertEquals(sousTitre.subheading.fontSize, sousTitre.term.fontSize)
    }

    @Test
    fun `dans le corps ils gardent la taille du corps`() {
        assertNotEquals(typo.heading.fontSize, typo.term.fontSize)
    }
}
