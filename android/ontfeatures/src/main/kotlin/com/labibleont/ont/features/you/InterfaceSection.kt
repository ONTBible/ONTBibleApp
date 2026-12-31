package com.labibleont.ont.features.you

import android.content.ActivityNotFoundException
import android.content.Intent
import android.icu.util.ULocale
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Contrast
import androidx.compose.material.icons.filled.Language
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.labibleont.ont.designsystem.components.ONTConnectedChoice
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.labelRes
import com.labibleont.ont.kit.reader.ReadingTheme
import java.util.Locale

/**
 * **L'allure et la langue de l'app**, entre « Notifications » et « Lecture »
 * (#1099, note de Gloire du 30 décembre 2026).
 *
 * La langue ne se choisit pas ici : depuis Android 13, le système la tient, app
 * par app. La rangée dit la langue courante et ouvre cet écran. Avant, rien
 * n'ouvre ce réglage-là : pas de rangée, plutôt qu'une rangée qui mène ailleurs.
 */
@Composable
internal fun InterfaceSection(theme: ReadingTheme, onTheme: (ReadingTheme) -> Unit) {
    val context = LocalContext.current
    ONTSectionHeader(stringResource(R.string.interface_section))
    ONTGroup {
        ONTRow(titre = stringResource(R.string.theme), icone = Icons.Filled.Contrast)
        ONTConnectedChoice(
            options = ReadingTheme.entries,
            selected = theme,
            onSelect = onTheme,
            label = { stringResource(it.labelRes()) },
            modifier = Modifier.padding(start = ontSpacing.m, end = ontSpacing.m, bottom = ontSpacing.m),
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val locales = LocalConfiguration.current.locales
            ONTGroupDivider()
            ONTRow(
                titre = stringResource(R.string.interface_language),
                detail = selfName(interfaceLocale(List(locales.size()) { locales[it] }, ::scriptOf)),
                icone = Icons.Filled.Language,
                onClick = {
                    val app = Uri.fromParts("package", context.packageName, null)
                    try {
                        context.startActivity(Intent(Settings.ACTION_APP_LOCALE_SETTINGS, app))
                    } catch (_: ActivityNotFoundException) {
                        // Certains constructeurs n'ont pas cet écran : la fiche de l'app y mène.
                        context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app))
                    }
                },
                fin = {
                    Icon(
                        Icons.AutoMirrored.Filled.OpenInNew,
                        contentDescription = null,
                        tint = ONTColors.inkSoft(LocalReadingTheme.current),
                    )
                },
            )
        }
    }
}

/** Les langues de l'interface ; la première est celle de `values/`, le repli du système. */
internal val INTERFACE_LOCALES: List<Locale> =
    listOf("en", "fr", "de", "es", "he", "ja", "zh-Hans").map(Locale::forLanguageTag)

/**
 * La langue où l'app s'affiche : la première du lecteur qu'elle connaît, comme
 * le système choisit les textes. La première tout court nommerait « Italiano »
 * une app qui s'affiche en anglais.
 */
internal fun interfaceLocale(preferred: List<Locale>, scriptOf: (Locale) -> String): Locale =
    preferred.firstNotNullOfOrNull { wanted ->
        INTERFACE_LOCALES.firstOrNull {
            it.language == wanted.language && (it.script.isEmpty() || it.script == scriptOf(wanted))
        }
    } ?: INTERFACE_LOCALES.first()

/** « Français », « 日本語 » : une langue écrite dans cette langue. */
internal fun selfName(locale: Locale): String =
    locale.getDisplayName(locale).replaceFirstChar { it.titlecase(locale) }

/** `zh-CN` s'écrit en Hans sans le dire, `zh-TW` en Hant. */
private fun scriptOf(locale: Locale): String =
    ULocale.addLikelySubtags(ULocale.forLocale(locale)).script
