package com.labibleont.ont.features.lexicon

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.components.ONTConnectedChoice
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.text.LocalPassages
import com.labibleont.ont.features.text.PassageRow
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.glossary.OccurrenceLevel
import com.labibleont.ont.kit.glossary.SourceLanguage
import com.labibleont.ont.kit.glossary.onePerVerse
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.text.UnbrokenTranscription

// Les trois pièces que la fiche d'un intraduisible et celle d'un Shem
// partagent (iOS `LexiconSheetParts.swift`, #870). Deux fiches qui s'ouvrent du
// même lexique portent la même forme ; ce qui les distingue est ce qu'elles
// passent à ces pièces, pas la façon de les dessiner.

/**
 * L'écriture d'origine en tête, puis le nom dans sa couleur, puis ce que la
 * fiche ajoute. [greekForms] : les noms grecs d'un porteur, sous sa forme
 * hébraïque, ou à sa place quand il n'en a pas (#1063).
 */
@Composable
internal fun LexiconSheetHeader(
    original: String?,
    title: String,
    titleColor: Color,
    script: SourceLanguage = SourceLanguage.HEBREW,
    greekForms: List<String> = emptyList(),
    slavonicForms: List<String> = emptyList(),
    details: @Composable ColumnScope.() -> Unit = {},
) {
    val theme = LocalReadingTheme.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
        original?.let { OriginalScriptText(it, script, size = 40f, color = ONTColors.ink(theme)) }
        for ((spellings, language) in listOf(greekForms to SourceLanguage.GREEK, slavonicForms to SourceLanguage.SLAVONIC)) {
            if (spellings.isEmpty()) continue
            OriginalScriptText(
                spellings.joinToString(" · "),
                language,
                size = if (original == null) 40f else 24f,
                color = ONTColors.ink(theme),
            )
        }
        Text(
            UnbrokenTranscription.display(title),
            style = hebreu(RoleDHebreu.Ecran(26f)),
            color = titleColor,
            modifier = Modifier.semantics {
                heading()
                contentDescription = title
            },
        )
        details()
    }
}

/** Un titre de section de fiche. */
@Composable
internal fun LexiconSectionTitle(text: String) {
    val theme = LocalReadingTheme.current
    Text(
        text,
        fontFamily = ONTFonts.display,
        fontSize = 18.sp,
        color = ONTColors.brandInk(theme),
        modifier = Modifier
            .padding(top = 24.dp, bottom = 8.dp)
            .semantics { heading() },
    )
}

/**
 * « Ce qu'il signifie » se montre-t-il ? Pas quand le corps commence par son
 * propre titre : le premier restait seul, sans rien dessous (décision d'iOS,
 * 30 décembre 2026).
 */
internal fun needsMeaningTitle(body: List<Block>): Boolean = body.firstOrNull() !is Block.Heading

/**
 * L'air entre l'en-tête d'une fiche et un corps que rien d'autre n'en sépare :
 * l'écart de deux sections. Un titre pose déjà le sien, compté ici pour que le
 * total reste le même (demande d'iOS, 1er janvier 2027).
 */
@Composable
internal fun LexiconBodyGap(body: List<Block>) {
    val first = body.firstOrNull() ?: return
    val alreadyThere = if (first is Block.Heading) COMPACT_HEADING_TOP else 0.dp
    Spacer(Modifier.height(ontSpacing.l - alreadyThere))
}

/** La marge qu'un titre resserré de [BlocDeFiche] pose au-dessus de lui. */
private val COMPACT_HEADING_TOP = 6.dp

/**
 * « Repères » : premier emploi, comptes, formes.
 *
 * Un compte à `null` veut dire que le corpus publié est antérieur à la mesure ;
 * sa ligne est **omise**, jamais écrite « 0 », et la section entière disparaît
 * quand il ne lui reste rien à dire.
 */
