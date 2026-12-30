package com.labibleont.ont.features.lexicon

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/** Le titre servi d'abord, sans jamais prendre au mot hébreu le plus large. */
class TitleBesideHebrewTest {

    @Test
    fun `un titre court garde sa largeur et laisse l'hebreu sur une ligne`() {
        assertEquals(300, titleWidthBesideHebrew(total = 1200, gap = 20, titleNatural = 300, hebrewWidestWord = 200))
    }

    /** tirʿatim : un titre japonais plus large que la rangée, trois mots hébreux. */
    @Test
    fun `un titre long prend tout sauf le mot hebreu le plus large`() {
        assertEquals(980, titleWidthBesideHebrew(total = 1200, gap = 20, titleNatural = 3000, hebrewWidestWord = 200))
    }

    @Test
    fun `un hebreu plus large que la rangee ne rend pas une largeur negative`() {
        assertEquals(0, titleWidthBesideHebrew(total = 1200, gap = 20, titleNatural = 500, hebrewWidestWord = 1500))
    }

    @Test
    fun `les trois rangees du lexique passent par cette mise en page`() {
        val tab = File("src/main/kotlin/com/labibleont/ont/features/lexicon/LexiconTab.kt").readText()
        assertEquals(3, Regex("""\bTitleBesideHebrew\(""").findAll(tab).count())
    }
}
