package com.labibleont.ont.kit

import com.labibleont.ont.kit.reader.GroupPaging
import org.junit.Assert.assertEquals
import org.junit.Test

class GroupPagingTest {
    private fun landing(heading: Int, position: Float, velocity: Float = 0f) =
        GroupPaging.landing(heading, position, velocity, count = 3)

    @Test
    fun `released slowly, the nearest group wins`() {
        assertEquals(0, landing(0, 0.49f))
        assertEquals(1, landing(0, 0.51f))
    }

    @Test
    fun `a flick carries a barely moved page`() {
        assertEquals(1, landing(0, 0.05f, velocity = 1f))
        assertEquals(0, landing(1, 0.95f, velocity = -1f))
    }

    @Test
    fun `two quick flicks advance two groups`() {
        assertEquals(2, landing(heading = 1, position = 0.4f, velocity = 1f))
    }

    @Test
    fun `no page exists beyond either end`() {
        assertEquals(2, landing(2, 2f, velocity = 3f))
        assertEquals(0, landing(0, 0f, velocity = -3f))
    }

    private fun pulled(position: Float, velocity: Float = 0f, attracted: Boolean = false) =
        GroupPaging.landing(2, position, velocity, count = 3, isAttracted = attracted, canCreate = true)

    @Test
    fun `the new group catches at 80 percent and lets go below 77`() {
        assertEquals(false, GroupPaging.isAttracted(0.79f, already = false))
        assertEquals(true, GroupPaging.isAttracted(0.8f, already = false))
        assertEquals(true, GroupPaging.isAttracted(0.78f, already = true))
        assertEquals(false, GroupPaging.isAttracted(0.76f, already = true))
    }

    @Test
    fun `released attracted, a group is born`() {
        assertEquals(3, pulled(2.9f, attracted = true))
        assertEquals(2, pulled(2.6f))
    }

    @Test
    fun `only a frank throw reaches the notch`() {
        assertEquals(3, pulled(2.4f, velocity = 2.5f))
        assertEquals(2, pulled(2.2f, velocity = 5f))
        assertEquals(2, pulled(2.4f, velocity = 1f))
        assertEquals(2, pulled(2.9f, velocity = -1f, attracted = true))
    }

    @Test
    fun `nothing is born when creation is not allowed`() {
        assertEquals(2, GroupPaging.landing(2, 2.9f, 3f, count = 3))
    }
}
