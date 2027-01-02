package com.labibleont.ont.designsystem.text

import com.labibleont.ont.kit.corpus.Inline
import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull

class ProseTableTest {
    private fun cell(text: String): List<Inline> = listOf(Inline.Text(text))

    private val headers = listOf(cell("mot"), cell("sens"), cell("emplois"))
    private val row = listOf(cell("lèvre"), cell("bord"), cell("175"))

    @Test
    fun `each answer is labelled with its own column header`() {
        assertEquals(cell("sens"), columnLabel(headers, row, 1))
        assertEquals(cell("emplois"), columnLabel(headers, row, 2))
    }

    @Test
    fun `a single answer reads by itself`() {
        assertNull(columnLabel(headers, row.take(2), 1))
    }

    @Test
    fun `a missing or empty header gives no label`() {
        assertNull(columnLabel(headers.take(2), row, 2))
        assertNull(columnLabel(listOf(cell("mot"), emptyList(), cell("emplois")), row, 1))
    }
}
