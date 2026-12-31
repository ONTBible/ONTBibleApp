package com.labibleont.ont.designsystem.text

import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.plainText

/**
 * Retire les niveaux éteints, puis resserre les blancs qu'ils laissent.
 *
 * Sans ce nettoyage, éteindre les gloses laisse « se laissa voir    par lui ».
 * Les données restent fidèles à la source ; c'est l'affichage qui recolle.
 */
public fun kotlin.collections.List<Inline>.prepared(
    showGloss: Boolean,
    showLevel3: Boolean,
): kotlin.collections.List<Inline> {
    val kept = mutableListOf<Inline>()

    for (node in this) {
        when (node) {
            is Inline.Gloss -> {
                if (!showGloss) continue
                kept.add(Inline.Gloss(node.children.prepared(showGloss, showLevel3)))
            }
            is Inline.Translit -> if (showLevel3) kept.add(node)
            is Inline.Hebrew -> if (showLevel3) kept.add(node)
            is Inline.Emphasis ->
                kept.add(Inline.Emphasis(node.children.prepared(showGloss, showLevel3)))
            is Inline.Accentuation ->
                // Une accentuation survit à l'extinction des niveaux : elle
                // appartient au corps, pas à l'appareil critique. Mais ses
                // enfants sont nettoyés — elle peut contenir une glose.
                kept.add(Inline.Accentuation(node.children.prepared(showGloss, showLevel3)))
            is Inline.Link ->
                kept.add(Inline.Link(node.children.prepared(showGloss, showLevel3), node.href))
            else -> kept.add(node)
        }
    }

    // Seulement dans un texte annoté : celui qui ne l'est pas a ses retours
    // pour lui-même, et les garde.
    val annotated = any { it is Inline.Gloss || it is Inline.Translit }
    val lines = if (!showGloss && annotated) kept.joiningInterruptedSentences() else kept

    val recolle = lines.mergingText()
    return (if (showLevel3) recolle else recolle.droppingEmptyParentheses()).tighteningWhitespace()
}

/**
 * **Sans les gloses, on ne va à la ligne qu'entre deux phrases** (Gloire,
 * 30/12/26, #1101).
 *
 * Une ligne du vault est une ligne à l'écran : avec les gloses, le retour aère
 * un texte dense ; sans elles, il coupait 1:27 en trois. Une phrase finie garde
 * ses retours, une parole s'ouvre à la ligne, l'hébreu tient la sienne ; partout
 * ailleurs la phrase continue, et le retour devient une espace.
 */
internal fun kotlin.collections.List<Inline>.joiningInterruptedSentences(): kotlin.collections.List<Inline> {
    val output = mutableListOf<Inline>()
    var index = 0
    while (index < size) {
        val gap = subList(index, size).takeWhile { it is Inline.LineBreak || it.isBlank }
        if (Inline.LineBreak !in gap) {
            output.add(this[index])
            index += 1
            continue
        }
        index += gap.size
        output += standing(gap, before = output.lastOrNull()?.edgeText, after = getOrNull(index)?.edgeText)
    }
    return output
}

private const val CLOSING_MARKS = "»”’)]\""
private const val SENTENCE_ENDS = ".!?…"
private const val OPENING_QUOTES = "«“"

/** Ce qui reste de ces retours entre deux textes. */
private fun standing(
    gap: kotlin.collections.List<Inline>,
    before: String?,
    after: String?,
): kotlin.collections.List<Inline> {
    val last = before?.lastOrNull { !it.isWhitespace() && it !in CLOSING_MARKS }
    val first = after?.firstOrNull { !it.isWhitespace() }
    return when {
        last == null || first == null || last in SENTENCE_ENDS -> gap
        first in OPENING_QUOTES -> listOf(Inline.LineBreak)
        else -> listOf(Inline.Text(" "))
    }
}

private val Inline.isBlank: Boolean get() = this is Inline.Text && value.isBlank()

/** Le texte que ce nœud montre au bord d'un retour ; `null` pour l'hébreu, qui tient sa ligne. */
private val Inline.edgeText: String?
    get() = when (this) {
        is Inline.LineBreak, is Inline.Hebrew, is Inline.Gloss -> null
        is Inline.Translit -> translit
        else -> listOf(this).plainText()
    }

private val PARENTHESE_VIDE = Regex("""\s*\(\s*\)""")

/**
 * **Une parenthèse que le retrait a vidée part avec lui** (iOS #751).
 *
 * Le vault écrit « basar (בָּשָׂר) » : les parenthèses sont du texte, l'hébreu
 * un nœud. Niveau 3 éteint, le nœud partait et les parenthèses restaient —
 * « basar () », dans les ḥuqqot comme dans les introductions des livres
 * (Gloire, 16/12/26). Seulement niveau 3 éteint : c'est le seul cas où un
 * retrait peut vider une parenthèse.
 */
internal fun kotlin.collections.List<Inline>.droppingEmptyParentheses(): kotlin.collections.List<Inline> =
    map { node -> if (node is Inline.Text) Inline.Text(PARENTHESE_VIDE.replace(node.value, "")) else node }

/** Fusionne les nœuds de texte devenus voisins après un retrait. */
internal fun kotlin.collections.List<Inline>.mergingText(): kotlin.collections.List<Inline> {
    val sortie = mutableListOf<Inline>()
    for (node in this) {
        val dernier = sortie.lastOrNull()
        if (node is Inline.Text && dernier is Inline.Text) {
            sortie[sortie.size - 1] = Inline.Text(dernier.value + node.value)
        } else {
            sortie.add(node)
        }
    }
    return sortie
}

private val BLANCS = Regex(" {2,}")

/**
 * Resserre les espaces, en respectant la typographie française.
 *
 * On rabat les blancs multiples et l'espace devant `, . …` — mais **pas** celui
 * qui précède `: ; ! ?` ni le guillemet fermant, que le français exige et que le
 * texte source porte déjà correctement.
 */
internal fun kotlin.collections.List<Inline>.tighteningWhitespace(): kotlin.collections.List<Inline> {
    val sortie = map { node ->
        if (node !is Inline.Text) {
            node
        } else {
            var resserre = BLANCS.replace(node.value, " ")
            resserre = PONCTUATION_COLLEE.replace(resserre) { it.groupValues[1] }
            Inline.Text(resserre)
        }
    }.toMutableList()

    val premier = sortie.firstOrNull()
    if (premier is Inline.Text) {
        val elague = premier.value.trimStart(' ')
        if (elague.isEmpty()) sortie.removeAt(0) else sortie[0] = Inline.Text(elague)
    }
    return sortie
}

private val PONCTUATION_COLLEE = Regex(" +([,.…])")

/**
 * **Un texte ne commence ni ne finit par une ligne vide.**
 *
 * Un passage peut s'ouvrir sur sa ligne d'hébreu : hébreu, deux retours, puis
 * la phrase française. Niveau 3 masqué, [prepared] retire l'hébreu et laisse
 * ses retours : le numéro du verset restait seul sur sa ligne, loin de la
 * phrase. Gloire, le 10 décembre 2026 (iOS, #479) : « je veux que le numéro de
 * verset soit à côté, pas loin comme il l'est ».
 *
 * Appliqué au texte entier et non dans [prepared], qui se rappelle sur les
 * enfants : un retour en tête d'une glose n'est pas en tête du texte.
 */
public fun kotlin.collections.List<Inline>.withoutEdgeLineBreaks(): kotlin.collections.List<Inline> =
    dropWhile { it is Inline.LineBreak }.dropLastWhile { it is Inline.LineBreak }
