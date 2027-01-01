package com.labibleont.ont.features.lexicon

import androidx.annotation.StringRes
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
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
        if (model.onlyNew) stringResource(R.string.filter_new_entries) else null,
        // « Tout » ne dit plus rien à côté de « Nouvelles fiches ».
        model.portee.takeIf { !model.onlyNew || it != LexiconScope.ALL }?.let { stringResource(it.label()) },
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

    if (choosing) FilterSheet(model, title, onClose = { choosing = false })
}

/** Au-delà, un nom et son nombre côte à côte se coupaient l'un l'autre. */
private const val ONE_CHIP_PER_LINE_FONT_SCALE = 1.5f

@Composable
private fun FilterSheet(model: LexiconModel, title: String, onClose: () -> Unit) {
    val theme = LocalReadingTheme.current
    val counts = model.filterCounts
    val buttonColors = ButtonDefaults.textButtonColors(
        contentColor = ONTColors.accent(theme),
        disabledContentColor = ONTColors.inkSoft(theme),
    )

    ONTModalSheet(onDismissRequest = onClose, containerColor = ONTColors.surface(theme)) {
        // Aux grands textes, les deux boutons passent sous le titre.
        FlowRow(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            ChoiceTitle(title)
            Row {
                TextButton(onClick = model::showAll, enabled = model.isFiltered, colors = buttonColors) {
                    Text(stringResource(R.string.filter_reset), fontSize = 16.sp)
                }
                TextButton(onClick = onClose, colors = buttonColors) {
                    Text(stringResource(R.string.close), fontSize = 16.sp)
                }
            }
        }

        // La feuille ne se ferme pas au choix : on compose « Verbes » puis
        // « Grec » sans la rouvrir.
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp).padding(bottom = 16.dp),
        ) {
            ChipGroup(R.string.filter_since_a_month) {
                CountedChip(R.string.filter_new_entries, counts.new, model.onlyNew, model::toggleNew)
            }
            ChipGroup(R.string.filter_language) {
                for (language in model.availableLanguages) {
                    CountedChip(language.label(), counts[language], model.languageChoice == language) { model.toggle(language) }
                }
            }
            for (family in ScopeFamily.entries) {
                val familyTitle = family.title() ?: continue
                ChipGroup(familyTitle) {
                    for (scope in model.availableScopes.filter { it.family == family }) {
                        CountedChip(scope.label(), counts[scope], model.portee == scope) { model.toggle(scope) }
                    }
                }
            }
            val themes = model.availableThemes
            if (themes.isNotEmpty() && !model.portee.showsOnlyNames) {
                ChipGroup(R.string.filter_word_theme) {
                    for (wordTheme in themes) {
                        CountedChip(wordTheme.label(), counts[wordTheme], model.wordTheme == wordTheme) { model.toggle(wordTheme) }
                    }
                }
            }
        }

        ShowResults(counts.shown, onClose)
    }
}

@Composable
private fun ChipGroup(@StringRes title: Int, chips: @Composable () -> Unit) {
    ChoiceTitle(stringResource(title), Modifier.padding(top = 16.dp, bottom = 4.dp))
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) { chips() }
}

@Composable
private fun CountedChip(@StringRes label: Int, count: Int, chosen: Boolean, onToggle: () -> Unit) {
    val theme = LocalReadingTheme.current
    val fontScale = LocalDensity.current.fontScale
    val oneByLine = fontScale >= ONE_CHIP_PER_LINE_FONT_SCALE
    // Un choix pris se rend toujours, même s'il ne donne rien.
    val enabled = count > 0 || chosen
    val countLabel = pluralStringResource(R.plurals.entry_count, count, count)
    val name: @Composable () -> Unit = {
        Text(stringResource(label), fontSize = 15.sp, fontWeight = if (chosen) FontWeight.SemiBold else null)
    }
    val number: @Composable () -> Unit = {
        Text(
            count.toString(),
            fontSize = 14.sp,
            color = when {
                chosen -> ONTColors.onBrand(theme)
                enabled -> ONTColors.inkSoft(theme)
                else -> ONTColors.ink(theme).copy(alpha = 0.6f)
            },
            modifier = Modifier.semantics { contentDescription = countLabel },
        )
    }

    FilterChip(
        selected = chosen,
        onClick = onToggle,
        enabled = enabled,
        label = {
            if (oneByLine) {
                Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                    name()
                    number()
                }
            } else {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    name()
                    number()
                }
            }
        },
        // La coche, et pas la seule couleur : le choix se voit aussi quand les
        // teintes se distinguent mal.
        leadingIcon = if (chosen) {
            // La coche grandit avec le texte qu'elle accompagne.
            { Icon(Icons.Filled.Check, contentDescription = null, Modifier.size(FilterChipDefaults.IconSize * fontScale.coerceAtLeast(1f))) }
        } else {
            null
        },
        colors = FilterChipDefaults.filterChipColors(
            labelColor = ONTColors.ink(theme),
            disabledLabelColor = ONTColors.ink(theme).copy(alpha = 0.6f),
            selectedContainerColor = ONTColors.brandInk(theme),
            selectedLabelColor = ONTColors.onBrand(theme),
            selectedLeadingIconColor = ONTColors.onBrand(theme),
        ),
        modifier = if (oneByLine) Modifier.fillMaxWidth() else Modifier,
    )
}

/** Toujours à portée de pouce, hors du défilement. */
@Composable
private fun ShowResults(count: Int, onClose: () -> Unit) {
    val theme = LocalReadingTheme.current
    Button(
        onClick = onClose,
        enabled = count > 0,
        colors = ButtonDefaults.buttonColors(
            containerColor = ONTColors.brandInk(theme),
            contentColor = ONTColors.onBrand(theme),
            disabledContainerColor = ONTColors.separator(theme),
            disabledContentColor = ONTColors.inkSoft(theme),
        ),
        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp).heightIn(min = 52.dp),
    ) {
        Text(
            if (count > 0) pluralStringResource(R.plurals.show_entries, count, count) else stringResource(R.string.no_word_with_filters),
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
        )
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
private fun ChoiceTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        fontFamily = ONTFonts.display,
        fontSize = 18.sp,
        color = ONTColors.brandInk(LocalReadingTheme.current),
        modifier = modifier.semantics { heading() },
    )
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
    LexiconScope.FIGURES -> R.string.lexicon_figures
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
    LanguageChoice.SLAVONIC -> R.string.language_slavonic
}
