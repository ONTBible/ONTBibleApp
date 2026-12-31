package com.labibleont.ont.designsystem.typography

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.kit.reader.HebrewFont
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.reader.ReadingTheme

/**
 * La fabrique de styles, pour un thème et une taille donnés.
 *
 * ## Des `SpanStyle` et non des styles de vue
 *
 * Tous les niveaux du texte cohabitent **dans une même ligne** : un verset peut
 * porter du corps, un intraduisible, une glose et de l'hébreu sans qu'aucun ne
 * commence un nouveau paragraphe. Un style de composable ne saurait pas les
 * mêler ; un `SpanStyle` se pose sur une plage d'un `AnnotatedString`, ce qui
 * est exactement la granularité du problème.
 *
 * C'est le pendant direct des `AttributedString` de la liseuse iOS.
 *
 * ## La taille arrive déjà mise à l'échelle
 *
 * [size] est en `sp`, donc le facteur d'accessibilité du système s'y applique
 * tout seul — l'équivalent Android du Dynamic Type. Aucun plafond n'est posé :
 * un lecteur qui monte le curseur le fait parce qu'il ne voit pas autrement.
 */
public data class ONTTypography(
    /** La taille du corps, en `sp`. */
    public val size: Float,
    public val theme: ReadingTheme,
    /** La fonte du corps, choisie par le lecteur. */
    public val face: ReadingFont = ReadingFont.LITERATA,
    /**
     * La fonte de l'hébreu carré dans ce contexte : celle du corpus dans un
     * chapitre, celle de l'interface hors du corpus (iOS #796).
     */
    public val hebrewFace: HebrewFont = HebrewFont.EZRA_SIL,
    /**
     * Le style du texte ordinaire, quand il n'est pas celui du corps — le
     * « fond » que le moteur d'iOS reçoit. Voir [enIntertitre].
     */
    private val fond: SpanStyle? = null,
) {
    private val body = ONTFonts.family(face)
    private val ink: Color get() = ONTColors.ink(theme)

    /** L'encre du niveau 2. */
    private val soft: Color get() = ONTColors.inkSoft(theme)

    /**
     * Les gloses sont plus petites : c'est la voix du projet, elle ne doit pas
     * concurrencer celle du texte.
     */
    private val glossSize: Float get() = size * 0.86f

    private val Float.pt: TextUnit get() = this.sp

    /** L'hébreu translittéré à une taille donnée, à la taille apparente de la fonte choisie (#705). */
    private fun hebreu(taille: Float, color: Color): SpanStyle = SpanStyle(
        fontFamily = ONTFonts.hebreu,
        fontStyle = FontStyle.Italic,
        fontWeight = FontWeight.Normal,
        fontSize = (taille * ONTFonts.hebreuScale(nextTo = face)).pt,
        color = color,
    )

    // ── Les styles ──────────────────────────────────────────────────────

    /** Titre d'unité. */
    public val display: SpanStyle
        get() = SpanStyle(
            fontFamily = ONTFonts.names,
            fontWeight = FontWeight.SemiBold,
            fontSize = (size * 1.7f * ONTFonts.NAMES_SCALE_FROM_DISPLAY).pt,
            color = ONTColors.inkStrong(theme),
        )

    /** Le nom du livre au-dessus du numéro de l'unité : la fonte du corps, × 1,45 (iOS #642). */
    public val unitBook: SpanStyle
        get() = SpanStyle(fontFamily = body, fontSize = (size * 1.45f).pt, color = ink)

    /** Le même, quand le nom du livre est son nom ONT : l'hébreu. */
    public val unitBookHebrew: SpanStyle
        get() = hebreu(size * 1.45f, ink)

    /** Le numéro de l'unité, en grand sous le nom du livre : gras, × 4,2 (iOS #642). */
    public val unitNumber: SpanStyle
        get() = SpanStyle(
            fontFamily = body,
            fontWeight = FontWeight.Bold,
            fontSize = (size * 4.2f).pt,
            color = ONTColors.inkStrong(theme),
        )

    /**
     * Titre de section, à l'intérieur d'une unité.
     *
     * La couleur passe par le thème depuis qu'on a mesuré : le bordeaux posé en
     * dur donnait 1,23:1 sur le fond sombre. Un titre invisible.
     */
    public val heading: SpanStyle
        get() = SpanStyle(
            fontFamily = ONTFonts.names,
            fontWeight = FontWeight.SemiBold,
            fontSize = (size * 1.25f * ONTFonts.NAMES_SCALE_FROM_DISPLAY).pt,
            color = ONTColors.brandInk(theme),
        )

    /**
     * Le `###` d'une page de lecture : même coupe que [heading], à 0,85, et **à
     * l'encre du texte** — le `##` garde la couleur de marque (iOS #756,
     * `subheading`). « Mes yeux ont besoin d'aide » : deux niveaux de titre qui
     * ne différaient que de rien se lisaient comme un seul.
     */
    public val subheading: SpanStyle
        get() = heading.copy(
            fontSize = (size * 1.25f * RAPPORT_DU_SOUS_TITRE * ONTFonts.NAMES_SCALE_FROM_DISPLAY).pt,
            color = ink,
        )

    /** Un `###` : le corps de fond devient [subheading]. */
    public fun enSousTitre(): ONTTypography = copy(fond = subheading)

    /** Niveau 1 — le corps de la traduction. */
    public val corpus: SpanStyle
        get() = fond ?: SpanStyle(fontFamily = body, fontSize = size.pt, color = ink)

    /**
     * **La même typographie, pour un intertitre** : son texte ordinaire prend le
     * style [heading], et l'hébreu, les intraduisibles et les Shemot gardent le
     * leur.
     *
     * Poser le style du titre sur le `Text` ne suffisait pas : chaque fragment
     * composé porte déjà celui du corps, et un fragment l'emporte sur son
     * enveloppe. Les intertitres de lecture sortaient donc dans la fonte et à
     * l'encre du corps (relevé en portant iOS #690).
     */
    public fun enIntertitre(): ONTTypography = copy(fond = heading)

    /**
     * L'hébreu pris dans le texte — intraduisible ou Shem — à la taille du texte
     * qui l'entoure : le corps, ou l'intertitre quand [fond] est posé (iOS #848).
     * À la taille du corps, un terme d'intertitre sortait plus petit que les
     * mots autour de lui.
     */
    private fun inlineHebrew(color: Color): SpanStyle {
        val style = hebreu(size, color)
        return fond?.let { style.copy(fontSize = it.fontSize) } ?: style
    }

    /** Niveau 1 — un intraduisible, touchable. */
    public val term: SpanStyle
        get() = inlineHebrew(ONTColors.accent(theme))

    /**
     * Niveau 1 — un **Shem**, touchable.
     *
     * Même graisse et même corps que l'intraduisible : ce sont deux couches du
     * texte, pas deux importances. Seule la teinte les sépare, et c'est
     * suffisant parce qu'elles ne se rencontrent presque jamais dans la même
     * phrase.
     */
    public val shem: SpanStyle
        get() = inlineHebrew(ONTColors.shem(theme))

    /** Un **renvoi** entre chuqqot — même graisse que le corps, seule la
     * teinte distingue, comme pour le Shem. */
    public val renvoi: SpanStyle
        get() = SpanStyle(
            fontFamily = body,
            fontSize = size.pt,
            color = ONTColors.renvoi(theme),
        )

    /**
     * Niveau 1 — une accentuation, qui ne se touche pas.
     *
     * Semi-gras **et** colorée : la couleur seule ne suffit pas — un lecteur
     * daltonien ne verrait rien, et l'accessibilité n'est pas une option sur un
     * texte qu'on lit des heures.
     */
    public val accentuation: SpanStyle
        get() = SpanStyle(
            fontFamily = body,
            fontWeight = FontWeight.SemiBold,
            fontSize = size.pt,
            color = ONTColors.accentuation(theme),
        )

    /**
     * Niveau 2 — une glose.
     *
     * **Deux signaux, jamais la pente.** Elle se distingue par la taille et par
     * la couleur, et c'est délibéré : Gloire a un kératocône, et une cornée
     * déformée diffuse la lumière au point que l'inclinaison des jambages
     * devient le pire discriminant possible. Un italique seul aurait paru
     * élégant et n'aurait rien distingué.
     *
     * L'italique du niveau 3 — [translit] — vient **par-dessus** ces deux
     * signaux, jamais à leur place.
     */
    public val gloss: SpanStyle
        get() = SpanStyle(fontFamily = body, fontSize = glossSize.pt, color = soft)

    /** Niveau 3 — la translittération, en Literata Italic quelle que soit la fonte du corps (#705). */
    public val translit: SpanStyle
        get() = hebreu(glossSize, soft)

    /** Niveau 3 — l'hébreu. */
    public val hebrew: SpanStyle
        get() = SpanStyle(
            fontFamily = ONTFonts.hebrewFamily(hebrewFace),
            fontSize = (size * ONTFonts.hebrewScale(hebrewFace)).pt,
            color = ink.copy(alpha = 0.85f),
        )

    /** L'hébreu à l'intérieur d'une glose ou d'une translittération. */
    public val hebrewSmall: SpanStyle
        get() = SpanStyle(
            fontFamily = ONTFonts.hebrewFamily(hebrewFace),
            fontSize = (glossSize * ONTFonts.hebrewScale(hebrewFace)).pt,
            color = ink.copy(alpha = 0.85f),
        )

    /** Le numéro de verset, en exposant. */
    public val verseNumber: SpanStyle
        get() = SpanStyle(
            fontFamily = body,
            fontSize = (size * 0.62f).pt,
            color = ONTColors.accent(theme),
        )

    /** Le décalage vertical du numéro de verset. */
    public val verseBaselineOffset: Float get() = size * 0.34f

    /**
     * Une ponctuation d'appareil — parenthèses, crochets de glose.
     *
     * Non italique, délibérément : une italique incline aussi les crochets, et
     * un « [ » penché se confond avec une barre oblique. L'appareil doit rester
     * droit même quand ce qu'il encadre ne l'est pas.
     */
    public val apparatus: SpanStyle
        get() = SpanStyle(fontFamily = body, fontSize = glossSize.pt, color = soft)
}

