package com.labibleont.ont.designsystem.text

import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.reader.ReadingTheme
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * L'hébreu emportait le grec et ses astérisques (#1129) : ils se lisaient tels
 * quels, dans la fonte hébraïque (iOS `trailingPartReadsAsApparatus`).
 */
class LevelThreeTrailingTest {

    private val typo = ONTTypography(size = 20f, theme = ReadingTheme.entries.first { it.isDark })
    private val nodes = listOf(
        Inline.Translit(
            "matstsāh", "מַצָּה",
            trailing = listOf(Inline.Text(" | "), Inline.Emphasis(listOf(Inline.Text("azumos"))), Inline.Text(" / ἄζυμος")),
        ),
    )

    private fun AnnotatedString.styleOf(word: String): SpanStyle {
        val start = text.indexOf(word)
        return spanStyles.last { it.start <= start && it.end >= start + word.length }.item
    }

    @Test
    fun `the trailing part reads as apparatus`() {
        val rendered = ONTTextRenderer.compose(nodes, typo, showGloss = true, showLevel3 = true)
        assertEquals("(matstsāh / \u2068מַצָּה\u2069 | azumos / ἄζυμος)", rendered.text)
        assertEquals(typo.translit, rendered.styleOf("azumos"))
        assertEquals(typo.apparatus, rendered.styleOf("ἄζυμος"))
    }

    @Test
    fun `it goes out with level three`() {
        assertEquals("", ONTTextRenderer.compose(nodes, typo, showGloss = true, showLevel3 = false).text)
    }
}
