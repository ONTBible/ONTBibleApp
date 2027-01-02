package com.labibleont.ont.data

import com.labibleont.ont.data.store.FileReadingTabsStore
import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.ReadingTabs
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FileReadingTabsStoreTest {

    private fun fichier(): File = Files.createTempDirectory("recents").toFile().resolve("recents.json")

    @Test
    fun `aller-retour par le disque`() {
        val f = fichier()
        val (t1, _) = ReadingTabs.initial(1).open("bereshit", "bereshit-1", 3, 2)
        val (t2, _) = t1.addGroup("Le sheol", 3)
        FileReadingTabsStore(f).save(t2)
        assertEquals(t2, FileReadingTabsStore(f).tabs)
    }

    @Test
    fun `un fichier illisible repart d un etat neuf, sans planter`() {
        val f = fichier().apply { writeText("{ pas du json") }
        val relu = FileReadingTabsStore(f).tabs
        assertEquals(1, relu.groups.size)
        assertTrue(relu.current.isMain)
        assertTrue(File(f.parentFile, "recents.illisible.json").exists())
    }

    @Test
    fun `un groupe courant disparu se repare a la lecture`() {
        val f = fichier().apply {
            writeText("""{"groups":[{"id":"g1","name":"","tabs":[]}],"currentGroupId":"disparu"}""")
        }
        assertEquals("g1", FileReadingTabsStore(f).tabs.current.id)
    }

    /** Un fichier d'avant l'épinglage se lit : rien n'y est épinglé. */
    @Test
    fun `un fichier d avant l epinglage se lit, rien n y est epingle`() {
        val f = fichier().apply {
            writeText("""{"groups":[{"id":"g1","name":"","tabs":[{"id":"t1","bookId":"x","chapterId":"x-1","openedAt":1}]}],"currentGroupId":"g1"}""")
        }
        val tab = FileReadingTabsStore(f).tabs.current.tabs.single()
        assertTrue(!tab.isPinned)
        assertEquals(null, tab.verse)
    }

    @Test
    fun `l epinglage traverse le disque`() {
        val f = fichier()
        val (t1, id) = ReadingTabs.initial(1).open("x", "x-1", null, 2)
        FileReadingTabsStore(f).save(t1.setPinned(id, true))
        assertTrue(FileReadingTabsStore(f).tabs.current.tabs.single().isPinned)
    }

    @Test
    fun `le tri choisi et la reouverture traversent le disque`() {
        val f = fichier()
        val (t1, a) = ReadingTabs.initial(1).open("x", "x-1", null, 2)
        val (t2, _) = t1.open("x", "x-2", null, 3)
        val sorted = t2.activate(a).enterActiveTab(10).arrange(ReadingTabOrder.DATE_ADDED)
        FileReadingTabsStore(f).save(sorted)
        assertEquals(sorted, FileReadingTabsStore(f).tabs)
    }

    /** Un fichier d'avant le tri, ou un nom de tri inconnu : « Dernière ouverture ». */
    @Test
    fun `un fichier d avant le tri se lit par derniere ouverture`() {
        for (order in listOf("", ""","order":"inconnu"""")) {
            val f = fichier().apply {
                writeText("""{"groups":[{"id":"g1","name":""$order,"tabs":[{"id":"t1","bookId":"x","chapterId":"x-1","openedAt":7}]}],"currentGroupId":"g1"}""")
            }
            val group = FileReadingTabsStore(f).tabs.current
            assertEquals(ReadingTabOrder.LAST_OPENED, group.order)
            assertEquals(7L, group.tabs.single().lastOpenedAt)
        }
    }
}
