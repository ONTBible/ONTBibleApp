package com.labibleont.ont.features.reading

import androidx.compose.foundation.background
import androidx.compose.animation.togetherWith
import androidx.compose.animation.fadeOut
import androidx.compose.animation.fadeIn
import androidx.compose.animation.AnimatedContent
import dev.chrisbanes.haze.blur.hazeBlur
import dev.chrisbanes.haze.blur.HazeColorEffect
import dev.chrisbanes.haze.blur.HazeBlurStyle
import dev.chrisbanes.haze.HazeState
import dev.chrisbanes.haze.HazeInput
import androidx.compose.ui.platform.LocalContext
import android.view.WindowManager
import android.os.PowerManager
import android.os.Build
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.draw.shadow
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.labelRes
import com.labibleont.ont.kit.reader.HighlightColor

/**
 * Ce qui paraît quand le lecteur désigne des versets.
 *
 * ## Cinq pastilles, et rien d'autre
 *
 * Le geste courant est « je marque ce passage ». Il doit tenir en un appui, pas
 * en un appui puis un menu. Les cinq teintes sont donc posées à plat — c'est
 * aussi ce qui rend visible qu'il y en a exactement cinq, et pas une palette
 * ouverte où l'on ne retrouverait plus la couleur employée la semaine passée.
 *
 * Le renvoi — « Bereshit 1:1-3, 7 » — est affiché au-dessus. Il dit ce qui est
 * désigné sans qu'on ait à recompter les lignes surlignées, et c'est exactement
 * ce que le partage enverra.
 */
@Composable
public fun SelectionBar(
    renvoi: String,
    dejaMarquee: Boolean,
    onCouleur: (HighlightColor) -> Unit,
    onEffacer: () -> Unit,
    onPartager: () -> Unit,
    onFermer: () -> Unit,
    modifier: Modifier = Modifier,
    /** La page à flouter sous la carte — `null` : la carte reste opaque. */
    pageAFlouter: HazeState? = null,
) {
    val theme = LocalReadingTheme.current
    val haptique = LocalHapticFeedback.current

    // Poser une couleur et l'effacer sont les deux sens d'une même bascule, et
    // le système a exactement ces deux vibrations-là. On ne les invente donc
    // pas : `ToggleOn` et `ToggleOff` se ressemblent assez pour qu'on sache
    // qu'il s'agit du même geste, et diffèrent assez pour qu'on sache dans
    // quel sens il vient d'aller — sans regarder.
    //
    // Un seul événement par intention : le verset qu'on désigne en vibre déjà
    // à l'appui long, et redoubler ici ferait de la pose d'un surlignage un
    // geste plus bruyant que ce qu'il est.
    val poser = { couleur: HighlightColor ->
        haptique.performHapticFeedback(HapticFeedbackType.ToggleOn)
        onCouleur(couleur)
    }
    val effacer = {
        haptique.performHapticFeedback(HapticFeedbackType.ToggleOff)
        onEffacer()
    }

    // ## Une carte flottante, sur la page floutée (iOS #769, refonte #788)
    //
    // Arrondie, détachée des bords, ombrée, posée **sur** la page. Derrière
    // elle, la page est réellement floutée (Haze, RenderEffect en API 31+),
    // puis voilée du niveau de surface « haut » : c'est le voile, et non le
    // flou, qui tient le contraste des libellés en sombre. Gloire : « les
    // users Android ont le droit à un truc qualy aussi ».
    //
    // Le repli opaque — la même surface, pleine — ne sert qu'aux appareils qui
    // ne savent pas flouter : avant Android 12, ou quand le système coupe les
    // flous (économie d'énergie, flous désactivés).
    val forme = RoundedCornerShape(28.dp)
    val surface = MaterialTheme.colorScheme.surfaceContainerHigh
    val floutable = pageAFlouter != null && flouPossible()
    Column(
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 12.dp, vertical = 12.dp)
            .shadow(8.dp, forme)
            .clip(forme)
            .then(
                if (floutable && pageAFlouter != null) {
                    Modifier.hazeBlur(
                        input = HazeInput.Sources(pageAFlouter),
                        style = HazeBlurStyle {
                            blurRadius(RAYON_DU_FLOU)
                            noiseFactor(GRAIN_DU_FLOU)
                            backgroundColor(surface)
                            colorEffects(listOf(HazeColorEffect.tint(surface.copy(alpha = OPACITE_DU_VOILE))))
                            fallbackColorEffect(HazeColorEffect.tint(surface))
                        },
                    )
                } else {
                    Modifier.background(surface)
                },
            ),
    ) {

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 20.dp, end = 8.dp, top = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Changer de sélection remplace le renvoi en fondu, au lieu de le
            // faire sauter d'un coup.
            val fonduRapide = MaterialTheme.motionScheme.fastEffectsSpec<Float>()
            AnimatedContent(
                targetState = renvoi,
                transitionSpec = { fadeIn(fonduRapide) togetherWith fadeOut(fonduRapide) },
                modifier = Modifier.weight(1f),
                label = "renvoi",
            ) { texte ->
                Text(
                    texte,
                    color = ONTColors.brandInk(theme),
                    fontSize = 15.sp,
                )
            }
            IconButton(onClick = onPartager) {
                Icon(
                    Icons.Filled.Share,
                    contentDescription = stringResource(R.string.share_passage),
                    tint = ONTColors.brandInk(theme),
                )
            }
            IconButton(onClick = onFermer) {
                Icon(
                    Icons.Filled.Close,
                    contentDescription = stringResource(R.string.clear_selection),
                    tint = ONTColors.inkSoft(theme),
                )
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 12.dp, end = 12.dp, top = 2.dp, bottom = 14.dp),
            // Les pastilles se répartissent sur toute la largeur de la carte :
            // serrées à gauche, elles laissaient un grand vide à droite (iOS,
            // revue de #787).
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for (couleur in HighlightColor.entries) {
                Pastille(couleur = couleur, onClick = { poser(couleur) })
            }

            // « Effacer » n'apparaît que s'il y a quelque chose à effacer :
            // proposer d'annuler ce qui n'existe pas fait douter d'avoir marqué.
            if (dejaMarquee) {
                Text(
                    stringResource(R.string.remove),
                    color = ONTColors.inkSoft(theme),
                    fontSize = 14.sp,
                    modifier = Modifier
                        .clickable(onClick = effacer)
                        .padding(horizontal = 6.dp, vertical = 4.dp),
                )
            }
        }
    }
}

