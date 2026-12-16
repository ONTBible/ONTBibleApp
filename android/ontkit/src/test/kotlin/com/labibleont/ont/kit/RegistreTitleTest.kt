package com.labibleont.ont.kit

import com.labibleont.ont.kit.corpus.Registre
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * « Le français reçu » allumé met le pont **en titre** — décision de Gloire du
 * 10 décembre 2026, portée depuis iOS (#488, `RegistreTitleTests`). Mêmes cas.
 */
class RegistreTitleTest {

    @Test
    fun `allume le francais est en titre et l hebreu dessous`() {
        assertEquals("Genèse", Registre.title("Bereshit", "Genèse", receivedFrench = true))
        assertEquals("Bereshit", Registre.subtitle("Bereshit", "Genèse", null, receivedFrench = true))
        assertTrue(Registre.frenchIsTitle("Genèse", receivedFrench = true))
    }

    @Test
    fun `eteint rien ne change`() {
        assertEquals("Machazeh", Registre.title("Machazeh", "Apocalypse", receivedFrench = false))
        assertEquals("le machazeh", Registre.subtitle("Machazeh", "Apocalypse", "le machazeh", receivedFrench = false))
        assertFalse(Registre.frenchIsTitle("Apocalypse", receivedFrench = false))
    }

    @Test
    fun `sans pont l hebreu reste en titre meme allume`() {
        assertEquals("Chazon Ezra", Registre.title("Chazon Ezra", " ", receivedFrench = true))
        assertFalse(Registre.frenchIsTitle(null, receivedFrench = true))
    }

    @Test
    fun `une section en titre prend sa majuscule initiale et seulement elle`() {
        assertEquals("L'Ancienne Alliance", Registre.title("Kenesset", "l'Ancienne Alliance", receivedFrench = true))
        assertEquals("Les Écrits apocalyptiques", Registre.title("Nistarot", "les Écrits apocalyptiques", receivedFrench = true))
        assertEquals("Kenesset", Registre.subtitle("Kenesset", "l'Ancienne Alliance", "le Rassemblement", receivedFrench = true))
        assertEquals("le Rassemblement", Registre.subtitle("Kenesset", "l'Ancienne Alliance", "le Rassemblement", receivedFrench = false))
    }

    /** « Torah reste Torah » — et la comparaison ignore casse et accents. */
    @Test
    fun `un pont qui redit le nom ONT ne se lit pas deux fois`() {
        assertEquals("Torah", Registre.title("Torah", "Torah", receivedFrench = true))
        assertNull(Registre.subtitle("Torah", "Torah", "la Fondation", receivedFrench = true))
        assertNull(Registre.subtitle("Torah", "tôrah", "la Fondation", receivedFrench = true))
        assertEquals("la Fondation", Registre.subtitle("Torah", "Torah", "la Fondation", receivedFrench = false))
    }

    /** Un pont avec un article ne redit pas le nom ONT (iOS `aBridgeWithAnArticleIsNotRepeated`, #679). */
    @Test
    fun `un pont avec un article n'est pas redit`() {
        assertEquals("La Torah", Registre.title("Torah", "la Torah", true))
        assertEquals(null, Registre.subtitle("Torah", "la Torah", "la Fondation", true))
        assertEquals("la Fondation", Registre.subtitle("Torah", "la Torah", "la Fondation", false))
        assertEquals("Besorot", Registre.subtitle("Besorot", "les Évangiles", null, true))
    }
}