/**
 * L'interligne naturel de Literata, en multiples du corps.
 *
 * Relevé dans sa table `hhea` — 1177 + 308 pour 1000 unités par cadratin —
 * et non estimé. C'est la valeur que la liseuse iOS a mesurée le jour où un
 * interligne « à peu près 1,35 » s'est révélé faux de dix pour cent.
 *
 * ## Pourquoi Android en a besoin alors qu'iOS ne le nomme pas
 *
 * Les deux plateformes ne comptent pas la même chose. `SwiftUI.lineSpacing`
 * **ajoute** des points à l'interligne que la fonte porte déjà ; Compose
 * `lineHeight` **fixe** la hauteur totale et efface le naturel. Le même
 * réglage rendait donc deux textes différents : au défaut de 0,5, iOS
 * composait à 1,735 fois le corps et Android à 1,500 — treize et demi pour
 * cent plus serré, et jusqu'à vingt-quatre pour cent au bas du curseur.
 *
 * Pour retrouver la même page, Compose doit donc rajouter à la main ce que
 * SwiftUI tenait de la fonte.
 */
public const val INTERLIGNE_NATUREL: Float = 1.485f

/**
 * L'interligne total, en multiples du corps, pour un réglage donné.
 *
 * La formule est celle d'iOS — `scaledTextSize × lineSpacing × 0.5` ajouté au
 * naturel —, ramenée en multiple parce que Compose raisonne ainsi.
 */
public fun interligne(reglage: Double): Float =
    INTERLIGNE_NATUREL + reglage.toFloat() * 0.5f

/** Le rapport du `###` au `##`, celui d'iOS et du site. */
private const val RAPPORT_DU_SOUS_TITRE = 0.85f
