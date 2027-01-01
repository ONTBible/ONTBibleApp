package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.ReadingTabs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Les cas neufs de `ReadingTabsTests` d'iOS (#636, Récents à la Safari), un pour un. */
class ReadingTabsSafariTest {

    private val t0 = 1_000L

    /** Trois onglets a, b, c dans le principal ; c actif. */
    private fun trois(): Triple<ReadingTabs, List<String>, String> {
        var t = ReadingTabs.initial(t0)
        val ids = listOf("bereshit-1", "shemot-2", "bereshit-3").map { c ->
            val (n, id) = t.open(c.substringBefore('-'), c, null, t0)
            t = n
            id
        }
        return Triple(t, ids, t.current.id)
    }

    private fun tab(id: String, chapitre: String = "x-1", ouvert: Long = t0) =
        ReadingTab(id = id, bookId = chapitre.substringBefore('-'), chapterId = chapitre, verse = null, openedAt = ouvert)

    @Test
    fun `un groupe qui a des onglets en a un actif, l un des siens, repare a la lecture`() {
        val principal = ReadingTabGroup(id = "m", name = "", tabs = listOf(tab("a"), tab("b")), activeTabId = "perdu", createdAt = t0)
        val etude = ReadingTabGroup(id = "s", name = "Étude", tabs = listOf(tab("d")), activeTabId = null, createdAt = t0)
        val r = ReadingTabs.repaired(listOf(principal, etude), "m", t0)
        assertEquals("a", r.groups[0].activeTabId)
        assertEquals("d", r.groups.first { it.id == "s" }.activeTabId)
    }

    @Test
    fun `fermer une selection garde le reste, et l actif ferme passe la main au premier`() {
        val (t, ids, _) = trois()
        val (a, b, c) = ids
        val r = t.activate(c, t0).close(setOf(b, c))
        assertEquals(listOf(a), r.current.tabs.map { it.id })
        assertEquals(a, r.current.activeTabId)
    }

    @Test
    fun `fermer les autres epargne les epingles`() {
        val (t, ids, _) = trois()
        val (a, b, _) = ids
        val r = t.setPinned(a, true).closeOthers(b)
        assertEquals(listOf(a, b), r.current.tabs.map { it.id })
        assertEquals(b, r.current.activeTabId)
    }

    @Test
    fun `dupliquer range la copie juste apres, sans changer l actif`() {
        val (t, ids, _) = trois()
        val (a, b, c) = ids
        val (r, copie) = t.duplicate(b, t0)
        assertEquals(listOf(a, b, copie, c), r.current.tabs.map { it.id })
        assertEquals("shemot-2", r.current.tabs[2].chapterId)
        assertEquals(c, r.current.activeTabId)
    }

    @Test
    fun `glisser-deposer, la destination se compte apres le retrait`() {
        val (t, ids, _) = trois()
        val (a, b, c) = ids
        val r1 = t.move(a, 2)
        assertEquals(listOf(b, c, a), r1.current.tabs.map { it.id })
        val r2 = r1.move(a, 0)
        assertEquals(listOf(a, b, c), r2.current.tabs.map { it.id })
        assertEquals(listOf(a, b, c), r2.move(c, 99).current.tabs.map { it.id })
    }

    @Test
    fun `deplacer vers un groupe, ils partent dans leur ordre, et le courant ne change pas`() {
        val (t, ids, principal) = trois()
        val (a, b, c) = ids
        val (t2, etude) = t.addGroup("Étude", t0)
        val r = t2.select(principal).activate(b, t0).move(setOf(c, a), etude!!)
        assertEquals(listOf(b), r.current.tabs.map { it.id })
        assertEquals(b, r.current.activeTabId)
        assertEquals(principal, r.currentGroupId)
        val arrive = r.groups.first { it.id == etude }
        assertEquals(listOf(a, c), arrive.tabs.map { it.id })
        assertEquals(a, arrive.activeTabId)
    }

