package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.ShemNature
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.glossary.WordTheme
import com.labibleont.ont.kit.search.SearchEngine

/**
 * Les filtres du lexique, dans l'ordre où ils s'affichent.
 *
 * Le 23/12/26, Gloire a fait de Tout le premier filtre, et celui de
 * l'ouverture (iOS #798). Le 30/12/26, les noms se partagent en six sortes
 * (#1109) : la feuille les réunit sous leur titre, et les mots sous le leur.
 */
public enum class LexiconScope(internal val family: ScopeFamily) {
    ALL(ScopeFamily.EVERYTHING),
    TAGGED(ScopeFamily.VOCABULARY),
    FIXED(ScopeFamily.VOCABULARY),
    VERBS(ScopeFamily.VOCABULARY),
    WORDS(ScopeFamily.VOCABULARY),
    SHEMOT(ScopeFamily.NAMES),
    DIVINE_NAMES(ScopeFamily.NAMES),
    PERSONS(ScopeFamily.NAMES),
    FIGURES(ScopeFamily.NAMES),
    PLACES(ScopeFamily.NAMES),
    PEOPLES(ScopeFamily.NAMES),
    MESSENGERS(ScopeFamily.NAMES),
    FOREIGN_GODS(ScopeFamily.NAMES),
    ;

    /** Un nom n'a pas de thème. */
    internal val showsOnlyNames: Boolean get() = family == ScopeFamily.NAMES

    /**
     * Ceux qui dépendent de ce que le vault écrit dans les fiches : un corpus
     * d'avant #1109 ne dit pas ce que désigne un nom, et « Lieux » y ouvrirait
     * une liste vide.
     */
    internal val appearsOnlyWhenFilled: Boolean get() = showsOnlyNames && this != SHEMOT
}

/** Le nombre de fiches derrière chaque choix, et celui que la liste montre. */
internal class LexiconFilterCounts(
    val shown: Int,
    val new: Int,
    private val scopes: Map<LexiconScope, Int>,
    private val languages: Map<LanguageChoice, Int>,
    private val themes: Map<WordTheme, Int>,
) {
    operator fun get(scope: LexiconScope): Int = scopes[scope] ?: 0
    operator fun get(language: LanguageChoice): Int = languages[language] ?: 0
    operator fun get(theme: WordTheme): Int = themes[theme] ?: 0
}

/** Les filtres d'une même famille, sous un même titre dans la feuille. */
internal enum class ScopeFamily { EVERYTHING, VOCABULARY, NAMES }

/**
 * La langue où le texte écrit la fiche, combinable avec chaque filtre :
 * « Verbes · Grec » (#1063, #1064). [language] est `null` pour « Toutes ».
 */
public enum class LanguageChoice(internal val language: SourceLanguage?) {
    ALL(null),
    HEBREW(SourceLanguage.HEBREW),
    ARAMAIC(SourceLanguage.ARAMAIC),
    GREEK(SourceLanguage.GREEK),
    SLAVONIC(SourceLanguage.SLAVONIC),
}

/**
 * Le vocabulaire que CLAUDE.md fixe : non balisé, et porteur de sa section.
 * Les mots courants (bayit, yom…) arrivent sans balise et sans section ; ils
 * ne sont pas du vocabulaire fixé (#967).
 */
internal val GlossaryEntry.isFixedVocabulary: Boolean get() = !tagged && sourceSection != null

/** Une rangée du Lexique : un terme, un nom propre ou un mot grec, chacun avec sa forme et sa fiche. */
public sealed interface LexiconRow {
    public val title: String

    /** Unique d'une espèce à l'autre ; plusieurs mots grecs partagent un titre (`pou`, `tis`). */
    public val id: String

    public data class Term(val entry: GlossaryEntry) : LexiconRow {
        override val title: String get() = entry.title
        override val id: String get() = cleDeTerme(entry.lemma)
    }

    public data class Name(val entry: ShemEntry) : LexiconRow {
        override val title: String get() = entry.title
        override val id: String get() = cleDeNom(entry.lemma)
    }

    public data class SourceWord(val entry: SourceLexiconEntry) : LexiconRow {
        override val title: String get() = entry.title
        override val id: String get() = sourceWordRowId(entry.key)
    }
}

