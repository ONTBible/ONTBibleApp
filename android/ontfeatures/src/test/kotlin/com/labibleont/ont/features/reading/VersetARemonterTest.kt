package com.labibleont.ont.features.reading

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Quand la page remonte le verset choisi au-dessus de la carte (iOS #769, #1032). */
class VersetARemonterTest {

    @Test
    fun `une premiere selection remonte son premier verset`() {
        assertEquals(5, versetARemonter(emptySet(), setOf(5)))
        // Un lien partagé désigne parfois trois versets d'un coup.
        assertEquals(3, versetARemonter(emptySet(), setOf(7, 3, 5)))
    }

    @Test
    fun `une selection revenue a un seul verset remonte celui qui reste`() {
        assertEquals(6, versetARemonter(setOf(5, 6), setOf(6)))
        assertEquals(9, versetARemonter(setOf(2, 5, 9), setOf(9)))
    }

    @Test
    fun `etendre ou reduire a plusieurs ne fait pas sauter la page`() {
        assertNull(versetARemonter(setOf(5), setOf(5, 6)))
        assertNull(versetARemonter(setOf(2, 5, 9), setOf(5, 9)))
        assertNull(versetARemonter(setOf(5), emptySet()))
    }
}
