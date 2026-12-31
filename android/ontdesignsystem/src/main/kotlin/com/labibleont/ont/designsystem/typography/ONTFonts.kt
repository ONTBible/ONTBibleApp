package com.labibleont.ont.designsystem.typography

import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import com.labibleont.ont.kit.reader.HebrewFont
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import com.labibleont.ont.designsystem.R
import com.labibleont.ont.kit.reader.ReadingFont

/**
 * Les familles de fontes, telles que Compose les attend.
 *
 * Les fichiers sont ceux de la liseuse iOS, recopiés au build par
 * `copierLesFontes`. Les deux plateformes composent donc avec les **mêmes**
 * dessins de lettres — ce qui est la condition pour que les captures comparées
 * veuillent dire quelque chose.
 */
public object ONTFonts {

    /**
     * L'hébreu — Ezra SIL.
     *
     * Une fonte à part, et pas seulement pour l'écriture : elle porte le niqqud
     * et les te'amim à leur place. Une fonte système hébraïque les décrocherait
     * de leur consonne, et le niveau 3 deviendrait illisible sans que rien ne
     * le signale.
     */
    public val hebrew: FontFamily = FontFamily(Font(R.font.ezra_sil))

    /**
     * Les titres — Jost SemiBold.
     *
     * La géométrique de l'édition imprimée. Elle ne sert qu'aux titres : sur un
     * paragraphe entier, une géométrique fatigue là où une serif porte.
     */
    public val display: FontFamily = FontFamily(
        Font(R.font.jost_semi_bold, FontWeight.SemiBold),
    )

    /**
     * **La Jost complétée** — « Jost ONT » (iOS #835) : Jost 3.710 plus ə Ə,
     * ʾ ʿ et ḥ Ḥ ṣ, construits avec ses propres formes par
     * `scripts/complete-jost.py`. Les mêmes octets qu'iOS, copiés et non
     * régénérés.
     *
     * Choisie par Gloire le 23/12/26 pour les noms des livres sous les cartes
     * de Récents, où la Jost d'origine empruntait ces signes à une autre fonte.
     */
    public val displayTransliterated: FontFamily = FontFamily(
        Font(R.font.jost_ont_semi_bold, FontWeight.SemiBold),
    )

    /**
     * **Les noms hébreux — Literata** (iOS #690, issue #689).
     *
     * Noms de livres, en-têtes de corpus, titres de mode, titre d'unité et
     * intertitres. Jost ne dessine ni ʾ, ni ʿ, ni Ḥ (mesuré dans sa cmap) :
     * « Ḥuqqot » ou « Malʾakhi » y tombaient sur une fonte de secours, d'une
     * autre graisse et d'une autre hauteur. Literata dessine ʾ ʿ Ḥ ḥ ; ḇ
     * reste emprunté à la fonte système, qui l'a. Jost garde la marque et
     * l'interface.
     */
    public val names: FontFamily get() = family(ReadingFont.LITERATA)

    /**
     * **Le slavon** — Monomakh, OFL (#1215). Elle dessine ꙁ, ꙑ, le titlo et les
     * lettres suscrites d'un même trait ; Literata n'a pas le cyrillique.
     */
    public val slavonic: FontFamily get() = FontFamily(Font(R.font.monomakh_regular, FontWeight.Normal))

    /**
     * L'échelle d'un nom hébreu posé **là où Jost était** : à hauteur d'x
     * égale, Literata 0,507 contre Jost 0,460 (OS/2 sxHeight ÷ unitsPerEm).
     * Là où la fonte système était, Literata garde la taille : Roboto est à
     * 0,528, et l'écart de 4 % ne se voit pas à 17 sp.
     */
    public const val NAMES_SCALE_FROM_DISPLAY: Float = 0.90f

    /**
     * **L'hébreu translittéré, partout — le jeton** (iOS #705, issue #704).
     *
     * Literata Italic, dans le texte (intraduisibles, Shemot,
     * translittérations) comme dans l'interface (noms de livres, de corpus,
     * de modes, termes du lexique). Décision de Gloire du 16 décembre 2026 :
     * « vraiment PARTOUT, j'insiste ». L'écriture carrée garde [hebrew].
     *
     * Une famille à une seule coupe, la normale italique : demander la pente
     * d'une famille complète laisse le moteur choisir, et il ne prenait pas
     * toujours la bonne.
     */
    public val hebreu: FontFamily = FontFamily(
        Font(R.font.literata_italic, FontWeight.Normal, FontStyle.Italic),
    )

    /**
     * La hauteur d'x de chaque fonte de lecture (OS/2 sxHeight ÷ unitsPerEm),
     * pour poser l'hébreu à la taille apparente du texte qui l'entoure.
     *
     * Georgia est rendue par Noto Serif ici (voir [family]) : sa valeur est
     * donc celle de Noto Serif, mesurée sur l'émulateur, 0,536 — et non le
     * 0,481 de Georgia sur iOS.
     */
    public fun xHeight(face: ReadingFont): Float = when (face) {
        ReadingFont.LITERATA -> 0.507f
        ReadingFont.EB_GARAMOND -> 0.400f
        ReadingFont.SPECTRAL -> 0.450f
        ReadingFont.SOURCE_SERIF -> 0.475f
        ReadingFont.NEWSREADER -> 0.426f
        ReadingFont.JOST -> 0.460f
        ReadingFont.GEORGIA -> 0.536f
    }

