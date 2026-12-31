package com.labibleont.ont

import com.labibleont.ont.features.you.ReleaseNotes
import org.junit.Assert.assertNotNull
import org.junit.Test

/**
 * Le mois où l'on livre une version sans ses nouveautés, c'est ici que cela se
 * voit, et non chez les lecteurs (#1195).
 */
class ReleaseNotesOfThisVersionTest {
    @Test
    fun `la version en cours a ses nouveautés`() {
        assertNotNull("version ${BuildConfig.VERSION_NAME}", ReleaseNotes.of(BuildConfig.VERSION_NAME))
    }
}
