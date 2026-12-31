package com.labibleont.ont.designsystem.text

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois

/**
 * Ce qu'un mot touché dans une fiche ouvre (#1258).
 *
 * Posé par l'écran qui présente la fiche, et lu par [BlocDeFiche]. Absent, les
 * mots gardent leur teinte sans être des liens : ḥuqqot, prononciation.
 */
public class EntryLinks(
    public val onTerm: (String) -> Unit,
    public val onShem: (String) -> Unit,
    /** Un mot sans fiche ne doit pas paraître touchable. */
    public val opens: (CibleDuNiveauTrois) -> Boolean,
)

public val LocalEntryLinks: androidx.compose.runtime.ProvidableCompositionLocal<EntryLinks?> =
    staticCompositionLocalOf { null }

/** La cible d'un lien posé par [ONTTextRenderer], d'après son étiquette. */
internal fun linkTarget(tag: String): CibleDuNiveauTrois? {
    val lemma = tag.substringAfter('/')
    return when (tag.substringBefore('/')) {
        ONTTextRenderer.TAG_TERME -> CibleDuNiveauTrois.Term(lemma)
        ONTTextRenderer.TAG_SHEM -> CibleDuNiveauTrois.Shem(lemma)
        else -> null
    }
}

/** Retire les liens qui ne mèneraient nulle part ; la teinte, elle, reste. */
internal fun AnnotatedString.keepingLinksThatOpen(links: EntryLinks): AnnotatedString =
    flatMapAnnotations { range ->
        val target = (range.item as? LinkAnnotation.Clickable)?.let { linkTarget(it.tag) }
        if (target != null && !links.opens(target)) emptyList() else listOf(range)
    }
