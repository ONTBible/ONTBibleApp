package com.labibleont.ont.features.reading

import androidx.compose.ui.unit.LayoutDirection
import com.labibleont.ont.kit.sources.SourceLanguage
import com.labibleont.ont.kit.sources.SourceVerse
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Les deux décisions de présentation de la feuille du verset d'origine. */
class SourceVerseSheetTest {

    @Test
    fun leNomDuTemoinGardeSaPremierePart() {
        // iOS `TemoinAffiche.court` : le nom du manifeste est une attribution.
        assertEquals(
            "Westminster Leningrad Codex",
            shortWitnessName("Westminster Leningrad Codex + Open Scriptures Hebrew Bible"),
        )
        assertEquals("Maṣḥafa Henok", shortWitnessName("Maṣḥafa Henok — le guèze de Dillmann"))
        assertEquals("SBLGNT", shortWitnessName("SBLGNT"))
    }

    @Test
    fun unPasHorsDeLUniteNeBougePas() {
        assertEquals(1, stepVerse(0, +1, 46))
        assertEquals(0, stepVerse(0, -1, 46))
        assertEquals(45, stepVerse(45, +1, 46))
        assertEquals(44, stepVerse(45, -1, 46))
        assertEquals(0, stepVerse(0, +1, 1))
    }

    /** #957, règle commune avec iOS : une cible sans fiche n'est pas une fiche vide. */
    @Test
    fun uneCibleSansFicheNEstPasUneFicheVide() {
        assertEquals(EmptyCardMessage.NO_ENTRY, emptyCardMessage(EntryLookup.Missing))
        assertEquals(
            EmptyCardMessage.NO_DEFINITION,
            emptyCardMessage(EntryLookup.Found(WordEntry("noaḥ", null, emptyList()))),
        )
        assertEquals(EmptyCardMessage.LOADING, emptyCardMessage(EntryLookup.Pending))
    }

    @Test
    fun uneFicheQuiADesBlocsNAppelleAucunMessage() {
        val bloc = com.labibleont.ont.kit.corpus.Block.Paragraph(emptyList())
        assertNull(emptyCardMessage(EntryLookup.Found(WordEntry("bāřāʾ", null, listOf(bloc)))))
    }

    /** Décision d'iOS du 24/12/26, forme d'iOS #1008 : l'écriture suit la langue du témoin. */
    @Test
    fun lEcritureSuitLaLangueDuTemoin() {
        for (code in listOf("he", "hbo", "arc")) {
            assertEquals(code, SourceScript(LayoutDirection.Rtl, usesHebrewFace = true), SourceScript.of(SourceLanguage(code)))
        }
        // Le syriaque court vers la gauche, mais la police hébraïque ne le porte pas.
        assertEquals(SourceScript(LayoutDirection.Rtl, usesHebrewFace = false), SourceScript.of(SourceLanguage("syr")))
        for (code in listOf("grc", "lat", "gez", "xx")) {
            assertEquals(code, SourceScript(LayoutDirection.Ltr, usesHebrewFace = false), SourceScript.of(SourceLanguage(code)))
        }
        assertEquals(SourceScript(LayoutDirection.Rtl, usesHebrewFace = true), SourceScript.of(null))
    }

    /**
     * La feuille ne pose plus de droite-à-gauche en dur : les deux sites
     * l'imposaient à tout témoin, grec et guèze compris.
     */
    @Test
    fun laFeuilleNImposePlusLaDroiteAGauche() {
        val source = File("src/main/kotlin/com/labibleont/ont/features/reading/SourceVerseSheet.kt")
        assertTrue("témoin : le fichier doit exister depuis ${File(".").absolutePath}", source.isFile)
        val texte = source.readText()
        assertFalse(texte.contains("provides LayoutDirection.Rtl"))
        assertEquals(2, Regex("""LocalLayoutDirection provides script\.direction""").findAll(texte).count())
    }

    /**
     * Le choix du témoin est un groupe de boutons connectés (refonte #788) :
     * une rangée de `FilterChip` ne passe pas à la ligne, et trois témoins en
     * texte agrandi pouvaient sortir de l'écran.
     */
    @Test
    fun witnessChoiceWrapsWhenTooWide() {
        val source = File("src/main/kotlin/com/labibleont/ont/features/reading/SourceVerseSheet.kt")
        assertTrue("témoin : le fichier doit exister depuis ${File(".").absolutePath}", source.isFile)
        val texte = source.readText()
        assertFalse(texte.contains("FilterChip("))
        assertEquals(1, Regex("""ONTConnectedChoice\(\s*options = witnesses""").findAll(texte).count())
    }

    @Test
    fun `la feuille s'ouvre sur le témoin qui répond au verset, et tait ceux qui ignorent l'unité`() {
        val offered = offeredWitnesses(
            listOf("silent" to verses("", ""), "late" to verses("", "beta"), "full" to verses("alpha", "beta")),
        )

        assertEquals(listOf("late", "full"), offered.map { it.first })
        assertEquals(1, initialWitness(offered.map { it.second }, rank = 0))
        assertEquals(0, initialWitness(offered.map { it.second }, rank = 1))
    }

    @Test
    fun `quand aucun témoin ne couvre l'unité, ils restent tous nommés`() {
        assertEquals(1, offeredWitnesses(listOf("silent" to verses(""))).size)
    }

    @Test
    fun `un fragment porte son nom, et non un numéro de chapitre`() {
        assertEquals("Scroll A, fragment 9 · Example", namedBlock("Scroll A, fragment 9", "Example"))
        assertEquals("Scroll A, fragment 9", namedBlock("Scroll A, fragment 9", null))
    }

    private fun verses(vararg texts: String) = texts.mapIndexed { i, text -> SourceVerse(rank = i, number = i + 1, text = text) }
}
