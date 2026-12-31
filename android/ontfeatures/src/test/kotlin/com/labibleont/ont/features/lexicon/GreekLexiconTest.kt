package com.labibleont.ont.features.lexicon

import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.GreekForm
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.glossary.WordNature
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Le lexique grec dans l'onglet : filtres, langues, recherche, étiquettes (#1063, #1064). */
class GreekLexiconTest {

    private fun term(
        lemma: String,
        tagged: Boolean = false,
        nature: WordNature = WordNature.WORD,
        language: SourceLanguage = SourceLanguage.HEBREW,
    ) = GlossaryEntry(
        lemma = lemma, title = lemma, tagged = tagged, forms = emptyList(), hebrew = null,
        rendering = null, definition = null, taggingNote = null, firstUse = null, sourceSection = null, count = 0,
        bodyCount = 0, glossCount = 0, language = language, nature = nature,
    )

    private fun greek(key: String, title: String, form: String, nature: WordNature = WordNature.WORD, forms: List<String> = emptyList()) =
        SourceLexiconEntry(key, title, form, SourceLanguage.GREEK, nature, greekForms = forms)

    private val kefa = ShemEntry("kefa", "Kefaʾ", language = SourceLanguage.ARAMAIC, greek = listOf(GreekForm("G4074", "Πέτρος")))
    private val barnabas = ShemEntry("barnabas", "Barnabas", language = SourceLanguage.GREEK, greek = listOf(GreekForm("G921", "Βαρνάβας")))
    private val yaaqov = ShemEntry("yaaqov", "Yaʿaqov", hebrew = "יַעֲקֹב", greek = listOf(GreekForm(null, "Ἰάκωβος")))
    private val noach = ShemEntry("noach", "Noaḥ", hebrew = "נֹחַ")

    private val index = LexiconIndex(
        glossary = listOf(
            term("yom"),
            term("bara", nature = WordNature.VERB),
            term("qahal", tagged = true, nature = WordNature.WORD_AND_VERB),
            term("bar", language = SourceLanguage.ARAMAIC),
        ),
        shemot = listOf(kefa, barnabas, yaaqov, noach),
        sourceWords = listOf(
            greek("grc-pou", "pou", "ποῦ"),
            greek("grc-pou-2", "pou", "πού"),
            greek("grc-lego", "legō", "λέγω", WordNature.VERB, forms = listOf("εἶπεν")),
        ),
    )

    private fun titles(scope: LexiconScope, language: LanguageChoice = LanguageChoice.ALL, query: String = "") =
        index.rows(scope, query, language).map { it.title }

    @Test
    fun `All mixes the three kinds by title`() {
        assertEquals(
            listOf("bar", "bara", "Barnabas", "Kefaʾ", "legō", "Noaḥ", "pou", "pou", "qahal", "Yaʿaqov", "yom"),
            titles(LexiconScope.ALL),
        )
    }

    @Test
    fun `two greek words sharing a title keep distinct row ids`() {
        val ids = index.rows(LexiconScope.ALL, "").map { it.id }
        assertEquals(ids.size, ids.toSet().size)
    }

    @Test
    fun `verbs and words take hebrew and greek, never a name, and qahal is in both`() {
        assertEquals(listOf("bara", "legō", "qahal"), titles(LexiconScope.VERBS))
        assertEquals(listOf("bar", "pou", "pou", "qahal", "yom"), titles(LexiconScope.WORDS))
    }

    @Test
    fun `a greek word is never untranslatable nor fixed vocabulary`() {
        assertEquals(listOf("qahal"), titles(LexiconScope.TAGGED))
        assertTrue(titles(LexiconScope.FIXED).isEmpty())
    }