    @Test
    fun `fermer une selection la cherche dans tous les groupes`() {
        val principal = ReadingTabGroup(id = "m", name = "", tabs = listOf(tab("a"), tab("b"), tab("c")), activeTabId = "a", createdAt = t0)
        val etude = ReadingTabGroup(id = "s", name = "Étude", tabs = listOf(tab("d"), tab("e")), activeTabId = "d", createdAt = t0)
        val r = ReadingTabs.repaired(listOf(principal, etude), "m", t0).close(setOf("b", "d"))
        assertEquals(listOf("a", "c"), r.current.tabs.map { it.id })
        val e = r.groups.first { it.id == "s" }
        assertEquals(listOf("e"), e.tabs.map { it.id })
        assertEquals("e", e.activeTabId)
    }

    @Test
    fun `deplacer une selection prise dans plusieurs groupes, jusque dans le courant`() {
        val principal = ReadingTabGroup(id = "m", name = "", tabs = listOf(tab("a"), tab("b"), tab("c"), tab("d")), activeTabId = "a", createdAt = t0)
        val etude = ReadingTabGroup(id = "s", name = "Étude", tabs = listOf(tab("e")), activeTabId = "e", createdAt = t0)
        val lu = ReadingTabGroup(id = "r", name = "Lu", tabs = listOf(tab("f")), activeTabId = "f", createdAt = t0)
        val r = ReadingTabs.repaired(listOf(principal, etude, lu), "m", t0).move(setOf("f", "a", "d"), "m")
        assertEquals(listOf("a", "b", "c", "d", "f"), r.current.tabs.map { it.id })
        assertEquals("m", r.currentGroupId)
        assertEquals(listOf("e"), r.groups.first { it.id == "s" }.tabs.map { it.id })
        val vide = r.groups.first { it.id == "r" }
        assertTrue(vide.tabs.isEmpty())
        assertNull(vide.activeTabId)
    }

    @Test
    fun `epingler un onglet d un autre groupe que le courant`() {
        val principal = ReadingTabGroup(id = "m", name = "", tabs = listOf(tab("a")), activeTabId = "a", createdAt = t0)
        val etude = ReadingTabGroup(id = "s", name = "Étude", tabs = listOf(tab("d")), activeTabId = "d", createdAt = t0)
        val r = ReadingTabs.repaired(listOf(principal, etude), "m", t0).setPinned("d", true)
        assertTrue(r.groups.first { it.id == "s" }.tabs.first().isPinned)
    }

    @Test
    fun `trier par canon, le livre puis l unite en ordre naturel puis le verset`() {
        val g = ReadingTabGroup(
            id = "m", name = "",
            tabs = listOf(tab("a", "shemot-1"), tab("b", "bereshit-10"), tab("c", "bereshit-2")),
            activeTabId = "a", createdAt = t0,
        )
        val r = ReadingTabs.repaired(listOf(g), "m", t0).arrange(ReadingTabOrder.CANON, mapOf("bereshit" to 0, "shemot" to 1))
        assertEquals(listOf("c", "b", "a"), r.current.tabs.map { it.id })
    }

    @Test
    fun `trier par date d ajout, le plus recent d abord`() {
        val g = ReadingTabGroup(
            id = "m", name = "",
            tabs = listOf(tab("a", ouvert = 1), tab("b", ouvert = 3), tab("c", ouvert = 2)),
            activeTabId = "a", createdAt = t0,
        )
        val r = ReadingTabs.repaired(listOf(g), "m", t0).arrange(ReadingTabOrder.DATE_ADDED)
        assertEquals(listOf("b", "c", "a"), r.current.tabs.map { it.id })
    }

    @Test
    fun `reordonner les groupes garde le principal en tete`() {
        var t = ReadingTabs.initial(t0)
        val main = t.current.id
        val (t1, a) = t.addGroup("A", t0); t = t1
        val (t2, b) = t.addGroup("B", t0); t = t2
        val r1 = t.moveGroups(setOf(2), 1)
        assertEquals(listOf(main, b, a), r1.groups.map { it.id })
        assertEquals(main, r1.moveGroups(setOf(2), 0).groups.first().id)
    }
}
