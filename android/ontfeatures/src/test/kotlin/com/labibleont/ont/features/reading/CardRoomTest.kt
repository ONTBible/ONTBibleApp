package com.labibleont.ont.features.reading

import org.junit.Assert.assertEquals
import org.junit.Test

/** La place de la carte : ce qui s'en voit encore quand la sélection se vide (#1069). */
class CardRoomTest {

    @Test
    fun `in the middle of a chapter none of the room shows, so nothing moves`() {
        assertEquals(0f, visibleCardRoom(lastItemEnd = null, basePadding = 126f, viewportEnd = 2000, reserved = 500f))
    }

    @Test
    fun `the last item far below the screen leaves no room in sight`() {
        assertEquals(0f, visibleCardRoom(lastItemEnd = 2600, basePadding = 126f, viewportEnd = 2000, reserved = 500f))
    }

    @Test
    fun `at the very end the whole room shows`() {
        // Fin du contenu 1374, marge 126 : la place commence à 1500 et court jusqu'à 2000.
        assertEquals(500f, visibleCardRoom(lastItemEnd = 1374, basePadding = 126f, viewportEnd = 2000, reserved = 500f))
    }

    @Test
    fun `partway, only the part on screen is returned slowly`() {
        assertEquals(200f, visibleCardRoom(lastItemEnd = 1674, basePadding = 126f, viewportEnd = 2000, reserved = 500f))
    }

    @Test
    fun `never more than what was reserved`() {
        assertEquals(0f, visibleCardRoom(lastItemEnd = 1000, basePadding = 126f, viewportEnd = 2000, reserved = 0f))
    }
}
