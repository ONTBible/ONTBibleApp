package com.labibleont.ont.designsystem.text

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.plainText
import com.labibleont.ont.kit.reader.ReadingPreferences

/**
 * Un bloc de **prose de fiche** — lexique, Shem, prononciation.
 *
 * ## Le défaut que ça ferme
 *
 * Les trois écrans de fiche d'Android rendaient **les paragraphes et rien
 * d'autre**. Mesuré sur le corpus du 16 septembre 2026 : **1 727 titres perdus
 * sur 378 fiches**, jetés en silence.
 *
 * Le vault avait pourtant autorisé les titres le 30 août, et sa raison est
 * explicite — une fiche porte trois mouvements, « la racine dans les six
 * ruachim, le porteur, les renvois », et sans leurs titres ils arrivent collés
 * en un seul flot. La règle d'avant imposait « des paragraphes et rien
 * d'autre » précisément parce que la feuille **laissait tomber le reste sans
 * rien dire** ; la contrainte est tombée quand iOS a su les rendre.
 *
 * Android ne l'a jamais su. La donnée arrivait, l'écran la jetait, et le seul
 * signe était une fiche qui se lit comme un bloc compact.
 *
 * ## Pourquoi un composant partagé, et non trois corrections
 *
 * `TermSheet`, `ShemSheet` et `PrononciationSheet` répétaient chacun leur
 * `if (bloc is Block.Paragraph)`. Corriger les trois laisserait le quatrième
 * écran de fiche — celui qu'on écrira — recommencer. iOS a `BlocDeFiche.swift`
 * depuis le début, partagé par la feuille d'un intraduisible et celle d'un
 * Shem ; c'est son pendant.
 *
 * ## Ce qu'on ne rend pas, et pourquoi on le nomme
 *
 * `Verses` est nommé plutôt que laissé à un `else`, pour que l'ajout d'un cas
 * au domaine **casse ici** — c'est le seul endroit qui le dirait. Un verset ne
 * peut pas arriver : la prose de fiche n'en porte pas.
 *
 * Les tableaux arrivent depuis le 16/12/26 (iOS #745) : `blocs_de_prose` les
 * recollait en paragraphe à barres verticales. Voir [RangeeDeTableau].
 */
