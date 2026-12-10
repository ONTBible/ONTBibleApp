package com.labibleont.ont.features

import java.io.File
import java.text.Normalizer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Le nom de l'app, dans les sept langues — vérifié **au point de code**.
 *
 * ## Pourquoi une épreuve pour sept chaînes
 *
 * Parce que l'une d'elles ne se vérifie pas à l'œil. En hébreu, « התנ״ך » porte
 * un **gershayim** (U+05F4) : un seul caractère, qui ressemble trait pour trait
 * à un guillemet droit `"` ou à deux apostrophes `''`. Un copier-coller, un
 * éditeur qui « corrige » la typographie, et le nom affiché sous l'icône devient
 * une faute que personne ne voit — sauf un lecteur hébraïsant.
 *
 * La table vient de Gloire, le 10 décembre 2026 : « Bible » se traduit, « ONT »
 * reste. Elle est recopiée ici **en points de code** et non en clair, pour que
 * l'épreuve ne partage pas la faute qu'elle cherche.
 */
class NomDeLAppTest {

    private val res = File("src/main/res")

    private fun nom(dossier: String): String {
        val xml = File(res, "$dossier/nom.xml").readText()
        return Regex("""name="app_name">([^<]*)<""").find(xml)?.groupValues?.get(1)
            ?: error("$dossier/nom.xml ne déclare pas app_name")
    }

    @Test
    fun `l instrument lit bien les fichiers`() {
        // Le témoin : un dossier de ressources introuvable rendrait toutes les
        // comparaisons fausses — mais par une exception, pas par un vert.
        assertTrue("le dossier res doit exister : ${res.absolutePath}", res.isDirectory)
    }

    @Test
    fun `les sept noms sont ceux que Gloire a tranches`() {
        val attendus = mapOf(
            "values" to "ONT Bible",
            "values-fr" to "La Bible ONT",
            "values-ja" to "ONT聖書",
            "values-de" to "ONT-Bibel",
            "values-es" to "La Biblia ONT",
            "values-iw" to "התנ״ך ONT",
            "values-b+zh+Hans" to "ONT圣经",
        )
        for ((dossier, attendu) in attendus) {
            assertEquals("le nom en $dossier", attendu, nom(dossier))
        }
    }

    @Test
    fun `l hebreu porte un gershayim et non un guillemet`() {
        val hebreu = nom("values-iw")
        assertTrue("le gershayim U+05F4 doit être là", '״' in hebreu)
        assertFalse("un guillemet droit a remplacé le gershayim", '"' in hebreu)
        assertFalse("une apostrophe a remplacé le gershayim", '\'' in hebreu || '’' in hebreu)
        assertTrue("le nom doit être en NFC", Normalizer.isNormalized(hebreu, Normalizer.Form.NFC))
    }

    /**
     * Une seule source : le module `app` ne redéclare pas le nom. Sinon la
     * fusion des ressources prendrait le sien, et la traduction ne se verrait
     * jamais sous l'icône.
     */
    @Test
    fun `le module app ne redeclare pas le nom`() {
        val app = File("../app/src/main/res/values")
        assertTrue("le dossier de app doit exister", app.isDirectory)
        val redeclare = app.listFiles().orEmpty().filter { "name=\"app_name\"" in it.readText() }
        assertTrue("app_name redéclaré dans : ${redeclare.map { it.name }}", redeclare.isEmpty())
    }
}
