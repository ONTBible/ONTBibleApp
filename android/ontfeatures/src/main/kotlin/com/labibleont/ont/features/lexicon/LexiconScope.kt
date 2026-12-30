package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.search.SearchEngine

/**
 * Les segments du lexique, dans l'ordre où ils s'affichent.
 *
 * Le 16/12/26, Gloire a fait passer Shemot avant Tout (iOS #733) ; le 23/12/26,
 * il a fait de Tout le premier filtre, et celui de l'ouverture (iOS #798). Les trois premiers
 * sont les trois espèces ; Tout ferme la rangée, et montre tout le vocabulaire
 * du glossaire, pas les Shemot, qui vivent dans un autre fichier.
 */
public enum class LexiconScope {
    ALL,
    TAGGED,
    FIXED,
    SHEMOT,
    ;

    /** Ce segment montre des noms propres, pas des entrées de glossaire. */
    public val showsNames: Boolean get() = this == SHEMOT

    /** « Tout » mêle termes et noms propres (iOS #779). */
    public val mixesNames: Boolean get() = this == ALL
}

/**
 * Une rangée du segment « Tout » : un terme ou un nom propre, chacun avec sa
 * forme et sa fiche (iOS #779). Gloire cherchait « Shaul » : deux résultats
 * sous Shemot, « aucun résultat » sous Tout, qui ne montrait que le glossaire.
 */
/**
 * Le vocabulaire que CLAUDE.md fixe : non balisé, et porteur de sa section.
 * Les mots courants (bayit, yom…) arrivent sans balise et sans section ; ils
 * ne sont pas du vocabulaire fixé, et ne paraissent que sous « Tout » (#967).
 */
internal val GlossaryEntry.isFixedVocabulary: Boolean get() = !tagged && sourceSection != null

public sealed interface EntreeDuLexique {
    public val titre: String

    public data class Terme(val entree: GlossaryEntry) : EntreeDuLexique {
        override val titre: String get() = entree.title
    }

    public data class Nom(val nom: ShemEntry) : EntreeDuLexique {
        override val titre: String get() = nom.title
    }
}

/**
 * **Le lexique plié une fois**, quand il change, et non à chaque comparaison ni
 * à chaque recomposition (iOS, 25/12/26). Trier « Tout » repliait les deux
 * titres à chaque comparaison, soit environ 2·n·log₂ n pliages pour 3 900
 * fiches, et le lexique grec (#1063) en double le nombre.
 *
 * Termes et noms gardent l'ordre reçu. « Tout » mêle les deux, rangés par leur
 * première lettre puis par titre replié — sans casse, sans accents, sans
 * demi-anneaux ; ce qui ne commence pas par une lettre va à la fin, comme le
 * « # » du rail d'iOS. Le tri est stable : filtrer la liste triée rend le même
 * ordre que trier la liste filtrée.
 *
 * La recherche plie la requête **et** ce qu'elle compare, avec le même `fold`
 * que le pipeline : « elohim » trouve *Élohîm*. Sous deux caractères, rien ne
 * filtre.
 */
internal class LexiconIndex(glossary: List<GlossaryEntry>, shemot: List<ShemEntry>) {

    private class Folded<T>(val value: T, val texts: List<String>, val hebrew: String? = null) {
        fun matches(foldedQuery: String, rawQuery: String): Boolean =
            texts.any { it.contains(foldedQuery) } || hebrew?.contains(rawQuery) == true
    }

    private val terms: List<Folded<GlossaryEntry>> = glossary.map { entry ->
        Folded(
            entry,
            (listOf(entry.title, entry.lemma) + entry.forms).map(SearchEngine::fold),
            entry.hebrew?.let(SearchEngine::stripHebrew),
        )
    }

    private val names: List<Folded<ShemEntry>> = shemot.map { name ->
        Folded(name, listOf(SearchEngine.fold(name.title), SearchEngine.fold(name.lemma)))
    }

    private val mixed: List<Folded<EntreeDuLexique>> = run {
        val rows: List<Folded<EntreeDuLexique>> =
            terms.map { Folded<EntreeDuLexique>(EntreeDuLexique.Terme(it.value), it.texts, it.hebrew) } +
                names.map { Folded<EntreeDuLexique>(EntreeDuLexique.Nom(it.value), it.texts) }
        val keys = rows.map { cleDeTri(it.value.titre) }
        rows.indices
            .sortedWith(compareBy({ if (keys[it].firstOrNull()?.isLetter() == true) 0 else 1 }, { keys[it] }))
            .map { rows[it] }
    }

    fun terms(scope: LexiconScope, query: String): List<GlossaryEntry> {
        val pool = when (scope) {
            LexiconScope.TAGGED -> terms.filter { it.value.tagged }
            LexiconScope.FIXED -> terms.filter { it.value.isFixedVocabulary }
            LexiconScope.ALL -> terms
            LexiconScope.SHEMOT -> return emptyList()
        }
        return pool.matching(query).map { it.value }
    }

    fun names(query: String): List<ShemEntry> = names.matching(query).map { it.value }

    fun all(query: String): List<EntreeDuLexique> = mixed.matching(query).map { it.value }

    private fun <T> List<Folded<T>>.matching(query: String): List<Folded<T>> {
        val raw = query.trim()
        val folded = SearchEngine.foldQuery(raw)
        if (folded.length < 2) return this
        return filter { it.matches(folded, raw) }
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
