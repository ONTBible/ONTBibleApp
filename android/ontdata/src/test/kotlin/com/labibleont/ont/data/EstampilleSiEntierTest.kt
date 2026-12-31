package com.labibleont.ont.data

import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.bundle.ShemotShelf
import kotlinx.serialization.json.Json
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * L'estampille du corpus ne se pose que sur un manifeste **entièrement** posé.
 *
 * Elle dit « le dossier porte la génération du tant », et
 * `purgerSiLeBundleEstPlusNeuf` la compare au bundle. Posée après un
 * téléchargement partiel, elle était trop neuve : elle empêchait la purge, et
 * un corpus mêlé survivait jusqu'à la synchronisation complète suivante.
 *
 * Corrigé sur iOS après un audit externe le 8 septembre 2026 ; Android posait
 * encore l'estampille dès un seul fichier remplacé, jusqu'au 24 décembre 2026.
 */
class EstampilleSiEntierTest {

    private val json = Json { ignoreUnknownKeys = true }

    private fun entree(nom: String) = """{"chemin":"$nom","empreinte":"e-$nom","octets":1}"""

    private val manifeste = json.decodeFromString<CorpusUpdater.Manifeste>(
        """{"schema":2,"genere":"2026-12-24T10:00:00Z",
        "fichiers":{"plan":${entree("corpus.json")},"shemot":${entree("shemot.json")}},
        "livres":{"bereshit":${entree("books/bereshit.json")},"shemot":${entree("books/shemot.json")}},
        "shemot":{"index":${entree("shemot/index.json")},"parts":{"a":${entree("shemot/a.json")}},
          "languages":{"en":{"index":${entree("shemot/en/index.json")},"parts":{}}}}}""",
    )

    /** Le registre d'une passe où tout est arrivé, en français. */
    private val toutEnFrancais = manifeste.toutPour(emptyList()).associate { (local, e) -> local to e.empreinte }

    @Test
    fun `tout pose a la bonne empreinte vaut entier`() {
        assertTrue(manifeste.entierementPose(toutEnFrancais, languages = emptyList()))
    }

    @Test
    fun `un livre manquant n est pas entier`() {
        // Le cas du défaut : sept livres sur huit sont arrivés.
        assertFalse(manifeste.entierementPose(toutEnFrancais - "books/shemot.json", languages = emptyList()))
    }

    @Test
    fun `un livre d une publication precedente n est pas entier`() {
        // Le registre garde l'empreinte d'avant pour un fichier dont le
        // téléchargement a échoué cette fois-ci.
        val ancien = toutEnFrancais + ("books/shemot.json" to "e-ancien")
        assertFalse(manifeste.entierementPose(ancien, languages = emptyList()))
    }

    @Test
    fun `le fichier entier des shemot n est pas exige quand les parts sont publiees`() {
        // Le manifeste publie encore `fichiers.shemot` pour les versions
        // d'avant ; celle-ci prend les parts, et ne doit pas l'attendre.
        assertFalse(ShemotShelf.ENTIER in toutEnFrancais)
        assertTrue(manifeste.entierementPose(toutEnFrancais, languages = emptyList()))
    }

    @Test
    fun `la langue de l interface est exigee et elle seule`() {
        assertFalse(
            "entier sans l'index anglais, pour un lecteur en anglais",
            manifeste.entierementPose(toutEnFrancais, languages = listOf("en")),
        )
        assertTrue(
            manifeste.entierementPose(toutEnFrancais + ("shemot/en/index.json" to "e-shemot/en/index.json"), languages = listOf("en")),
        )
        // Une langue que le site ne publie pas n'ajoute rien à attendre.
        assertTrue(manifeste.entierementPose(toutEnFrancais, languages = listOf("de")))
    }
}
