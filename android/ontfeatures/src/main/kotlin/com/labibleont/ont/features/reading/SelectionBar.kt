package com.labibleont.ont.features.reading

import androidx.compose.foundation.background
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

    // ## Une carte flottante (iOS #769, refonte #788)
    //
    // Arrondie, détachée des bords, ombrée, posée **sur** la page : la surface
    // flottante de Material. iOS la veut translucide, comme la feuille de
    // partage d'iOS 26 ; essayée à 90, 94 et 96 % sur l'émulateur en sombre, la
    // page restait lisible à travers et brouillait les libellés des couleurs.
    // Compose n'a pas de flou d'arrière-plan natif, et l'invariant « sombre,
    // fort contraste » prime : la carte est opaque, sur le niveau de surface
    // « haut » de la palette ONT.
    val forme = RoundedCornerShape(28.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 12.dp, vertical = 12.dp)
            .shadow(8.dp, forme)
            .clip(forme)
            .background(MaterialTheme.colorScheme.surfaceContainerHigh),
    ) {

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 20.dp, end = 8.dp, top = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                renvoi,
                color = ONTColors.brandInk(theme),
                fontSize = 15.sp,
                modifier = Modifier.weight(1f),
            )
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
                .padding(horizontal = 20.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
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
                .border(1.dp, ONTColors.separator(theme), CircleShape),
        ) {}
        Text(
            stringResource(couleur.labelRes()),
            fontSize = 10.sp,
            color = ONTColors.inkSoft(theme),
            modifier = Modifier.padding(top = 2.dp),
        )
    }
}
