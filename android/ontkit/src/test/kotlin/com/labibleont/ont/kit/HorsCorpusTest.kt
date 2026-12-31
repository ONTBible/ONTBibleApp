package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Gloses et niveau 3 ne valent que pour le corpus (iOS #751). */
class HorsCorpusTest {

    @Test
    fun `hors corpus, gloses et hebreu restent visibles malgre les reglages`() {
        val eteints = ReadingPreferences(showGloss = false, showLevel3 = false)
        val force = eteints.horsCorpus()
        assertTrue(force.showGloss)
        assertTrue(force.showLevel3)
    }

    @Test
    fun `le reste des reglages passe tel quel`() {
        val p = ReadingPreferences(showGloss = false, textSize = 23.0)
        assertEquals(p.textSize, p.horsCorpus().textSize, 0.0)
    }
}