@Composable
public fun BlocDeFiche(
    bloc: Block,
    typo: ONTTypography,
    preferences: ReadingPreferences,
    titresPleins: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val showGloss = preferences.showGloss
    val showLevel3 = preferences.showLevel3

    // **La taille du corps, d'où tout le reste se dérive.**
    //
    // Les préférences entières plutôt que deux booléens extraits : il manquait
    // `textSize`, et c'est ce qui rendait les titres sourds au réglage du
    // lecteur. Passer un objet par ses parties fait qu'on oublie celle qu'on
    // n'a pas encore employée.
    val corps = preferences.textSize.toFloat()

    val links = LocalEntryLinks.current

    fun rendu(nodes: kotlin.collections.List<com.labibleont.ont.kit.corpus.Inline>): AnnotatedString {
        val text = ONTTextRenderer.compose(
            nodes,
            typo,
            showGloss = showGloss,
            showLevel3 = showLevel3,
            onTerme = links?.onTerm,
            onShem = links?.onShem,
        )
        return if (links == null) text else text.keepingLinksThatOpen(links)
    }

    when (bloc) {
        is Block.Paragraph -> Text(
            rendu(bloc.nodes),
            modifier = modifier.padding(bottom = 10.dp),
        )

        // **Les niveaux se resserrent au lieu de se suivre.** Un `##` de fiche
        // est déjà sous un en-tête de section ; lui donner une taille de titre
        // le ferait rivaliser avec ce qui le contient. Deux tailles suffisent,
        // et la seconde n'est qu'une nuance. La règle vient d'iOS.
        // Taille, fonte et couleur posées **sur le texte lui-même** : le rendu
        // riche porte les siennes, qui l'emportaient sur celles du `Text`. Les
        // titres sortaient à la taille et à l'encre du corps, et l'or des `##`
        // ne s'est jamais vu sur Android (relevé sur émulateur le 17/12/26).
        is Block.Heading -> Text(
            rendu(bloc.nodes).imposant(
                SpanStyle(
                    fontFamily = ONTFonts.display,
                    fontSize = tailleDeTitre(corps, bloc.level, titresPleins),
                    fontWeight = FontWeight.SemiBold,
                    color = couleurDeTitre(bloc.level, theme),
                ),
            ),
            fontFamily = ONTFonts.display,
            // ## Des rapports au corps, jamais des points fixes
            //
            // Ces quatre valeurs étaient `20.sp`, `17.sp`, `15.sp`, `13.sp` —
            // écrites en dur, donc **sourdes au réglage de taille du lecteur**.
            // Le corps d'une fiche, lui, suit `preferences.textSize`. Dès que le
            // lecteur monte le curseur au-delà de 20, un titre « plein » passait
            // *sous* son propre corps de texte, et un titre resserré s'y trouvait
            // déjà à 15.
            //
            // Ce n'est pas un détail d'esthétique : c'est le curseur que monte
            // celui qui voit mal, donc le défaut frappe exactement qui en dépend
            // le plus. `ShemSheet` était le seul écran à faire juste — ses titres
            // valaient `textSize * 1.1f` — et le brancher ici sans ce correctif
            // aurait cassé la seule chose qui marchait.
            //
            // Les rapports sont ceux d'iOS au chiffre près, relevés dans
            // `BlocDeFiche.swift:86-93` : `title3` et `headline` en régime plein,
            // `subheadline` et `footnote` en resserré.
            //
            // ## Un titre resserré est plus petit que sa propre prose
            //
            // `0.88` et `0.76` sont bien **sous** le corps, et c'est délibéré. Ce
            // qui tient ces titres n'est pas la taille — c'est le demi-gras et la
            // couleur. La taille est cédée volontairement, parce qu'un `##` de
            // fiche est déjà sous un en-tête de section : lui donner une taille de
            // titre le ferait rivaliser avec le bloc qui le contient.
            //
            // **Le demi-gras et la couleur ne sont donc pas décoratifs : ils sont
            // la moitié du mécanisme.** Les retirer ne rendrait pas le titre plus
            // discret, il cesserait d'être un titre — une phrase en retrait.
            //
            // Le principe vient d'iOS et il est documenté là-bas. Il est remonté à
            // l'auteur le 18 septembre 2026, parce qu'un titre plus petit que son
            // corps dans une app dont l'auteur monte le curseur mérite qu'il l'ait
            // vu. S'il le renverse, c'est l'échelle qui changera — pas le régime.
            fontSize = tailleDeTitre(corps, bloc.level, titresPleins),
            fontWeight = FontWeight.SemiBold,
            // ## `accent`, et non `brandInk` — arbitrage iOS du 18 septembre 2026
            //
            // Les deux tokens sont identiques en sombre et **divergent en clair** :
            // `accent` rend goldDeep, `brandInk` rend burgundy. iOS emploie
            // `theme.accent` pour les trois — titre, puce de liste, barre de
            // citation —, et son `ONTColors.swift` porte la phrase qui tranche :
            // « pour de l'encre, ce rôle ; pour un accent doré, `accent(_:)` ».
            //
            // Un titre de fiche n'est pas de l'encre. C'est un accent, et c'est
            // même l'essentiel de ce qui le tient : au régime resserré il est plus
            // petit que sa prose, donc seuls le demi-gras et la couleur le
            // distinguent. J'avais écrit `brandInk` par réflexe de marque — juste
            // dans le principe, à un cran dans la teinte.
            //
            // ## `##` en or, `###` à l'encre (iOS #756, 16/12/26)
            //
            // Les deux niveaux étaient dorés et ne différaient que par la
            // taille. Le `###` prend la couleur du texte : l'or reste au
            // niveau qui ouvre une section.
            color = couleurDeTitre(bloc.level, theme),
            // Un titre est un en-tête pour TalkBack, sans quoi il se lit comme
            // une phrase de plus dans le flot.
            modifier = modifier
                .semantics { heading() }
                .padding(top = if (titresPleins) 14.dp else 6.dp, bottom = 6.dp),
        )

        // Le « Voir aussi » est une liste, et c'est le bloc qui devenait le plus
        // illisible collé à la prose.
        is Block.List -> Column(modifier = modifier.padding(bottom = 10.dp)) {
            for (item in bloc.items) {
                Row(verticalAlignment = Alignment.Top) {
                    Text("·", color = ONTColors.accent(theme))
                    Spacer(Modifier.width(8.dp))
                    Text(rendu(item))
                }
                Spacer(Modifier.height(4.dp))
            }
        }

        // **Une citation de fiche se lit comme dans un livre du corpus** (iOS
        // #745, Gloire, 16/12/26) : ni barre ni italique, un retrait de 22, le
        // texte en romain, quatre d'interligne de plus, et des « » posés au
        // rendu quand le texte ne s'ouvre pas déjà sur l'un d'eux, tenus par
        // une espace insécable.
        is Block.Quote -> {
            val corpsDeCitation = rendu(bloc.nodes)
            val ouverte = corpsDeCitation.text.trimStart().startsWith("«")
            Text(
                buildAnnotatedString {
                    if (!ouverte) append("«\u00A0")
                    append(corpsDeCitation)
                    if (!ouverte) append("\u00A0»")
                },
                lineHeight = (corps * HAUTEUR_NATURELLE_DE_LIGNE + INTERLIGNE_DE_CITATION).sp,
                modifier = modifier.padding(start = 22.dp, bottom = 10.dp),
            )
        }

        is Block.Rule -> HorizontalDivider(
            modifier = modifier.fillMaxWidth().padding(vertical = 10.dp),
            color = ONTColors.separator(theme),
        )

        // **Un tableau se lit rangée par rangée, de haut en bas**, et non dans
        // la grille des chapitres : sur un téléphone, avec le texte agrandi,
        // ses cellules longues débordaient et une troisième colonne sortait de
        // l'écran (vu par iOS sur simulateur).
        is Block.Table -> Column(modifier = modifier.fillMaxWidth().padding(bottom = 10.dp)) {
            bloc.rows.forEachIndexed { rang, cellules ->
                if (rang > 0) {
                    HorizontalDivider(color = ONTColors.separator(theme), modifier = Modifier.padding(vertical = 10.dp))
                }
                RangeeDeTableau(
                    entetes = bloc.headers,
                    cellules = cellules,
                    rendu = ::rendu,
                    tailleDeLegende = (corps * RAPPORT_DE_LEGENDE).sp,
                )
            }
        }

        is Block.Verses -> Unit
    }
}

