package com.labibleont.ont.features.lexicon

import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.LocalPassages
import com.labibleont.ont.kit.corpus.ontName
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import com.labibleont.ont.kit.corpus.Block
import androidx.compose.ui.Alignment
import androidx.compose.runtime.produceState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.glossary.Occurrence
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTProse
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus

/**
 * La fiche d'un **Shem** — un porteur de nom.
 *
 * ## Pourquoi ce n'est pas [TermSheet]
 *
 * Une fiche d'intraduisible dit un **concept** : un champ sémantique, une
 * traduction fixée, les endroits où le mot paraît. Une fiche de Shem dit un
 * **porteur** : le sens de la racine, ce que le nom met sur les épaules de qui
 * le porte, et ce qui reste à venir.
 *
 * **La forme de la fiche d'un intraduisible, sans ce qu'un nom n'a pas**
 * (iOS #870, 23/12/26 — Gloire : « les fiches des shemot n'ont pas eu leur
 * refonte »). L'hébreu en tête, ses repères, ses passages ; ni traduction
 * arrêtée ni règle de balisage, parce qu'un nom propre ne se traduit pas. Et
 * elle porte des **titres de section**, que les fiches de concepts n'ont pas :
 * 197 des 305 fiches en comptent, avec quatre à six mouvements.
 *
 * Les rendre visibles est tout l'objet de cette feuille. Sans eux, six
 * mouvements arrivent en un seul bloc et le « Voir aussi » se colle au reste.
 */
@Composable
public fun ShemSheet(
    entree: ShemEntry,
    occurrences: List<Occurrence>,
    reglages: ReadingPreferences,
    /** `ShemotRepository.definition` : la part de la lettre, lue à l'ouverture. */
    lireLeCorps: (String) -> List<Block>?,
    modifier: Modifier = Modifier,
) {
    // ## Le corps, lu à l'ouverture et hors du fil principal (iOS #903)
    //
    // La liste des noms ne porte plus les corps : ils vivent dans une part par
    // lettre, jusqu'à 2,4 Mo de JSON pour la plus grosse. La décoder pendant la
    // composition figerait l'ouverture de la feuille. La clé `entree.lemma` :
    // une feuille réemployée pour un autre nom relit.
    val corps by produceState<CorpsDeLaFiche>(CorpsDeLaFiche.EnLecture, entree.lemma) {
        value = CorpsDeLaFiche.EnLecture
        value = withContext(Dispatchers.IO) { lireLeCorps(entree.lemma) }
            ?.let { CorpsDeLaFiche.Lu(it) } ?: CorpsDeLaFiche.Illisible
    }
    // Une fiche est hors corpus : gloses et hébreu toujours visibles (iOS #751).
    val preferences = reglages.horsCorpus()
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont, hebrewFace = preferences.interfaceHebrewFont)
    val espace = ontSpacing
    var corpsSeulement by rememberSaveable { mutableStateOf(true) }
    val interligne =
        (preferences.textSize * com.labibleont.ont.designsystem.typography.interligne(
            preferences.lineSpacing,
        )).sp

    Column(
        modifier = modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = espace.page, vertical = espace.m),
    ) {
        // Le nom, dans sa terre brûlée — la couleur qu'on vient de toucher en
        // lecture. C'est la seule couleur de la feuille : le corps de la fiche
        // est de l'encre ordinaire, parce qu'il parle du porteur et non du nom.
        LexiconSheetHeader(
            original = entree.hebrew,
            title = entree.title,
            titleColor = nameColor(entree.natures, theme),
            greekForms = entree.greek.map { it.form },
            slavonicForms = entree.slavonic,
        ) {
            LanguageLine(nameLanguageLabel(entree.languages))
            NaturesLine(entree.natures)
        }

        LexiconSectionTitle(stringResource(R.string.what_the_name_carries))
        // Même garde que pour un intraduisible : un en-tête sans rien dessous
        // a l'air complet.
        when (val c = corps) {
            CorpsDeLaFiche.EnLecture -> CircularProgressIndicator(
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.align(Alignment.CenterHorizontally).padding(vertical = espace.m),
            )
            // Pas « pas encore écrite » : la fiche l'est peut-être, c'est sa
            // lecture qui a échoué. Le dire autrement mentirait sur l'état du vault.
            CorpsDeLaFiche.Illisible ->
                Text(stringResource(R.string.shem_unreadable), fontSize = 15.sp, color = ONTColors.inkSoft(theme))
            is CorpsDeLaFiche.Lu -> if (c.blocs.isEmpty()) {
                Text(stringResource(R.string.shem_without_entry), fontSize = 15.sp, color = ONTColors.inkSoft(theme))
            }
        }

        // ## Le rendu des blocs est délégué — arbitrage iOS du 18 septembre 2026
        //
        // Cet écran gardait sa propre boucle : titres et paragraphes, un seul
        // corps de titre à `textSize * 1.1f`, et les trois autres formes ignorées
        // en silence. Mesuré côté iOS : `ShemSheet.swift:71` appelle `BlocDeFiche`
        // comme les deux autres feuilles — il n'y a **pas** deux rendus là-bas.
        //
        // `titresPleins` reste à `false`, le régime **resserré**, et c'est un
        // argument de structure de contenu, pas de plateforme : un `##` de fiche
        // est déjà sous un en-tête de section, et lui donner une taille de titre
        // le ferait rivaliser avec le bloc qui le contient. Cette feuille a les
        // mêmes sections que celle d'iOS.
        //
        // Ce qu'on perd en le faisant : le titre devient plus petit que sa propre
        // prose. Ce qu'on gagne : un seul rendu de bloc pour les trois feuilles.
        // Deux régimes pour le même composant sur deux plateformes divergeraient
        // à la première correction — c'est l'argument qui avait déjà fait préférer
        // un drapeau à une seconde vue, un cran plus bas.
        val body = (corps as? CorpsDeLaFiche.Lu)?.blocs.orEmpty()
        LexiconBodyGap(body)
        for (bloc in body) {
            BlocDeFiche(
                bloc = bloc.inAppLanguage(),
                typo = typo,
                preferences = preferences,
            )
        }

        // Le premier emploi se **dérive** des passages, que le pipeline livre
        // dans l'ordre du texte (iOS, suite de #870) : le premier du corps qui
        // porte un verset, une introduction n'en ayant pas.
        val passages = LocalPassages.current.value
        val naming = LocalBookNaming.current
        LexiconLandmarksSection(
            firstUse = firstUseOf(occurrences) { id -> passages?.bookOf?.invoke(id)?.ontName(naming) },
            bodyCount = entree.bodyCount,
            glossCount = entree.glossCount,
            forms = entree.forms,
        )
        LexiconOccurrencesSection(
            occurrences = occurrences,
            bodyOnly = corpsSeulement,
            onBodyOnlyChange = { corpsSeulement = it },
        )

        Spacer(Modifier.height(espace(48)))
    }
}

internal sealed interface CorpsDeLaFiche {
    data object EnLecture : CorpsDeLaFiche
    data class Lu(val blocs: List<Block>) : CorpsDeLaFiche

    /** Le corps n'a pu être lu d'aucune source — une divergence entre l'index et ses parts, pas une fiche à écrire. */
    data object Illisible : CorpsDeLaFiche
}
