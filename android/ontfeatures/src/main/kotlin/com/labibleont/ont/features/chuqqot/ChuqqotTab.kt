package com.labibleont.ont.features.chuqqot

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.LibraryBooks
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.reader.ReadingPreferences

/**
 * L'écran **Ḥuqqot** — חֻקּוֹת, ce qui est *gravé* et qui demeure (iOS
 * `ChuqqotTab`).
 *
 * L'index, ou la page d'une ḥuqqah poussée par-dessus, plein écran : une
 * ḥuqqah est un texte long qui se lit d'un bout à l'autre, pas une fiche qu'on
 * consulte et qu'on referme d'un glissement — d'où une page, et non une
 * feuille. Le retour du système ramène à l'index.
 */
@Composable
public fun ChuqqotTab(
    model: ChuqqotModel,
    preferences: ReadingPreferences,
    modifier: Modifier = Modifier,
) {
    val ouverte = model.ouverte
    if (ouverte != null) {
        BackHandler { model.ouverte = null }
        PageDeChuqqah(ouverte, preferences, retour = { model.ouverte = null }, modifier = modifier)
        return
    }
    val theme = LocalReadingTheme.current
    Column(modifier.fillMaxSize()) {
        Text(
            stringResource(R.string.tab_huqqot),
            fontFamily = ONTFonts.display,
            fontSize = 32.sp,
            color = ONTColors.inkStrong(theme),
            modifier = Modifier.padding(start = 20.dp, top = 16.dp, bottom = 8.dp).semantics { heading() },
        )
        if (model.chuqqot.isEmpty()) {
            EnAttenteDeValidation()
        } else {
            ListeDesChuqqot(model.chuqqot) { model.ouverte = it }
        }
    }
}

/**
 * L'index, dans l'ordre de lecture. Le titre seul : pas d'extrait — les
 * premières lignes posent un cadre, elles ne résument pas —, et pas de numéro
 * de rang, qui inviterait à citer « la n° 3 » et changerait à la première
 * insertion.
 */
@Composable
private fun ListeDesChuqqot(chuqqot: List<Chuqqah>, ouvrir: (Chuqqah) -> Unit) {
    val theme = LocalReadingTheme.current
    LazyColumn(Modifier.fillMaxWidth()) {
        item {
            Text(
                stringResource(R.string.huqqot_subtitle),
                fontSize = 13.sp,
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
            )
        }
        itemsIndexed(chuqqot, key = { _, c -> c.id }) { _, chuqqah ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable { ouvrir(chuqqah) }
                    .padding(horizontal = 20.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                // Une phrase entière, qui se replie : jamais tronquée.
                Text(chuqqah.title, fontSize = 17.sp, color = ONTColors.ink(theme), modifier = Modifier.weight(1f))
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = ONTColors.inkSoft(theme))
            }
            HorizontalDivider(color = ONTColors.separator(theme), modifier = Modifier.padding(start = 20.dp))
        }
    }
}

/**
 * La page d'une ḥuqqah — le texte du vault, rendu comme une fiche. Elle ne
 * compose rien : une mise en forme propre aux ḥuqqot serait une seconde
 * grammaire. `titresPleins` : sans en-tête au-dessus d'elle, les `##` seraient
 * plus petits que le corps.
 */
@Composable
private fun PageDeChuqqah(chuqqah: Chuqqah, preferences: ReadingPreferences, retour: () -> Unit, modifier: Modifier) {
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont)
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        IconButton(onClick = retour, modifier = Modifier.padding(start = 4.dp, top = 4.dp)) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.tab_huqqot), tint = ONTColors.brandInk(theme))
        }
        // Literata, comme les noms hébreux (#690) : le titre porte des ʾ et des
        // ʿ, que Jost ne dessine pas.
        Text(
            chuqqah.title,
            fontFamily = ONTFonts.names,
            fontWeight = FontWeight.SemiBold,
            fontSize = (26 * ONTFonts.NAMES_SCALE_FROM_DISPLAY).sp,
            lineHeight = 32.sp,
            color = ONTColors.inkStrong(theme),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp).semantics { heading() },
        )
        Column(Modifier.padding(horizontal = 20.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            for (bloc in chuqqah.blocks) {
                BlocDeFiche(bloc = bloc, typo = typo, preferences = preferences, titresPleins = true)
            }
        }
    }
}

/**
 * L'état vide — et il dit la **vérité** : les ḥuqqot sont écrites, elles
 * attendent leur validation. Rangé en haut, pas centré : il décrit une
 * situation normale, pas une alerte. Lu d'un seul tenant par TalkBack, pour
 * que la raison ne se perde pas derrière le titre.
 */
@Composable
private fun EnAttenteDeValidation() {
    val theme = LocalReadingTheme.current
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 24.dp)
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.AutoMirrored.Filled.LibraryBooks, null, tint = ONTColors.brandInk(theme), modifier = Modifier.size(32.dp))
        Text(stringResource(R.string.nothing_to_read), fontSize = 19.sp, color = ONTColors.ink(theme))
        Text(stringResource(R.string.huqqot_pending), fontSize = 16.sp, color = ONTColors.inkSoft(theme))
        Text(stringResource(R.string.huqqot_permanent), fontSize = 13.sp, color = ONTColors.inkSoft(theme), modifier = Modifier.padding(top = 4.dp))
    }
}
