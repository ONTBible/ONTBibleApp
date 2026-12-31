package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.sources.Witness
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Les éditions dont viennent les textes hébreux, grecs, araméens, latins…
 *
 * Plusieurs sont sous CC BY : la licence demande l'attribution là où le texte
 * est distribué. Elle se lit dans le manifeste des sources et n'est jamais
 * recopiée ici : un témoin ajouté au vault se crédite de lui-même (#1222).
 */
@Composable
public fun SourceTextCredits(sources: SourcesRepository, modifier: Modifier = Modifier) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    val witnesses by produceState(emptyList<Witness>(), sources) {
        value = withContext(Dispatchers.IO) { sources.witnessesInUse() }
    }

    Column(modifier = modifier.fillMaxWidth().verticalScroll(rememberScrollState())) {
        ONTPage {
            witnesses.forEach { witness ->
                // Le nom entier et la phrase exacte : les licences les exigent tels.
                ONTSectionHeader(witness.name, Modifier.semantics { heading() })
                ONTGroup {
                    SelectionContainer {
                        Text(
                            witness.attribution,
                            color = ONTColors.ink(theme),
                            fontSize = 15.sp,
                            modifier = Modifier.fillMaxWidth().padding(espace.l),
                        )
                    }
                }
            }
            Spacer(Modifier.height(espace.xxl))
        }
    }
}
