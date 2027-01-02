package com.labibleont.ont.features.lexicon

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.labibleont.ont.designsystem.components.ONTModalSheet
import com.labibleont.ont.designsystem.text.EntryLinks
import com.labibleont.ont.designsystem.text.LocalEntryLinks
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.text.LocalPassages
import com.labibleont.ont.features.text.PassageActions
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import com.labibleont.ont.kit.ports.ShemotRepository
import com.labibleont.ont.kit.reader.ReadingPreferences

/**
 * Les mots touchables d'une fiche, et la fiche qu'ils ouvrent **par-dessus**
 * (#1258) — le pendant d'`ontEmpilerLesFiches` chez iOS.
 *
 * Chaque fiche empilée reprend ce composant : la fermer ramène à celle d'en
 * dessous.
 */
@Composable
public fun LinkedEntries(
    model: LexiconModel,
    shemot: ShemotRepository,
    preferences: ReadingPreferences,
    content: @Composable () -> Unit,
) {
    var term: String? by rememberSaveable { mutableStateOf(null) }
    var shem: String? by rememberSaveable { mutableStateOf(null) }
    val theme = LocalReadingTheme.current

    // Sans le lexique, aucun intraduisible n'aurait de fiche à ouvrir.
    LaunchedEffect(model) { model.charger() }

    val links = remember(model, shemot) {
        EntryLinks(
            onTerm = { term = it },
            onShem = { shem = it },
            opens = { target ->
                when (target) {
                    is CibleDuNiveauTrois.Term -> model.entree(target.lemma) != null || model.isSourceWord(target.lemma)
                    is CibleDuNiveauTrois.Shem -> shemot.fiche(target.lemma) != null
                }
            },
        )
    }
    CompositionLocalProvider(LocalEntryLinks provides links) { content() }

    // Un passage ouvert depuis une fiche empilée referme d'abord la pile (iOS).
    val above = LocalPassages.current
    val fromStack = remember(above) {
        derivedStateOf {
            above.value?.let { actions ->
                PassageActions(
                    open = { occurrence -> term = null; shem = null; actions.open(occurrence) },
                    bookOf = actions.bookOf,
                    receivedFrench = actions.receivedFrench,
                )
            }
        }
    }

    term?.let { lemma ->
        ONTModalSheet(onDismissRequest = { term = null }, containerColor = ONTColors.surface(theme)) {
            CompositionLocalProvider(LocalPassages provides fromStack) {
                LinkedEntries(model, shemot, preferences) {
                    TermSheet(lemme = lemma, model = model, reglages = preferences)
                }
            }
        }
    }
    shem?.let { lemma ->
        shemot.fiche(lemma)?.let { entry ->
            ONTModalSheet(onDismissRequest = { shem = null }, containerColor = ONTColors.surface(theme)) {
                CompositionLocalProvider(LocalPassages provides fromStack) {
                    LinkedEntries(model, shemot, preferences) {
                        ShemSheet(
                            entree = entry,
                            occurrences = remember(lemma) { shemot.occurrences(lemma) },
                            reglages = preferences,
                            lireLeCorps = shemot::definition,
                        )
                    }
                }
            }
        }
    }
}
