package com.labibleont.ont.features

import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.features.text.labelRes
import com.labibleont.ont.features.text.noteRes
import com.labibleont.ont.features.text.warningRes
import com.labibleont.ont.kit.corpus.Status
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.search.SearchScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** Les valeurs du domaine trouvent chacune leur texte, et deux valeurs n'en partagent pas un. */
class TexteDInterfaceTest {

    /** Un chantier n'est pas un texte relu : deux avertissements distincts. */
    @Test
    fun `tout statut qui ne fait pas reference a son avertissement, distinct`() {
        val warnings = Status.entries.filter { !it.faitReference }.map { it.warningRes() }
        warnings.forEach { assertNotNull(it) }
        assertEquals(warnings.size, warnings.toSet().size)
        Status.entries.filter { it.faitReference }.forEach { assertNull(it.warningRes()) }
    }

    @Test
    fun `chaque fonte et chaque portee ont leur texte`() {
        assertEquals(ReadingFont.entries.size, ReadingFont.entries.map { it.noteRes() }.toSet().size)
        assertEquals(HebrewFont.entries.size, HebrewFont.entries.map { it.noteRes() }.toSet().size)
        assertEquals(SearchScope.entries.size, SearchScope.entries.map { it.labelRes() }.toSet().size)
    }
}
