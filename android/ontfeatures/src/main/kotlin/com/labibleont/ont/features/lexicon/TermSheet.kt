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
    if (model.isSourceWord(lemme)) {
        SourceWordSheet(key = lemme, model = model, settings = reglages, modifier = modifier)
        return
    }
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

        LexiconSheetHeader(
            original = entree.hebrew,
            title = entree.title,
            titleColor = ONTColors.accent(theme),
            greekForms = if (entree.hebrew == null) entree.greek.map { it.form } else emptyList(),
        ) {
            LanguageLine(wordLanguageLabel(entree.nature, entree.languages))
            entree.rendering?.takeIf { it != entree.title }?.let {
                Text(it, fontSize = 16.sp, color = ONTColors.ink(theme))
            }
            // Un terme non balisé n'est pas un terme oublié : c'est un mot que
            // la traduction a fixé et qui se lit dans le corps. Le dire évite
            // qu'on cherche un intraduisible là où il n'y en a pas. Un mot
            // courant n'a pas d'étiquette, et rien ne garde sa place (#967).
            if (entree.isFixedVocabulary) {
                Text(
                    stringResource(R.string.fixed_vocabulary),
                    fontSize = 13.sp,
                    color = ONTColors.inkSoft(theme),
                )
            }
        }

        entree.definition?.let { blocs ->
            if (needsMeaningTitle(blocs)) {
                LexiconSectionTitle(stringResource(R.string.what_it_means))
            } else {
                LexiconBodyGap(blocs)
            }
            for (bloc in blocs) {
                BlocDeFiche(
                    bloc = bloc.inAppLanguage(),
                    typo = typo,
                    preferences = preferences,
                )
            }
        }

        // Les formes attestées permettent de reconnaître le terme sous ses
        // flexions — de comprendre qu'`ishto` est `ishah`. « Dans les gloses »
        // dit combien de fois l'ONT l'explique, ce que « Tout » ne dit pas.
        LexiconLandmarksSection(
            firstUse = entree.firstUse,
            bodyCount = entree.bodyCount,
            glossCount = entree.glossCount,
            forms = entree.forms,
        )
        LexiconOccurrencesSection(
            occurrences = model.occurrences(entree.lemma, corpsSeulement = false),
            bodyOnly = corpsSeulement,
            onBodyOnlyChange = { corpsSeulement = it },
        )
    }
}
