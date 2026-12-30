package com.labibleont.ont.features.lexicon

import androidx.compose.foundation.BorderStroke
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTModalSheet
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.glossary.WordTheme

/**
 * Le filtre du Lexique : une pastille qui dit le choix, « Verbes · Grec », et
 * une feuille en sections titrées où ils se composent (#1063, #1064, #1109).
 *
 * Toujours replié, comme sur iOS : tant de filtres en rangées repousseraient la
 * liste sous le pli aux grandes tailles de texte.
 */
@Composable
internal fun LexiconFilter(
    model: LexiconModel,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    var choosing by rememberSaveable { mutableStateOf(false) }
    val title = stringResource(R.string.filter)
    val chosen = listOfNotNull(
        stringResource(model.portee.label()),
        model.languageChoice.takeIf { it != LanguageChoice.ALL }?.let { stringResource(it.label()) },
        model.wordTheme?.let { stringResource(it.label()) },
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
                for (family in ScopeFamily.entries) {
                    family.title()?.let { SectionTitle(stringResource(it)) }
                    Choices(model.availableScopes.filter { it.family == family }, model.portee, model::choose) { it.label() }
                }
                SectionTitle(stringResource(R.string.filter_language))
                Choices(LanguageChoice.entries, model.languageChoice, { model.languageChoice = it }) { it.label() }
                val themes = model.availableThemes
                if (themes.isNotEmpty() && !model.portee.showsOnlyNames) {
                    SectionTitle(stringResource(R.string.filter_word_theme))
                    Choices(listOf(null) + themes, model.wordTheme, { model.wordTheme = it }) { it?.label() ?: R.string.theme_all }
                }
            }
        }
    }
}

/**
 * Des filtres qui ne laissent rien : « Intraduisibles » et « Grec », par
 * exemple. Personne n'a rien cherché, donc pas d'orthographe à vérifier.
 */
@Composable
internal fun NothingMatchesFilters(onShowAll: () -> Unit) {
    val theme = LocalReadingTheme.current
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(
            stringResource(R.string.no_word_with_filters),
            style = MaterialTheme.typography.titleMedium,
            textAlign = TextAlign.Center,
            color = ONTColors.ink(theme),
        )
        OutlinedButton(
            onClick = onShowAll,
            colors = ButtonDefaults.outlinedButtonColors(contentColor = ONTColors.accent(theme)),
            border = BorderStroke(1.dp, ONTColors.accent(theme)),
        ) { Text(stringResource(R.string.show_all_words)) }
    }
}

@Composable
private fun SectionTitle(text: String) {
    ChoiceTitle(text, Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 4.dp))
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
    LexiconScope.DIVINE_NAMES -> R.string.lexicon_divine_names
    LexiconScope.PERSONS -> R.string.lexicon_persons
    LexiconScope.PLACES -> R.string.lexicon_places
    LexiconScope.PEOPLES -> R.string.lexicon_peoples
    LexiconScope.MESSENGERS -> R.string.lexicon_messengers
    LexiconScope.FOREIGN_GODS -> R.string.lexicon_foreign_gods
}

@StringRes
private fun ScopeFamily.title(): Int? = when (this) {
    ScopeFamily.EVERYTHING -> null
    ScopeFamily.VOCABULARY -> R.string.filter_vocabulary
    ScopeFamily.NAMES -> R.string.filter_names
}

@StringRes
private fun WordTheme.label(): Int = when (this) {
    WordTheme.ANIMALS_AND_PLANTS -> R.string.theme_animals_and_plants
    WordTheme.BODY -> R.string.theme_body
    WordTheme.FAMILY -> R.string.theme_family
    WordTheme.JUSTICE_AND_FAULT -> R.string.theme_justice_and_fault
    WordTheme.HOUSE_AND_OBJECTS -> R.string.theme_house_and_objects
    WordTheme.CRAFTS_AND_TRADE -> R.string.theme_crafts_and_trade
    WordTheme.MOVEMENT_AND_GESTURE -> R.string.theme_movement_and_gesture
    WordTheme.FOOD -> R.string.theme_food
    WordTheme.SPEECH -> R.string.theme_speech
    WordTheme.THOUGHT_AND_DESIRE -> R.string.theme_thought_and_desire
    WordTheme.SMALL_WORDS -> R.string.theme_small_words
    WordTheme.KINGSHIP_AND_WAR -> R.string.theme_kingship_and_war
    WordTheme.SIZE_AND_QUALITY -> R.string.theme_size_and_quality
    WordTheme.TIME_AND_NUMBERS -> R.string.theme_time_and_numbers
    WordTheme.TEMPLE_AND_OFFERING -> R.string.theme_temple_and_offering
    WordTheme.EARTH_AND_SKY -> R.string.theme_earth_and_sky
    WordTheme.LIFE_AND_DEATH -> R.string.theme_life_and_death
}

@StringRes
private fun LanguageChoice.label(): Int = when (this) {
    LanguageChoice.ALL -> R.string.language_all
    LanguageChoice.HEBREW -> R.string.hebrew
    LanguageChoice.ARAMAIC -> R.string.language_aramaic
    LanguageChoice.GREEK -> R.string.language_greek
}
