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
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.WordNature

// La ligne qui dit la langue d'une fiche, sous son titre (#1063).
//
// Des phrases entières, une par cas, jamais « Mot » + « hébreu » assemblés :
// l'accord et l'ordre changent selon la langue de l'interface (*palabra
// hebrea*, *ヘブライ語の単語*).

@StringRes
internal fun wordLanguageLabel(nature: WordNature, language: SourceLanguage): Int = when (language) {
    SourceLanguage.HEBREW -> when (nature) {
        WordNature.WORD -> R.string.word_hebrew
        WordNature.VERB -> R.string.verb_hebrew
        WordNature.WORD_AND_VERB -> R.string.word_and_verb_hebrew
    }
    SourceLanguage.ARAMAIC -> when (nature) {
        WordNature.WORD -> R.string.word_aramaic
        WordNature.VERB -> R.string.verb_aramaic
        WordNature.WORD_AND_VERB -> R.string.word_and_verb_aramaic
    }
    SourceLanguage.GREEK -> when (nature) {
        WordNature.WORD -> R.string.word_greek
        WordNature.VERB -> R.string.verb_greek
        WordNature.WORD_AND_VERB -> R.string.word_and_verb_greek
    }
}

/** La langue où le texte écrit le nom, pas son origine : *Parʿoh* est un « Nom en hébreu ». */
@StringRes
internal fun nameLanguageLabel(languages: List<SourceLanguage>): Int {
    val greek = SourceLanguage.GREEK in languages
    return when {
        SourceLanguage.ARAMAIC in languages -> if (greek) R.string.name_aramaic_and_greek else R.string.name_aramaic
        SourceLanguage.HEBREW in languages -> if (greek) R.string.name_hebrew_and_greek else R.string.name_hebrew
        else -> R.string.name_greek
    }
}

/** À l'encre pleine : petite et grise, c'était la ligne la moins lisible de la fiche en sombre (iOS #1089). */
@Composable
internal fun LanguageLine(@StringRes label: Int) {
    Text(stringResource(label), fontSize = 16.sp, color = ONTColors.ink(LocalReadingTheme.current))
}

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
    val greek = language == SourceLanguage.GREEK
    Text(
        text,
        fontFamily = if (greek) ONTFonts.names else ONTFonts.hebrewFamily(face),
        fontSize = (if (greek) size else tailleHebraique(face, size)).sp,
        color = color,
        modifier = modifier,
    )
}
