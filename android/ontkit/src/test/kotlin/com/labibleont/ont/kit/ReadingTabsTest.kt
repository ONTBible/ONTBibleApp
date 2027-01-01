package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Les cas de `ReadingTabsTests` d'iOS (#608), un pour un. */
class ReadingTabsTest {

    private val t0 = 1_000L
    private val vide = ReadingTabs.initial(t0)

    @Test
    fun `un resultat ouvre toujours un nouvel onglet, qui devient l actif`() {
        val (t1, a) = vide.open("bereshit", "bereshit-1", 1, t0)
        val (t2, b) = t1.open("bereshit", "bereshit-1", 1, t0)
        assertEquals(listOf(a, b), t2.current.tabs.map { it.id })
        assertEquals(b, t2.current.activeTabId)
    }

    @Test
    fun `la lecture fait suivre l onglet actif, sans en creer un autre`() {
        val (t1, a) = vide.open("bereshit", "bereshit-1", null, t0)
        val t2 = t1.follow("bereshit", "bereshit-2", 7, t0)
        assertEquals(1, t2.current.tabs.size)
        assertEquals(a, t2.current.activeTab?.id)
        assertEquals("bereshit-2", t2.current.activeTab?.chapterId)
        assertEquals(7, t2.current.activeTab?.verse)
    }

    @Test
    fun `sans onglet actif, la lecture en devient un`() {
        val t = vide.follow("shemot", "shemot-3", null, t0)
        assertEquals(1, t.current.tabs.size)
        assertEquals("shemot-3", t.current.activeTab?.chapterId)
    }

    @Test
    fun `fermer l actif designe le suivant, puis le precedent, puis rien`() {
        val (t1, a) = vide.open("x", "x-1", null, t0)
        val (t2, b) = t1.open("x", "x-2", null, t0)
        val (t3, c) = t2.open("x", "x-3", null, t0)
        val t4 = t3.activate(b, 10).close(b)
        assertEquals(c, t4.current.activeTabId)
        val t5 = t4.close(c)
        assertEquals(a, t5.current.activeTabId)
        val t6 = t5.close(a)
        assertNull(t6.current.activeTabId)
        assertTrue(t6.current.tabs.isEmpty())
    }

    @Test
    fun `fermer un autre onglet ne change pas l actif`() {
        val (t1, a) = vide.open("x", "x-1", null, t0)
        val (t2, b) = t1.open("x", "x-2", null, t0)
        assertEquals(b, t2.close(a).current.activeTabId)
    }

    @Test
    fun `un groupe neuf devient le courant, et les resultats y arrivent`() {
        val (t1, _) = vide.open("x", "x-1", null, t0)
        val (t2, g) = t1.addGroup("  Le sheol  ", t0)
        assertEquals(g, t2.current.id)
        assertEquals("Le sheol", t2.current.name)
        assertTrue(t2.current.tabs.isEmpty())
        val (t3, _) = t2.open("x", "x-2", null, t0)
        assertEquals(1, t3.current.tabs.size)
        assertEquals(1, t3.groups.first { it.isMain }.tabs.size)
    }

    @Test
    fun `un nom vide est reserve au groupe principal`() {
        val (t, id) = vide.addGroup("   ", t0)
        assertNull(id)
        assertEquals(1, t.groups.size)
    }

    @Test
    fun `le groupe principal ne se supprime pas, et supprimer le courant y ramene`() {
        val main = vide.current.id
        assertEquals(1, vide.delete(main).groups.size)
        val (t1, g) = vide.addGroup("Autre", t0)
        val t2 = t1.delete(g!!)
        assertEquals(1, t2.groups.size)
        assertEquals(main, t2.current.id)
    }

    @Test
    fun `un fichier dont le groupe courant a disparu se repare a la lecture`() {
        val g = ReadingTabGroup(id = "00000000-0000-0000-0000-000000000001", name = "", createdAt = t0)
        assertEquals(g.id, ReadingTabs.repaired(listOf(g), "disparu", t0).current.id)
    }

    @Test
    fun `un fichier sans groupe retombe sur un principal neuf`() {
        val t = ReadingTabs.repaired(emptyList(), null, t0)
        assertEquals(1, t.groups.size)
        assertTrue(t.current.isMain)
    }
}
