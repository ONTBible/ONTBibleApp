package com.labibleont.ont.features.lexicon

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.text.ONTTextRenderer
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.LocalHebreuDInterface
import com.labibleont.ont.designsystem.typography.tailleHebraique
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import com.labibleont.ont.kit.reader.ReferenceStyle

/**
 * La fiche d'un intraduisible.
 *
 * ## Un terme sans fiche est un état prévu, pas une erreur
 *
 * Vingt lemmes de *Bereshit* n'ont pas encore d'entrée — `ishto`, `neshei`,
 * `ad-olam` : des formes dérivées de termes qui, eux, en ont une. On le dit au
 * lecteur plutôt que d'ouvrir une feuille vide, parce qu'une feuille vide
 * ressemble à un défaut de l'app alors que c'est l'état du corpus.
 */
@Composable
public fun TermSheet(
    lemme: String,
    model: LexiconModel,
    reglages: ReadingPreferences,
    modifier: Modifier = Modifier,
) {
    // Une fiche est hors corpus : gloses et hébreu toujours visibles (iOS #751).
    val preferences = reglages.horsCorpus()
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont, hebrewFace = preferences.interfaceHebrewFont)
    val entree = model.entree(lemme)
    // `rememberSaveable` et non `remember` : une rotation recrée l'activité,
    // et le lecteur qui a déplié l'entrée pour lire au-delà du corps la
    // retrouverait repliée sans avoir rien demandé.
    var corpsSeulement by rememberSaveable { mutableStateOf(true) }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
    ) {
        if (entree == null) {
            Text(
                stringResource(R.string.undocumented_term),
                fontFamily = ONTFonts.display,
                fontSize = 22.sp,
                color = ONTColors.inkStrong(theme),
            )
            Spacer(Modifier.height(8.dp))
            Text(
                stringResource(R.string.tagged_without_entry, lemme),
                color = ONTColors.inkSoft(theme),
            )
            return@Column
        }

        Row(modifier = Modifier.fillMaxWidth()) {
            Text(
                entree.title,
                style = hebreu(RoleDHebreu.Ecran(28f)),
                color = ONTColors.accent(theme),
                modifier = Modifier.weight(1f),
            )
            entree.hebrew?.let {
                Text(
                    it,
                    fontFamily = ONTFonts.hebrewFamily(LocalHebreuDInterface.current),
                    fontSize = tailleHebraique(LocalHebreuDInterface.current, 26f).sp,
                    color = ONTColors.ink(theme).copy(alpha = 0.85f),
                )
            }
        }

        entree.rendering?.let {
            Spacer(Modifier.height(4.dp))
            Text(it, fontSize = 16.sp, color = ONTColors.ink(theme))
        }

        // Les formes attestées : c'est ce qui permet de reconnaître le terme
        // sous ses flexions, et donc de comprendre qu'`ishto` est `ishah`.
        if (entree.forms.size > 1) {
            Spacer(Modifier.height(6.dp))
            Text(
                entree.forms.joinToString(" · "),
                style = hebreu(RoleDHebreu.Legende).copy(fontSize = 13.sp),
                color = ONTColors.inkSoft(theme),
            )
        }

        entree.firstUse?.let {
            Spacer(Modifier.height(6.dp))
            Text("${stringResource(R.string.first_use)} — $it", fontSize = 13.sp, color = ONTColors.inkSoft(theme))
        }

        // « Dans les gloses », que la fiche taisait.
        //
        // Les deux pastilles plus bas comptent « dans le texte » et « partout » ;
        // ni l'une ni l'autre ne dit **combien de fois l'ONT l'explique**. C'est
        // pourtant la mesure qui distingue un mot que le corpus emploie d'un
        // mot que le projet commente — iOS la nomme, il fallait la porter.
        Spacer(Modifier.height(6.dp))
        Text(
            "${stringResource(R.string.in_the_glosses)} — ${entree.glossCount}",
            fontSize = 13.sp,
            color = ONTColors.inkSoft(theme),
        )

        // Un terme non balisé n'est pas un terme oublié : c'est un mot que la
        // traduction a fixé et qui se lit dans le corps. Le dire évite qu'on
        // cherche un intraduisible là où il n'y en a pas.
        if (!entree.tagged) {
            Spacer(Modifier.height(6.dp))
            Text(
                stringResource(R.string.fixed_vocabulary),
                fontSize = 13.sp,
                color = ONTColors.inkSoft(theme).copy(alpha = 0.8f),
            )
        }

        Spacer(Modifier.height(16.dp))
        HorizontalDivider(color = ONTColors.separator(theme))
        Spacer(Modifier.height(16.dp))

        entree.definition?.let { blocs ->
            for (bloc in blocs) {
                BlocDeFiche(
                    bloc = bloc,
                    typo = typo,
                    preferences = preferences,
                    titresPleins = true,
                )
            }
        }

        // La règle de balisage — pourquoi ce mot est traité comme il l'est.
        //
        // C'est du texte éditorial, comme les décisions terminologiques du pied
        // d'unité : il dit la règle, pas le mot. Android le taisait.
        entree.taggingNote?.let { blocs ->
            Spacer(Modifier.height(20.dp))
            Text(
                stringResource(R.string.tagging_rule),
                fontFamily = ONTFonts.display,
                fontSize = 18.sp,
                color = ONTColors.brandInk(theme),
            )
            Spacer(Modifier.height(8.dp))
            for (bloc in blocs) {
                BlocDeFiche(
                    bloc = bloc,
                    typo = typo,
                    preferences = preferences,
                    titresPleins = true,
                )
            }
        }

        Spacer(Modifier.height(20.dp))
        Text(
            stringResource(R.string.where_it_appears),
            fontFamily = ONTFonts.display,
            fontSize = 18.sp,
            color = ONTColors.brandInk(theme),
        )
        Spacer(Modifier.height(8.dp))

        // Deux questions, pas deux filtres : « où le texte dit ce mot » et
        // « où on l'explique » (§2.1).
        Row {
            FilterChip(
                selected = corpsSeulement,
                onClick = { corpsSeulement = true },
                label = { Text("${stringResource(R.string.in_the_text)} (${entree.bodyCount})") },
            )
            Spacer(Modifier.padding(4.dp))
            FilterChip(
                selected = !corpsSeulement,
                onClick = { corpsSeulement = false },
                label = { Text("${stringResource(R.string.everywhere)} (${entree.count})") },
            )
        }

        Spacer(Modifier.height(12.dp))
        for (occurrence in model.occurrences(entree.lemma, corpsSeulement).take(60)) {
            Column(modifier = Modifier.padding(bottom = 10.dp)) {
                Text(
                    listOfNotNull(occurrence.chapterId, occurrence.verse?.toString())
                        .joinToString(ReferenceStyle.CHAPTER_VERSE_SEPARATOR),
                    fontSize = 12.sp,
                    color = ONTColors.accent(theme),
                )
                Text(occurrence.snippet, fontSize = 14.sp, color = ONTColors.ink(theme))
            }
        }
    }
}
