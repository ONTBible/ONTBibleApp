package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingTabs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** La carte d'une ḥuqqah dans Récents (`ReadingTabs.follow(chuqqah:)` d'iOS). */
class ReadingTabsChuqqahTest {

    private fun chapterThenHuqqah(): Triple<ReadingTabs, String, String> {
        val (withChapter, chapter) = ReadingTabs.initial(0).open("bereshit", "bereshit-1", 1, 1)
        val tabs = withChapter.followChuqqah("shabbat", null, 2)
        return Triple(tabs, chapter, tabs.current.tabs.last().id)
    }

    @Test
    fun `une huqqah lue a une carte, et la Bible reste active`() {
        val (tabs, chapter, card) = chapterThenHuqqah()
        val reread = tabs.followChuqqah("shabbat", 4, 3)
        assertEquals(listOf(chapter, card), reread.current.tabs.map { it.id })
        assertEquals(chapter, reread.current.activeTabId)
        assertEquals("shabbat", reread.current.tabs.last().chuqqahId)
        assertEquals(4, reread.current.tabs.last().verse)
    }

    @Test
    fun `rouverte avant tout defilement, elle garde sa place`() {
        val (tabs) = chapterThenHuqqah()
        val reopened = tabs.followChuqqah("shabbat", 4, 3).followChuqqah("shabbat", null, 4)
        assertEquals(4, reopened.current.tabs.last().verse)
    }

    @Test
    fun `relue, elle repasse devant`() {
        val (tabs, chapter, card) = chapterThenHuqqah()
        val sorted = tabs.activate(chapter).enterActiveTab(5).followChuqqah("shabbat", null, 6).keepSorted(emptyMap())
        assertEquals(listOf(card, chapter), sorted.current.tabs.map { it.id })
    }

    @Test
    fun `elle ne devient jamais la carte active`() {
        val (tabs, chapter, card) = chapterThenHuqqah()
        assertEquals(chapter, tabs.activate(card).current.activeTabId)
        assertNull(tabs.close(chapter).current.activeTabId)
        assertNull(tabs.close(setOf(chapter)).current.activeTabId)
        assertNull(tabs.closeOthers(card).current.activeTabId)
        val repaired = ReadingTabs.repaired(tabs.close(chapter).groups, null, 7)
        assertNull(repaired.current.activeTabId)
    }

    @Test
    fun `sans autre carte, la lecture en cree une a cote`() {
        val tabs = ReadingTabs.initial(0).followChuqqah("shabbat", null, 1).follow("bereshit", "bereshit-1", 1, 2)
        assertEquals(2, tabs.current.tabs.size)
        assertEquals("bereshit", tabs.current.activeTab?.bookId)
    }

    @Test
    fun `elle ne se duplique pas`() {
        val (tabs, _, card) = chapterThenHuqqah()
        assertEquals(tabs to null, tabs.duplicate(card, 9))
    }

    @Test
    fun `rouvrir ne la double pas, si elle a ete relue entre temps`() {
        val (tabs, _, card) = chapterThenHuqqah()
        val closed = tabs.close(card)
        val removal = com.labibleont.ont.kit.reader.ReadingTabsRemoval.between(tabs, closed)!!
        val reopened = closed.followChuqqah("shabbat", null, 8).reopen(removal)
        assertEquals(1, reopened.current.tabs.count { it.chuqqahId == "shabbat" })
    }
}
