package com.labibleont.ont.features.lexicon

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * Le titre à gauche, l'hébreu à droite, et **le titre servi d'abord** (pendant
 * du `layoutPriority(1)` d'iOS #1018).
 *
 * Un `Row` mesure d'abord ce qui n'a pas de poids : l'hébreu prenait sa largeur
 * naturelle sur une ligne, jusqu'à la moitié de la rangée pour trois mots
 * (tirʿatim), et le titre japonais, dont la transcription « （…） » ne se coupe
 * plus, se faisait couper de force — un « ） » orphelin en début de ligne.
 * Mesuré sur l'émulateur le 24 décembre 2026.
 *
 * Ici le titre reçoit sa largeur naturelle, bornée par ce que laisse le mot
 * hébreu le plus large ; l'hébreu prend le reste et se replie par mot. Un titre
 * court laisse donc l'hébreu sur une ligne, comme avant.
 *
 * [stackWhenCrowded] : quand les deux ne tiennent pas côte à côte, le second
 * passe **sous** le titre. Pour le grec, dont les titres sont un seul mot, qui se
 * couperait sinon au milieu (« hup / ola / mba », vu sur iOS le 25/12/26).
 */
@Composable
internal fun TitleBesideHebrew(
    title: @Composable () -> Unit,
    hebrew: (@Composable () -> Unit)?,
    modifier: Modifier = Modifier,
    gap: Dp = 8.dp,
    stackWhenCrowded: Boolean = false,
) {
    Layout(
        content = {
            title()
            hebrew?.invoke()
        },
        modifier = modifier,
    ) { measurables, constraints ->
        val total = constraints.maxWidth
        val titleMeasurable = measurables[0]
        val hebrewMeasurable = measurables.getOrNull(1)
        if (hebrewMeasurable == null) {
            val placed = titleMeasurable.measure(constraints.copy(minWidth = 0))
            return@Layout layout(total, placed.height) { placed.place(0, 0) }
        }
        val gapPx = gap.roundToPx()
        val titleNatural = titleMeasurable.maxIntrinsicWidth(Constraints.Infinity)
        val hebrewWidestWord = hebrewMeasurable.minIntrinsicWidth(Constraints.Infinity)
        if (stackWhenCrowded && titleNatural + gapPx + hebrewWidestWord > total) {
            val above = titleMeasurable.measure(Constraints(maxWidth = total))
            val below = hebrewMeasurable.measure(Constraints(maxWidth = total))
            return@Layout layout(total, above.height + gapPx / 2 + below.height) {
                above.placeRelative(0, 0)
                below.placeRelative(0, above.height + gapPx / 2)
            }
        }
        val titleWidth = titleWidthBesideHebrew(
            total = total,
            gap = gapPx,
            titleNatural = titleNatural,
            hebrewWidestWord = hebrewWidestWord,
        )
        val titlePlaced = titleMeasurable.measure(Constraints(maxWidth = titleWidth))
        val hebrewPlaced = hebrewMeasurable.measure(
            Constraints(maxWidth = (total - gapPx - titlePlaced.width).coerceAtLeast(0)),
        )
        val height = maxOf(titlePlaced.height, hebrewPlaced.height)
        layout(total, height) {
            titlePlaced.place(0, (height - titlePlaced.height) / 2)
            hebrewPlaced.place(total - hebrewPlaced.width, (height - hebrewPlaced.height) / 2)
        }
    }
}

/** La largeur donnée au titre : la sienne, sans jamais prendre au mot hébreu le plus large. */
internal fun titleWidthBesideHebrew(total: Int, gap: Int, titleNatural: Int, hebrewWidestWord: Int): Int =
    minOf(titleNatural, total - gap - hebrewWidestWord).coerceIn(0, total)
