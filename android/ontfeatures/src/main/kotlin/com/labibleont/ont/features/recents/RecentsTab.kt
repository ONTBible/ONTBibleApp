package com.labibleont.ont.features.recents

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.LibraryAdd
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.ViewAgenda
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTBookName
import com.labibleont.ont.designsystem.components.ONTBookNameStyle
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.search.SearchEngine
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Récents — les onglets de lecture, en cartes (iOS #608, `RecentsTab`).
 *
 * Une grille dans l'ordre d'ouverture, la carte « + » toujours là. Toucher une
 * carte : une surface couleur de page naît sur elle, grandit jusqu'à couvrir
 * l'écran, puis la Bible s'ouvre sur le passage, avec le focus d'arrivée.
 * Glisser une carte vers la gauche la ferme.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
public fun RecentsTab(
    model: RecentsModel,
    /** Le livre d'une carte, pour ses deux noms. */
    livreDe: (String) -> BookOutline?,
    /** L'extrait d'une carte — cinq lignes du verset, ou du début de l'unité. */
    extraitDe: (ReadingTab) -> String?,
    francaisRecu: Boolean,
    /** Le filtre du champ de l'onglet : les cartes par nom de livre. */
    filtre: String,
    onFiltre: (String) -> Unit,
    /** Ouvrir l'onglet : la Bible sur son passage, avec le focus. */
    onOuvrir: (ReadingTab) -> Unit,
    /** La carte « + » : retour au sommaire, le prochain livre ouvert remplit la carte. */
    onNouvelOnglet: () -> Unit,
    /** « Fermer tous les onglets » ramène aussi la Bible au sommaire. */
    onToutFermer: () -> Unit,
    mouvementReduit: Boolean,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val portee = rememberCoroutineScope()
    val groupe = model.current
    var nommer by remember { mutableStateOf(false) }
    var mesGroupes by remember { mutableStateOf(false) }
    var menuDuTitre by remember { mutableStateOf(false) }
    var menuOptions by remember { mutableStateOf(false) }

    // Les cartes visibles, filtrées par nom de livre (ONT ou français).
    val requete = SearchEngine.fold(filtre.trim())
    val visibles = groupe.tabs.filter { tab ->
        if (requete.isEmpty()) return@filter true
        val livre = livreDe(tab.bookId) ?: return@filter true
        listOfNotNull(livre.title, livre.french).any { SearchEngine.fold(it).contains(requete) }
    }

    // ## La surface qui s'ouvre, et la carte qui part
    val cadres = remember { mutableStateMapOf<String, Rect>() }
    var ouverture by remember { mutableStateOf<Pair<Rect, () -> Unit>?>(null) }
    var fantome by remember { mutableStateOf<Fantome?>(null) }

    fun entrer(cle: String, atterrir: () -> Unit) {
        val depuis = cadres[cle]
        if (mouvementReduit || depuis == null) {
            atterrir()
            return
        }
        ouverture = depuis to atterrir
    }

    Box(modifier.fillMaxSize().onGloballyPositioned { cadres["ecran"] = it.boundsInRoot() }) {
        Column(Modifier.fillMaxSize()) {
            // ## Le titre : le groupe courant, son menu pour en changer, et « … »
            Row(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.weight(1f)) {
                    Row(
                        Modifier.clickable { menuDuTitre = true },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            titreDe(groupe),
                            fontFamily = ONTFonts.display,
                            fontSize = 30.sp,
                            color = ONTColors.inkStrong(theme),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Icon(Icons.Filled.ExpandMore, contentDescription = null, tint = ONTColors.inkSoft(theme))
                    }
                    DropdownMenu(expanded = menuDuTitre, onDismissRequest = { menuDuTitre = false }) {
                        for (g in model.tabs.groups) {
                            DropdownMenuItem(
                                text = { Text(titreDe(g)) },
                                leadingIcon = {
                                    if (g.id == groupe.id) Icon(Icons.Filled.Check, contentDescription = null)
                                },
                                onClick = {
                                    menuDuTitre = false
                                    model.select(g.id)
                                },
                            )
                        }
                    }
                }
                Box {
                    IconButton(onClick = { menuOptions = true }) {
                        Icon(Icons.Filled.MoreHoriz, contentDescription = stringResource(R.string.options), tint = ONTColors.brandInk(theme))
                    }
                    DropdownMenu(expanded = menuOptions, onDismissRequest = { menuOptions = false }) {
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.new_group)) },
                            leadingIcon = { Icon(Icons.Filled.LibraryAdd, contentDescription = null) },
                            onClick = { menuOptions = false; nommer = true },
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.my_groups)) },
                            leadingIcon = { Icon(Icons.Filled.ViewAgenda, contentDescription = null) },
                            onClick = { menuOptions = false; mesGroupes = true },
                        )
                        HorizontalDivider()
                        // **Un seul rouge** : la croix et le texte dans le rouge
                        // destructif du système, pas la terre cuite de la
                        // marque — Gloire a refusé deux rouges côte à côte.
                        val rouge = MaterialTheme.colorScheme.error
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.close_all_tabs), color = rouge) },
                            leadingIcon = { Icon(Icons.Filled.Close, contentDescription = null, tint = rouge) },
                            enabled = groupe.tabs.isNotEmpty(),
                            onClick = {
                                menuOptions = false
                                model.closeAll()
                                onToutFermer()
                            },
                        )
                    }
                }
            }

            // Le champ de l'onglet : il filtre les cartes par nom de livre, et
            // garde son texte à lui (iOS #608, point 8).
            OutlinedTextField(
                value = filtre,
                onValueChange = onFiltre,
                placeholder = { Text(stringResource(R.string.search)) },
                leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                singleLine = true,
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = ONTColors.surface(theme),
                    unfocusedContainerColor = ONTColors.surface(theme),
                    focusedIndicatorColor = ONTColors.accent(theme),
                    unfocusedIndicatorColor = ONTColors.separator(theme),
                    cursorColor = ONTColors.accent(theme),
                    focusedLeadingIconColor = ONTColors.inkSoft(theme),
                    unfocusedLeadingIconColor = ONTColors.inkSoft(theme),
                ),
                modifier = Modifier.zoneDeSaisie().fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
            )

            LazyVerticalGrid(
                columns = GridCells.Adaptive(150.dp),
                contentPadding = PaddingValues(16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.weight(1f),
            ) {
                itemsIndexed(visibles, key = { _, tab -> tab.id }) { rang, tab ->
                    Apparition(rang, mouvementReduit) {
                        Carte(
                            tab = tab,
                            livre = livreDe(tab.bookId),
                            extrait = extraitDe(tab),
                            francaisRecu = francaisRecu,
                            active = tab.id == groupe.activeTabId,
                            onCadre = { cadres[tab.id] = it },
                            onOuvrir = {
                                entrer(tab.id) {
                                    model.activate(tab.id)
                                    onOuvrir(tab)
                                }
                            },
                            onFermer = { model.close(tab.id) },
                            onPartir = { cadre, decalage ->
                                // **Retirée du modèle tout de suite**, et une
                                // copie s'anime à part : laissée dans la grille
                                // pendant le réarrangement, la carte animée
                                // pouvait passer son état à sa voisine (le
                                // piège relevé par Pinkha).
                                fantome = Fantome(tab, cadre, decalage)
                                model.close(tab.id)
                            },
                            mouvementReduit = mouvementReduit,
                        )
                    }
                }
                item(key = "+") {
                    Apparition(visibles.size, mouvementReduit) {
                        CarteNouvelle(
                            onCadre = { cadres["+"] = it },
                            onClick = { entrer("+", onNouvelOnglet) },
                        )
                    }
                }
                if (groupe.tabs.isEmpty()) {
                    item(span = { GridItemSpan(maxLineSpan) }) {
                        Text(
                            stringResource(R.string.recents_hint),
                            fontSize = 13.sp,
                            color = ONTColors.inkSoft(theme),
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }

        // La copie de la carte qui part, au-dessus de la grille.
        fantome?.let { f ->
            FantomeQuiPart(f, mouvementReduit) { fantome = null }
        }

        // La surface couleur de page, de la carte à l'écran.
        ouverture?.let { (depuis, atterrir) ->
            SurfaceQuiSOuvre(depuis, cadres["ecran"], theme.let { ONTColors.background(it) }) {
                atterrir()
                portee.launch {
                    delay(250)
                    ouverture = null
                }
            }
        }
    }

    if (nommer) {
        var nom by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { nommer = false },
            title = { Text(stringResource(R.string.new_group)) },
            text = {
                OutlinedTextField(
                    value = nom,
                    onValueChange = { nom = it },
                    placeholder = { Text(stringResource(R.string.group_name)) },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(onClick = { model.addGroup(nom); nommer = false }, enabled = nom.isNotBlank()) {
                    Text(stringResource(R.string.create))
                }
            },
            dismissButton = { TextButton(onClick = { nommer = false }) { Text(stringResource(R.string.annuler)) } },
            containerColor = ONTColors.surface(theme),
        )
    }

    if (mesGroupes) {
        ModalBottomSheet(
            onDismissRequest = { mesGroupes = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = ONTColors.screenBackground(theme),
        ) {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.my_groups),
                        fontFamily = ONTFonts.display,
                        fontSize = 22.sp,
                        color = ONTColors.inkStrong(theme),
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = { mesGroupes = false }) { Text(stringResource(R.string.close)) }
                }
                for (g in model.tabs.groups) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clickable { model.select(g.id); mesGroupes = false }
                            .padding(vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(titreDe(g), color = ONTColors.ink(theme), fontSize = 17.sp)
                            Text("${g.tabs.size}", color = ONTColors.inkSoft(theme), fontSize = 12.sp)
                        }
                        if (g.id == groupe.id) Icon(Icons.Filled.Check, contentDescription = null, tint = ONTColors.accent(theme))
                        // Le principal ne se supprime pas.
                        if (!g.isMain) {
                            IconButton(onClick = { model.delete(g.id) }) {
                                Icon(Icons.Filled.Delete, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                            }
                        }
                    }
                }
                Spacer(Modifier.size(24.dp))
            }
        }
    }
}

