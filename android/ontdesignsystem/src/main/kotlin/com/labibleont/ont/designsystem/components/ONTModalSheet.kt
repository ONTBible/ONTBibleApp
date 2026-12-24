package com.labibleont.ont.designsystem.components

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors

/**
 * La feuille de l'app : pleine, qui monte par le bas, aux couleurs du thème
 * de lecture.
 *
 * ## Pourquoi passer par elle plutôt que par `ModalBottomSheet`
 *
 * La feuille se dessine dans sa propre fenêtre, et Material 3 (1.5) choisit la
 * couleur des icônes de **sa** barre d'état d'après la couleur de contenu :
 * `isAppearanceLightStatusBars = isDark(contentColor)`. Nos feuilles passaient
 * un fond à nous sans couleur de contenu ; `contentColorFor` ne reconnaît pas
 * une couleur hors du schéma Material et retombait sur un contenu sombre. En
 * thème nuit, l'heure et la batterie devenaient noires sur la nuit
 * (24 décembre 2026).
 *
 * Donner l'encre du thème corrige la règle à la source, en clair comme en
 * sombre, et sert aussi de couleur par défaut aux textes de la feuille. Le
 * poser ici une fois évite qu'une septième feuille l'oublie.
 *
 * @param containerColor le fond — `ONTColors.screenBackground` pour un écran
 *   entier (compte, réglages), `ONTColors.surface` pour une fiche.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
public fun ONTModalSheet(
    onDismissRequest: () -> Unit,
    containerColor: Color,
    content: @Composable ColumnScope.() -> Unit,
) {
    val theme = LocalReadingTheme.current
    ModalBottomSheet(
        onDismissRequest = onDismissRequest,
        // Pleine d'emblée, sans palier à mi-hauteur : seules « cachée » et
        // « dépliée » sont permises (l'ancien `skipPartiallyExpanded = true`).
        sheetState = rememberBottomSheetState(
            initialValue = SheetValue.Hidden,
            enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded),
        ),
        containerColor = containerColor,
        contentColor = ONTColors.ink(theme),
        content = content,
    )
}
