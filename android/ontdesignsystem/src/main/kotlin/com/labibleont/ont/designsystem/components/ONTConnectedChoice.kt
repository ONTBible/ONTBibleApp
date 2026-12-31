package com.labibleont.ont.designsystem.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ButtonGroupDefaults
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ToggleButton
import androidx.compose.material3.ToggleButtonDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/**
 * **Un choix parmi quelques-uns, en groupe de boutons connectés** (refonte, #788).
 *
 * C'est le sélecteur des réglages Pixel : des boutons accolés, le choisi
 * arrondi et rempli. Il remplace les pastilles détachées (`FilterChip`) et les
 * menus déroulants dont le choix ne se voyait qu'après l'ouverture.
 *
 * **La taille de texte de l'utilisateur gagne toujours.** Si les libellés, à
 * leur taille réelle, ne tiennent plus côte à côte, les boutons passent l'un
 * sous l'autre, en pleine largeur. Rétrécir le texte pour qu'il tienne
 * reviendrait à annuler le réglage de qui l'a monté pour lire.
 *
 * @param label le texte d'une option, déjà traduit.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
public fun <T> ONTConnectedChoice(
    options: List<T>,
    selected: T,
    onSelect: (T) -> Unit,
    label: @Composable (T) -> String,
    modifier: Modifier = Modifier,
) {
    val labels = options.map { label(it) }
    val measurer = rememberTextMeasurer()
    val style = MaterialTheme.typography.labelLarge
    val density = LocalDensity.current
    // 12 dp de chaque côté, et non les 24 des boutons isolés : quatre thèmes
    // tiennent ainsi sur une ligne à la taille de texte ordinaire.
    val padding = PaddingValues(horizontal = 12.dp, vertical = ButtonDefaults.ContentPadding.calculateTopPadding())
    val layoutDirection = LocalLayoutDirection.current
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val gap = ButtonGroupDefaults.ConnectedSpaceBetween
        // Chaque bouton prend une part de la ligne proportionnelle à son
        // libellé : « Clair » n'a pas à réserver la place de « Parchemin ».
        val naturalWidths = with(density) {
            val sides = (padding.calculateLeftPadding(layoutDirection) + padding.calculateRightPadding(layoutDirection)).roundToPx()
            labels.map { measurer.measure(it, style, maxLines = 1).size.width + sides }
        }
        val needed = naturalWidths.sum() + with(density) { (options.size - 1) * gap.roundToPx() }
        val sideBySide = needed <= constraints.maxWidth

        @Composable
        fun Option(index: Int, buttonModifier: Modifier) {
            val option = options[index]
            ToggleButton(
                checked = option == selected,
                onCheckedChange = { onSelect(option) },
                shapes = when {
                    !sideBySide || options.size == 1 -> ToggleButtonDefaults.shapesFor(ButtonDefaults.MinHeight)
                    index == 0 -> ButtonGroupDefaults.connectedLeadingButtonShapes()
                    index == options.lastIndex -> ButtonGroupDefaults.connectedTrailingButtonShapes()
                    else -> ButtonGroupDefaults.connectedMiddleButtonShapes()
                },
                // Le conteneur « highest » et l'encre pleine : par défaut, un
                // bouton non choisi se fondait dans la carte, en sombre.
                colors = ToggleButtonDefaults.colors(
                    containerColor = MaterialTheme.colorScheme.surfaceContainerHighest,
                    contentColor = MaterialTheme.colorScheme.onSurface,
                ),
                contentPadding = padding,
                modifier = buttonModifier.semantics { role = Role.RadioButton },
            ) {
                Text(labels[index], textAlign = TextAlign.Center, maxLines = if (sideBySide) 1 else Int.MAX_VALUE)
            }
        }

        if (sideBySide) {
            Row(
                Modifier.fillMaxWidth().selectableGroup(),
                horizontalArrangement = Arrangement.spacedBy(gap),
            ) {
                options.indices.forEach { Option(it, Modifier.weight(naturalWidths[it].toFloat())) }
            }
        } else {
            Column(
                Modifier.fillMaxWidth().selectableGroup(),
                verticalArrangement = Arrangement.spacedBy(gap),
            ) {
                options.indices.forEach { Option(it, Modifier.fillMaxWidth()) }
            }
        }
    }
}
