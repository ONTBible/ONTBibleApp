package com.labibleont.ont.features.lexicon

import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Inline
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EntryHeadingsTest {

    private val theName = listOf(Inline.Text("Le "), Inline.Term("Shém", "shem"))

    @Test
    fun recurringHeadingIsRecognisedWithEitherApostrophe() {
        assertEquals(R.string.entry_heading_how_we_know, recurringHeading(listOf(Inline.Text("D'où nous le savons"))))
        assertEquals(R.string.entry_heading_how_we_know, recurringHeading(listOf(Inline.Text("D’où nous le savons "))))
    }

    @Test
    fun ownHeadingIsLeftAlone() {
        assertNull(recurringHeading(listOf(Inline.Text("Fils du feu"))))
        assertFalse(isTheNameHeading(listOf(Inline.Text("Le "), Inline.Term("Ruach", "ruach"))))
    }

    @Test
    fun theNameStaysATermWithNothingEmptyAround() {
        assertTrue(isTheNameHeading(theName))
        assertEquals(listOf(Inline.Text("The "), theName[1]), aroundTerm(theName[1], "The %1\$s"))
        assertEquals(listOf(theName[1]), aroundTerm(theName[1], "%1\$s"))
    }
}
