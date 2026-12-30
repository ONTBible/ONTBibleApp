package com.labibleont.ont.features.you

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.LibraryBooks
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Download
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.labibleont.ont.designsystem.components.ONTConnectedChoice
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.ONTGroup
import com.labibleont.ont.designsystem.surfaces.ONTGroupDivider
import com.labibleont.ont.designsystem.surfaces.ONTRow
import com.labibleont.ont.designsystem.surfaces.ONTSectionHeader
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.reader.ExternalBible
import com.labibleont.ont.kit.reader.ReadingPreferences

/**
 * **La Bible externe** (iOS `ExternalBibleSection`) : où ouvrir un verset que
 * l'ONT ne porte pas encore. Éteinte, un renvoi le dit, comme avant.
 */
@Composable
internal fun ExternalBibleSection(preferences: ReadingPreferences, onPreferences: (ReadingPreferences) -> Unit) {
    val context = LocalContext.current
    val chosen = preferences.externalBible
    var installed by remember { mutableStateOf(ExternalBible.entries.toSet()) }
    // Relu à chaque retour : on revient du Play Store après l'avoir installée.
    LifecycleResumeEffect(Unit) {
        installed = ExternalBible.entries.filter(context::hasInstalled).toSet()
        onPauseOrDispose {}
    }

    ONTSectionHeader(stringResource(R.string.external_bible))
    ONTGroup {
        ONTRow(titre = stringResource(R.string.external_bible_app), icone = Icons.AutoMirrored.Filled.LibraryBooks)
        val none = stringResource(R.string.external_bible_none)
        ONTConnectedChoice(
            options = listOf(null) + ExternalBible.entries,
            selected = chosen,
            onSelect = { onPreferences(preferences.copy(externalBible = it)) },
            label = { it?.appName ?: none },
            modifier = Modifier.padding(start = ontSpacing.m, end = ontSpacing.m, bottom = ontSpacing.m),
        )
        if (chosen != null && chosen !in installed) {
            ONTGroupDivider()
            ONTRow(
                titre = stringResource(R.string.download_app, chosen.appName),
                icone = Icons.Filled.Download,
                onClick = { context.view("https://play.google.com/store/apps/details?id=${chosen.packageName}") },
            )
        }
        ONTGroupDivider()
        ONTRow(
            titre = stringResource(R.string.open_missing_verses),
            icone = Icons.AutoMirrored.Filled.OpenInNew,
            fin = {
                Switch(
                    checked = preferences.opensMissingVersesExternally,
                    enabled = chosen != null,
                    onCheckedChange = { onPreferences(preferences.copy(opensMissingVersesExternally = it)) },
                )
            },
        )
    }
    Text(
        stringResource(R.string.external_bible_note),
        color = ONTColors.inkSoft(LocalReadingTheme.current),
        fontSize = 13.sp,
        modifier = Modifier.padding(start = ontSpacing.l, end = ontSpacing.l, top = ontSpacing.s),
    )
}

/**
 * Ouvre [url] dans [bible], ou sur son site quand elle manque et que ce site
 * montre le verset. `false` : rien ne s'est ouvert, à l'appelant de le dire.
 */
public fun Context.openIn(bible: ExternalBible, url: String): Boolean = when {
    hasInstalled(bible) && view(url, bible.packageName) -> true
    bible.hasVersePages -> view(url)
    else -> false
}

private fun Context.view(url: String, packageName: String? = null): Boolean = try {
    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(packageName))
    true
} catch (_: ActivityNotFoundException) {
    false
}

private fun Context.hasInstalled(bible: ExternalBible): Boolean = try {
    packageManager.getPackageInfo(bible.packageName, 0)
    true
} catch (_: PackageManager.NameNotFoundException) {
    false
}
