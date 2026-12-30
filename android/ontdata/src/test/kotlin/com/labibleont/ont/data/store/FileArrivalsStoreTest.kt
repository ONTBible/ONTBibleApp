package com.labibleont.ont.data.store

import com.labibleont.ont.kit.reader.Arrivals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class FileArrivalsStoreTest {
    @get:Rule
    val folder = TemporaryFolder()

    @Test
    fun `le relevé traverse le disque`() {
        val file = folder.newFolder().resolve("arrivals.json")
        val arrivals = Arrivals(1_000L, mapOf("words" to setOf("a", "b"), "chuqqot" to emptySet()), mapOf("b" to 2_000L))

        FileArrivalsStore(file).save(arrivals)

        assertEquals(arrivals, FileArrivalsStore(file).load())
    }

    @Test
    fun `un fichier illisible repart de zéro`() {
        val file = folder.newFile("arrivals.json").apply { writeText("{ abîmé") }

        assertNull(FileArrivalsStore(file).load())
    }
}
