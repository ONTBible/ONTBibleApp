package com.labibleont.ont.features.lexicon

import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.ShemNature
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.glossary.WordTheme
import com.labibleont.ont.kit.reader.ReadingTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Proxy

/** Les noms par sorte, les noms de YHWH et le thème des mots (#1109). */
class NameFiltersTest {

    private fun term(lemma: String, nature: WordNature = WordNature.WORD, theme: WordTheme? = null, tagged: Boolean = true) = GlossaryEntry(
        lemma = lemma, title = lemma, tagged = tagged, forms = emptyList(), hebrew = null,
        rendering = null, definition = null, taggingNote = null, firstUse = null, sourceSection = null, count = 0,
        bodyCount = 0, glossCount = 0, nature = nature, theme = theme,
    )

    private val kenaan = ShemEntry("kenaan", "Kənaʿan", natures = listOf(ShemNature.PERSON, ShemNature.PEOPLE, ShemNature.PLACE))
    private val noach = ShemEntry("noach", "Noaḥ", natures = listOf(ShemNature.PERSON))
    private val unsaid = ShemEntry("lot", "Lōṭ")

    private val index = LexiconIndex(
        listOf(term("YHWH", WordNature.DIVINE_NAME), term("chesed"), term("dibber", WordNature.VERB, WordTheme.SPEECH)),
        listOf(kenaan, noach, unsaid),
    )

    private inline fun <reified T> neverRead(): T =
        Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ -> error("${method.name} n'a pas à être lu") } as T

    private fun titles(scope: LexiconScope, theme: WordTheme? = null) = index.rows(scope, "", theme = theme).map { it.title }

    @Test
    fun `a name of YHWH is among the names, not among untranslatables nor words`() {
        assertEquals(listOf("Kənaʿan", "Lōṭ", "Noaḥ", "YHWH"), titles(LexiconScope.SHEMOT))
        assertEquals(listOf("YHWH"), titles(LexiconScope.DIVINE_NAMES))
        assertEquals(listOf("chesed", "dibber"), titles(LexiconScope.TAGGED))
        assertEquals(listOf("chesed"), titles(LexiconScope.WORDS))
        assertEquals(listOf("dibber"), titles(LexiconScope.VERBS))
    }

    @Test
    fun `its sheet says Name of YHWH, and it keeps the gold in every theme`() {
        assertEquals(R.string.divine_name, wordLanguageLabel(WordNature.DIVINE_NAME, emptyList()))
        for (theme in ReadingTheme.entries) {
            assertEquals(ONTColors.accent(theme), nameColor(listOf(ShemNature.DIVINE_NAME), theme))
            assertEquals(ONTColors.shem(theme), nameColor(listOf(ShemNature.PERSON), theme))
        }
    }

    @Test
    fun `a name of YHWH also says its language`() {
        val labels = SourceLanguage.entries.map { wordLanguageLabel(WordNature.DIVINE_NAME, listOf(it)) }
        assertFalse(null in labels || R.string.divine_name in labels)
        assertEquals(SourceLanguage.entries.size, labels.toSet().size)
    }

    @Test
    fun `a name of several kinds is under each`() {
        assertEquals(listOf("Kənaʿan", "Noaḥ"), titles(LexiconScope.PERSONS))
        assertEquals(listOf("Kənaʿan"), titles(LexiconScope.PLACES))
        assertEquals(listOf("Kənaʿan"), titles(LexiconScope.PEOPLES))
    }

    @Test
    fun `a figure of a parable has its own filter, apart from persons`() {
        val sower = ShemEntry("semeur", "Semeur", natures = listOfNotNull(ShemNature.of("figure")))
        val withFigure = LexiconIndex(emptyList(), listOf(noach, sower))
        assertEquals(listOf("Semeur"), withFigure.rows(LexiconScope.FIGURES, "").map { it.title })
        assertEquals(listOf("Noaḥ"), withFigure.rows(LexiconScope.PERSONS, "").map { it.title })
    }

    @Test
    fun `an empty name filter hides, Shemot never does`() {
        assertFalse(LexiconScope.MESSENGERS in index.scopes)
        assertTrue(LexiconScope.PLACES in index.scopes)
        assertEquals(
            listOf(LexiconScope.ALL, LexiconScope.TAGGED, LexiconScope.FIXED, LexiconScope.VERBS, LexiconScope.WORDS, LexiconScope.SHEMOT),
            LexiconIndex(emptyList(), listOf(unsaid)).scopes,
        )
    }

    @Test
    fun `the theme narrows the words, and only present themes are offered`() {
        assertEquals(listOf(WordTheme.SPEECH), index.themes)
        assertEquals(listOf("dibber"), titles(LexiconScope.ALL, WordTheme.SPEECH))
    }

    @Test
    fun `show all clears every filter, and names forget the theme`() {
        val model = LexiconModel(neverRead(), neverRead(), neverRead(), neverRead())
        assertFalse(model.isFiltered)
        model.wordTheme = WordTheme.SPEECH
        assertTrue(model.isFiltered)
        model.choose(LexiconScope.PLACES)
        assertNull(model.wordTheme)
        model.languageChoice = LanguageChoice.GREEK
        model.showAll()
        assertFalse(model.isFiltered)
        assertEquals(LexiconScope.ALL, model.portee)
    }

    /** Un mot grec cité dans le texte arrive comme n'importe quel mot d'or (#1176). */
    @Test
    fun `a gold word with a Greek key opens the Greek sheet, even before the index is read`() {
        val model = LexiconModel(neverRead(), neverRead(), neverRead(), neverRead())
        assertTrue(model.isSourceWord("grc-psukhe"))
        assertFalse(model.isSourceWord("qahal"))
        assertFalse(model.isSourceWord("mot-inconnu"))
    }

    @Test
    fun `an unknown kind or theme is ignored, never an error`() {
        assertNull(ShemNature.of("licorne"))
        assertNull(WordTheme.of("licorne"))
        assertEquals(ShemNature.FOREIGN_GOD, ShemNature.of("dieu"))
        assertEquals(WordTheme.TEMPLE_AND_OFFERING, WordTheme.of("Temple et offrande"))
    }
}