@Composable
private fun Pastille(couleur: HighlightColor, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(
                    // La même opacité qu'à la lecture : la pastille montre ce
                    // que le verset aura, pas une version plus vive qui
                    // décevrait au moment de la poser.
                    ONTColors.highlight(couleur, theme).copy(alpha = ONTColors.HIGHLIGHT_OPACITY),
                )
                // Le contour du thème : en sombre, Or et Olive se confondaient
                // avec le fond de la carte. `outlineVariant` ne montait qu'à
                // 1,9:1 sur la carte ; `outline` tient les 3:1 d'un contour.
                .border(1.5.dp, MaterialTheme.colorScheme.outline, CircleShape),
        ) {}
        Text(
            stringResource(couleur.labelRes()),
            fontSize = 10.sp,
            // L'encre du texte, et non l'encre douce : sur le voile de la carte,
            // l'encre douce tombait à 3,8:1 en Parchemin, mesuré sous un verset
            // surligné en or (refonte #788).
            color = ONTColors.ink(theme),
            modifier = Modifier.padding(top = 2.dp),
        )
    }
}

/** Assez pour que les lettres de la page ne se lisent plus, pas au point d'en perdre la couleur. */
private val RAYON_DU_FLOU = 28.dp

/** Le léger grain du verre dépoli : il évite un aplat trop lisse. */
private const val GRAIN_DU_FLOU = 0.04f

/**
 * Le voile posé sur le flou. C'est lui qui tient le contraste des libellés en
 * sombre, mesuré sur le pire fond : un verset surligné en or sous la carte.
 */
private const val OPACITE_DU_VOILE = 0.70f

/**
 * Le flou d'arrière-plan est-il possible ici ? Non avant Android 12 (pas de
 * RenderEffect), ni quand le système coupe les flous : économie d'énergie, ou
 * flous désactivés (`isCrossWindowBlurEnabled`).
 */
@Composable
private fun flouPossible(): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
    val contexte = LocalContext.current
    val energie = contexte.getSystemService(PowerManager::class.java)
    val fenetres = contexte.getSystemService(WindowManager::class.java)
    return energie?.isPowerSaveMode != true && fenetres?.isCrossWindowBlurEnabled != false
}
