package com.labibleont.ont.kit

import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.glossary.OccurrenceLevel
import com.labibleont.ont.kit.glossary.onePerVerse
import org.junit.Assert.assertEquals
import org.junit.Test

class OnePerVerseTest {
    private fun at(verse: Int?, level: OccurrenceLevel = OccurrenceLevel.BODY, snippet: String = "a") =
        Occurrence("bereshit", "bereshit-1", verse, "Elohim", level, snippet)

    @Test
    fun `a verse appears once per level`() {
        val kept = listOf(at(1), at(1, snippet = "b"), at(1, OccurrenceLevel.GLOSS), at(2)).onePerVerse()
        assertEquals(3, kept.size)
    }

    @Test
    fun `passages without a verse stay apart`() {
        assertEquals(2, listOf(at(null, snippet = "a"), at(null, snippet = "b")).onePerVerse().size)
    }
}
