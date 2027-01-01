package com.labibleont.ont.features.recents

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.FloatingToolbarDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.HorizontalFloatingToolbar
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R

/**
 * **La barre de Récents, à l'idiome Pixel** (refonte, #788).
 *
 * Elle remplace la capsule de verre copiée de Safari — loupe, noms qui
 * défilent sous le doigt, deux ronds de part et d'autre —, que Gloire a
 * reconnue sur sa capture : « tu as juste repris celle d'iOS ». Sur un Pixel,
 * les actions d'un écran vivent dans une barre d'outils flottante Material 3
 * Expressive, et l'action qui conclut y est attachée en bouton principal.
 *
 * - « + » ouvre un nouvel onglet ;
 * - le nom du groupe courant déroule la liste des groupes, et « Gérer les
 *   groupes » ;
 * - « ⋯ » porte le menu de toujours : sélectionner, trier, copier, tout fermer ;
 * - ✓ « Terminé » ramène à la lecture.
 *
 * Changer de groupe se fait aussi en glissant la page, voir [RecentsTab].
 * En sélection, la barre se replie : les actions de la sélection sont en haut.
 */
@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
internal fun BarreExpressiveDesGroupes(
    model: RecentsModel,
    nouvelOnglet: () -> Unit,
    /** Ce que « + » ouvre, dit à voix haute : un onglet, ou le choix d'une ḥuqqah. */
    newTabLabel: String,
    termine: () -> Unit,
    gererLesGroupes: () -> Unit,
    enSelection: Boolean,
    menuDeLaCapsule: @Composable (ouvert: Boolean, fermer: () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    var listeOuverte by remember { mutableStateOf(false) }
    var menuOuvert by remember { mutableStateOf(false) }
    val groupes = model.tabs.groups
    val courant = model.current

    Box(
        modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        HorizontalFloatingToolbar(
            expanded = !enSelection,
            floatingActionButton = {
                FloatingToolbarDefaults.VibrantFloatingActionButton(
                    onClick = termine,
                    containerColor = ONTColors.accent(theme),
                    contentColor = ONTColors.screenBackground(theme),
                ) {
                    Icon(Icons.Filled.Check, contentDescription = stringResource(R.string.done))
                }
            },
            colors = FloatingToolbarDefaults.standardFloatingToolbarColors(),
        ) {
            if (!enSelection) {
                IconButton(onClick = nouvelOnglet) {
                    Icon(Icons.Filled.Add, contentDescription = newTabLabel)
                }
            }
            Box {
                TextButton(onClick = { listeOuverte = true }, enabled = !enSelection) {
                    Text(
                        titreDe(courant),
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = 160.dp),
                    )
                    Spacer(Modifier.width(2.dp))
                    Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
                }
                DropdownMenu(expanded = listeOuverte, onDismissRequest = { listeOuverte = false }) {
                    groupes.forEach { g ->
                        DropdownMenuItem(
                            text = { Text(titreDe(g), maxLines = 1, overflow = TextOverflow.Ellipsis) },
                            leadingIcon = {
                                if (g.id == courant.id) Icon(Icons.Filled.Check, contentDescription = null)
                            },
                            onClick = {
                                listeOuverte = false
                                if (g.id != courant.id) model.select(g.id)
                            },
                        )
                    }
                    HorizontalDivider()
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.manage_groups)) },
                        onClick = {
                            listeOuverte = false
                            gererLesGroupes()
                        },
                    )
                }
            }
            if (!enSelection) {
                Box {
                    IconButton(onClick = { menuOuvert = true }) {
                        Icon(Icons.Filled.MoreVert, contentDescription = stringResource(R.string.options))
                    }
                    menuDeLaCapsule(menuOuvert) { menuOuvert = false }
                }
            }
        }
    }
}
