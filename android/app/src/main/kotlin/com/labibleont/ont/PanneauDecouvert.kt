package com.labibleont.ont

import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import androidx.compose.ui.zIndex
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R as FeaturesR
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/**
 * Un panneau **découvert** sous la vue principale, et non posé par-dessus.
 *
 * ## Pourquoi pas `ModalNavigationDrawer`
 *
 * Il pose le tiroir **sur** le contenu. Le geste décidé par Gloire le
 * 11 décembre 2026 (iOS, `qahal-dans-un-panneau`), devant les apps Claude et
 * ChatGPT, est l'inverse : la vue principale, barre comprise, glisse comme une
 * carte — coins arrondis, ombre, voile — et découvre le panneau qui était
 * dessous. D'où un décalage (`offset`), un découpage et une ombre sur le
 * contenu, et le panneau au fond.
 *
 * ## Le mouvement
 *
 * - largeur : min(86 % de l'écran, 410 dp) — réglée par Gloire téléphone en main, le 11 décembre 2026 : 90 % poussait la carte trop loin ;
 * - le panneau ne coulisse pas, il **recule** : échelle 0,90 couvert → 1
 *   découvert, sous une ombre de 70 % qui se lève ;
 * - la carte rangée : voile de 60 %, coins de 40, ombre, liseré de lumière ;
 * - un ressort léger ; « réduire les animations » donne un fondu court, sans
 *   glissement ;
 * - en hébreu (de droite à gauche), tout se retourne : le panneau est à droite.
 *
 * ## Le geste
 *
 * Glisser vers l'ouverture, **n'importe où**, l'ouvre — seulement quand
 * [bordActif], c'est-à-dire à la racine d'un onglet ; ailleurs, le geste
 * appartient à la pile. Le bord reste au retour du système. Toucher ou
 * glisser la carte la referme, le retour du système aussi.
 */