@Composable
private fun titreDe(groupe: ReadingTabGroup): String =
    if (groupe.isMain) stringResource(R.string.recents) else groupe.name

/** Une carte qui part : la copie animée, hors de la grille. */
private class Fantome(val tab: ReadingTab, val cadre: Rect, val decalage: Float)

/** La cascade d'apparition : chaque carte un peu après la précédente. */
@Composable
private fun Apparition(rang: Int, mouvementReduit: Boolean, contenu: @Composable () -> Unit) {
    val montee = remember { Animatable(if (mouvementReduit) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!mouvementReduit) {
            delay(40L * rang.coerceAtMost(12))
            montee.animateTo(1f, spring(dampingRatio = 0.8f, stiffness = Spring.StiffnessMediumLow))
        }
    }
    Box(Modifier.graphicsLayer { alpha = montee.value; translationY = (1f - montee.value) * 24.dp.toPx() }) { contenu() }
}

@Composable
private fun Carte(
    tab: ReadingTab,
    livre: BookOutline?,
    extrait: String?,
    francaisRecu: Boolean,
    active: Boolean,
    onCadre: (Rect) -> Unit,
    onOuvrir: () -> Unit,
    onFermer: () -> Unit,
    onPartir: (Rect, Float) -> Unit,
    mouvementReduit: Boolean,
) {
    val theme = LocalReadingTheme.current
    val forme = RoundedCornerShape(ONTRadius.card)
    val hauteurMin = (170f * LocalDensity.current.fontScale).dp
    val densite = LocalDensity.current
    val portee = rememberCoroutineScope()
    val glisse = remember { Animatable(0f) }
    var largeur by remember { mutableStateOf(1f) }
    var cadre by remember { mutableStateOf(Rect.Zero) }
    val unite = tab.chapterId.removePrefix("${tab.bookId}-")
    val adresse = tab.verse?.let { ReferenceStyle.chapterVerse(unite, it.toString()) } ?: unite

    Box(
        Modifier
            .onGloballyPositioned {
                largeur = it.size.width.toFloat()
                cadre = it.boundsInRoot()
                onCadre(cadre)
            }
            .offset { IntOffset(glisse.value.roundToInt(), 0) }
            .alpha(1f - (-glisse.value / largeur).coerceIn(0f, 1f) * 0.6f)
            // **Vers la gauche, elle se ferme** ; vers la droite, rien — c'est
            // le panneau. Au-delà de 35 % de sa largeur, ou d'un geste vif.
            .pointerInput(Unit) {
                awaitEachGesture {
                    val premier = awaitFirstDown(requireUnconsumed = false)
                    var dx = 0f
                    var dy = 0f
                    var pris = false
                    val vitesses = VelocityTracker()
                    while (true) {
                        val ev = awaitPointerEvent()
                        val doigt = ev.changes.firstOrNull { it.id == premier.id } ?: break
                        if (!doigt.pressed) break
                        val d = doigt.positionChange()
                        vitesses.addPosition(doigt.uptimeMillis, doigt.position)
                        if (!pris) {
                            dx += d.x
                            dy += d.y
                            if (abs(dx) + abs(dy) < viewConfiguration.touchSlop) continue
                            if (dx < 0f && abs(dx) > 1.5f * abs(dy)) pris = true else break
                        }
                        portee.launch { glisse.snapTo((glisse.value + d.x).coerceAtMost(0f)) }
                        doigt.consume()
                    }
                    if (!pris) return@awaitEachGesture
                    val vx = vitesses.calculateVelocity().x
                    val ferme = -glisse.value > largeur * 0.35f || vx < -600f * densite.density
                    portee.launch {
                        if (ferme) {
                            if (mouvementReduit) onFermer() else onPartir(cadre, glisse.value)
                        } else {
                            glisse.animateTo(0f, spring(dampingRatio = 0.7f))
                        }
                    }
                }
            },
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .heightIn(min = hauteurMin)
                .clip(forme)
                .background(ONTColors.surface(theme))
                .border(if (active) BorderStroke(2.dp, ONTColors.accent(theme)) else BorderStroke(0.dp, ONTColors.surface(theme)), forme)
                .clickable(onClick = onOuvrir)
                .padding(start = 12.dp, top = 12.dp, bottom = 12.dp, end = 28.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            val apres: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {
                Text(adresse, fontFamily = ONTFonts.display, fontSize = 15.sp, color = ONTColors.accent(theme), maxLines = 1, softWrap = false)
            }
            if (livre != null) {
                ONTBookName(
                    ont = livre.title,
                    french = livre.french,
                    gloss = livre.glose,
                    receivedFrench = francaisRecu,
                    style = ONTBookNameStyle.LABEL,
                    accessory = apres,
                )
            } else {
                Row { Text(tab.bookId, color = ONTColors.ink(theme)); apres() }
            }
            Text(
                extrait.orEmpty(),
                fontSize = 13.sp,
                color = ONTColors.inkSoft(theme),
                maxLines = 5,
                overflow = TextOverflow.Ellipsis,
            )
        }
        val fermer = stringResource(R.string.close_tab)
        IconButton(
            onClick = onFermer,
            modifier = Modifier.align(Alignment.TopEnd).size(36.dp).semantics { contentDescription = fermer },
        ) {
            Icon(Icons.Filled.Cancel, contentDescription = null, tint = ONTColors.inkSoft(theme).copy(alpha = 0.7f))
        }
    }
}

