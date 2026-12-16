package com.labibleont.ont.designsystem.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.reader.ReadingFont

/** Les deux usages du nom d'un livre — voir [ONTBookName]. */
public enum class ONTBookNameStyle {
    /** Une ligne de sommaire : la typographie du corps, sur autant de lignes qu'il faut. */
    ROW,

    /** Une étiquette : la police de la marque, 15, dorée, sur une ligne coupée par « … ». */
    LABEL,
}

/**
 * Le nom d'un livre **sur deux lignes**, selon le registre du lecteur.
 *
 * En titre, le nom que [Registre.title] choisit — le pont, traduit dans la
 * langue du pont, quand le français reçu est allumé ; le nom ONT sinon. Dessous,
 * en petit et atténué, le second nom ([Registre.subtitle]). L'hébreu — le nom
 * ONT — est en Literata Italic ([hebreu], iOS #705), le français droit.
 *
 * Le pendant d'`ONTBookName` d'iOS (#608) : le sommaire, les résultats de
 * recherche et les cartes de Récents l'emploient, et un seul composant garde
 * leurs règles d'accord.
 *
 * [accessory] suit le titre sur la même ligne — la référence et la pastille
 * « glose » d'un résultat de recherche.
 */
@Composable
public fun ONTBookName(
    ont: String,
    french: String?,
    gloss: String?,
    receivedFrench: Boolean,
    modifier: Modifier = Modifier,
    dimmed: Boolean = false,
    style: ONTBookNameStyle = ONTBookNameStyle.ROW,
    accessory: @Composable RowScope.() -> Unit = {},
) {
    val theme = LocalReadingTheme.current
    val frenchIsTitle = Registre.frenchIsTitle(french, receivedFrench)
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            when (style) {
                ONTBookNameStyle.ROW -> Text(
                    Registre.title(ont, french, receivedFrench),
                    style = if (frenchIsTitle) {
                        TextStyle(fontFamily = ONTFonts.family(ReadingFont.LITERATA), fontSize = 17.sp)
                    } else {
                        hebreu(RoleDHebreu.Ligne)
                    },
                    color = if (dimmed) ONTColors.inkSoft(theme) else ONTColors.ink(theme),
                    modifier = Modifier.weight(1f, fill = false),
                )
                ONTBookNameStyle.LABEL -> Text(
                    Registre.title(ont, french, receivedFrench),
                    style = if (frenchIsTitle) {
                        TextStyle(
                            fontFamily = ONTFonts.names,
                            fontWeight = FontWeight.SemiBold,
                            fontSize = (15 * ONTFonts.NAMES_SCALE_FROM_DISPLAY).sp,
                        )
                    } else {
                        hebreu(RoleDHebreu.Etiquette)
                    },
                    color = ONTColors.accent(theme),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    // Le nom cède, l'accessoire (référence, pastille) reste entier.
                    modifier = Modifier.weight(1f, fill = false),
                )
            }
            accessory()
        }
        Registre.subtitle(ont, french, gloss, receivedFrench)?.let { second ->
            // Le second nom est l'hébreu quand le français est en titre.
            val taille = if (style == ONTBookNameStyle.ROW) 13.sp else 12.sp
            Text(
                second,
                style = if (frenchIsTitle) hebreu(RoleDHebreu.Legende).copy(fontSize = taille) else TextStyle(fontSize = taille),
                color = ONTColors.inkSoft(theme),
                maxLines = if (style == ONTBookNameStyle.LABEL) 1 else Int.MAX_VALUE,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
