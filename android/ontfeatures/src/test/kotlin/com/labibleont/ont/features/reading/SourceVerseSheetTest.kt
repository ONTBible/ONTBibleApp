package com.labibleont.ont.features.reading

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
}
