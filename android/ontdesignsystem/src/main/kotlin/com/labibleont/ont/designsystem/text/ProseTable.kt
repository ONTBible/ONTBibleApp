package com.labibleont.ont.designsystem.text

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.kit.corpus.Inline

/**
 * Un tableau rencontré dans la prose : **un seul bloc**, un groupe de lignes
 * par rangée. Pendant de `ProseTable.swift` (iOS #1263).
 *
 * La première cellule nomme la rangée ; chaque autre est une réponse, son
 * en-tête de colonne posé à sa gauche, petit et discret. Forme choisie par
 * Gloire sur maquette le 1er janvier 2027, contre une vraie grille, dont les
 * colonnes devenaient trop étroites sur un téléphone.
 *
 * [onSurface] : sur une page, le tableau a son propre fond ; dans une fiche, la
 * section en est déjà une.
 */
@Composable
internal fun ProseTable(
    headers: List<List<Inline>>,
    rows: List<List<List<Inline>>>,
    onSurface: Boolean,
    textSize: Float,
    render: (List<Inline>) -> AnnotatedString,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val surface = if (onSurface) {
        Modifier
            .background(ONTColors.surface(theme), RoundedCornerShape(ONTRadius.block))
            .padding(16.dp)
    } else {
        Modifier
    }
    // **Un corps converti, puis multiplié.** Convertir seize fois le corps en
    // une fois passerait par l'agrandissement non linéaire d'Android, qui ne
    // grossit presque pas les grandes valeurs : le seuil ne bougerait plus avec
    // la police du système.
    val oneText = with(LocalDensity.current) { textSize.sp.toDp() }

    BoxWithConstraints(modifier.fillMaxWidth().then(surface)) {
        val sideBySide = maxWidth >= oneText * TEXTS_NEEDED_SIDE_BY_SIDE
        Column {
            rows.forEachIndexed { index, cells ->
                if (index > 0) {
                    HorizontalDivider(
                        color = ONTColors.separator(theme),
                        modifier = Modifier.padding(vertical = 14.dp),
                    )
                }
                ProseTableRow(headers, cells, textSize, render, labelWidth = oneText.takeIf { sideBySide }?.times(TEXTS_PER_LABEL))
            }
        }
    }
}

/** [labelWidth] nul : la place manque, le libellé passe au-dessus de sa réponse. */
@Composable
private fun ProseTableRow(
    headers: List<List<Inline>>,
    cells: List<List<Inline>>,
    textSize: Float,
    render: (List<Inline>) -> AnnotatedString,
    labelWidth: Dp?,
) {
    val theme = LocalReadingTheme.current
    val nameStyle = SpanStyle(fontSize = (textSize * NAME_RATIO).sp, fontWeight = FontWeight.SemiBold)
    val labelStyle = SpanStyle(fontSize = (textSize * LABEL_RATIO).sp, color = ONTColors.inkSoft(theme))
    val answerLineHeight = (textSize * NATURAL_LINE_HEIGHT + ANSWER_LINE_SPACING).sp

    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        cells.firstOrNull()?.let {
            Text(render(it).imposing(nameStyle), modifier = Modifier.semantics { heading() })
        }
        for (column in 1 until cells.size) {
            val answer = render(cells[column])
            val label = columnLabel(headers, cells, column)?.let { render(it).imposing(labelStyle) }
            when {
                label == null -> Text(answer, lineHeight = answerLineHeight)

                labelWidth != null -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(label, modifier = Modifier.width(labelWidth).alignByBaseline())
                    Text(answer, lineHeight = answerLineHeight, modifier = Modifier.weight(1f).alignByBaseline())
                }

                else -> Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(label)
                    Text(answer, lineHeight = answerLineHeight)
                }
            }
        }
    }
}

/** Avec une seule réponse, la rangée se lit seule et n'a pas besoin de libellé. */
internal fun columnLabel(headers: List<List<Inline>>, cells: List<List<Inline>>, column: Int): List<Inline>? =
    headers.getOrNull(column)?.takeIf { cells.size > 2 && it.isNotEmpty() }

/** Deux colonnes demandent une largeur d'environ seize fois le corps. */
private const val TEXTS_NEEDED_SIDE_BY_SIDE = 16
private const val TEXTS_PER_LABEL = 6
private const val NAME_RATIO = 1.1f
private const val LABEL_RATIO = 0.76f
private const val ANSWER_LINE_SPACING = 4f
