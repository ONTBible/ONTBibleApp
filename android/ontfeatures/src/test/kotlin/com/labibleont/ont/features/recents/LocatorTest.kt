package com.labibleont.ont.features.recents

import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.ChapterStub
import com.labibleont.ont.kit.corpus.Status
import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.ReferenceStyle
import org.junit.Assert.assertEquals
import org.junit.Test

class LocatorTest {

    private val book = BookOutline(
        id = "bereshit", slot = 1, title = "Bereshit", french = "Genèse", glose = null, hebrew = null,
        groupId = null, empty = false,
        intro = ChapterStub("bereshit-0-intro", 0, "Bereshit", Status.entries.first(), 0, null),
        chapters = emptyList(),
    )

    private fun tab(unit: String, place: Int?) =
        ReadingTab(bookId = "bereshit", chapterId = unit, verse = place, openedAt = 0)

    @Test
    fun `une unite s ecrit avec son verset`() {
        assertEquals(ReferenceStyle.chapterVerse("7", "17"), locator(tab("bereshit-7", 17), book))
    }

    @Test
    fun `la place d une introduction ne s ecrit pas`() {
        assertEquals("", locator(tab("bereshit-0-intro", 14), book))
    }
}
