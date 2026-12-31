package com.labibleont.ont.features.text

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalResources
import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Status
import com.labibleont.ont.kit.corpus.UnitWords
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.reader.ReadingTheme
import com.labibleont.ont.kit.search.SearchScope

/*
 * Les valeurs du domaine, nommées dans la langue de l'interface.
 *
 * Le domaine (`ontkit`) est du Kotlin pur : il dit **quoi** — un statut, une
 * fonte, une portée de recherche —, jamais comment cela s'écrit en japonais.
 * Ces fonctions font le pont vers les ressources, qui reprennent le catalogue
 * d'iOS (`scripts/import-ios-strings.py`).
 *
 * Des identifiants de ressource plutôt que des chaînes : ils se testent sans
 * Android, et une valeur oubliée dans un `when` ne compile pas.
 */

/** L'avertissement d'un texte non arrêté, ou `null` pour un texte qui fait référence. */
@StringRes
public fun Status.warningRes(): Int? = when (this) {
    Status.LOCKED -> null
    Status.BROUILLON -> R.string.status_draft
    Status.WORKSHOP -> R.string.status_workshop
}

@StringRes
public fun ReadingFont.noteRes(): Int = when (this) {
    ReadingFont.LITERATA -> R.string.font_literata_note
    ReadingFont.EB_GARAMOND -> R.string.font_garamond_note
    ReadingFont.SPECTRAL -> R.string.font_spectral_note
    ReadingFont.SOURCE_SERIF -> R.string.font_source_serif_note
    ReadingFont.NEWSREADER -> R.string.font_newsreader_note
    ReadingFont.JOST -> R.string.font_jost_note
    ReadingFont.GEORGIA -> R.string.font_georgia_note
}

@StringRes
public fun SearchScope.labelRes(): Int = when (this) {
    SearchScope.BODY -> R.string.in_the_text
    SearchScope.GLOSS -> R.string.in_the_glosses
    SearchScope.ALL -> R.string.everywhere
}

@StringRes
public fun ReadingTheme.labelRes(): Int = when (this) {
    ReadingTheme.PARCHMENT -> R.string.theme_parchment
    ReadingTheme.LIGHT -> R.string.theme_light
    ReadingTheme.DARK -> R.string.theme_dark
    ReadingTheme.MYSTIQUE -> R.string.theme_mystique
}

@StringRes
public fun HighlightColor.labelRes(): Int = when (this) {
    HighlightColor.GOLD -> R.string.color_gold
    HighlightColor.OLIVE -> R.string.color_olive
    HighlightColor.SKY -> R.string.color_sky
    HighlightColor.ROSE -> R.string.color_rose
    HighlightColor.VIOLET -> R.string.color_violet
}

/**
 * Les mots d'unité de l'interface, relus quand la langue change.
 *
 * `LocalConfiguration` en clé : un changement de langue par app recrée
 * l'activité, mais une configuration qui change sans recréation doit aussi
 * rendre des mots neufs.
 */
@Composable
public fun rememberUnitWords(): UnitWords {
    val resources = LocalResources.current
    val configuration = LocalConfiguration.current
    return remember(resources, configuration) {
        object : UnitWords {
            override fun parashah(n: Int) = resources.getString(R.string.parashah_n, n)
            override val wholeChapter = resources.getString(R.string.whole_chapter)
            override val wholeParashah = resources.getString(R.string.whole_parashah)
            override val chaptersNoun = resources.getString(R.string.chapters_noun)
            override val parashiotNoun = resources.getString(R.string.parashiot_noun)
        }
    }
}

/** Ce que chaque fonte hébraïque apporte, en une ligne (iOS #796). */
public fun HebrewFont.noteRes(): Int = when (this) {
    HebrewFont.EZRA_SIL -> R.string.hebrew_font_ezra_note
    HebrewFont.CARDO -> R.string.hebrew_font_cardo_note
    HebrewFont.FRANK_RUHL_LIBRE -> R.string.hebrew_font_frank_note
    HebrewFont.DAVID_LIBRE -> R.string.hebrew_font_david_note
    HebrewFont.LIBERTINUS_SERIF -> R.string.hebrew_font_libertinus_note
    HebrewFont.BELLEFAIR -> R.string.hebrew_font_bellefair_note
    HebrewFont.NOTO_SANS_HEBREW -> R.string.hebrew_font_noto_note
    HebrewFont.ARIMO -> R.string.hebrew_font_arimo_note
    HebrewFont.ALEF -> R.string.hebrew_font_alef_note
}
