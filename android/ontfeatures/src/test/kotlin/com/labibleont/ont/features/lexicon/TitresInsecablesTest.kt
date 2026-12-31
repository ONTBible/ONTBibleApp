package com.labibleont.ont.features.lexicon

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Les trois titres qui portent une transcription « （…） » la gardent d'un seul
 * tenant à l'écran (pendant d'iOS #1018), et TalkBack lit le titre d'origine.
 *
 * Une garde sur le source, faute d'épreuve d'interface : la mesure de la
 * coupure demande un rendu réel, et la fonction elle-même est éprouvée dans
 * `ontkit` (`UnbrokenTranscriptionTest`).
 */
class TitresInsecablesTest {

    private val dossier = File("src/main/kotlin/com/labibleont/ont/features/lexicon")

    private fun source(nom: String) = File(dossier, nom).readText()

    @Test
    fun `l'en-tete des fiches affiche la transcription insecable et dit l'original`() {
        val s = source("LexiconSheetParts.kt")
        assertEquals(1, Regex("""UnbrokenTranscription\.display\(title\)""").findAll(s).count())
        assertEquals(1, Regex("""contentDescription = title\b""").findAll(s).count())
    }

    @Test
    fun `les rangees du lexique affichent la transcription insecable et disent l'original`() {
        val s = source("LexiconTab.kt")
        for (titre in listOf("entree.title", "nom.title")) {
            val t = Regex.escape(titre)
            assertEquals(titre, 1, Regex("""UnbrokenTranscription\.display\($t\)""").findAll(s).count())
            assertEquals(titre, 1, Regex("""contentDescription = $t\b""").findAll(s).count())
        }
    }
}
