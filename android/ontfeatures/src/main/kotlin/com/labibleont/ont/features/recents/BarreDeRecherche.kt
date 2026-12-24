package com.labibleont.ont.features.recents

import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import kotlin.math.PI

/** Les mesures d'iOS (`GroupSwitcherMetrics`) que la barre de recherche reprend. */
private object Mesures {
    val bouton = 49.dp
    val marge = 16.dp // spacing.l
}

/**
 * Le `spring(duration:bounce:)` de SwiftUI, traduit : la raideur vient de la
 * période (2π / durée)², l'amortissement du rebond (1 − rebond).
 */
internal fun ressort(duree: Float, rebond: Float = 0f): AnimationSpec<Float> {
    val omega = 2f * PI.toFloat() / duree
    return spring(dampingRatio = 1f - rebond, stiffness = omega * omega)
}

/** Les pages de groupe glissent sur ce ressort (`ONTMouvement.pageDeGroupe`). */
internal val RESSORT_DES_PAGES: AnimationSpec<Float> = ressort(0.55f)

/** Un rond de verre de 49 dp (`RoundGlassButton`) ; [plein] pour « Terminé ». */
@Composable
private fun RondDeVerre(
    icone: ImageVector,
    description: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    plein: Boolean = false,
    actif: Boolean = true,
) {
    val theme = LocalReadingTheme.current
    val or = ONTColors.accent(theme)
    Box(
        modifier
            .size(Mesures.bouton)
            .clip(CircleShape)
            .background(if (plein) or else ONTColors.surface(theme).copy(alpha = 0.78f))
            .border(1.dp, ONTColors.ink(theme).copy(alpha = 0.12f), CircleShape)
            .clickable(enabled = actif, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icone, null, tint = if (plein) ONTColors.background(theme) else or)
    }
}

/**
 * La barre de « Rechercher dans les onglets » (iOS `TabSearchBar`) : le champ,
 * sa loupe et son effacement, puis le rond ✕ qui referme. Elle prend la place
 * de la barre des groupes et monte avec le clavier.
 */
@Composable
internal fun BarreDeRecherche(ui: RecentsUi) {
    val theme = LocalReadingTheme.current
    val focus = remember { androidx.compose.ui.focus.FocusRequester() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    val effacer = stringResource(R.string.clear)
    Row(
        Modifier
            .fillMaxWidth()
            .imePadding()
            .padding(start = Mesures.marge, end = Mesures.marge, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp),
    ) {
        Row(
            Modifier
                .weight(1f)
                .height(Mesures.bouton)
                .clip(RoundedCornerShape(50))
                .background(ONTColors.surface(theme).copy(alpha = 0.78f))
                .border(1.dp, ONTColors.ink(theme).copy(alpha = 0.12f), RoundedCornerShape(50))
                .padding(horizontal = Mesures.marge),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp),
        ) {
            Icon(Icons.Filled.Search, null, tint = ONTColors.inkSoft(theme))
            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                if (ui.tabQuery.isEmpty()) {
                    Text(stringResource(R.string.search_in_tabs), color = ONTColors.inkSoft(theme), fontSize = 17.sp, maxLines = 1)
                }
                androidx.compose.foundation.text.BasicTextField(
                    value = ui.tabQuery,
                    onValueChange = { ui.tabQuery = it },
                    singleLine = true,
                    textStyle = androidx.compose.ui.text.TextStyle(color = ONTColors.ink(theme), fontSize = 17.sp),
                    cursorBrush = androidx.compose.ui.graphics.SolidColor(ONTColors.accent(theme)),
                    keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(
                        autoCorrectEnabled = false,
                        imeAction = androidx.compose.ui.text.input.ImeAction.Search,
                    ),
                    modifier = Modifier.fillMaxWidth().focusRequester(focus).zoneDeSaisie(),
                )
            }
            if (ui.tabQuery.isNotEmpty()) {
                Icon(
                    Icons.Filled.Cancel,
                    null,
                    tint = ONTColors.inkSoft(theme),
                    modifier = Modifier
                        .size(22.dp)
                        .clip(CircleShape)
                        .clickable { ui.tabQuery = "" }
                        .semantics { contentDescription = effacer },
                )
            }
        }
        RondDeVerre(Icons.Filled.Close, stringResource(R.string.annuler), onClick = { ui.closeTabSearch() })
    }
}