@Composable
private fun CarteNouvelle(onCadre: (Rect) -> Unit, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    val hauteurMin = (170f * LocalDensity.current.fontScale).dp
    val nom = stringResource(R.string.new_tab)
    val encre = ONTColors.ink(theme).copy(alpha = 0.18f)
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = hauteurMin)
            .onGloballyPositioned { onCadre(it.boundsInRoot()) }
            .clip(RoundedCornerShape(ONTRadius.card))
            // Le pointillé : la carte à remplir.
            .drawBehind {
                val r = ONTRadius.card.toPx()
                drawRoundRect(
                    color = encre,
                    cornerRadius = CornerRadius(r, r),
                    style = Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                )
            }
            .clickable(onClick = onClick)
            .semantics { contentDescription = nom },
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.Add, contentDescription = null, tint = ONTColors.accent(theme), modifier = Modifier.size(34.dp))
    }
}

/** La copie d'une carte qui part vers la gauche et s'efface. */
@Composable
private fun FantomeQuiPart(f: Fantome, mouvementReduit: Boolean, fin: () -> Unit) {
    val theme = LocalReadingTheme.current
    val densite = LocalDensity.current
    val x = remember { Animatable(f.decalage) }
    LaunchedEffect(f) {
        if (!mouvementReduit) x.animateTo(-f.cadre.width * 1.2f, tween(180))
        fin()
    }
    with(densite) {
        Box(
            Modifier
                .offset { IntOffset((f.cadre.left + x.value).roundToInt(), f.cadre.top.roundToInt()) }
                .width(f.cadre.width.toDp())
                .heightIn(min = f.cadre.height.toDp())
                .alpha(1f - (-x.value / f.cadre.width).coerceIn(0f, 1f) * 0.6f)
                .clip(RoundedCornerShape(ONTRadius.card))
                .background(ONTColors.surface(theme)),
        )
    }
}

/** La surface couleur de page qui grandit de la carte jusqu'à l'écran. */
@Composable
private fun SurfaceQuiSOuvre(depuis: Rect, ecran: Rect?, couleur: androidx.compose.ui.graphics.Color, arrivee: () -> Unit) {
    val cible = ecran ?: return
    val densite = LocalDensity.current
    val avance = remember { Animatable(0f) }
    LaunchedEffect(depuis) {
        avance.animateTo(1f, spring(dampingRatio = 0.86f, stiffness = Spring.StiffnessMediumLow))
        arrivee()
    }
    val a = avance.value.coerceIn(0f, 1f)
    fun mix(x: Float, y: Float) = x + (y - x) * a
    val gauche = mix(depuis.left, cible.left) - cible.left
    val haut = mix(depuis.top, cible.top) - cible.top
    with(densite) {
        Box(
            Modifier
                .offset { IntOffset(gauche.roundToInt(), haut.roundToInt()) }
                .width(mix(depuis.width, cible.width).toDp())
                .heightIn(min = mix(depuis.height, cible.height).toDp())
                .clip(RoundedCornerShape((ONTRadius.card.value * (1f - a)).dp))
                .background(couleur),
        )
    }
}
