package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.RecentsShelf
import com.labibleont.ont.kit.reader.ReadingTabs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RecentsShelfTest {
    private val tabs = ReadingTabs.initial(0)
        .follow("bereshit", "bereshit-1", 1, 1)
        .followChuqqah("first", null, 2)
        .followChuqqah("second", null, 3)

    private fun ReadingTabs.reading(shelf: RecentsShelf) = shelf.tabInReading(current)

    @Test
    fun `chaque côté ne tient que les siennes`() {
        assertEquals(listOf("bereshit"), tabs.current.tabs.filter(RecentsShelf.CORPUS::holds).map { it.bookId })
        assertEquals(listOf("first", "second"), tabs.current.tabs.filter(RecentsShelf.CHUQQOT::holds).map { it.chuqqahId })
    }

    @Test
    fun `la ḥuqqah en lecture est la dernière ouverte`() {
        assertEquals("second", tabs.reading(RecentsShelf.CHUQQOT)?.chuqqahId)
        assertEquals("first", tabs.followChuqqah("first", null, 4).reading(RecentsShelf.CHUQQOT)?.chuqqahId)
        assertEquals("bereshit", tabs.reading(RecentsShelf.CORPUS)?.bookId)
    }

    @Test
    fun `la fermer désigne la précédente`() {
        val second = tabs.reading(RecentsShelf.CHUQQOT)!!.id
        val left = tabs.close(second)
        assertEquals("first", left.reading(RecentsShelf.CHUQQOT)?.chuqqahId)
        assertNull(left.close(left.reading(RecentsShelf.CHUQQOT)!!.id).reading(RecentsShelf.CHUQQOT))
    }

    @Test
    fun `fermer les autres épargne le côté qu'on ne voit pas`() {
        val shown = tabs.current.tabs.filter(RecentsShelf.CHUQQOT::holds).map { it.id }.toSet()
        val left = tabs.closeOthers(tabs.reading(RecentsShelf.CHUQQOT)!!.id, shown)
        assertEquals(listOf("bereshit-1", "second"), left.current.tabs.map { it.chapterId })
        assertEquals("bereshit", left.current.activeTab?.bookId)
    }
}
