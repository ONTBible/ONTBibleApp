package com.labibleont.ont.features.recents

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.reader.ReadingTabGroup
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/*
 * La barre des groupes de Récents (iOS `GroupSwitcher.swift`, #636) — R3.
 *
 * [+]  ( Récents  Étude  Psaumes )  [✓]
 *
 * Toucher un nom y passe ; toucher le groupe courant ouvre « Groupes
 * d'onglets ». Glisser fait défiler les noms sous une loupe (× 1,14) qui suit
 * le doigt au pixel, et les pages suivent. Le relâchement se fait en trois
 * temps : le nom se centre (0,3 s), la capsule se rétracte à +720 ms
 * (ressort 0,53 s), la rangée glisse à sa place de repos à +1 370 ms
 * (ressort 0,52 s). Le verre rebondit au relâchement (0,5 s, rebond 0,41).
 */

/** Les mesures d'iOS (`GroupSwitcherMetrics`). */
private object Mesures {
    const val LOUPE = 1.14f
    val largeurMinDeLaLoupe = 112.dp
    val hauteur = 48.dp
    val bouton = 49.dp
    val ecartDesNoms = 32.dp // spacing.xxl
    val marge = 16.dp // spacing.l
    val retrait = 36.dp // spacing.xxl + spacing.xs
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

@Composable
internal fun BarreDesGroupes(
    model: RecentsModel,
    /** La position fractionnaire des pages : 1,5 = entre le 2ᵉ et le 3ᵉ groupe. */
    position: Animatable<Float, AnimationVector1D>,
    onDefilement: (Boolean) -> Unit,
    nouvelOnglet: () -> Unit,
    termine: () -> Unit,
    gererLesGroupes: () -> Unit,
    enSelection: Boolean,
    menuDeLaCapsule: @Composable (ouvert: Boolean, fermer: () -> Unit) -> Unit,
    mouvementReduit: Boolean,
    modifier: Modifier = Modifier,
) {
    val densite = LocalDensity.current
    val px = { d: androidx.compose.ui.unit.Dp -> with(densite) { d.toPx() } }

    var largeurDeLaBarre by remember { mutableFloatStateOf(0f) }
    var deploye by remember { mutableStateOf(enSelection) }
    var ressortDeLargeur by remember { mutableStateOf(ressort(0.4f, 0.18f)) }
    val decalageDesBoutons by animateFloatAsState(
        targetValue = if (deploye) px(Mesures.retrait) + px(Mesures.bouton) / 2 + px(27.dp) else 0f,
        animationSpec = if (mouvementReduit) snap() else ressortDeLargeur,
        label = "boutons",
    )
    val boutonsVisibles = !deploye

    Box(
        modifier
            .fillMaxWidth()
            .padding(start = Mesures.retrait, end = Mesures.retrait, bottom = 16.dp)
            .onSizeChanged { largeurDeLaBarre = it.width.toFloat() },
        contentAlignment = Alignment.Center,
    ) {
        RondDeVerre(
            Icons.Filled.Add,
            stringResource(R.string.new_tab),
            onClick = nouvelOnglet,
            modifier = Modifier
                .align(Alignment.CenterStart)
                .offset { IntOffset(-decalageDesBoutons.roundToInt(), 0) },
            actif = boutonsVisibles,
        )
        RondDeVerre(
            Icons.Filled.Check,
            stringResource(R.string.done),
            onClick = termine,
            plein = true,
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .offset { IntOffset(decalageDesBoutons.roundToInt(), 0) },
            actif = boutonsVisibles,
        )
        if (largeurDeLaBarre > 0f) {
            Capsule(
                model = model,
                position = position,
                largeurDeLaBarre = largeurDeLaBarre,
                deploye = deploye,
                onDeploye = { valeur, spec ->
                    ressortDeLargeur = spec
                    deploye = valeur
                },
                ressortDeLargeur = ressortDeLargeur,
                onDefilement = onDefilement,
                gererLesGroupes = gererLesGroupes,
                enSelection = enSelection,
                menuDeLaCapsule = menuDeLaCapsule,
                mouvementReduit = mouvementReduit,
            )
        }
    }
    // En sélection, la capsule reste déployée (elle tient le groupe au centre).
    LaunchedEffect(enSelection) {
        if (enSelection) {
            ressortDeLargeur = ressort(0.4f, 0.18f)
            deploye = true
        }
    }
}

@Composable
private fun Capsule(
    model: RecentsModel,
    position: Animatable<Float, AnimationVector1D>,
    largeurDeLaBarre: Float,
    deploye: Boolean,
    onDeploye: (Boolean, AnimationSpec<Float>) -> Unit,
    ressortDeLargeur: AnimationSpec<Float>,
    onDefilement: (Boolean) -> Unit,
    gererLesGroupes: () -> Unit,
    enSelection: Boolean,
    menuDeLaCapsule: @Composable (Boolean, () -> Unit) -> Unit,
    mouvementReduit: Boolean,
) {
    val theme = LocalReadingTheme.current
    val densite = LocalDensity.current
    val vibreur = LocalHapticFeedback.current
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val portee = rememberCoroutineScope()
    val px = { d: androidx.compose.ui.unit.Dp -> with(densite) { d.toPx() } }
    val groupes = model.tabs.groups
    val courant = model.current.id
    val enSelectionAJour by rememberUpdatedState(enSelection)

    val largeurs = remember { mutableStateMapOf<String, Float>() }
    var defilement by remember { mutableStateOf<Float?>(null) } // scrollDX
    var ancre by remember { mutableStateOf<String?>(null) }
    var decalageTenu by remember { mutableStateOf<Float?>(null) } // heldOffset
    var tientLeCentre by remember { mutableStateOf(enSelection) } // holdsCenter
    var loupeVisible by remember { mutableStateOf(false) }
    var numeroDuGeste by remember { mutableIntStateOf(0) }
    var menuOuvert by remember { mutableStateOf(false) }
    var ressortDeLaRangee by remember { mutableStateOf(RESSORT_DES_PAGES) }
    val gonflement = remember { Animatable(1f) } // glassLift
    val loupe by animateFloatAsState(
        if (loupeVisible) Mesures.LOUPE else 1f,
        if (mouvementReduit) snap() else ressort(0.2f),
        label = "loupe",
    )

    val hauteur = px(Mesures.hauteur)
    val marge = px(Mesures.marge)
    val ecart = px(Mesures.ecartDesNoms)

    // Le centre de chaque nom dans la rangée, depuis son début.
    val centres: Map<String, Float> = run {
        var x = marge
        groupes.associate { g ->
            val w = largeurs[g.id] ?: 0f
            val c = x + w / 2
            x += w + ecart
            g.id to c
        }
    }
    val largeurDeLaRangee = marge * 2 + groupes.sumOf { (largeurs[it.id] ?: 0f).toDouble() }.toFloat() +
        ecart * max(groupes.size - 1, 0)
    val largeurMax = max(0f, largeurDeLaBarre - 2 * (px(Mesures.bouton) + px(8.dp)))
    val largeurNecessaire = run {
        val i = groupes.indexOfFirst { it.id == courant }
        if (i < 0) return@run 0f
        val dernier = groupes[max(i, min(1, groupes.size - 1))].id
        (centres[dernier] ?: 0f) + (largeurs[dernier] ?: 0f) / 2 + marge
    }
    val largeurVisee = if (deploye) max(0f, largeurDeLaBarre - 2 * px(4.dp)) else min(largeurMax, max(largeurNecessaire, hauteur * 2))
    val largeur by animateFloatAsState(largeurVisee, if (mouvementReduit) snap() else ressortDeLargeur, label = "capsule")

    // Le geste vit plus longtemps qu'une composition : il lit ces valeurs à
    // jour, sans quoi il calculerait sur les centres de son début.
    val centresAJour by rememberUpdatedState(centres)
    val deployeAJour by rememberUpdatedState(deploye)
    val onDeployeAJour by rememberUpdatedState(onDeploye)
    val onDefilementAJour by rememberUpdatedState(onDefilement)
    val gererAJour by rememberUpdatedState(gererLesGroupes)

    fun centrer(id: String, w: Float): Float = w / 2 - (centresAJour[id] ?: 0f)
    fun repos(w: Float): Float {
        if (largeurNecessaire <= largeurMax) return 0f
        val plusBas = min(0f, w - largeurDeLaRangee)
        return centrer(courant, w).coerceIn(plusBas, 0f)
    }
    val base = centrer(ancre ?: courant, largeur)
    val decalageVise = defilement?.let { base + it }
        ?: (if (tientLeCentre) centrer(courant, largeur) else null)
        ?: decalageTenu
        ?: repos(largeur)
    val decalage = remember { Animatable(decalageVise) }
    LaunchedEffect(decalageVise, defilement != null) {
        if (defilement != null || mouvementReduit) decalage.snapTo(decalageVise) else decalage.animateTo(decalageVise, ressortDeLaRangee)
    }

    fun plusProche(dansLaRangee: Float): String? = centresAJour.minByOrNull { abs(it.value - dansLaRangee) }?.key
    fun choisir(id: String?) {
        if (id == null || id == model.current.id) return
        model.select(id)
        vibreur.performHapticFeedback(HapticFeedbackType.TextHandleMove)
    }
    fun indexFractionnaire(dansLaRangee: Float): Float {
        val points = model.tabs.groups.mapNotNull { centresAJour[it.id] }
        if (points.size < 2) return 0f
        if (dansLaRangee <= points.first()) return 0f
        if (dansLaRangee >= points.last()) return (points.size - 1).toFloat()
        val i = points.indexOfLast { it <= dansLaRangee }.coerceAtLeast(0)
        val portee = points[i + 1] - points[i]
        return i + if (portee > 0) (dansLaRangee - points[i]) / portee else 0f
    }
    fun elastique(dx: Float, w: Float, b: Float): Float {
        val points = model.tabs.groups.mapNotNull { centresAJour[it.id] }
        if (points.isEmpty()) return dx
        val plusBas = w / 2 - b - points.last()
        val plusHaut = w / 2 - b - points.first()
        return when {
            dx < plusBas -> plusBas + (dx - plusBas) * 0.3f
            dx > plusHaut -> plusHaut + (dx - plusHaut) * 0.3f
            else -> dx
        }
    }

    // La sélection garde la capsule déployée et le groupe au centre ; en
    // sortir la rétracte, puis rend la rangée à son repos.
    LaunchedEffect(enSelection) {
        numeroDuGeste += 1
        if (enSelection) {
            tientLeCentre = true
            decalageTenu = null
        } else {
            val n = numeroDuGeste
            onDeploye(false, ressort(0.53f))
            if (!mouvementReduit) delay(450)
            if (n == numeroDuGeste && defilement == null) {
                ressortDeLaRangee = ressort(0.52f)
                tientLeCentre = false
            }
        }
    }

    val groupesDescription = stringResource(R.string.tab_groups)
    val titreCourant = groupes.firstOrNull { it.id == courant }?.let { titreDe(it) } ?: ""
    val indexCourant = groupes.indexOfFirst { it.id == courant }.coerceAtLeast(0)
    val reposDeLaLoupe = (largeurs[courant] ?: px(80.dp)) + px(24.dp)
    val largeurDeLaLoupeAuRepos by animateFloatAsState(
        reposDeLaLoupe,
        if (mouvementReduit) snap() else ressort(0.4f, 0.4f),
        label = "loupe-largeur",
    )

    Box(
        Modifier
            .width(with(densite) { largeur.toDp() })
            .height(Mesures.hauteur)
            .clip(RoundedCornerShape(50))
            .background(ONTColors.surface(theme).copy(alpha = 0.78f))
            .border(1.dp, ONTColors.ink(theme).copy(alpha = 0.12f), RoundedCornerShape(50))
            .semantics {
                contentDescription = groupesDescription
                stateDescription = titreCourant
                val dernier = max(groupes.size - 1, 1).toFloat()
                progressBarRangeInfo = ProgressBarRangeInfo(indexCourant.toFloat(), 0f..dernier, max(groupes.size - 2, 0))
                setProgress { v ->
                    groupes.getOrNull(v.roundToInt().coerceIn(0, groupes.size - 1))?.let { model.select(it.id) }
                    true
                }
                onClick { gererLesGroupes(); true }
                onLongClick { menuOuvert = true; true }
            }
            // Pas la largeur en clé : elle change pendant que la capsule se
            // déploie, et relancer le geste l'annulait en plein vol — les pages
            // restaient alors à mi-course.
            .pointerInput(groupes.map { it.id }) {
                val dureeDAppuiLong = viewConfiguration.longPressTimeoutMillis
                awaitEachGesture {
                    val premier = awaitFirstDown(requireUnconsumed = false)
                    val w = size.width.toFloat()
                    fun debut(x: Float) = if (rtl) w - x else x
                    numeroDuGeste += 1
                    decalageTenu = decalage.value
                    tientLeCentre = false
                    loupeVisible = true
                    portee.launch { gonflement.animateTo(Mesures.LOUPE, if (mouvementReduit) snap() else ressort(0.2f)) }
                    var dx = 0f
                    var defile = false
                    var dernierX = debut(premier.position.x)
                    val vitesses = VelocityTracker()
                    vitesses.addPosition(premier.uptimeMillis, premier.position)
                    var appuiLong = false
                    while (true) {
                        val ev = if (defile || abs(dx) > 0f) {
                            awaitPointerEvent()
                        } else {
                            withTimeoutOrNull(dureeDAppuiLong) { awaitPointerEvent() }
                        }
                        if (ev == null) {
                            // Appui long sans bouger : le menu de la capsule.
                            appuiLong = true
                            break
                        }
                        val doigt = ev.changes.firstOrNull { it.id == premier.id } ?: break
                        if (!doigt.pressed) {
                            dernierX = debut(doigt.position.x)
                            break
                        }
                        val d = doigt.positionChange().x * if (rtl) -1f else 1f
                        dx += d
                        dernierX = debut(doigt.position.x)
                        vitesses.addPosition(doigt.uptimeMillis, doigt.position)
                        if (!defile && abs(dx) > 4.dp.toPx()) {
                            defile = true
                            ancre = model.current.id
                            onDefilementAJour(true)
                            defilement = 0f
                            if (!deployeAJour) onDeployeAJour(true, ressort(0.4f, 0.18f))
                        }
                        if (defile) {
                            val b = centrer(ancre ?: model.current.id, w)
                            val glisse = elastique(dx / Mesures.LOUPE, w, b)
                            defilement = glisse
                            val dansLaRangee = w / 2 - (b + glisse)
                            portee.launch { position.snapTo(indexFractionnaire(dansLaRangee)) }
                            choisir(plusProche(dansLaRangee))
                            doigt.consume()
                        }
                    }

                    loupeVisible = false
                    portee.launch { gonflement.animateTo(1f, if (mouvementReduit) snap() else ressort(0.5f, 0.41f)) }
                    if (appuiLong) {
                        decalageTenu = null
                        menuOuvert = true
                        vibreur.performHapticFeedback(HapticFeedbackType.LongPress)
                        // Attendre que le doigt se lève, sans rien faire d'autre.
                        while (true) {
                            val ev = awaitPointerEvent()
                            if (ev.changes.none { it.pressed }) break
                        }
                        return@awaitEachGesture
                    }

                    if (!defile) {
                        val touche = plusProche(dernierX - decalage.value)
                        if (touche == model.current.id) {
                            decalageTenu = null
                            gererAJour()
                        } else {
                            ressortDeLaRangee = ressort(0.32f)
                            decalageTenu = null
                            tientLeCentre = enSelectionAJour
                            choisir(touche)
                            portee.launch {
                                delay(400)
                                ressortDeLaRangee = RESSORT_DES_PAGES
                            }
                        }
                    } else {
                        val vx = vitesses.calculateVelocity().x * if (rtl) -1f else 1f
                        val b = centrer(ancre ?: model.current.id, w)
                        // La fin projetée du geste, comme `predictedEndTranslation`.
                        choisir(plusProche(w / 2 - (b + (dx + vx * 0.2f) / Mesures.LOUPE)))
                        ressortDeLaRangee = ressort(0.3f)
                        tientLeCentre = true
                        decalageTenu = null
                    }
                    defilement = null
                    ancre = null
                    val index = model.tabs.groups.indexOfFirst { it.id == model.current.id }.coerceAtLeast(0)
                    portee.launch { position.animateTo(index.toFloat(), if (mouvementReduit) snap() else RESSORT_DES_PAGES) }
                    onDefilementAJour(false)
                    if (!deployeAJour || enSelectionAJour) return@awaitEachGesture
                    val n = numeroDuGeste
                    portee.launch {
                        // Trois temps : centré tout de suite, rétracté à +720 ms,
                        // la rangée à son repos à +1 370 ms.
                        if (!mouvementReduit) delay(720)
                        if (n != numeroDuGeste || defilement != null) return@launch
                        onDeployeAJour(false, ressort(0.53f))
                        if (!mouvementReduit) delay(650)
                        if (n != numeroDuGeste || defilement != null) return@launch
                        ressortDeLaRangee = ressort(0.52f)
                        tientLeCentre = false
                    }
                }
            },
    ) {
        val encre = ONTColors.ink(theme)
        val encreForte = ONTColors.inkStrong(theme)
        val douce = ONTColors.inkSoft(theme)
        // La rangée des noms, hors de la loupe, avec ses bords fondus.
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { scaleX = loupe; scaleY = loupe; compositingStrategy = CompositingStrategy.Offscreen }
                .drawWithContent {
                    drawContent()
                    drawRect(
                        Brush.horizontalGradient(
                            0f to Color.Transparent, 0.12f to Color.Black, 0.88f to Color.Black, 1f to Color.Transparent,
                        ),
                        blendMode = BlendMode.DstIn,
                    )
                },
        ) {
            Rangee(groupes, decalage.value, couleur = { g ->
                if (loupeVisible) douce else if (g.id == courant) encre.copy(alpha = 0.8f) else douce
            }, onLargeur = { id, w -> if (largeurs[id] != w) largeurs[id] = w })
        }
        // La loupe : un verre autour du nom courant au repos, au centre pendant
        // le défilement ; dessous, les noms en clair.
        val inflation = (gonflement.value - 1f) / (Mesures.LOUPE - 1f)
        val largeurDeLaLoupe = max(largeurDeLaLoupeAuRepos * Mesures.LOUPE, px(Mesures.largeurMinDeLaLoupe))
        val largeurDuVerre = largeurDeLaLoupeAuRepos + (largeurDeLaLoupe - largeurDeLaLoupeAuRepos) * inflation
        val hauteurDuVerre = (hauteur - px(7.dp)) * gonflement.value
        val centreDuVerre = if (defilement == null) (centres[courant] ?: (largeur / 2)) + decalage.value else largeur / 2
        val xDuVerre = if (rtl) largeur - centreDuVerre else centreDuVerre
        val verre = RoundRect(
            left = xDuVerre - largeurDuVerre / 2,
            top = (hauteur - hauteurDuVerre) / 2,
            right = xDuVerre + largeurDuVerre / 2,
            bottom = (hauteur + hauteurDuVerre) / 2,
            cornerRadius = CornerRadius(hauteurDuVerre / 2),
        )
        Canvas(Modifier.fillMaxSize()) {
            val chemin = Path().apply { addRoundRect(verre) }
            drawPath(chemin, ONTColors.ink(theme).copy(alpha = if (loupeVisible) 0.16f else 0.10f))
            drawPath(chemin, ONTColors.ink(theme).copy(alpha = 0.18f), style = Stroke(1.dp.toPx()))
        }
        Box(
            Modifier
                .fillMaxSize()
                .drawWithContent {
                    clipPath(Path().apply { addRoundRect(verre) }) { this@drawWithContent.drawContent() }
                },
        ) {
            Box(Modifier.fillMaxSize().graphicsLayer { scaleX = loupe; scaleY = loupe }) {
                Rangee(groupes, decalage.value, couleur = { g ->
                    if (loupeVisible) encreForte else if (g.id == courant) encreForte else encre
                }, onLargeur = null)
            }
        }
        menuDeLaCapsule(menuOuvert) { menuOuvert = false }
    }
}

/** Les noms des groupes en une rangée, décalée de [decalage] depuis son début. */
@Composable
private fun Rangee(
    groupes: List<ReadingTabGroup>,
    decalage: Float,
    couleur: (ReadingTabGroup) -> Color,
    onLargeur: ((String, Float) -> Unit)?,
) {
    Row(
        Modifier
            .fillMaxSize()
            .wrapContentWidth(Alignment.Start, unbounded = true)
            .offset { IntOffset(decalage.roundToInt(), 0) }
            .padding(horizontal = Mesures.marge),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(Mesures.ecartDesNoms),
    ) {
        for (g in groupes) {
            Text(
                titreDe(g),
                fontSize = 21.3.sp,
                fontWeight = FontWeight.SemiBold,
                color = couleur(g),
                maxLines = 1,
                softWrap = false,
                modifier = if (onLargeur != null) Modifier.onSizeChanged { onLargeur(g.id, it.width.toFloat()) } else Modifier,
            )
        }
    }
}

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
