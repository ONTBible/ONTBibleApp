package com.labibleont.ont.designsystem

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Toute feuille de l'app passe par `ONTModalSheet`.
 *
 * Un `ModalBottomSheet` posé directement, sans couleur de contenu, rend les
 * icônes de la barre d'état noires sur le thème nuit (24 décembre 2026) — et
 * rien ne le signale, puisque la feuille s'affiche par ailleurs très bien.
 * Cette épreuve lit les sources : c'est le seul endroit où l'oubli se voit
 * avant qu'un lecteur le voie.
 */
class FeuillesTest {

    // Les tests d'un module tournent dans son dossier : les voisins sont à côté.
    private val racine = File("..").canonicalFile

    private val sources = listOf("app", "ontfeatures", "ontdesignsystem")
        .map { File(racine, "$it/src/main") }

    @Test
    fun `aucune feuille ne contourne ONTModalSheet`() {
        assertTrue("les sources ne sont pas où l'épreuve les cherche : $racine", sources.all { it.isDirectory })
        val fautifs = sources.flatMap { dossier ->
            dossier.walkTopDown()
                .filter { it.extension == "kt" && it.name != "ONTModalSheet.kt" }
                .filter { fichier -> Regex("""\bModalBottomSheet\s*\(""").containsMatchIn(fichier.readText()) }
                .map { it.relativeTo(racine).path }
                .toList()
        }
        assertEquals("ces fichiers posent un ModalBottomSheet sans passer par ONTModalSheet", emptyList<String>(), fautifs)
    }

    @Test
    fun `l epreuve voit une feuille quand il y en a une`() {
        // Le témoin : ONTModalSheet en contient une, l'instrument doit la voir.
        val temoin = File(racine, "ontdesignsystem/src/main/kotlin/com/labibleont/ont/designsystem/components/ONTModalSheet.kt")
        assertTrue(Regex("""\bModalBottomSheet\s*\(""").containsMatchIn(temoin.readText()))
    }
}
