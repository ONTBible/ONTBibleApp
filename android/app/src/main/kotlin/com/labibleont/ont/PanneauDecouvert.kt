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
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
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
 * - largeur du panneau : min(84 % de l'écran, 380 dp) ;
 * - le panneau suit à **1/5** de la vitesse de la carte (parallaxe) ;
 * - un ressort léger ; « réduire les animations » donne un fondu court, sans
 *   glissement ;
 * - en hébreu (de droite à gauche), tout se retourne : le panneau est à droite.
 *
 * ## Le bord
 *
 * Glisser depuis le bord l'ouvre, mais seulement quand [bordActif] : hors de
 * la racine d'un onglet, le bord appartient au retour de la pile. Toucher ou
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
        val largeur = min(maxWidth * 0.84f, 380.dp)
        val largeurPx = with(densite) { largeur.toPx() }

        val glisser = rememberDraggableState { delta ->
            portee.launch { avancement.snapTo((avancement.value + sens * delta / largeurPx).coerceIn(0f, 1f)) }
        }
        val relacher: suspend (Float) -> Unit = { vitesse ->
            val voulu = when {
                sens * vitesse > 800f -> true
                sens * vitesse < -800f -> false
                else -> avancement.value > 0.5f
            }
            if (voulu == ouvert) allerA(if (voulu) 1f else 0f) else onOuvertChange(voulu)
        }

        // Le panneau, au fond, en retard d'un cinquième sur la carte.
        Box(
            Modifier
                .align(Alignment.TopStart)
                .width(largeur)
                .fillMaxHeight()
                // `offset {}` se retourne seul en droite-à-gauche : pas de `sens` ici.
                .offset {
                    IntOffset(((avancement.value - 1f) * largeurPx / 5f).roundToInt(), 0)
                }
                .graphicsLayer { alpha = if (avancement.value > 0f) fondu.value.coerceIn(0f, 1f) else 0f },
        ) { panneau() }

        // La carte : la vue principale, barre comprise.
        //
        // **Bornée pour la forme, libre pour la position.** Le ressort dépasse
        // sa cible au retour — c'est le rebond voulu —, et `avancement` passe
        // un instant sous 0. Un rayon de coin négatif fait planter Compose
        // (« Corner size in Px can't be negative ») : mesuré sur l'émulateur,
        // le 11 décembre 2026, au premier toucher qui refermait la carte.
        val ouverture = avancement.value.coerceIn(0f, 1f)
        val coin = 28.dp * ouverture
        Box(
            Modifier
                .fillMaxSize()
                .zIndex(1f)
                .offset { IntOffset((avancement.value * largeurPx).roundToInt(), 0) }
                .graphicsLayer {
                    shape = RoundedCornerShape(coin)
                    clip = ouverture > 0f
                    shadowElevation = 24.dp.toPx() * ouverture
                },
        ) {
            contenu()
            if (ouverture > 0f) {
                // Le voile, qui rend aussi la carte entière touchable : la
                // toucher ou la glisser referme, et rien dessous ne répond.
                val fermer = stringResource(FeaturesR.string.close)
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.32f * ouverture * fondu.value))
                        .draggable(glisser, Orientation.Horizontal, onDragStopped = { relacher(it) })
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                        ) { onOuvertChange(false) }
                        .semantics { contentDescription = fermer },
                )
            }
            // Après le voile, donc au-dessus : pendant qu'un doigt tire depuis
            // le bord, le voile apparaît déjà, et c'est ce bandeau qui doit
            // garder le geste jusqu'au bout.
            if (!ouvert && bordActif) {
                // Le bord qui ouvre — vingt points, assez pour le pouce, pas
                // assez pour voler les touchers du contenu.
                //
                // **Le bord appartient à Android.** En navigation par gestes,
                // glisser depuis le bord est le retour du système : mesuré sur
                // l'émulateur le 11 décembre 2026, le geste sortait de l'app au
                // lieu d'ouvrir le panneau. Android laisse une app reprendre
                // **200 dp au plus** par bord : on les prend au milieu, où le
                // pouce passe, et le retour du système garde le reste.
                Box(
                    Modifier
                        .align(Alignment.CenterStart)
                        .width(20.dp)
                        .height(200.dp)
                        .systemGestureExclusion()
                        .draggable(glisser, Orientation.Horizontal, onDragStopped = { relacher(it) }),
                )
            }
        }
    }
}

/**
 * Le compte, en bouton rond flottant au bas du panneau, en verre.
 *
 * iOS y montre le portrait, ou les initiales, ou la silhouette. Android ne
 * reçoit ni l'un ni les autres — le backend ne rend que des jetons à la
 * connexion (voir `YouTab`) : c'est donc la silhouette, toujours.
 */
@Composable
internal fun BoutonDuCompte(onClick: () -> Unit, modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    val nom = stringResource(FeaturesR.string.compte)
    Box(
        modifier
            .size(56.dp)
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
        Icon(Icons.Filled.Person, contentDescription = null, tint = ONTColors.brandInk(theme))
    }
}
