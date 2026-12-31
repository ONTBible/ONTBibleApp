package com.labibleont.ont.features.you

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R

/** La largeur au-delà de laquelle une ligne se suit mal, comme sur iOS. */
private val READABLE_WIDTH = 560.dp

/** Le texte s'éteint avant le bouton, au lieu de passer dessous. */
private val FADE_HEIGHT = 28.dp

/**
 * Les nouveautés par-dessus l'app, après une mise à jour.
 *
 * **Une fenêtre du système et non un calque** : sous un calque, TalkBack lirait
 * encore l'app dessous (iOS l'a vu avec VoiceOver). Le retour du système ferme,
 * comme « Continuer ».
 */
@Composable
public fun WhatsNewDialog(model: WhatsNewModel, onClose: () -> Unit) {
    val notes = model.pending
    if (!model.isShown || notes == null) return
    val close = {
        model.close()
        onClose()
    }
    Dialog(
        onDismissRequest = close,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        val theme = LocalReadingTheme.current
        Box(Modifier.fillMaxSize().background(ONTColors.screenBackground(theme))) {
            WhatsNewContent(notes, Modifier.safeDrawingPadding(), onContinue = close)
        }
    }
}

/**
 * Un titre, puis pour chaque nouveauté son symbole, son titre et une phrase.
 *
 * Deux portes : la fenêtre, avec « Continuer », et depuis Compte, où la barre
 * porte déjà le titre et le retour ([onContinue] est alors `null`).
 */
@Composable
public fun WhatsNewContent(notes: ReleaseNotes, modifier: Modifier = Modifier, onContinue: (() -> Unit)? = null) {
    val theme = LocalReadingTheme.current
    val background = ONTColors.screenBackground(theme)
    Column(modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Column(
                    Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth()
                        .padding(horizontal = 32.dp).padding(top = 16.dp, bottom = FADE_HEIGHT),
                    verticalArrangement = Arrangement.spacedBy(32.dp),
                ) {
                    if (onContinue != null) {
                        Text(
                            stringResource(R.string.whats_new_title),
                            fontFamily = ONTFonts.display,
                            fontSize = 34.sp,
                            lineHeight = 40.sp,
                            color = ONTColors.ink(theme),
                            modifier = Modifier.padding(top = 32.dp).semantics { heading() },
                        )
                    }
                    notes.highlights.forEach { Highlight(it) }
                    if (onContinue == null) ArchiveLink()
                }
            }
            if (onContinue != null) {
                Box(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(FADE_HEIGHT)
                        .background(Brush.verticalGradient(listOf(Color.Transparent, background))),
                )
            }
        }
        if (onContinue != null) {
            ArchiveLink()
            Button(
                onClick = onContinue,
                colors = ButtonDefaults.buttonColors(
                    containerColor = ONTColors.brandInk(theme),
                    contentColor = ONTColors.onBrand(theme),
                ),
                modifier = Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth()
                    .padding(horizontal = 32.dp).padding(bottom = 16.dp).heightIn(min = 52.dp),
            ) {
                Text(stringResource(R.string.whats_new_continue), fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

/** Toutes les mises à jour, sur le site, dans la langue de l'app. */
@Composable
private fun ArchiveLink() {
    val theme = LocalReadingTheme.current
    val browser = LocalUriHandler.current
    val locales = LocalConfiguration.current.locales
    TextButton(
        onClick = {
            val languages = List(locales.size()) { locales[it].language }
            // Sans navigateur sur l'appareil, rien à ouvrir : pas de quoi fermer l'app.
            runCatching { browser.openUri(updatesAddress(languages)) }
        },
        colors = ButtonDefaults.textButtonColors(contentColor = ONTColors.accent(theme)),
        modifier = Modifier.heightIn(min = 48.dp),
    ) {
        Text(stringResource(R.string.whats_new_all_updates), fontSize = 16.sp)
        Icon(Icons.AutoMirrored.Filled.OpenInNew, contentDescription = null, Modifier.padding(start = 8.dp).size(18.dp))
    }
}

/** Les langues où le site porte la page ; les ressources de l'app sont les mêmes. */
private val SITE_LANGUAGES = setOf("fr", "en", "ja", "de", "es", "he", "zh")

/**
 * La page dans la première langue du lecteur que l'app parle, comme Android
 * choisit ses textes ; l'anglais sinon, qui est le texte par défaut.
 */
internal fun updatesAddress(preferred: List<String>): String {
    // Java dit encore « iw » pour l'hébreu avant Android 14.
    val language = preferred.map { if (it == "iw") "he" else it }.firstOrNull { it in SITE_LANGUAGES } ?: "en"
    return "https://ontbible.com/$language/updates"
}

@Composable
private fun Highlight(highlight: ReleaseHighlight) {
    val theme = LocalReadingTheme.current
    // Lus d'un bloc par TalkBack ; le symbole n'ajoute rien à entendre.
    Column(
        Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Icon(
            highlight.icon,
            contentDescription = null,
            tint = ONTColors.accent(theme),
            modifier = Modifier.padding(bottom = 4.dp).size(36.dp),
        )
        Text(
            stringResource(highlight.title),
            fontSize = 20.sp,
            lineHeight = 26.sp,
            fontWeight = FontWeight.SemiBold,
            color = ONTColors.ink(theme),
        )
        Text(stringResource(highlight.text), fontSize = 17.sp, lineHeight = 24.sp, color = ONTColors.inkSoft(theme))
    }
}
