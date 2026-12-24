package com.labibleont.ont.features.reading

import org.junit.Assert.assertEquals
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
}
