package com.labibleont.ont.features.you

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.typography.tailleHebraique
import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTPage
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.interligne
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.labelRes
import com.labibleont.ont.features.text.noteRes
import com.labibleont.ont.kit.corpus.BookNumbering
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReadingTheme

/**
 * Les réglages de lecture.
 *
 * Les deux premiers interrupteurs ne sont pas des préférences d'affichage : ce
 * sont les **niveaux du texte** (§2.1), et pouvoir les éteindre est la raison
 * d'être de la liseuse. Corps seul, on lit d'une traite ; gloses allumées, on
 * lit l'appareil ; hébreu allumé, on travaille. Ils sont donc en tête.
 */
@Composable
public fun ReadingSettings(
    preferences: ReadingPreferences,
    onChange: (ReadingPreferences) -> Unit,
    /**
     * Faux quand l'écran est **déjà** dans un défilement.
     *
     * Deux défilements verticaux imbriqués font lever Compose : le parent
     * mesure l'enfant avec une hauteur infinie, et un composant défilant ne
     * sait pas quoi en faire. C'est ce qui faisait planter la feuille des
     * réglages en boucle.
     */
    defilant: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing

    Column(
        modifier = modifier
            .fillMaxWidth()
            .then(if (defilant) Modifier.verticalScroll(rememberScrollState()) else Modifier),
    ) {
        ONTPage {
            ONTSectionHeader(stringResource(R.string.text_levels))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.glosses),
                    detail = stringResource(R.string.level_2_subtitle),
                    fin = {
                        Switch(
                            checked = preferences.showGloss,
                            onCheckedChange = { onChange(preferences.copy(showGloss = it)) },
                        )
                    },
                )
                ONTGroupDivider()
                ONTRow(
                    titre = stringResource(R.string.translit_and_hebrew),
                    detail = stringResource(R.string.level_3_subtitle),
                    fin = {
                        Switch(
                            checked = preferences.showLevel3,
                            onCheckedChange = { onChange(preferences.copy(showLevel3 = it)) },
                        )
                    },
                )
            }

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.the_reading))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.verses_inline),
                    detail = stringResource(R.string.verses_inline_subtitle),
                    fin = {
                        Switch(
                            checked = preferences.continuous,
                            onCheckedChange = { onChange(preferences.copy(continuous = it)) },
                        )
                    },
                )
                ONTGroupDivider()
                Column(modifier = Modifier.padding(espace.l)) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            stringResource(R.string.size),
                            color = ONTColors.ink(theme),
                            fontSize = 16.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            stringResource(R.string.text_size_pt, preferences.textSize.toInt()),
                            color = ONTColors.accent(theme),
                            fontSize = 15.sp,
                        )
                    }
                    Text(
                        // Le curseur du système s'applique par-dessus : ce
                        // réglage est la taille de base, pas la taille finale.
                        // Le dire évite qu'on le croie plafonné quand c'est
                        // l'inverse.
                        stringResource(R.string.system_accessibility_adds),
                        color = ONTColors.inkSoft(theme),
                        fontSize = 13.sp,
                    )
                    Slider(
                        value = preferences.textSize.toFloat(),
                        onValueChange = { onChange(preferences.copy(textSize = it.toDouble())) },
                        valueRange = 14f..34f,
                        steps = 19,
                    )
                }
                ONTGroupDivider()
                // L'interligne, qui existait dans le modèle et n'avait jamais
                // eu de curseur.
                //
                // Le champ était là, persisté, et la liseuse l'appliquait — un
                // lecteur qui l'avait réglé sur iOS puis synchronisé voyait son
                // choix respecté sans pouvoir en changer. La même plage et le
                // même pas que sur iOS, pour qu'un compte donne la même page
                // des deux côtés.
                Column(modifier = Modifier.padding(espace.l)) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            stringResource(R.string.line_spacing),
                            color = ONTColors.ink(theme),
                            fontSize = 16.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            // L'interligne total, pas le réglage brut : « 0,5 »
                            // ne dit rien, « 1,74 × » se compare à ce qu'on voit.
                            // Isolé de gauche à droite (LRI … PDI) : dans une ligne hébraïque,
                            // « 1,74 × » s'afficherait « × 1,74 ».
                            "\u2066%.2f ×\u2069".format(interligne(preferences.lineSpacing)),
                            color = ONTColors.accent(theme),
                            fontSize = 15.sp,
                        )
                    }
                    Text(
                        stringResource(R.string.line_spacing_subtitle),
                        color = ONTColors.inkSoft(theme),
                        fontSize = 13.sp,
                    )
                    Slider(
                        value = preferences.lineSpacing.toFloat(),
                        onValueChange = {
                            onChange(preferences.copy(lineSpacing = it.toDouble()))
                        },
                        valueRange = 0.2f..1.0f,
                        steps = 7,
                    )
                }
            }

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.book_names))
            ONTGroup {
                ONTRow(
                    titre = stringResource(R.string.received_name),
                    fin = {
                        Switch(
                            checked = preferences.french,
                            onCheckedChange = { onChange(preferences.copy(french = it)) },
                        )
                    },
                )
                // La langue du nom reçu, à part de celle de l'interface : on
                // peut lire l'app en anglais et garder les noms en français.
                // Demande de Gloire, 10 décembre 2026 (iOS, #587). Éteint, il
                // n'y a pas de nom reçu, donc rien à choisir : la ligne part.
                if (preferences.french) {
                    ONTGroupDivider()
                    LangueDuPont(
                        choisie = preferences.bridgeLanguage,
                        onChoix = { onChange(preferences.copy(bridgeLanguage = it)) },
                    )
                }
                // Le nom court par défaut — « Titos » plutôt que « El Titos » —,
                // le nom complet du vault pour qui l'allume (iOS #674, Gloire,
                // 16 décembre 2026). Visible pont allumé aussi : le nom ONT
                // passe alors sous le pont, et c'est lui que ce réglage change.
                ONTGroupDivider()
                ONTRow(
                    titre = stringResource(R.string.full_book_names),
                    fin = {
                        Switch(
                            checked = preferences.fullBookNames,
                            onCheckedChange = { onChange(preferences.copy(fullBookNames = it)) },
                        )
                    },
                )
                ONTGroupDivider()
                NumerotationDesLivres(
                    choisie = preferences.bookNumbering,
                    onChoix = { onChange(preferences.copy(bookNumbering = it)) },
                )
            }
            // Le texte d'iOS, mot pour mot. `Form` lui donne un bas de section ;
            // Compose n'en a pas, donc il se pose sous le groupe — mais il ne
            // se résume pas : c'est le seul endroit où le lecteur apprend
            // pourquoi le réglage existe.
            Text(
                stringResource(R.string.received_name_explanation),
                color = ONTColors.inkSoft(theme),
                fontSize = 13.sp,
                modifier = Modifier.padding(
                    start = espace.l,
                    end = espace.l,
                    top = espace.s,
                ),
            )

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.theme))
            ONTGroup {
                Column(modifier = Modifier.padding(espace.m)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(espace.s)) {
                        for (t in ReadingTheme.entries) {
                            FilterChip(
                                selected = preferences.theme == t,
                                onClick = { onChange(preferences.copy(theme = t)) },
                                label = { Text(stringResource(t.labelRes()), fontSize = 13.sp) },
                            )
                        }
                    }
                }
            }

            Spacer(Modifier.height(espace.xl))

            ONTSectionHeader(stringResource(R.string.font))
            ONTGroup {
                ReadingFont.entries.forEachIndexed { i, f ->
                    if (i > 0) ONTGroupDivider()
                    ONTRow(
                        titre = f.label,
                        detail = stringResource(f.noteRes()),
                        onClick = { onChange(preferences.copy(bodyFont = f)) },
                        fin = {
                            // Un aperçu de la fonte à côté de son nom : on
                            // choisit une lettre, pas une étiquette.
                            Text(
                                "Aa",
                                fontFamily = ONTFonts.family(f),
                                fontSize = 22.sp,
                                color = if (preferences.bodyFont == f) {
                                    ONTColors.accent(theme)
                                } else {
                                    ONTColors.inkSoft(theme)
                                },
                            )
                        },
                    )
                }
            }

            // ## Deux réglages pour l'hébreu, et pas un (Gloire, 23/12/26 ; iOS #796)
            //
            // L'hébreu du corpus porte les teʿamim : seules deux fontes les
            // posent à côté de la voyelle. Celui de l'interface n'a que le
            // niqqud, et toutes le placent.
            Spacer(Modifier.height(espace.xl))
            ChoixDeLHebreu(
                titre = stringResource(R.string.hebrew_text_font),
                pied = stringResource(R.string.hebrew_text_font_footer),
                fontes = HebrewFont.forCorpus,
                choisie = preferences.corpusHebrewFont,
                onChoix = { onChange(preferences.copy(corpusHebrewFont = it)) },
            )
            Spacer(Modifier.height(espace.xl))
            ChoixDeLHebreu(
                titre = stringResource(R.string.hebrew_interface_font),
                pied = stringResource(R.string.hebrew_interface_font_footer),
                fontes = HebrewFont.forInterface,
                choisie = preferences.interfaceHebrewFont,
                onChoix = { onChange(preferences.copy(interfaceHebrewFont = it)) },
            )

            Spacer(Modifier.height(espace.xxl))
        }
    }
}

