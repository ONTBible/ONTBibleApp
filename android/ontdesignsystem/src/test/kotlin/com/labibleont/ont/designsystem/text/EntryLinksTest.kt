package com.labibleont.ont.designsystem.text

import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withLink
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class EntryLinksTest {

    @Test
    fun tagNamesItsTarget() {
        assertEquals(CibleDuNiveauTrois.Term("shem"), linkTarget("${ONTTextRenderer.TAG_TERME}/shem"))
        assertEquals(CibleDuNiveauTrois.Shem("tamar"), linkTarget("${ONTTextRenderer.TAG_SHEM}/tamar"))
        assertNull(linkTarget("${ONTTextRenderer.TAG_RENVOI}/shabbat"))
    }

    @Test
    fun aWordWithoutEntryLosesItsLinkAndKeepsItsText() {
        val text = buildAnnotatedString {
            for (lemma in listOf("ruach", "ishto")) {
                withLink(LinkAnnotation.Clickable("${ONTTextRenderer.TAG_TERME}/$lemma") {}) { append(lemma) }
            }
        }
        val kept = text.keepingLinksThatOpen(
            EntryLinks(onTerm = {}, onShem = {}, opens = { it == CibleDuNiveauTrois.Term("ruach") }),
        )

        assertEquals(text.text, kept.text)
        assertEquals(listOf(0 to 5), kept.getLinkAnnotations(0, kept.length).map { it.start to it.end })
    }
}
