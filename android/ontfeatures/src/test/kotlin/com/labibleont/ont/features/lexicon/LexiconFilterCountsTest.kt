package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.ShemNature
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.glossary.WordTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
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
        newRows = setOf("chesed", "noach").flatMap { listOf(LexiconRow.Term(term(it, WordNature.WORD)).id, LexiconRow.Name(ShemEntry(it, it)).id) }.toSet(),
        glossary = listOf(
            term("YHWH", WordNature.DIVINE_NAME, hebrew = "יהוה"),
            term("chesed", WordNature.WORD, WordTheme.JUSTICE_AND_FAULT, hebrew = "חֶסֶד"),
            term("dibber", WordNature.VERB, WordTheme.SPEECH, hebrew = "דִּבֵּר"),
            term("yom", WordNature.WORD, WordTheme.TIME_AND_NUMBERS, hebrew = "יוֹם", tagged = false),
        ),
        shemot = listOf(
            ShemEntry("kenaan", "Kənaʿan", natures = listOf(ShemNature.PERSON, ShemNature.PLACE)),
            ShemEntry("noach", "Noaḥ", natures = listOf(ShemNature.PERSON)),
        ),
    )

    private val themes = listOf(null) + WordTheme.entries

    @Test
    fun `each count is the length of the list that choice would show`() {
        for (onlyNew in listOf(false, true))
            for (query in listOf("", "ch", "zzz"))
                for (scope in LexiconScope.entries)
                    for (language in LanguageChoice.entries)
                        for (theme in themes) check(scope, query, language, theme, onlyNew)
    }

    private fun check(scope: LexiconScope, query: String, language: LanguageChoice, theme: WordTheme?, onlyNew: Boolean) {
        fun size(s: LexiconScope = scope, l: LanguageChoice = language, t: WordTheme? = theme, n: Boolean = onlyNew) =
            index.rows(s, query, l, t, n).size
        val counts = index.counts(scope, query, language, theme, onlyNew)
        val case = "$scope $language $theme « $query » $onlyNew"
        assertEquals(case, size(), counts.shown)
        assertEquals("$case → nouvelles", size(n = true), counts.new)
        for (other in LexiconScope.entries) {
            val kept = theme.takeUnless { other.showsOnlyNames }
            assertEquals("$case → $other", size(s = other, t = kept), counts[other])
        }
        for (other in LanguageChoice.entries) assertEquals("$case → $other", size(l = other), counts[other])
        for (other in WordTheme.entries) assertEquals("$case → $other", size(t = other), counts[other])
    }

    @Test
    fun `new entries are the ones that arrived, under every other filter`() {
        assertEquals(listOf("chesed", "Noaḥ"), index.rows(LexiconScope.ALL, "", onlyNew = true).map { it.title })
        assertEquals(listOf("Noaḥ"), index.rows(LexiconScope.PERSONS, "", onlyNew = true).map { it.title })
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
        model.toggleNew()
        assertTrue(model.isFiltered)
        model.showAll()
        assertFalse(model.onlyNew)
    }
}
