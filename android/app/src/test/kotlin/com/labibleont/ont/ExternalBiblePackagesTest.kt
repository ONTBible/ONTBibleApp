package com.labibleont.ont

import com.labibleont.ont.kit.reader.ExternalBible
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/** Un paquet non déclaré est invisible depuis Android 11 : l'app paraîtrait absente sans erreur. */
class ExternalBiblePackagesTest {

    @Test
    fun `every external Bible is declared in the manifest queries`() {
        val manifest = File("src/main/AndroidManifest.xml").readText()
        val queries = manifest.substringAfter("<queries>").substringBefore("</queries>")
        val declared = Regex("""<package android:name="([^"]+)"""").findAll(queries).map { it.groupValues[1] }.toSet()
        assertEquals(ExternalBible.entries.map { it.packageName }.toSet(), declared)
    }
}
