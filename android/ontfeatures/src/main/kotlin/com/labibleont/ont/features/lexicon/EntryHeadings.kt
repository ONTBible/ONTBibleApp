package com.labibleont.ont.features.lexicon

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline

/*
 * Les titres qui reviennent d'une fiche du Lexique à l'autre, dits dans la
 * langue de l'app (#1255). Pendant d'`EntryHeading.swift`, qui tient la liste.
 *
 * Le texte d'une fiche n'existe qu'en français, mais « Prononciation » ou
 * « Voir aussi » sont des repères d'interface. Un titre propre à une fiche
 * reste tel qu'il est écrit.
 */
private val RECURRING_HEADINGS: Map<String, Int> = mapOf(
    "D'où nous le savons" to R.string.entry_heading_how_we_know,
    "Prononciation" to R.string.entry_heading_pronunciation,
    "Formes" to R.string.entry_heading_forms,
    "Ce que le mot dit" to R.string.entry_heading_what_the_word_says,
    "Voir aussi" to R.string.entry_heading_see_also,
    "Le même nom" to R.string.entry_heading_same_name,
    "En grec" to R.string.entry_heading_in_greek,
    "Ce que le corpus en fait" to R.string.entry_heading_corpus_use,
    "Ce que le texte en fait" to R.string.entry_heading_text_use,
    "Le singulier" to R.string.entry_heading_singular,
    "Le pluriel" to R.string.entry_heading_plural,
    "Ce que le pluriel dit" to R.string.entry_heading_plural_meaning,
    "Où elle se trouve" to R.string.entry_heading_where_found_feminine,
    "Où il se trouve" to R.string.entry_heading_where_found_masculine,
    "Où cela se trouve" to R.string.entry_heading_where_found_neuter,
    "Où c'est" to R.string.entry_heading_where_it_is,
    "Le livre qui porte son nom" to R.string.entry_heading_name_book,
    "La ville" to R.string.entry_heading_city,
)

/** Le vault écrit l'apostrophe droite ; une courbe ne doit pas faire retomber en français. */
internal fun recurringHeading(nodes: List<Inline>): Int? {
    val french = (nodes.singleOrNull() as? Inline.Text)?.value ?: return null
    return RECURRING_HEADINGS[french.trim().replace('’', '\'')]
}

/** « Le **Shém** » : le mot reste un intraduisible touchable, seul l'article change. */
internal fun isTheNameHeading(nodes: List<Inline>): Boolean =
    nodes.size == 2 && nodes[0] == Inline.Text("Le ") && nodes[1] == Inline.Term("Shém", "shem")

/** [term] à la place de `%1$s` ; en japonais et en chinois, rien ne l'entoure. */
internal fun aroundTerm(term: Inline, pattern: String): List<Inline> {
    val slot = "%1\$s"
    if (slot !in pattern) return listOf(term)
    val before = Inline.Text(pattern.substringBefore(slot))
    val after = Inline.Text(pattern.substringAfter(slot))
    return listOf(before, term, after).filter { it != Inline.Text("") }
}

/** Le même bloc, son titre dans la langue de l'app s'il est de ceux qui reviennent. */
@Composable
internal fun Block.inAppLanguage(): Block {
    if (this !is Block.Heading) return this
    if (isTheNameHeading(nodes)) {
        return copy(nodes = aroundTerm(nodes[1], stringResource(R.string.entry_heading_the_name)))
    }
    val translation = recurringHeading(nodes) ?: return this
    return copy(nodes = listOf(Inline.Text(stringResource(translation))))
}