/**
 * Une liste de fontes hébraïques, chacune montrée sur un mot vocalisé : c'est
 * le niqqud qu'on choisit autant que la lettre.
 */
@Composable
private fun ChoixDeLHebreu(
    titre: String,
    pied: String,
    fontes: List<HebrewFont>,
    choisie: HebrewFont,
    onChoix: (HebrewFont) -> Unit,
) {
    val theme = LocalReadingTheme.current
    ONTSectionHeader(titre)
    ONTGroup {
        fontes.forEachIndexed { i, f ->
            if (i > 0) ONTGroupDivider()
            ONTRow(
                titre = f.label,
                detail = stringResource(f.noteRes()),
                onClick = { onChoix(f) },
                fin = {
                    Text(
                        MOT_DE_DEMONSTRATION,
                        fontFamily = ONTFonts.hebrewFamily(f),
                        fontSize = tailleHebraique(f, 24f).sp,
                        color = if (f == choisie) ONTColors.accent(theme) else ONTColors.inkSoft(theme),
                    )
                },
            )
        }
    }
    Text(
        pied,
        fontSize = 13.sp,
        color = ONTColors.inkSoft(theme),
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
    )
}

/** « Au commencement », vocalisé : bet, shva, resh, tsere, alef, shin, ḥiriq, yod, tav. */
private const val MOT_DE_DEMONSTRATION = "בְּרֵאשִׁית"


