package com.labibleont.ont.features.reading

import androidx.compose.ui.unit.LayoutDirection
import com.labibleont.ont.kit.sources.SourceLanguage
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

    /** Décision d'iOS du 24/12/26 : la direction suit la langue du témoin. */
    @Test
    fun laDirectionSuitLaLangueDuTemoin() {
        for (code in listOf("he", "syr", "arc")) {
            assertEquals(code, LayoutDirection.Rtl, sourceLayoutDirection(SourceLanguage(code)))
        }
        for (code in listOf("grc", "lat", "gez")) {
            assertEquals(code, LayoutDirection.Ltr, sourceLayoutDirection(SourceLanguage(code)))
        }
        assertEquals(LayoutDirection.Rtl, sourceLayoutDirection(null))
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
        assertEquals(2, Regex("""LocalLayoutDirection provides direction""").findAll(texte).count())
    }
}
