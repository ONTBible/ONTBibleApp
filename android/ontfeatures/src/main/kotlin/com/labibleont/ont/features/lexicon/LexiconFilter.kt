package com.labibleont.ont.features.lexicon

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTModalSheet
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R

/**
 * Le filtre du Lexique : une pastille qui dit le choix, « Verbes · Grec », et
 * une feuille où l'on compose les deux (#1063, #1064).
 *
 * Toujours replié, comme sur iOS : six filtres et quatre langues en rangées
 * repousseraient la liste sous le pli aux grandes tailles de texte.
 */
@Composable
internal fun LexiconFilter(
    scope: LexiconScope,
    onScope: (LexiconScope) -> Unit,
    language: LanguageChoice,
    onLanguage: (LanguageChoice) -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    var choosing by rememberSaveable { mutableStateOf(false) }
    val title = stringResource(R.string.filter)
    val chosen = listOfNotNull(
        stringResource(scope.label()),
        language.takeIf { it != LanguageChoice.ALL }?.let { stringResource(it.label()) },
    ).joinToString(" · ")

    Button(
        onClick = { choosing = true },
        colors = ButtonDefaults.buttonColors(
            containerColor = ONTColors.accent(theme),
            contentColor = ONTColors.screenBackground(theme),
        ),
        modifier = modifier.semantics { contentDescription = "$title, $chosen" },
    ) {
        Text(chosen, fontFamily = ONTFonts.display, fontSize = 15.sp, modifier = Modifier.weight(1f, fill = false))
        Spacer(Modifier.width(4.dp))
        Icon(Icons.Filled.ExpandMore, contentDescription = null)
    }

    if (choosing) {
        ONTModalSheet(onDismissRequest = { choosing = false }, containerColor = ONTColors.surface(theme)) {
            Row(
                Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ChoiceTitle(title, Modifier.weight(1f))
                // La feuille ne se ferme pas au choix : on compose « Verbes »
                // puis « Grec » sans la rouvrir. Un bouton nommé la referme.
                TextButton(
                    onClick = { choosing = false },
                    colors = ButtonDefaults.textButtonColors(contentColor = ONTColors.accent(theme)),
                ) { Text(stringResource(R.string.close), fontSize = 16.sp) }
            }
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(bottom = 24.dp)) {
                Choices(LexiconScope.entries, scope, onScope) { it.label() }
                ChoiceTitle(
                    stringResource(R.string.filter_language),
                    Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 4.dp),
                )
                Choices(LanguageChoice.entries, language, onLanguage) { it.label() }
            }
        }
    }
}

@Composable
private fun ChoiceTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        fontFamily = ONTFonts.display,
        fontSize = 18.sp,
        color = ONTColors.brandInk(LocalReadingTheme.current),
        modifier = modifier.semantics { heading() },
    )
}

@Composable
private fun <T> Choices(options: List<T>, chosen: T, onChoose: (T) -> Unit, label: (T) -> Int) {
    val theme = LocalReadingTheme.current
    Column(Modifier.fillMaxWidth().selectableGroup()) {
        options.forEach { option ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .selectable(selected = option == chosen, role = Role.RadioButton) { onChoose(option) }
                    .heightIn(min = 52.dp)
                    .padding(horizontal = 20.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                RadioButton(
                    selected = option == chosen,
                    onClick = null,
                    colors = RadioButtonDefaults.colors(
                        selectedColor = ONTColors.accent(theme),
                        unselectedColor = ONTColors.inkSoft(theme),
                    ),
                )
                Spacer(Modifier.width(16.dp))
                Text(stringResource(label(option)), fontSize = 16.sp, color = ONTColors.ink(theme))
            }
        }
    }
}

@StringRes
private fun LexiconScope.label(): Int = when (this) {
    LexiconScope.ALL -> R.string.lexique_tout
    LexiconScope.TAGGED -> R.string.lexique_intraduisibles
    LexiconScope.FIXED -> R.string.lexique_vocabulaire_fixe
    LexiconScope.SHEMOT -> R.string.lexique_shemot
    LexiconScope.VERBS -> R.string.lexicon_verbs
    LexiconScope.WORDS -> R.string.lexicon_words
}

@StringRes
private fun LanguageChoice.label(): Int = when (this) {
    LanguageChoice.ALL -> R.string.language_all
    LanguageChoice.HEBREW -> R.string.hebrew
    LanguageChoice.ARAMAIC -> R.string.language_aramaic
    LanguageChoice.GREEK -> R.string.language_greek
}
