package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingTabs
import com.labibleont.ont.kit.reader.ReadingTabsRemoval
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Rouvrir ce qu'on vient de fermer dans Récents (#1123, iOS `ReadingTabsRemovalTests`). */
class ReadingTabsRemovalTest {

    /** Trois onglets, celui du milieu en lecture. */
    private fun threeTabs(): Pair<ReadingTabs, List<String>> {
        var tabs = ReadingTabs.initial(0)
        val ids = (1..3).map { n -> tabs.open("b", "b-$n", n, 0).let { (next, id) -> tabs = next; id } }
        return tabs.activate(ids[1], 10) to ids
    }

    private fun removal(before: ReadingTabs, after: ReadingTabs) = ReadingTabsRemoval.between(before, after)!!

    @Test
    fun `a closed tab comes back in its place, and in reading if it was`() {
        val (before, ids) = threeTabs()
        val after = before.close(ids[1])
        val closed = removal(before, after)
        assertEquals(1, closed.closedTabCount)
        assertEquals(before, after.reopen(closed))
    }

    @Test
    fun `closing everything is undone entirely`() {
        val (before, _) = threeTabs()
        val after = before.closeAll()
        assertEquals(3, removal(before, after).closedTabCount)
        assertEquals(before, after.reopen(removal(before, after)))
    }

    @Test
    fun `a selection across two groups comes back in each`() {
        val (three, ids) = threeTabs()
        val (before, other) = three.addGroup("Étude", 0).first.open("c", "c-1", null, 0)
        val after = before.close(setOf(ids[0], ids[2], other))
        assertEquals(3, removal(before, after).closedTabCount)
        assertEquals(before, after.reopen(removal(before, after)))
    }

    @Test
    fun `a deleted group comes back at its rank, with its tabs, and current again`() {
        val (three, _) = threeTabs()
        val (withStudy, study) = three.addGroup("Étude", 0)
        val before = withStudy.open("c", "c-1", null, 0).first.addGroup("Autre", 0).first.select(study!!)
        val after = before.delete(study)
        val deleted = removal(before, after)
        assertTrue(deleted.deletesAGroup)
        assertEquals(before, after.reopen(deleted))
    }

    @Test
    fun `what the reader did meanwhile stays`() {
        val (before, ids) = threeTabs()
        val after = before.close(ids[1])
        val (since, opened) = after.follow("b", "b-9", 4, 0).open("d", "d-1", null, 0)
        val reopened = since.reopen(removal(before, after))
        assertEquals(listOf(ids[0], ids[1], ids[2], opened), reopened.current.tabs.map { it.id })
        assertEquals("b-9", reopened.current.tabs[2].chapterId)
        assertEquals(opened, reopened.current.activeTabId)
    }

    @Test
    fun `undoing twice adds nothing`() {
        val (before, ids) = threeTabs()
        val after = before.close(ids[1])
        val closed = removal(before, after)
        assertEquals(before, after.reopen(closed).reopen(closed))
    }

    @Test
    fun `a gesture without effect has nothing to say`() {
        val (tabs, _) = threeTabs()
        assertNull(ReadingTabsRemoval.between(tabs, tabs))
    }
}
