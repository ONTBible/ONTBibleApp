package com.labibleont.ont.features.lexicon

import androidx.annotation.StringRes
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.LocalHebreuDInterface
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.tailleHebraique
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.glossary.ShemNature
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.WordNature
import com.labibleont.ont.kit.reader.ReadingTheme

// La ligne qui dit la langue d'une fiche, sous son titre (#1063).
//
// Des phrases entières, une par cas, jamais « Mot » + « hébreu » assemblés :
// l'accord et l'ordre changent selon la langue de l'interface (*palabra
// hebrea*, *ヘブライ語の単語*).

/** `null` : la fiche ne montre ni ne déclare aucune langue, donc aucune ligne (#1147). */
@StringRes
internal fun wordLanguageLabel(nature: WordNature, languages: List<SourceLanguage>): Int? {
    val language = languages.firstOrNull()
    // Un nom de YHWH se dit tel même sans forme d'origine à montrer.
    if (language == null) return R.string.divine_name.takeIf { nature == WordNature.DIVINE_NAME }
    return LANGUAGE_PHRASES.getValue(language to nature)
}

private val LANGUAGE_PHRASES: Map<Pair<SourceLanguage, WordNature>, Int> = mapOf(
    (SourceLanguage.HEBREW to WordNature.WORD) to R.string.word_hebrew,
    (SourceLanguage.HEBREW to WordNature.VERB) to R.string.verb_hebrew,
    (SourceLanguage.HEBREW to WordNature.WORD_AND_VERB) to R.string.word_and_verb_hebrew,
    (SourceLanguage.ARAMAIC to WordNature.WORD) to R.string.word_aramaic,
    (SourceLanguage.ARAMAIC to WordNature.VERB) to R.string.verb_aramaic,
    (SourceLanguage.ARAMAIC to WordNature.WORD_AND_VERB) to R.string.word_and_verb_aramaic,
    (SourceLanguage.GREEK to WordNature.WORD) to R.string.word_greek,
    (SourceLanguage.GREEK to WordNature.VERB) to R.string.verb_greek,
    (SourceLanguage.GREEK to WordNature.WORD_AND_VERB) to R.string.word_and_verb_greek,
    (SourceLanguage.HEBREW to WordNature.DIVINE_NAME) to R.string.divine_name_hebrew,
    (SourceLanguage.ARAMAIC to WordNature.DIVINE_NAME) to R.string.divine_name_aramaic,
    (SourceLanguage.GREEK to WordNature.DIVINE_NAME) to R.string.divine_name_greek,
    // Aucun verbe slavon : seuls des noms nous viennent par lui.
    (SourceLanguage.SLAVONIC to WordNature.WORD) to R.string.word_slavonic,
    (SourceLanguage.SLAVONIC to WordNature.VERB) to R.string.word_slavonic,
    (SourceLanguage.SLAVONIC to WordNature.WORD_AND_VERB) to R.string.word_slavonic,
    (SourceLanguage.SLAVONIC to WordNature.DIVINE_NAME) to R.string.divine_name_slavonic,
)

/** La langue où le texte écrit le nom, pas son origine : *Parʿoh* est un « Nom en hébreu ». `null` : rien à dire. */
@StringRes
internal fun nameLanguageLabel(languages: List<SourceLanguage>): Int? {
    val greek = SourceLanguage.GREEK in languages
    return when {
        SourceLanguage.ARAMAIC in languages -> if (greek) R.string.name_aramaic_and_greek else R.string.name_aramaic
        SourceLanguage.HEBREW in languages -> if (greek) R.string.name_hebrew_and_greek else R.string.name_hebrew
        greek -> R.string.name_greek
        SourceLanguage.SLAVONIC in languages -> R.string.name_slavonic
        else -> null
    }
}

/** À l'encre pleine : petite et grise, c'était la ligne la moins lisible de la fiche en sombre (iOS #1089). */
@Composable
internal fun LanguageLine(@StringRes label: Int?) {
    if (label == null) return
    Text(stringResource(label), fontSize = 16.sp, color = ONTColors.ink(LocalReadingTheme.current))
}

/** « Personne · Peuple · Lieu » : ce qu'un Shem désigne (#1109). Rien quand sa fiche ne le dit pas. */
@Composable
internal fun NaturesLine(natures: List<ShemNature>) {
    if (natures.isEmpty()) return
    Text(
        natures.map { stringResource(it.label()) }.joinToString(" · "),
        fontSize = 16.sp,
        color = ONTColors.ink(LocalReadingTheme.current),
    )
}

@StringRes
private fun ShemNature.label(): Int = when (this) {
    ShemNature.PERSON -> R.string.nature_person
    ShemNature.FIGURE -> R.string.nature_figure
    ShemNature.PLACE -> R.string.nature_place
    ShemNature.PEOPLE -> R.string.nature_people
    ShemNature.MESSENGER -> R.string.nature_messenger
    ShemNature.FOREIGN_GOD -> R.string.nature_foreign_god
    ShemNature.DIVINE_NAME -> R.string.divine_name
}

/**
 * La terre brûlée des Shemot, et l'or pour un nom de YHWH : « les seuls Shemot
 * qui soient de la couleur intra » (Gloire, 30/12/26).
 */
internal fun nameColor(natures: List<ShemNature>, theme: ReadingTheme): Color =
    if (ShemNature.DIVINE_NAME in natures) ONTColors.accent(theme) else ONTColors.shem(theme)

/**
 * Un mot dans son écriture, dans la fonte qui la dessine : l'hébreu carré prend
 * la fonte hébraïque de l'interface ; le grec, Literata, qui dessine le grec
 * polytonique.
 */
@Composable
internal fun OriginalScriptText(
    text: String,
    language: SourceLanguage,
    size: Float,
    color: Color,
    modifier: Modifier = Modifier,
) {
    val face = LocalHebreuDInterface.current
    // Le grec et le slavon ont leur fonte ; l'hébreu et l'araméen, celle du lecteur.
    val own = when (language) {
        SourceLanguage.GREEK -> ONTFonts.names
        SourceLanguage.SLAVONIC -> ONTFonts.slavonic
        SourceLanguage.HEBREW, SourceLanguage.ARAMAIC -> null
    }
    Text(
        text,
        fontFamily = own ?: ONTFonts.hebrewFamily(face),
        fontSize = (if (own != null) size else tailleHebraique(face, size)).sp,
        color = color,
        modifier = modifier,
    )
}