/**
 * Le `lineSpacing(4)` d'iOS s'ajoute à la hauteur **naturelle** de la ligne, pas
 * à l'interligne de lecture du corpus : calée sur celui-ci, la citation sortait
 * presque en double interligne.
 */
private const val INTERLIGNE_DE_CITATION = 4f

/** La hauteur de ligne naturelle de la Literata, à peu près 1,3 fois le corps. */
private const val HAUTEUR_NATURELLE_DE_LIGNE = 1.3f

private fun tailleDeTitre(corps: Float, niveau: Int, titresPleins: Boolean): TextUnit = (
    corps * when {
        titresPleins && niveau <= 2 -> 1.18f // title3   20/17
        titresPleins -> 1.00f // headline    17/17
        niveau <= 2 -> 0.88f // subheadline 15/17
        else -> 0.76f // footnote    13/17
    }
    ).sp

/** `##` en or, `###` à l'encre (iOS #756). */
private fun couleurDeTitre(niveau: Int, theme: com.labibleont.ont.kit.reader.ReadingTheme): Color =
    if (niveau <= 2) ONTColors.accent(theme) else ONTColors.ink(theme)

/** Pose un style sur tout le texte, par-dessus ceux du rendu riche. */
private fun AnnotatedString.imposant(style: SpanStyle): AnnotatedString = buildAnnotatedString {
    append(this@imposant)
    addStyle(style, 0, length)
}

/** `caption` d'iOS sur `body` : 12 / 17. */
private const val RAPPORT_DE_LEGENDE = 12f / 17f

/**
 * Une rangée de tableau, posée en hauteur : la première cellule la titre en
 * demi-gras, les autres suivent dessous. Avec deux colonnes, la seconde se
 * comprend seule ; au-delà, chaque valeur dit à quelle colonne elle répond.
 */
@Composable
private fun RangeeDeTableau(
    entetes: kotlin.collections.List<kotlin.collections.List<Inline>>,
    cellules: kotlin.collections.List<kotlin.collections.List<Inline>>,
    rendu: (kotlin.collections.List<Inline>) -> AnnotatedString,
    tailleDeLegende: TextUnit,
) {
    val theme = LocalReadingTheme.current
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        cellules.firstOrNull()?.let { Text(rendu(it), fontWeight = FontWeight.SemiBold) }
        cellules.drop(1).forEachIndexed { rang, cellule ->
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (cellules.size > 2) {
                    // En texte brut : le rendu riche porte sa propre taille et
                    // sa propre encre, qui l'emporteraient sur la légende.
                    entetes.getOrNull(rang + 1)?.let {
                        Text(it.plainText(), fontSize = tailleDeLegende, color = ONTColors.inkSoft(theme))
                    }
                }
                Text(rendu(cellule))
            }
        }
    }
}