@Composable
internal fun PanneauDecouvert(
    ouvert: Boolean,
    onOuvertChange: (Boolean) -> Unit,
    bordActif: Boolean,
    panneau: @Composable () -> Unit,
    contenu: @Composable () -> Unit,
) {
    val contexte = LocalContext.current
    val mouvementReduit = remember {
        Settings.Global.getFloat(contexte.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }
    val sens = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f
    val densite = LocalDensity.current
    val portee = rememberCoroutineScope()

    // 0 : fermé, 1 : ouvert. Le doigt le pose directement ; le ressort le mène
    // à sa cible au relâcher.
    val avancement = remember { Animatable(if (ouvert) 1f else 0f) }
    // Sous « réduire les animations », la carte saute à sa place et seul ce
    // fondu se voit.
    val fondu = remember { Animatable(if (ouvert) 1f else 0f) }

    suspend fun allerA(cible: Float) {
        if (mouvementReduit) {
            avancement.snapTo(cible)
            fondu.animateTo(cible, tween(150))
        } else {
            fondu.snapTo(1f)
            avancement.animateTo(cible, spring(dampingRatio = 0.82f, stiffness = Spring.StiffnessMediumLow))
        }
    }
    LaunchedEffect(ouvert) { allerA(if (ouvert) 1f else 0f) }

    BackHandler(enabled = ouvert) { onOuvertChange(false) }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        val largeur = min(maxWidth * 0.86f, 410.dp)
        val largeurPx = with(densite) { largeur.toPx() }

        val relacher: suspend (Float) -> Unit = { vitesse ->
            val voulu = when {
                sens * vitesse > 800f -> true
                sens * vitesse < -800f -> false
                else -> avancement.value > 0.5f
            }
            if (voulu == ouvert) allerA(if (voulu) 1f else 0f) else onOuvertChange(voulu)
        }
        // Le doigt pose l'avancement : `d` est un déplacement **à l'écran**,
        // en pixels physiques ; en droite-à-gauche, ouvrir va vers la gauche.
        val suivre: (Float) -> Unit = { d ->
            portee.launch { avancement.snapTo((avancement.value + sens * d / largeurPx).coerceIn(0f, 1f)) }
        }

        // Le panneau, au fond. Il ne coulisse pas, il **recule** : 0,90 couvert,
        // 1 découvert, et une ombre qui le noie à 70 % tant que la carte le
        // couvre (spécification finale validée par Gloire sur iPhone).
        val decouvert = avancement.value.coerceIn(0f, 1f)
        // **Fermé, il n'est pas monté** (iOS #608) : monté derrière la lecture,
        // même invisible, il restait lu par TalkBack et par les épreuves.
        if (ouvert || avancement.value > 0f) Box(
            Modifier
                .align(Alignment.TopStart)
                .width(largeur)
                .fillMaxHeight()
                .graphicsLayer {
                    val echelle = 0.90f + 0.10f * decouvert
                    scaleX = echelle
                    scaleY = echelle
                    alpha = if (avancement.value > 0f) fondu.value.coerceIn(0f, 1f) else 0f
                },
        ) {
            panneau()
            Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.70f * (1f - decouvert))))
        }

        // La carte : la vue principale, barre comprise.
        //
        // **Bornée pour la forme, libre pour la position.** Le ressort dépasse
        // sa cible au retour — c'est le rebond voulu —, et `avancement` passe
        // un instant sous 0. Un rayon de coin négatif fait planter Compose
        // (« Corner size in Px can't be negative ») : mesuré sur l'émulateur,
        // le 11 décembre 2026, au premier toucher qui refermait la carte.
        val ouverture = avancement.value.coerceIn(0f, 1f)
        val coin = 40.dp * ouverture
        Box(
            Modifier
                .fillMaxSize()
                .zIndex(1f)
                // **N'importe où sur l'écran**, comme dans Claude — décision
                // de Gloire au premier essai sur iPhone, le 11 décembre 2026 :
                // un mouvement nettement horizontal vers l'ouverture
                // (|vx| > 1,5 × |vy|), à la racine seulement. Le bord reste au
                // retour du système.
                //
                // Posé **avant** le décalage, donc dans l'espace de l'écran,
                // et **seulement fermé** : ouvert, sa zone couvrirait le
                // panneau et lui volerait ses touchers.
                .then(
                    if (!ouvert && bordActif) {
                        Modifier.pointerInput(largeurPx, sens) {
                            awaitEachGesture {
                                val premier = awaitFirstDown(requireUnconsumed = false)
                                var dx = 0f
                                var dy = 0f
                                var pris = false
                                val vitesses = VelocityTracker()
                                while (true) {
                                    // Passe `Main` : les enfants voient le
                                    // mouvement d'abord. Un carrousel ou une
                                    // liste qui le consomme l'emporte.
                                    val evenement = awaitPointerEvent(PointerEventPass.Main)
                                    val doigt = evenement.changes.firstOrNull { it.id == premier.id } ?: break
                                    if (!doigt.pressed) break
                                    val delta = doigt.positionChange()
                                    vitesses.addPosition(doigt.uptimeMillis, doigt.position)
                                    if (!pris) {
                                        if (doigt.isConsumed) break
                                        dx += delta.x
                                        dy += delta.y
                                        if (abs(dx) + abs(dy) < viewConfiguration.touchSlop) continue
                                        if (sens * dx > 0f && abs(dx) > 1.5f * abs(dy)) pris = true else break
                                    } else {
                                        suivre(delta.x)
                                    }
                                    doigt.consume()
                                }
                                if (pris) portee.launch { relacher(vitesses.calculateVelocity().x) }
                            }
                        }
                    } else {
                        Modifier
                    },
                )
                .offset { IntOffset((avancement.value * largeurPx).roundToInt(), 0) }
                .graphicsLayer {
                    shape = RoundedCornerShape(coin)
                    clip = ouverture > 0f
                    shadowElevation = 24.dp.toPx() * ouverture
                }
                // Le liseré de lumière sur la bordure de la carte rangée : un
                // dégradé blanc, 38 % en haut, 6 % en bas, d'un point, qui
                // paraît avec l'avancement.
                .then(
                    if (ouverture > 0f) {
                        Modifier.border(
                            1.dp,
                            Brush.verticalGradient(
                                listOf(
                                    Color.White.copy(alpha = 0.38f * ouverture),
                                    Color.White.copy(alpha = 0.06f * ouverture),
                                ),
                            ),
                            RoundedCornerShape(coin),
                        )
                    } else {
                        Modifier
                    },
                ),
        ) {
            contenu()
            if (ouverture > 0f) {
                // Le voile, qui rend aussi la carte entière touchable : la
                // toucher ou la glisser referme, et rien dessous ne répond.
                val fermer = stringResource(FeaturesR.string.close)
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.60f * ouverture * fondu.value))
                        .pointerInput(largeurPx, sens) {
                            // **Mesuré à l'écran, pas dans la carte.** La carte
                            // suit le doigt : dans ses propres coordonnées, le
                            // doigt ne bouge presque pas, et la carte ne se
                            // refermait jamais — le défaut trouvé sur iOS. On
                            // rajoute donc son décalage courant à chaque
                            // position.
                            awaitEachGesture {
                                val premier = awaitFirstDown()
                                fun aLEcran(x: Float) = x + sens * avancement.value * largeurPx
                                var dernier = aLEcran(premier.position.x)
                                var parcouru = 0f
                                val vitesses = VelocityTracker()
                                while (true) {
                                    val evenement = awaitPointerEvent()
                                    val doigt = evenement.changes.firstOrNull { it.id == premier.id } ?: break
                                    if (!doigt.pressed) break
                                    val x = aLEcran(doigt.position.x)
                                    val d = x - dernier
                                    dernier = x
                                    parcouru += abs(d)
                                    vitesses.addPosition(doigt.uptimeMillis, Offset(x, 0f))
                                    if (parcouru > viewConfiguration.touchSlop) suivre(d)
                                    doigt.consume()
                                }
                                if (parcouru <= viewConfiguration.touchSlop) {
                                    onOuvertChange(false) // un toucher
                                } else {
                                    portee.launch { relacher(vitesses.calculateVelocity().x) }
                                }
                            }
                        }
                        .semantics { contentDescription = fermer },
                )
            }
        }
    }
}

