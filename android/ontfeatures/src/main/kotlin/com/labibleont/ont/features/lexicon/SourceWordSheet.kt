package com.labibleont.ont.features.lexicon

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * La fiche d'un mot du lexique grec (#1063), dans la tenue de [TermSheet].
 *
 * Elle en diffère par ce que le mot porte : le grec en tête, le numéro G parmi
 * les repères, et un corps lu dans une part, qui peut manquer.
 */
@Composable
public fun SourceWordSheet(
    key: String,
    model: LexiconModel,
    settings: ReadingPreferences,
    modifier: Modifier = Modifier,
) {
    val preferences = settings.horsCorpus()
    val theme = LocalReadingTheme.current
    val typography = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont, hebrewFace = preferences.interfaceHebrewFont)
    val entry = model.sourceWord(key)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
    ) {
        if (entry == null) {
            if (model.hasRead) {
                Text(stringResource(R.string.undocumented_term), fontSize = 22.sp, color = ONTColors.inkStrong(theme))
            }
            return@Column
        }
        LexiconSheetHeader(
            original = entry.greek,
            title = entry.title,
            titleColor = ONTColors.accent(theme),
            script = entry.language,
        ) {
            LanguageLine(wordLanguageLabel(entry.nature, listOf(entry.language)))
        }

        // La clé porte l'entrée, pas seulement son adresse : après une
        // synchronisation, le modèle rend une entrée neuve et la part se relit.
        val body by produceState<CorpsDeLaFiche>(CorpsDeLaFiche.EnLecture, model, entry) {
            value = CorpsDeLaFiche.EnLecture
            value = withContext(Dispatchers.IO) { model.sourceWordDefinition(key) }
                ?.let { CorpsDeLaFiche.Lu(it) } ?: CorpsDeLaFiche.Illisible
        }
        // Rien pendant la lecture : la plupart des corps portent leur titre, et
        // celui-ci paraîtrait pour s'effacer aussitôt.
        val showsTitle = when (val read = body) {
            CorpsDeLaFiche.EnLecture -> false
            CorpsDeLaFiche.Illisible -> true
            is CorpsDeLaFiche.Lu -> needsMeaningTitle(read.blocs)
        }
        if (showsTitle) LexiconSectionTitle(stringResource(R.string.what_it_means))
        when (val read = body) {
            CorpsDeLaFiche.EnLecture -> CircularProgressIndicator(
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.align(Alignment.CenterHorizontally).padding(vertical = 16.dp),
            )
            CorpsDeLaFiche.Illisible -> Explanation(stringResource(R.string.entry_not_on_device), ONTColors.ink(theme))
            is CorpsDeLaFiche.Lu -> {
                if (!showsTitle) LexiconBodyGap(read.blocs)
                if (read.blocs.isEmpty()) Explanation(stringResource(R.string.entry_without_definition), ONTColors.inkSoft(theme))
                for (block in read.blocs) {
                    BlocDeFiche(bloc = block.inAppLanguage(), typo = typography, preferences = preferences)
                }
            }
        }

        LexiconLandmarksSection(
            strong = entry.strong,
            firstUse = null,
            bodyCount = null,
            glossCount = null,
            forms = entry.forms,
        )
    }
}

@Composable
private fun Explanation(text: String, color: Color) {
    Text(text, fontSize = 15.sp, color = color)
}