/**
 * **Le lexique plié et trié une fois**, quand il change, et non à chaque
 * comparaison ni à chaque recomposition (iOS, 25/12/26).
 *
 * Tout est rangé par première lettre puis par titre replié — sans casse, sans
 * accents, sans demi-anneaux ; ce qui ne commence pas par une lettre va à la
 * fin, comme le « # » du rail d'iOS. Un filtre garde cet ordre.
 *
 * La recherche plie la requête **et** ce qu'elle compare, avec le même `fold`
 * que le pipeline : « elohim » trouve *Élohîm*. Sous deux caractères, rien ne
 * filtre.
 */
internal class LexiconIndex(
    glossary: List<GlossaryEntry>,
    shemot: List<ShemEntry>,
    sourceWords: List<SourceLexiconEntry> = emptyList(),
    /** Les rangées arrivées depuis un mois, par leur [LexiconRow.id]. */
    private val newRows: Set<String> = emptySet(),
) {

    private class Item(
        val row: LexiconRow,
        fields: List<String>,
        val hebrew: String?,
        val languages: List<SourceLanguage>,
        /** `null` pour un nom propre : ni verbe ni mot, il a « Shemot ». */
        val nature: WordNature?,
        val theme: WordTheme? = null,
        /** Ce que désigne un nom ; vide pour un mot. */
        val designates: List<ShemNature> = emptyList(),
    ) {
        // Un saut de ligne entre les champs : aucune requête repliée n'en
        // contient, donc aucune ne s'étend d'un champ à l'autre.
        private val searchable: String = fields.joinToString("\n", transform = SearchEngine::fold)

        fun belongsTo(scope: LexiconScope): Boolean = when (scope) {
            LexiconScope.ALL -> true
            // Un nom de YHWH n'en est plus : Gloire l'a rangé parmi les Shemot
            // (30/12/26). Il garde l'or.
            LexiconScope.TAGGED -> row is LexiconRow.Term && row.entry.tagged && nature != WordNature.DIVINE_NAME
            LexiconScope.FIXED -> row is LexiconRow.Term && row.entry.isFixedVocabulary
            LexiconScope.SHEMOT -> row is LexiconRow.Name || ShemNature.DIVINE_NAME in designates
            LexiconScope.DIVINE_NAMES -> ShemNature.DIVINE_NAME in designates
            LexiconScope.PERSONS -> ShemNature.PERSON in designates
            LexiconScope.FIGURES -> ShemNature.FIGURE in designates
            LexiconScope.PLACES -> ShemNature.PLACE in designates
            LexiconScope.PEOPLES -> ShemNature.PEOPLE in designates
            LexiconScope.MESSENGERS -> ShemNature.MESSENGER in designates
            LexiconScope.FOREIGN_GODS -> ShemNature.FOREIGN_GOD in designates
            LexiconScope.VERBS -> nature?.isVerb == true
            LexiconScope.WORDS -> nature?.isWord == true
        }

        fun matches(foldedQuery: String, rawQuery: String): Boolean =
            searchable.contains(foldedQuery) || hebrew?.contains(rawQuery) == true
    }

    private val items: List<Item> = run {
        val all = glossary.map { entry ->
            Item(
                LexiconRow.Term(entry),
                fields = listOf(entry.title, entry.lemma) + entry.forms + entry.greek.map { it.form },
                hebrew = entry.hebrew?.let(SearchEngine::stripHebrew),
                languages = entry.languages,
                nature = entry.nature,
                theme = entry.theme,
                designates = if (entry.nature == WordNature.DIVINE_NAME) listOf(ShemNature.DIVINE_NAME) else emptyList(),
            )
        } + shemot.map { entry ->
            Item(
                LexiconRow.Name(entry),
                // Ses noms grecs aussi : « Πέτρος » trouve *Kefaʾ*.
                fields = listOf(entry.title, entry.lemma) + entry.greek.map { it.form } + entry.slavonic,
                hebrew = null,
                languages = entry.languages,
                nature = null,
                designates = entry.natures,
            )
        } + sourceWords.map { entry ->
            Item(
                LexiconRow.SourceWord(entry),
                fields = listOf(entry.title, entry.key, entry.greek) + entry.forms + entry.greekForms,
                hebrew = null,
                languages = listOf(entry.language),
                nature = entry.nature,
                theme = entry.theme,
            )
        }
        val keys = all.map { cleDeTri(it.row.title) }
        all.indices
            .sortedWith(compareBy({ if (keys[it].firstOrNull()?.isLetter() == true) 0 else 1 }, { keys[it] }))
            .map { all[it] }
    }

    /** Les filtres qui montrent quelque chose, et les thèmes que porte au moins une fiche. */
    val scopes: List<LexiconScope> = LexiconScope.entries.filter { scope ->
        !scope.appearsOnlyWhenFilled || items.any { it.belongsTo(scope) }
    }
    val themes: List<WordTheme> = WordTheme.entries.filter { theme -> items.any { it.theme == theme } }
    /** « Slavon » ne paraît pas devant un corpus qui n'en a pas (#1215). */
    val languages: List<LanguageChoice> = LanguageChoice.entries.filter { choice ->
        choice != LanguageChoice.ALL && items.any { choice.language in it.languages }
    }

    fun rows(
        scope: LexiconScope,
        query: String,
        choice: LanguageChoice = LanguageChoice.ALL,
        theme: WordTheme? = null,
        onlyNew: Boolean = false,
    ): List<LexiconRow> {
        val found = search(query)
        return items.filter { item ->
            item.belongsTo(scope) &&
                item.isIn(choice) &&
                (theme == null || item.theme == theme) &&
                (!onlyNew || item.row.id in newRows) &&
                found(item)
        }.map { it.row }
    }

    /** Ce que donnerait chaque choix, les autres restant tels quels, en un seul passage. */
    fun counts(
        scope: LexiconScope,
        query: String,
        choice: LanguageChoice = LanguageChoice.ALL,
        theme: WordTheme? = null,
        onlyNew: Boolean = false,
    ): LexiconFilterCounts {
        val found = search(query)
        var shown = 0
        var new = 0
        val scopeCounts = mutableMapOf<LexiconScope, Int>()
        val languageCounts = mutableMapOf<LanguageChoice, Int>()
        val themeCounts = mutableMapOf<WordTheme, Int>()
        for (item in items) {
            if (!found(item)) continue
            val inScope = item.belongsTo(scope)
            val inLanguage = item.isIn(choice)
            val inTheme = theme == null || item.theme == theme
            val isNew = item.row.id in newRows
            if (isNew && inScope && inLanguage && inTheme) new++
            // « Nouvelles fiches » choisi, les autres nombres ne comptent qu'elles.
            if (onlyNew && !isNew) continue
            if (inScope && inLanguage && inTheme) shown++
            if (inLanguage) {
                for (other in LexiconScope.entries) {
                    // Choisir une sorte de noms rend le thème.
                    if (item.belongsTo(other) && (inTheme || other.showsOnlyNames)) scopeCounts.merge(other, 1, Int::plus)
                }
            }
            if (inScope && inTheme) {
                for (other in LanguageChoice.entries) if (item.isIn(other)) languageCounts.merge(other, 1, Int::plus)
            }
            if (inScope && inLanguage) item.theme?.let { themeCounts.merge(it, 1, Int::plus) }
        }
        return LexiconFilterCounts(shown, new, scopeCounts, languageCounts, themeCounts)
    }

    private fun Item.isIn(choice: LanguageChoice): Boolean =
        choice.language == null || choice.language in languages

    private fun search(query: String): (Item) -> Boolean {
        val raw = query.trim()
        val folded = SearchEngine.foldQuery(raw)
        val searching = folded.length >= 2
        return { item -> !searching || item.matches(folded, raw) }
    }

    companion object {
        val EMPTY: LexiconIndex = LexiconIndex(emptyList(), emptyList())
    }
}

/** Trié par [cleDeTri], calculée une fois par élément et non à chaque comparaison. */
internal fun <T> List<T>.sortedByFoldedTitle(title: (T) -> String): List<T> =
    map { cleDeTri(title(it)) to it }.sortedBy { it.first }.map { it.second }

/**
 * Le titre replié, débarrassé de ce qui précède sa première lettre (« 'Adam » →
 * « adam »).
 *
 * Par [SearchEngine.foldForSorting], **sans les contractions** de la
 * recherche : depuis #821, « ch » s'y contracte en « h », et « chesed » se
 * serait rangé après « Élohîm ». Ranger et trouver sont deux questions.
 */
internal fun cleDeTri(titre: String): String {
    val replie = SearchEngine.foldForSorting(titre)
    val debut = replie.indexOfFirst { it.isLetterOrDigit() }
    return if (debut < 0) replie else replie.substring(debut)
}
