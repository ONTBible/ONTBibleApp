package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.SourceLexiconEntry
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.search.SearchEngine

/**
 * Les filtres du lexique, dans l'ordre où ils s'affichent.
 *
 * Le 23/12/26, Gloire a fait de Tout le premier filtre, et celui de
 * l'ouverture (iOS #798) ; « Verbes » et « Mots » suivent les espèces (#1064).
 */
public enum class LexiconScope {
    ALL,
    TAGGED,
    FIXED,
    SHEMOT,
    VERBS,
    WORDS,
}

/**
 * La langue où le texte écrit la fiche, combinable avec chaque filtre :
 * « Verbes · Grec » (#1063, #1064). [language] est `null` pour « Toutes ».
 */
public enum class LanguageChoice(internal val language: SourceLanguage?) {
    ALL(null),
    HEBREW(SourceLanguage.HEBREW),
    ARAMAIC(SourceLanguage.ARAMAIC),
    GREEK(SourceLanguage.GREEK),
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
) {

    private class Item(
        val row: LexiconRow,
        fields: List<String>,
        val hebrew: String?,
        val languages: List<SourceLanguage>,
        /** `null` pour un nom propre : ni verbe ni mot, il a « Shemot ». */
        val nature: WordNature?,
    ) {
        // Un saut de ligne entre les champs : aucune requête repliée n'en
        // contient, donc aucune ne s'étend d'un champ à l'autre.
        private val searchable: String = fields.joinToString("\n", transform = SearchEngine::fold)

        fun belongsTo(scope: LexiconScope): Boolean = when (scope) {
            LexiconScope.ALL -> true
            LexiconScope.TAGGED -> row is LexiconRow.Term && row.entry.tagged
            LexiconScope.FIXED -> row is LexiconRow.Term && row.entry.isFixedVocabulary
            LexiconScope.SHEMOT -> row is LexiconRow.Name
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
                fields = listOf(entry.title, entry.lemma) + entry.forms,
                hebrew = entry.hebrew?.let(SearchEngine::stripHebrew),
                languages = listOf(entry.language),
                nature = entry.nature,
            )
        } + shemot.map { entry ->
            Item(
                LexiconRow.Name(entry),
                // Ses noms grecs aussi : « Πέτρος » trouve *Kefaʾ*.
                fields = listOf(entry.title, entry.lemma) + entry.greek.map { it.form },
                hebrew = null,
                languages = entry.languages,
                nature = null,
            )
        } + sourceWords.map { entry ->
            Item(
                LexiconRow.SourceWord(entry),
                fields = listOf(entry.title, entry.key, entry.greek) + entry.forms + entry.greekForms,
                hebrew = null,
                languages = listOf(entry.language),
                nature = entry.nature,
            )
        }
        val keys = all.map { cleDeTri(it.row.title) }
        all.indices
            .sortedWith(compareBy({ if (keys[it].firstOrNull()?.isLetter() == true) 0 else 1 }, { keys[it] }))
            .map { all[it] }
    }

    fun rows(
        scope: LexiconScope,
        query: String,
        choice: LanguageChoice = LanguageChoice.ALL,
    ): List<LexiconRow> {
        val raw = query.trim()
        val folded = SearchEngine.foldQuery(raw)
        val searching = folded.length >= 2
        return items.filter { item ->
            item.belongsTo(scope) &&
                (choice.language == null || choice.language in item.languages) &&
                (!searching || item.matches(folded, raw))
        }.map { it.row }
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
