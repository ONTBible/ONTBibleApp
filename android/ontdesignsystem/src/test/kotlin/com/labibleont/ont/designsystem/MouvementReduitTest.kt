package com.labibleont.ont.designsystem

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * « Supprimer les animations » se lit en un seul endroit :
 * `rememberReducedMotion()`.
 *
 * Il était lu six fois au 24 décembre 2026, chaque écran recopiant les mêmes
 * lignes. Une septième copie ne casserait rien le jour où on l'écrit ; elle
 * casserait le jour où la règle change (iOS câble à la main ce que `withAnimation`
 * ignore, et Android devra peut-être suivre) en oubliant une copie.
 */
class MouvementReduitTest {

    private val racine = File("..").canonicalFile

    private val sources = listOf("app", "ontfeatures", "ontdesignsystem")
        .map { File(racine, "$it/src/main") }

    private val lecture = Regex("""\bANIMATOR_DURATION_SCALE\b""")

    @Test
    fun `le reglage ne se lit que dans rememberReducedMotion`() {
        assertTrue("les sources ne sont pas où l'épreuve les cherche : $racine", sources.all { it.isDirectory })
        val fautifs = sources.flatMap { dossier ->
            dossier.walkTopDown()
                .filter { it.extension == "kt" && it.name != "ReducedMotion.kt" }
                .filter { lecture.containsMatchIn(it.readText()) }
                .map { it.relativeTo(racine).path }
                .toList()
        }
        assertEquals("ces fichiers lisent le réglage sans passer par rememberReducedMotion()", emptyList<String>(), fautifs)
    }

    @Test
    fun `l epreuve voit une lecture quand il y en a une`() {
        val temoin = File(racine, "ontdesignsystem/src/main/kotlin/com/labibleont/ont/designsystem/motion/ReducedMotion.kt")
        assertTrue(lecture.containsMatchIn(temoin.readText()))
    }
}
