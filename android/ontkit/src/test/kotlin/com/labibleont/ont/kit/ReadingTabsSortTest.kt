package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.ReadingTabs
import org.junit.Assert.assertEquals
import org.junit.Test

/** Les cas de « Dernière ouverture » de `ReadingTabsTests` d'iOS (#1270). */
class ReadingTabsSortTest {

    private data class Three(val tabs: ReadingTabs, val a: String, val b: String, val c: String)

    /** Trois cartes ouvertes dans l'ordre a, b, c. */
    private fun threeInOrder(): Three {
        val (t1, a) = ReadingTabs.initial(0).open("bereshit", "bereshit-1", 1, 1)
        val (t2, b) = t1.open("bereshit", "bereshit-2", 1, 2)
        val (t3, c) = t2.open("shemot", "shemot-3", 1, 3)
        return Three(t3, a, b, c)
    }

    private val ReadingTabs.ids: List<String> get() = current.tabs.map { it.id }

    @Test
    fun `la derniere carte ou l on est entre passe en tete, pas la derniere creee`() {
        val (tabs, a, b, c) = threeInOrder()
        val sorted = tabs.activate(a, 10).arrange(ReadingTabOrder.LAST_OPENED)
        assertEquals(listOf(a, c, b), sorted.ids)
    }

    @Test
    fun `trier par date d ajout, rouvrir une carte ne la fait pas avancer`() {
        val (tabs, a, b, c) = threeInOrder()
        val sorted = tabs.arrange(ReadingTabOrder.DATE_ADDED).activate(a, 10).keepSorted(emptyMap())
        assertEquals(listOf(c, b, a), sorted.ids)
    }

    @Test
    fun `le tri se garde, la carte ouverte ensuite passe devant`() {
        val (tabs, a, b, c) = threeInOrder()
        val sorted = tabs.arrange(ReadingTabOrder.LAST_OPENED).activate(b, 10).keepSorted(emptyMap())
        assertEquals(listOf(b, c, a), sorted.ids)
    }

    @Test
    fun `sans rien choisir, un groupe est trie par derniere ouverture`() {
        val (tabs, a, b, c) = threeInOrder()
        assertEquals(listOf(c, b, a), tabs.keepSorted(emptyMap()).ids)
        assertEquals(ReadingTabOrder.LAST_OPENED, tabs.addGroup("Étude", 4).first.current.order)
    }

    @Test
    fun `lire la carte deja en tete ne change pas sa date, rien de plus a enregistrer`() {
        val tabs = threeInOrder().tabs
        assertEquals(tabs, tabs.follow("shemot", "shemot-3", 1, 50))
    }

    @Test
    fun `la lecture qui suit la carte active la fait passer devant`() {
        val (tabs, a, b, c) = threeInOrder()
        val read = tabs.activate(a, 10).activate(b, 11).follow("bereshit", "bereshit-2", 4, 12)
        assertEquals(listOf(b, a, c), read.keepSorted(emptyMap()).ids)
    }

    @Test
    fun `ranger une carte a la main met fin au tri`() {
        val (tabs, a, b, c) = threeInOrder()
        val moved = tabs.arrange(ReadingTabOrder.LAST_OPENED).move(a, 0).keepSorted(emptyMap())
        assertEquals(ReadingTabOrder.MANUAL, moved.current.order)
        assertEquals(listOf(a, c, b), moved.ids)
    }

    @Test
    fun `reposer une carte a sa place ne met pas fin au tri`() {
        val (tabs, a) = threeInOrder()
        val moved = tabs.arrange(ReadingTabOrder.LAST_OPENED).move(a, 2)
        assertEquals(ReadingTabOrder.LAST_OPENED, moved.current.order)
    }

    @Test
    fun `choisir Manuel laisse les cartes ou elles sont`() {
        val (tabs, a, b, c) = threeInOrder()
        val frozen = tabs.arrange(ReadingTabOrder.LAST_OPENED).arrange(ReadingTabOrder.MANUAL)
            .activate(a, 10).keepSorted(emptyMap())
        assertEquals(listOf(c, b, a), frozen.ids)
    }

    @Test
    fun `sans la place des livres, l ordre du canon attend au lieu de melanger`() {
        val (tabs, a, b, c) = threeInOrder()
        val waiting = tabs.arrange(ReadingTabOrder.CANON)
        assertEquals(listOf(a, b, c), waiting.ids)
        assertEquals(listOf(c, a, b), waiting.keepSorted(mapOf("shemot" to 0, "bereshit" to 1)).ids)
    }

    @Test
    fun `une copie garde la derniere ouverture de l original`() {
        val (tabs, a) = threeInOrder()
        val (duplicated, copy) = tabs.activate(a, 10).duplicate(a, 20)
        assertEquals(10L, duplicated.current.tabs.first { it.id == copy }.lastOpenedAt)
    }
}