    /** L'échelle de l'hébreu à côté d'une fonte : sa hauteur d'x sur celle de Literata Italic. */
    public fun hebreuScale(nextTo: ReadingFont): Float = xHeight(nextTo) / LITERATA_ITALIC_X_HEIGHT

    private const val LITERATA_ITALIC_X_HEIGHT: Float = 0.507f

    /**
     * La famille correspondant au choix du lecteur.
     *
     * ## Georgia n'existe pas ici, et c'est documenté depuis iOS
     *
     * Le Swift le dit déjà : Georgia « appartient à Microsoft, donc
     * disparaîtrait hors d'iOS ». Nous y sommes. Android livre Noto Serif à sa
     * place — une serif système, robuste et familière, exactement le rôle que
     * Georgia tenait.
     *
     * On garde donc le choix dans les réglages plutôt que de le retirer : un
     * lecteur qui a réglé Georgia sur son iPhone et synchronise son compte
     * retrouve « la fonte du système » sur Android. Retirer l'entrée l'aurait
     * silencieusement renvoyé à Literata.
     */
    public fun family(font: ReadingFont): FontFamily = when (font) {
        ReadingFont.LITERATA -> FontFamily(
            Font(R.font.literata_regular, FontWeight.Normal),
            Font(R.font.literata_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.literata_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.EB_GARAMOND -> FontFamily(
            Font(R.font.ebgaramond_regular, FontWeight.Normal),
            Font(R.font.ebgaramond_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.ebgaramond_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.SPECTRAL -> FontFamily(
            Font(R.font.spectral_regular, FontWeight.Normal),
            Font(R.font.spectral_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.spectral_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.SOURCE_SERIF -> FontFamily(
            Font(R.font.source_serif4_regular, FontWeight.Normal),
            Font(R.font.source_serif4_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.source_serif4_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.NEWSREADER -> FontFamily(
            Font(R.font.newsreader_regular, FontWeight.Normal),
            Font(R.font.newsreader_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.newsreader_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.JOST -> FontFamily(
            Font(R.font.jost_regular, FontWeight.Normal),
            Font(R.font.jost_italic, FontWeight.Normal, FontStyle.Italic),
            Font(R.font.jost_semi_bold, FontWeight.SemiBold),
        )
        ReadingFont.GEORGIA -> FontFamily.Serif
    }

    /**
     * L'hébreu compose plus petit que le latin à taille égale : sans cette
     * correction, les deux écritures ne s'accordent pas sur une même ligne.
     */
    public const val HEBREW_SCALE: Float = 1.08f

    /**
     * La famille de chaque fonte hébraïque proposée (iOS #796).
     *
     * Arimo n'existe qu'en fonte variable chez Google ; son instance par défaut
     * est déjà wght 400 (lu par iOS dans `fvar`), donc elle rend en Regular
     * sans `FontVariation`, encore expérimental dans Compose. Noto Sans Hebrew est le
     * statique Regular de notofonts : la variable de Google a pour défaut le
     * Thin.
     */
    public fun hebrewFamily(font: HebrewFont): FontFamily = famillesHebraiques.getValue(font)

    private val famillesHebraiques: Map<HebrewFont, FontFamily> by lazy {
        mapOf(
            HebrewFont.EZRA_SIL to hebrew,
            HebrewFont.CARDO to FontFamily(Font(R.font.cardo_regular)),
            HebrewFont.FRANK_RUHL_LIBRE to FontFamily(Font(R.font.frank_ruhl_libre_medium)),
            HebrewFont.DAVID_LIBRE to FontFamily(Font(R.font.david_libre_regular)),
            HebrewFont.LIBERTINUS_SERIF to FontFamily(Font(R.font.libertinus_serif_regular)),
            HebrewFont.BELLEFAIR to FontFamily(Font(R.font.bellefair_regular)),
            HebrewFont.NOTO_SANS_HEBREW to FontFamily(Font(R.font.noto_sans_hebrew_regular)),
            HebrewFont.ARIMO to FontFamily(Font(R.font.arimo_variable)),
            HebrewFont.ALEF to FontFamily(Font(R.font.alef_regular)),
        )
    }

    /**
     * L'échelle qui donne à chaque fonte **la même taille apparente** qu'Ezra
     * SIL : changer de fonte ne doit pas rapetisser l'hébreu. La mesure est la
     * hauteur du ב en fraction du cadratin, lue par iOS dans la table `glyf` de
     * chaque fichier (23/12/26) ; Ezra SIL a un œil très grand (0,705).
     */
    public fun hebrewScale(font: HebrewFont): Float = HEBREW_SCALE * HAUTEUR_DU_BET_EZRA / hauteurDuBet(font)

    private const val HAUTEUR_DU_BET_EZRA = 0.705f

    private fun hauteurDuBet(font: HebrewFont): Float = when (font) {
        HebrewFont.EZRA_SIL -> HAUTEUR_DU_BET_EZRA
        HebrewFont.CARDO -> 0.617f
        HebrewFont.FRANK_RUHL_LIBRE -> 0.597f
        HebrewFont.DAVID_LIBRE -> 0.528f
        HebrewFont.LIBERTINUS_SERIF -> 0.565f
        HebrewFont.BELLEFAIR -> 0.456f
        HebrewFont.NOTO_SANS_HEBREW -> 0.584f
        HebrewFont.ARIMO -> 0.599f
        HebrewFont.ALEF -> 0.525f
    }
}
