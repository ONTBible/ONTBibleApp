package com.labibleont.ont.designsystem

import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.kit.reader.ReadingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.math.roundToInt

/** Le voile des écrans d'onglet (iOS 9e5a350) : sombre seulement, et la mesure d'iOS. */
class VoileDesEcransTest {

    @Test
    fun `rien sur le parchemin ni sur le clair`() {
        assertNull(ONTColors.screenVeil(ReadingTheme.PARCHMENT))
        assertNull(ONTColors.screenVeil(ReadingTheme.LIGHT))
        assertEquals(ONTColors.background(ReadingTheme.PARCHMENT), ONTColors.screenBackground(ReadingTheme.PARCHMENT))
    }

    /** La mesure d'iOS sur la nuit : (24, 9, 13) devient ≈ (13, 5, 7) avant le grain. */
    @Test
    fun `la nuit voilee rejoint la mesure d iOS`() {
        val c = ONTColors.screenBackground(ReadingTheme.MYSTIQUE)
        val rgb = listOf(c.red, c.green, c.blue).map { (it * 255).roundToInt() }
        assertEquals(listOf(13, 5, 7), rgb)
    }
}