@Composable
internal fun LexiconLandmarksSection(
    firstUse: String?,
    bodyCount: Int?,
    glossCount: Int?,
    forms: List<String>,
    strong: String? = null,
) {
    if (strong == null && firstUse == null && bodyCount == null && glossCount == null && forms.size < 2) return
    LexiconSectionTitle(stringResource(R.string.landmarks))
    strong?.let { Landmark(STRONG, it) }
    firstUse?.let { Landmark(stringResource(R.string.first_use), it) }
    bodyCount?.let { Landmark(stringResource(R.string.in_the_body), it.toString()) }
    glossCount?.let { Landmark(stringResource(R.string.in_the_glosses), it.toString()) }
    if (forms.size > 1) {
        Landmark(stringResource(R.string.forms_label), forms.joinToString(" · "), valueIsHebrew = true)
    }
}

/** Un nom propre, le même dans toutes les langues. */
private const val STRONG = "Strong"

@Composable
private fun Landmark(label: String, value: String, valueIsHebrew: Boolean = false) {
    val theme = LocalReadingTheme.current
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(label, fontSize = 16.sp, color = ONTColors.ink(theme))
        Text(
            value,
            style = if (valueIsHebrew) hebreu(RoleDHebreu.Ligne) else androidx.compose.ui.text.TextStyle(fontSize = 16.sp),
            color = ONTColors.inkSoft(theme),
            textAlign = TextAlign.End,
            modifier = Modifier.weight(1f),
        )
    }
}

private const val SHOWN_AT_MOST = 60

/**
 * Les passages, avec « Dans le texte / Tout » : deux questions, pas deux
 * filtres — où le texte dit ce mot, et où on l'explique (§2.1).
 */
@Composable
internal fun LexiconOccurrencesSection(
    occurrences: List<Occurrence>,
    bodyOnly: Boolean,
    onBodyOnlyChange: (Boolean) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val passages = LocalPassages.current.value
    val shown = (if (bodyOnly) occurrences.filter { it.level == OccurrenceLevel.BODY } else occurrences).onePerVerse()
    val inTheText = stringResource(R.string.in_the_text)
    val all = stringResource(R.string.lexique_tout)

    LexiconSectionTitle(stringResource(R.string.where_it_appears))
    ONTConnectedChoice(
        options = listOf(true, false),
        selected = bodyOnly,
        onSelect = onBodyOnlyChange,
        label = { if (it) inTheText else all },
    )
    Spacer(Modifier.height(12.dp))

    if (shown.isEmpty()) {
        Text(stringResource(R.string.no_occurrence_yet), fontSize = 15.sp, color = ONTColors.inkSoft(theme))
        return
    }
    for (occurrence in shown.take(SHOWN_AT_MOST)) {
        PassageRow(
            book = passages?.bookOf?.invoke(occurrence.bookId),
            bookId = occurrence.bookId,
            chapterId = occurrence.chapterId,
            verse = occurrence.verse,
            isGloss = occurrence.level == OccurrenceLevel.GLOSS,
            excerpt = occurrence.snippet,
            match = occurrence.form,
            receivedFrench = passages?.receivedFrench == true,
            horizontalPadding = 0.dp,
            onClick = passages?.let { { it.open(occurrence) } },
        )
    }
    val rest = shown.size - SHOWN_AT_MOST
    if (rest > 0) {
        Text(pluralStringResource(R.plurals.and_n_others, rest, rest), fontSize = 13.sp, color = ONTColors.inkSoft(theme))
    }
}

/**
 * Le premier emploi d'un nom, dérivé de ses passages : le premier du corps qui
 * porte un verset. Les passages arrivent dans l'ordre du texte, triés par le
 * pipeline — on ne re-trie pas ici.
 */
internal fun firstUseOf(occurrences: List<Occurrence>, bookName: (String) -> String? = { null }): String? {
    val first = occurrences.firstOrNull { it.level == OccurrenceLevel.BODY && it.verse != null } ?: return null
    val reference = referenceOf(first)
    // Le nom du livre, jamais son identifiant (iOS #1333).
    return bookName(first.bookId)?.let { reference.replaceFirst(first.bookId, it) } ?: reference
}

/** `bereshit-1` → « bereshit 1 : 3 », `…-0-intro` → « … — intro » (iOS `reference`). */
internal fun referenceOf(occurrence: Occurrence): String {
    val unit = occurrence.chapterId.replace("-", " ").replace(" 0 intro", " — intro")
    val verse = occurrence.verse ?: return unit
    return unit + ReferenceStyle.CHAPTER_VERSE_SEPARATOR + verse
}
