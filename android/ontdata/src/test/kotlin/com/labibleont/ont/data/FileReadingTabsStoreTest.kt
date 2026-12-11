package com.labibleont.ont.data

import com.labibleont.ont.data.store.FileReadingTabsStore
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
}
