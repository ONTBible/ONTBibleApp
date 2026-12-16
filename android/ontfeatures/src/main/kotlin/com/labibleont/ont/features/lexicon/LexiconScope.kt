package com.labibleont.ont.features.lexicon

import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.search.SearchEngine

/**
 * Les segments du lexique, dans l'ordre où ils s'affichent.
 *
 * Le 16/12/26, Gloire a fait passer Shemot en troisième, avant Tout : « ce
 * n'est pas logique de le mettre après Tout » (iOS #733). Les trois premiers
 * sont les trois espèces ; Tout ferme la rangée, et montre tout le vocabulaire
 * du glossaire, pas les Shemot, qui vivent dans un autre fichier.
 */
public enum class LexiconScope {
    TAGGED,
    FIXED,
    SHEMOT,
    ALL,
    ;

    /** Ce segment montre des noms propres, pas des entrées de glossaire. */
    public val showsNames: Boolean get() = this == SHEMOT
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
    val q = SearchEngine.fold(brute)
    if (q.length < 2) return vivier
    return vivier.filter { entree ->
        SearchEngine.fold(entree.title).contains(q) ||
            SearchEngine.fold(entree.lemma).contains(q) ||
            entree.forms.any { SearchEngine.fold(it).contains(q) } ||
            entree.hebrew?.let { SearchEngine.stripHebrew(it).contains(brute) } == true
    }
}

internal fun filtrerLesNoms(noms: List<ShemEntry>, requete: String): List<ShemEntry> {
    val q = SearchEngine.fold(requete.trim())
    if (q.length < 2) return noms
    return noms.filter { SearchEngine.fold(it.title).contains(q) || SearchEngine.fold(it.lemma).contains(q) }
}
