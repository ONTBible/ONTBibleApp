package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.ShemNature
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.glossary.WordTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.lang.reflect.Proxy

/** Le nombre écrit sur une pastille est celui que la liste montre ensuite (#1165). */
class LexiconFilterCountsTest {

    private fun term(lemma: String, nature: WordNature, theme: WordTheme? = null, hebrew: String? = null, tagged: Boolean = true) =
        GlossaryEntry(
            lemma = lemma, title = lemma, tagged = tagged, forms = emptyList(), hebrew = hebrew,
            rendering = null, definition = null, taggingNote = null, firstUse = null,
            sourceSection = if (tagged) null else "§2.5", count = 0, bodyCount = 0, glossCount = 0,
            nature = nature, theme = theme,
        )

    private val index = LexiconIndex(
        listOf(
            term("YHWH", WordNature.DIVINE_NAME, hebrew = "יהוה"),
            term("chesed", WordNature.WORD, WordTheme.JUSTICE_AND_FAULT, hebrew = "חֶסֶד"),
            term("dibber", WordNature.VERB, WordTheme.SPEECH, hebrew = "דִּבֵּר"),
            term("yom", WordNature.WORD, WordTheme.TIME_AND_NUMBERS, hebrew = "יוֹם", tagged = false),
        ),
        listOf(
            ShemEntry("kenaan", "Kənaʿan", natures = listOf(ShemNature.PERSON, ShemNature.PLACE)),
            ShemEntry("noach", "Noaḥ", natures = listOf(ShemNature.PERSON)),
        ),
    )

    private val themes = listOf(null) + WordTheme.entries

    @Test
    fun `each count is the length of the list that choice would show`() {
        for (query in listOf("", "ch", "zzz"))
            for (scope in LexiconScope.entries)
                for (language in LanguageChoice.entries)
                    for (theme in themes) {
                        val counts = index.counts(scope, query, language, theme)
                        val case = "$scope $language $theme « $query »"
                        assertEquals(case, index.rows(scope, query, language, theme).size, counts.shown)
                        for (other in LexiconScope.entries) {
                            val kept = theme.takeUnless { other.showsOnlyNames }
                            assertEquals("$case → $other", index.rows(other, query, language, kept).size, counts[other])
                        }
                        for (other in LanguageChoice.entries) {
                            assertEquals("$case → $other", index.rows(scope, query, other, theme).size, counts[other])
                        }
                        for (other in WordTheme.entries) {
                            assertEquals("$case → $other", index.rows(scope, query, language, other).size, counts[other])
                        }
                    }
    }

    private inline fun <reified T> neverRead(): T =
        Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ -> error("${method.name} n'a pas à être lu") } as T

    @Test
    fun `a second touch gives the choice back, and a name scope drops the theme`() {
        val model = LexiconModel(neverRead(), neverRead(), neverRead(), neverRead())
        model.toggle(LexiconScope.VERBS)
        model.toggle(LanguageChoice.GREEK)
        model.toggle(WordTheme.SPEECH)
        model.toggle(LexiconScope.VERBS)
        model.toggle(LanguageChoice.GREEK)
        assertEquals(LexiconScope.ALL, model.portee)
        assertEquals(LanguageChoice.ALL, model.languageChoice)
        model.toggle(LexiconScope.PLACES)
        assertNull(model.wordTheme)
        model.toggle(WordTheme.SPEECH)
        model.toggle(WordTheme.SPEECH)
        assertNull(model.wordTheme)
    }
}