/**
 * « Numérotation des livres » : « Alef, Bet » ou « 1, 2 ». Les deux valeurs ne
 * se traduisent pas — les noms hébreux des numéros tels que le vault les
 * écrit, et des chiffres (iOS #674).
 */
@Composable
private fun NumerotationDesLivres(choisie: BookNumbering, onChoix: (BookNumbering) -> Unit) {
    var ouvert by remember { mutableStateOf(false) }
    val nomDe: (BookNumbering) -> String = {
        when (it) {
            BookNumbering.HEBREW -> "Alef, Bet"
            BookNumbering.DIGITS -> "1, 2"
        }
    }
    Box {
        ONTRow(
            titre = stringResource(R.string.book_numbering),
            detail = nomDe(choisie),
            onClick = { ouvert = true },
        )
        DropdownMenu(expanded = ouvert, onDismissRequest = { ouvert = false }) {
            BookNumbering.entries.forEach { valeur ->
                DropdownMenuItem(
                    text = { Text(nomDe(valeur)) },
                    onClick = {
                        ouvert = false
                        onChoix(valeur)
                    },
                )
            }
        }
    }
}

/**
 * « Langue du pont » : comme l'interface, ou l'une des sept langues, chacune
 * nommée dans sa propre langue — on cherche « 日本語 », pas « japonais ».
 */
@Composable
private fun LangueDuPont(choisie: String?, onChoix: (String?) -> Unit) {
    var ouvert by remember { mutableStateOf(false) }
    val likeInterface = stringResource(R.string.like_interface)
    val nomDe: (String?) -> String = { code ->
        Registre.bridgeLanguages.firstOrNull { it.code == code }?.name ?: likeInterface
    }
    Box {
        ONTRow(
            titre = stringResource(R.string.bridge_language),
            detail = nomDe(choisie),
            onClick = { ouvert = true },
        )
        DropdownMenu(expanded = ouvert, onDismissRequest = { ouvert = false }) {
            (listOf<String?>(null) + Registre.bridgeLanguages.map { it.code }).forEach { code ->
                DropdownMenuItem(
                    text = { Text(nomDe(code)) },
                    onClick = {
                        ouvert = false
                        onChoix(code)
                    },
                )
            }
        }
    }
}
