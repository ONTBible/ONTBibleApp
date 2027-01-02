package com.labibleont.ont.features.text

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTBookName
import com.labibleont.ont.designsystem.components.ONTBookNameStyle
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.reader.ReadingTheme
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.search.SearchEngine

/**
 * **Une ligne de passage**, la même dans la recherche et dans une fiche
 * (iOS `ONTPassageRow`) : le livre, l'adresse, la pastille « glose », l'extrait
 * avec le mot en évidence.
 */
@Composable
internal fun PassageRow(
    book: BookOutline?,
    bookId: String,
    chapterId: String,
    verse: Int?,
    isGloss: Boolean,
    excerpt: String,
    match: String,
    receivedFrench: Boolean,
    horizontalPadding: Dp = 20.dp,
    onClick: (() -> Unit)? = null,
) {
    val theme = LocalReadingTheme.current
    // L'adresse dans le book — « 9 : 7 », ou l'unité seule.
    val unite = chapterId.removePrefix("$bookId-").replace("0-intro", stringResource(R.string.introduction))
    val adresse = verse?.let { ReferenceStyle.chapterVerse(unite, it.toString()) } ?: unite

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = horizontalPadding, vertical = 12.dp),
    ) {
        // **Le book comme dans la Bible** (iOS #608) : ses deux noms, en
        // étiquette ; puis l'adresse dorée, et la pastille « glose ». Le nom
        // ONT seul ne disait pas de quel book on parlait.
        val apres: @Composable RowScope.() -> Unit = {
            // Dans la typo et la graisse du nom : « Bereshit 4:25 » se lit d'un
            // seul trait (iOS #690).
            Text(
                adresse,
                fontFamily = ONTFonts.names,
                fontWeight = FontWeight.SemiBold,
                fontSize = (15 * ONTFonts.NAMES_SCALE_FROM_DISPLAY).sp,
                color = ONTColors.accent(theme),
                maxLines = 1,
                softWrap = false,
            )
            // Comme iOS : seule une glose porte une étiquette.
            if (isGloss) {
                Text(
                    stringResource(R.string.gloss_badge),
                    fontSize = 11.sp,
                    color = ONTColors.inkSoft(theme),
                    maxLines = 1,
                    softWrap = false,
                )
            }
        }
        if (book != null) {
            ONTBookName(
                ont = book.ontName(LocalBookNaming.current),
                french = book.french,
                gloss = book.glose,
                receivedFrench = receivedFrench,
                style = ONTBookNameStyle.LABEL,
                accessory = apres,
            )
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(bookId, color = ONTColors.ink(theme))
                apres()
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(
            surligne(excerpt, match, theme),
            fontSize = 15.sp,
            color = ONTColors.ink(theme),
            maxLines = 3,
        )
    }
}

/**
 * Le terme trouvé, marqué dans l'extrait.
 *
 * ## L'or voilé sur fond clair, l'encre dorée sur la nuit
 *
 * À 45 % sur un fond clair, l'or surligne. Sur la nuit il devient un aplat
 * lumineux sous une encre claire — c'est-à-dire un trou blanc. Sur fond sombre
 * on marque donc **par l'encre**, l'accent doré sur le texte lui-même, plutôt
 * que par un fond.
 *
 * La recherche ignore casse et diacritiques ; le marquage doit faire de même,
 * sans quoi « chesed » trouvé ne serait pas « Chesed » marqué.
 */
private fun surligne(extrait: String, requete: String, theme: ReadingTheme): AnnotatedString {
    val aiguille = requete.trim()
    if (aiguille.length < 2) return AnnotatedString(extrait)

    // La plage se lit dans le texte d'origine, repli compris (iOS #677) :
    // « malakhi » surligne *Malʾakhi*, ʾ et accents retirés seulement pour
    // comparer.
    val found = SearchEngine.rangeOfMatch(aiguille, extrait) ?: return AnnotatedString(extrait)
    // Le ʾ ou le ʿ qui ouvre le mot en fait partie (iOS c8722fd6).
    val opening = found.first > 0 && extrait[found.first - 1] in "ʾʿ"
    val plage = if (opening) found.first - 1..found.last else found

    return buildAnnotatedString {
        append(extrait.substring(0, plage.first))
        withStyle(
            if (theme.isDark) {
                SpanStyle(color = ONTColors.accent(theme), fontWeight = FontWeight.Bold)
            } else {
                SpanStyle(
                    background = ONTColors.gold.copy(alpha = 0.45f),
                    fontWeight = FontWeight.Bold,
                )
            },
        ) { append(extrait.substring(plage.first, plage.last + 1)) }
        append(extrait.substring(plage.last + 1))
    }
}