    @Test
    fun `the language combines with the filter, and a name of two languages is in both`() {
        assertEquals(listOf("legō"), titles(LexiconScope.VERBS, LanguageChoice.GREEK))
        assertEquals(listOf("Barnabas", "Kefaʾ", "Yaʿaqov"), titles(LexiconScope.SHEMOT, LanguageChoice.GREEK))
        assertEquals(listOf("Kefaʾ"), titles(LexiconScope.SHEMOT, LanguageChoice.ARAMAIC))
        assertEquals(listOf("Noaḥ", "Yaʿaqov"), titles(LexiconScope.SHEMOT, LanguageChoice.HEBREW))
    }

    @Test
    fun `greek is found without its accents, by an inflected form, and through a name`() {
        assertEquals(listOf("legō"), titles(LexiconScope.ALL, query = "λεγω"))
        assertEquals(listOf("legō"), titles(LexiconScope.ALL, query = "ειπεν"))
        assertEquals(listOf("Kefaʾ"), titles(LexiconScope.ALL, query = "πετρος"))
    }

    @Test
    fun `a name says the languages the text writes it in`() {
        assertEquals(R.string.name_aramaic_and_greek, nameLanguageLabel(kefa.languages))
        assertEquals(R.string.name_greek, nameLanguageLabel(barnabas.languages))
        assertEquals(R.string.name_hebrew_and_greek, nameLanguageLabel(yaaqov.languages))
        assertEquals(R.string.name_hebrew, nameLanguageLabel(noach.languages))
        assertEquals(R.string.name_aramaic, nameLanguageLabel(listOf(SourceLanguage.ARAMAIC)))
        assertEquals(R.string.name_slavonic, nameLanguageLabel(listOf(SourceLanguage.SLAVONIC)))
    }

    @Test
    fun `each nature and language has its own phrase`() {
        val labels = SourceLanguage.entries.flatMap { l -> (WordNature.entries - WordNature.DIVINE_NAME).map { wordLanguageLabel(it, listOf(l)) } }
        // Neuf, et un seul pour le slavon : aucun verbe ne nous vient par lui.
        assertEquals(10, labels.toSet().size)
    }

    @Test
    fun `an entry that shows no form and declares no language says none, and no language filter keeps it`() {
        val blindMan = ShemEntry("aveugle", "L'aveugle de naissance")
        assertEquals(null, nameLanguageLabel(blindMan.languages))
        val latin = term("praetorium")
        assertEquals(null, wordLanguageLabel(latin.nature, latin.languages))

        val index = LexiconIndex(listOf(latin), listOf(blindMan))
        assertEquals(2, index.rows(LexiconScope.ALL, "").size)
        assertTrue(index.rows(LexiconScope.ALL, "", LanguageChoice.HEBREW).isEmpty())
    }

    @Test
    fun `an entry known only by its greek says greek, and is found by it`() {
        val agora = term("agora").copy(greek = listOf(GreekForm("G58", "ἀγορά")))
        assertEquals(R.string.word_greek, wordLanguageLabel(agora.nature, agora.languages))
        val name = ShemEntry("klopas", "Klopas", greek = listOf(GreekForm("G2832", "Κλωπᾶς")))
        assertEquals(R.string.name_greek, nameLanguageLabel(name.languages))

        val index = LexiconIndex(listOf(agora), listOf(name))
        assertEquals(listOf("agora", "Klopas"), index.rows(LexiconScope.ALL, "", LanguageChoice.GREEK).map { it.title })
        assertEquals(listOf("agora"), index.rows(LexiconScope.ALL, "αγορα").map { it.title })
    }

    @Test
    fun `the wire codes read as iOS reads them`() {
        assertEquals(listOf(SourceLanguage.HEBREW, SourceLanguage.ARAMAIC, SourceLanguage.GREEK, SourceLanguage.HEBREW), listOf(null, "arc", "grc", "xyz").map(SourceLanguage::of))
        assertEquals(listOf(WordNature.WORD, WordNature.VERB, WordNature.WORD_AND_VERB, WordNature.WORD), listOf(null, "verbe", "mot et verbe", "xyz").map(WordNature::of))
    }
}
