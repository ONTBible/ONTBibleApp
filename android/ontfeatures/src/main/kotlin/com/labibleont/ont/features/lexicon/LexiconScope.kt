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
 * La recherche plie la requête **et** ce qu'elle compare, avec le même `fold`
 * que le pipeline : « elohim » trouve *Élohîm*. Sous deux caractères, rien ne
 * filtre.
 */
internal fun filtrerLesTermes(
    entrees: List<GlossaryEntry>,
    portee: LexiconScope,
    requete: String,
): List<GlossaryEntry> {
    val vivier = when (portee) {
        LexiconScope.TAGGED -> entrees.filter { it.tagged }
        LexiconScope.FIXED -> entrees.filter { !it.tagged }
        LexiconScope.ALL -> entrees
        LexiconScope.SHEMOT -> return emptyList()
    }
    val brute = requete.trim()
    val q = SearchEngine.foldQuery(brute)
    if (q.length < 2) return vivier
    return vivier.filter { entree ->
        SearchEngine.fold(entree.title).contains(q) ||
            SearchEngine.fold(entree.lemma).contains(q) ||
            entree.forms.any { SearchEngine.fold(it).contains(q) } ||
            entree.hebrew?.let { SearchEngine.stripHebrew(it).contains(brute) } == true
    }
}

internal fun filtrerLesNoms(noms: List<ShemEntry>, requete: String): List<ShemEntry> {
    val q = SearchEngine.foldQuery(requete.trim())
    if (q.length < 2) return noms
    return noms.filter { SearchEngine.fold(it.title).contains(q) || SearchEngine.fold(it.lemma).contains(q) }
}

/**
 * Une rangée du segment « Tout » : un terme ou un nom propre, chacun avec sa
 * forme et sa fiche (iOS #779). Gloire cherchait « Shaul » : deux résultats
 * sous Shemot, « aucun résultat » sous Tout, qui ne montrait que le glossaire.
 */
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
 * Termes et noms, rangés par leur première lettre puis par titre replié —
 * sans casse, sans accents, sans demi-anneaux. Ce qui ne commence pas par une
 * lettre va à la fin, comme le « # » du rail d'iOS.
 */
internal fun toutLeLexique(
    entrees: List<GlossaryEntry>,
    noms: List<ShemEntry>,
    requete: String,
): List<EntreeDuLexique> {
    val termes = filtrerLesTermes(entrees, LexiconScope.ALL, requete).map { EntreeDuLexique.Terme(it) }
    val propres = filtrerLesNoms(noms, requete).map { EntreeDuLexique.Nom(it) }
    return (termes + propres).sortedWith(
        compareBy<EntreeDuLexique> { cleDeTri(it.titre).let { c -> if (c.firstOrNull()?.isLetter() == true) 0 else 1 } }
            .thenBy { cleDeTri(it.titre) },
    )
}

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