/**
 * Le compte, en bouton rond flottant au bas du panneau, en verre.
 *
 * **Une roue dentée** (iOS #608, 2fbb3b9, validé par Gloire sur l'iPhone) :
 * iOS y montre le portrait quand il en a un ; Android n'en reçoit pas — le
 * backend ne rend que des jetons —, c'est donc la roue, toujours.
 *
 * 48 dp qui suivent la taille du texte, plafonnés à 56.
 */
@Composable
internal fun BoutonDuCompte(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    val nom = stringResource(FeaturesR.string.compte)
    val cote = (48f * LocalDensity.current.fontScale).coerceAtMost(56f).dp
    Box(
        modifier
            .size(cote)
            .shadow(8.dp, CircleShape)
            .clip(CircleShape)
            // Le verre : la surface du thème, translucide, et un liseré clair
            // qui en dessine le bord sur le sombre comme sur le parchemin.
            .background(ONTColors.surface(theme).copy(alpha = 0.78f))
            .border(1.dp, ONTColors.ink(theme).copy(alpha = 0.14f), CircleShape)
            .clickable(onClick = onClick)
            .semantics { contentDescription = nom },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            Icons.Filled.Settings,
            contentDescription = null,
            tint = ONTColors.brandInk(theme),
            modifier = Modifier.size(cote * 0.5f),
        )
    }
}
