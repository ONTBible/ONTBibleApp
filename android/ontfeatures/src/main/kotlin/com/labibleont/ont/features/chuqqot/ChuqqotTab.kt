package com.labibleont.ont.features.chuqqot

import androidx.activity.BackEventCompat
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.LibraryBooks
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.motion.BACK_EXIT_MILLIS
import com.labibleont.ont.designsystem.motion.BackGesture
import com.labibleont.ont.designsystem.motion.leavingOnBack
import com.labibleont.ont.designsystem.motion.rememberReducedMotion
import com.labibleont.ont.designsystem.motion.revealedOnBack
import com.labibleont.ont.designsystem.surfaces.ParchmentPage
import com.labibleont.ont.designsystem.surfaces.StatusPill
import com.labibleont.ont.designsystem.surfaces.ontScreen
import com.labibleont.ont.designsystem.text.BlocDeFiche
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.plainText
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt


/**
 * L'écran **Ḥuqqot** — חֻקּוֹת, ce qui est *gravé* et qui demeure (iOS
 * `ChuqqotTab`).
 *
 * L'index, ou la page d'une ḥuqqah poussée par-dessus, plein écran : une
 * ḥuqqah est un texte long qui se lit d'un bout à l'autre, pas une fiche qu'on
 * consulte et qu'on referme d'un glissement — d'où une page, et non une
 * feuille.
 *
 * **Le retour se suit au doigt** (refonte #788), comme celui de la lecture : la
 * page rétrécit et s'arrondit, et l'index se dessine dessous, à la hauteur où
 * on l'avait laissé. Son défilement vit donc ici, pas dans la liste : ouvrir
 * une ḥuqqah retire la liste de la composition, et la position partait avec.
 */
@Composable
public fun ChuqqotTab(
    model: ChuqqotModel,
    preferences: ReadingPreferences,
    modifier: Modifier = Modifier,
) {
    val ouverte = model.ouverte
    val etatDeLIndex = rememberLazyListState()
    var geste by remember { mutableStateOf<BackGesture?>(null) }
    PredictiveBackHandler(enabled = ouverte != null) { progression ->
        try {
            progression.collect { evenement ->
                geste = BackGesture(
                    progress = evenement.progress,
                    fromRightEdge = evenement.swipeEdge == BackEventCompat.EDGE_RIGHT,
                )
            }
            // Le bouton retour et la navigation à trois boutons rendent un flux
            // vide : rien à effacer, la page cède aussitôt.
            geste?.let { enCours ->
                animate(0f, 1f, animationSpec = tween(BACK_EXIT_MILLIS)) { sortie, _ ->
                    geste = enCours.copy(exit = sortie)
                }
            }
            model.ouverte = null
        } finally {
            geste = null
        }
    }
    Box(modifier.fillMaxSize()) {
        if (ouverte == null || geste != null) {
            Column(Modifier.fillMaxSize()) {
                // Le titre est dans la grande barre repliable de la racine (refonte #788).
                if (model.chuqqot.isEmpty()) {
                    EnAttenteDeValidation()
                } else {
                    ListeDesChuqqot(model.chuqqot, model::isNew, etatDeLIndex) { model.ouverte = it }
                }
            }
            geste?.let { Box(Modifier.matchParentSize().revealedOnBack(it)) }
        }
        if (ouverte != null) {
            key(ouverte.id) {
                PageDeChuqqah(
                    ouverte,
                    preferences,
                    model,
                    // Opaque, au fond des onglets : sans lui, l'index transparaîtrait
                    // sous la page pendant le geste.
                    modifier = Modifier.leavingOnBack(geste).ontScreen(),
                )
            }
        }
    }
}

/**
 * **Les ḥuqqot en cartes qui s'empilent** (Gloire, 16/12/26, d'après une vidéo
 * d'app de lecture : « je veux vraiment la même anim » ; iOS #743).
 *
 * Chaque carte se colle à [Pile.collage] sous le haut de la liste ; la suivante
 * monte et la recouvre, et pendant ce temps la carte collée recule — elle
 * rétrécit depuis son centre et s'assombrit un peu. Les nombres sont ceux
 * qu'iOS a mesurés image par image sur la vidéo, à 60 i/s.
 *
 * Le recul est **linéaire** en ce que la carte a dépassé de son point de
 * collage, qui est exactement ce que la suivante a recouvert d'elle. Il suit le
 * doigt : rien n'est lancé, rien ne continue après qu'on a lâché.
 *
 * **Toutes les cartes ont la même hauteur** : collées au même endroit, une
 * carte plus haute que celle qui la couvre dépasserait par-dessous.
 */
@Composable
private fun ListeDesChuqqot(
    chuqqot: List<Chuqqah>,
    isNew: (String) -> Boolean,
    etat: LazyListState,
    ouvrir: (Chuqqah) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val densite = LocalDensity.current
    // « Réduire les animations » coupe l'effet : les cartes défilent à plat.
    val mouvementReduit = rememberReducedMotion()
    // Mise à l'échelle avec la taille du texte, comme le `@ScaledMetric` d'iOS.
    val hauteur = with(densite) { Pile.HAUTEUR.sp.toDp() }
    val collage = with(densite) { Pile.collage.toPx() }

    LazyColumn(
        state = etat,
        verticalArrangement = Arrangement.spacedBy(Pile.ecart),
        contentPadding = PaddingValues(start = 20.dp, end = 20.dp, bottom = 32.dp),
        modifier = Modifier.fillMaxWidth(),
    ) {
        item {
            Text(
                stringResource(R.string.huqqot_subtitle),
                fontSize = 13.sp,
                color = ONTColors.inkSoft(theme),
                modifier = Modifier.padding(vertical = 4.dp),
            )
        }
        // Le numéro gravé est la place dans la série **entière** ; `rank` est
        // une clé de tri du vault (429…), pas un numéro qu'on lit.
        itemsIndexed(chuqqot, key = { _, c -> c.id }) { numero, chuqqah ->
            CarteDeChuqqah(
                chuqqah = chuqqah,
                numero = numero,
                isNew = isNew(chuqqah.id),
                hauteur = hauteur,
                ouvrir = { ouvrir(chuqqah) },
                modifier = if (mouvementReduit) Modifier else Modifier.pile(etat, chuqqah.id, collage),
            )
        }
    }
}

/** Les mesures de la pile. Voir [ListeDesChuqqot]. */
private object Pile {
    val ecart = 9.dp
    val collage = 8.dp
    const val HAUTEUR = 236f
    const val RETRAIT_AU_PALIER = 0.071f
    const val DISTANCE_DU_RECUL = 0.615f
    const val ASSOMBRISSEMENT = 0.022f
}

/**
 * Ce que la carte [cle] a dépassé de son point de collage, en pixels.
 *
 * Lu depuis `layoutInfo` dans les phases de calque et de dessin : le défilement
 * ne recompose rien, il redessine.
 */
private fun LazyListState.depassement(cle: Any, collage: Float): Float {
    val haut = layoutInfo.visibleItemsInfo.firstOrNull { it.key == cle }?.offset ?: return 0f
    return max(0f, collage - haut)
}

private fun recul(depasse: Float, hauteur: Float): Float =
    min(1f, depasse / max(1f, hauteur * Pile.DISTANCE_DU_RECUL))

private fun Modifier.pile(etat: LazyListState, cle: Any, collage: Float): Modifier = this
    .graphicsLayer {
        val depasse = etat.depassement(cle, collage)
        val echelle = 1f - Pile.RETRAIT_AU_PALIER * recul(depasse, size.height)
        translationY = depasse
        scaleX = echelle
        scaleY = echelle
    }
    .drawWithContent {
        val r = recul(etat.depassement(cle, collage), size.height)
        if (r <= 0f) {
            drawContent()
            return@drawWithContent
        }
        // La luminosité de SwiftUI : une constante ôtée aux trois canaux, et
        // non un voile noir, qui assombrirait le clair plus que le sombre.
        val o = -Pile.ASSOMBRISSEMENT * 255f * r
        val peinture = Paint().apply {
            colorFilter = ColorFilter.colorMatrix(
                ColorMatrix(
                    floatArrayOf(
                        1f, 0f, 0f, 0f, o,
                        0f, 1f, 0f, 0f, o,
                        0f, 0f, 1f, 0f, o,
                        0f, 0f, 0f, 1f, 0f,
                    ),
                ),
            )
        }
        drawIntoCanvas { canvas ->
            canvas.saveLayer(Rect(Offset.Zero, size), peinture)
            drawContent()
            canvas.restore()
        }
    }

/**
 * Une carte de la pile : « Ḥuqqah », le titre, l'attaque du texte, et le numéro
 * gravé dans l'angle. L'introduction ([numero] 0) n'en porte pas : elle ouvre
 * la série, elle n'en fait pas partie.
 */
@Composable
private fun CarteDeChuqqah(
    chuqqah: Chuqqah,
    numero: Int,
    isNew: Boolean,
    hauteur: Dp,
    ouvrir: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val forme = RoundedCornerShape(ONTRadius.card)
    Box(
        modifier
            .fillMaxWidth()
            .height(hauteur)
            .clip(forme)
            .background(ONTColors.surface(theme))
            .border(1.dp, ONTColors.separator(theme), forme)
            .clickable(onClick = ouvrir),
    ) {
        if (numero > 0) {
            Text(
                numero.toString(),
                fontFamily = ONTFonts.names,
                fontSize = 120.sp,
                maxLines = 1,
                softWrap = false,
                color = ONTColors.accent(theme).copy(alpha = 0.12f),
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .padding(end = 20.dp)
                    .offset(y = 18.dp)
                    .clearAndSetSemantics {},
            )
        }
        Column(Modifier.fillMaxSize().padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "Ḥuqqah",
                    style = hebreu(RoleDHebreu.Etiquette).copy(fontFeatureSettings = "smcp"),
                    color = ONTColors.accent(theme),
                    maxLines = 1,
                    modifier = Modifier.weight(1f),
                )
                if (isNew) StatusPill(stringResource(R.string.chuqqah_new))
            }
            Text(
                titreCompose(chuqqah.title, 24f),
                color = ONTColors.ink(theme),
                lineHeight = (24 * INTERLIGNE_DU_TITRE).sp,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.weight(1f))
            attaque(chuqqah)?.let {
                Text(it, fontSize = 13.sp, color = ONTColors.inkSoft(theme), maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/**
 * Le premier paragraphe **sous un intertitre**. Celui d'avant le premier
 * intertitre est une note sur la ḥuqqah elle-même, pas son propos.
 */
internal fun attaque(chuqqah: Chuqqah): String? {
    var apresUnIntertitre = false
    for (bloc in chuqqah.blocks) {
        when {
            bloc is Block.Heading -> apresUnIntertitre = true
            bloc is Block.Paragraph && apresUnIntertitre -> {
                // Hors corpus : gloses et hébreu y restent (iOS #751), et la
                // parenthèse de « basar (בָּשָׂר) » ne reste pas vide.
                val texte = bloc.nodes.plainText(gloss = true, level3 = true).trim()
                if (texte.isNotEmpty()) return texte
            }
        }
    }
    return null
}

/**
 * Le titre d'une ḥuqqah, lu du vault en Markdown : les mots hébreux y sont
 * entre `**`, l'emphase entre `*` (« ce qui *est* dit »). Les deux passent en
 * Literata italique — le jeton de l'hébreu et l'italique d'un livre sont la
 * même coupe —, le reste en Literata droite. Seul `**` était lu : l'emphase
 * sortait avec ses astérisques (iOS #749, Gloire, 16/12/26).
 */
internal fun titreCompose(titre: String, taille: Float): AnnotatedString = buildAnnotatedString {
    for ((morceau, italique) in morceauxDuTitre(titre)) {
        val style = if (italique) {
            hebreu(RoleDHebreu.Ecran(taille)).toSpanStyle()
        } else {
            SpanStyle(fontFamily = ONTFonts.names, fontSize = taille.sp)
        }
        withStyle(style) { append(morceau) }
    }
}

/**
 * Découpe aux astérisques : un morceau sur deux est en italique, que la marque
 * soit simple ou double. Une marque qui ne se referme pas reste du texte.
 */
internal fun morceauxDuTitre(titre: String): List<Pair<String, Boolean>> {
    val sortie = mutableListOf<Pair<String, Boolean>>()
    val courant = StringBuilder()
    var italique = false
    var reste = titre
    while (true) {
        val etoile = reste.indexOf('*')
        if (etoile < 0) break
        courant.append(reste, 0, etoile)
        var apres = etoile + 1
        if (apres < reste.length && reste[apres] == '*') apres++
        if (!italique && reste.indexOf('*', apres) < 0) {
            courant.append(reste, etoile, apres)
            reste = reste.substring(apres)
            continue
        }
        if (courant.isNotEmpty()) sortie.add(courant.toString() to italique)
        courant.clear()
        italique = !italique
        reste = reste.substring(apres)
    }
    courant.append(reste)
    if (courant.isNotEmpty()) sortie.add(courant.toString() to italique)
    return sortie
}

// Sans interligne déclaré, deux tailles mêlées sur une ligne (l'hébreu est mis
// à l'échelle) laissaient les lignes du titre se chevaucher, vu sur émulateur.
private const val INTERLIGNE_DU_TITRE = 1.2f

/** Le titre sans ses marques, pour TalkBack. */
internal fun titreBrut(titre: String): String = morceauxDuTitre(titre).joinToString("") { it.first }

/**
 * **Une ḥuqqah se lit comme un livre** (Gloire, 16/12/26 : « un plein écran
 * comme quand on est dans les livres ONT, à la différence qu'il n'y a pas de
 * verset »). La page d'un chapitre : le parchemin, un en-tête centré, le texte
 * à la largeur de lecture, et aucun titre à côté du retour.
 *
 * Elle ne compose rien du texte : une mise en forme propre aux ḥuqqot serait
 * une seconde grammaire. `titresPleins` : sans en-tête de section au-dessus,
 * les `##` seraient plus petits que le corps.
 */
@Composable
private fun PageDeChuqqah(chuqqah: Chuqqah, reglages: ReadingPreferences, model: ChuqqotModel, modifier: Modifier) {
    val preferences = reglages.horsCorpus()
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont, hebrewFace = preferences.interfaceHebrewFont)
    // ## La place retenue : le bloc en haut de la page (#1288)
    //
    // Les coordonnées sont gardées, jamais observées : les lire à l'arrêt du
    // défilement ne recompose rien.
    val scroll = rememberScrollState()
    val blocks = remember { mutableMapOf<Int, LayoutCoordinates>() }
    var viewport by remember { mutableStateOf<LayoutCoordinates?>(null) }

    /** De combien le haut du bloc est sous le haut de la page ; négatif, il a défilé. */
    fun offsetOf(coordinates: LayoutCoordinates): Float? =
        viewport?.takeIf { it.isAttached && coordinates.isAttached }
            ?.let { coordinates.positionInRoot().y - it.positionInRoot().y }

    DisposableEffect(chuqqah.id) {
        model.reading(chuqqah.id, null)
        onDispose { model.stoppedReading(chuqqah.id) }
    }
    LaunchedEffect(chuqqah.id) {
        var scrolled = false
        snapshotFlow { scroll.isScrollInProgress }.collect { moving ->
            if (moving) {
                scrolled = true
            } else if (scrolled) {
                val top = if (scroll.value == 0) {
                    0
                } else {
                    blocks.entries.sortedBy { it.key }
                        .firstOrNull { (_, it) -> (offsetOf(it) ?: return@firstOrNull false) + it.size.height > 1 }
                        ?.key
                }
                if (top != null) model.reading(chuqqah.id, top)
            }
        }
    }
    val resume = model.resume?.takeIf { it.id == chuqqah.id }
    LaunchedEffect(resume) {
        val block = resume?.block
        if (block != null && block > 0) {
            var frames = 0
            while (blocks[block]?.isAttached != true && frames++ < 60) withFrameNanos {}
            blocks[block]?.let(::offsetOf)?.let { scroll.scrollTo(scroll.value + it.roundToInt()) }
        }
        if (resume != null) model.resume = null
    }

    // Le retour est dans la barre de la racine, qui reste quand la page défile.
    Column(modifier.fillMaxSize().onGloballyPositioned { viewport = it }.verticalScroll(scroll)) {
        ChuqqahContent(chuqqah, typo, preferences) { index, coordinates -> blocks[index] = coordinates }
    }
}

/**
 * L'état vide — et il dit la **vérité** : les ḥuqqot sont écrites, elles
 * attendent leur validation. Rangé en haut, pas centré : il décrit une
 * situation normale, pas une alerte. Lu d'un seul tenant par TalkBack, pour
 * que la raison ne se perde pas derrière le titre.
 */
@Composable
private fun EnAttenteDeValidation() {
    val theme = LocalReadingTheme.current
    Column(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 24.dp)
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.AutoMirrored.Filled.LibraryBooks, null, tint = ONTColors.brandInk(theme), modifier = Modifier.size(32.dp))
        Text(stringResource(R.string.nothing_to_read), fontSize = 19.sp, color = ONTColors.ink(theme))
        Text(stringResource(R.string.huqqot_pending), fontSize = 16.sp, color = ONTColors.inkSoft(theme))
        Text(stringResource(R.string.huqqot_permanent), fontSize = 13.sp, color = ONTColors.inkSoft(theme), modifier = Modifier.padding(top = 4.dp))
    }
}

/** Le texte à partir d'un bloc, assez pour remplir une vignette de Récents. */
internal fun Chuqqah.excerpt(from: Int): String =
    blocks.drop(from).take(6).map { it.proseText() }.filter { it.isNotEmpty() }.joinToString("\n")

private fun Block.proseText(): String {
    fun prose(nodes: List<Inline>) = nodes.plainText(gloss = true, level3 = true).trim()
    return when (this) {
        is Block.Heading -> prose(nodes)
        is Block.Paragraph -> prose(nodes)
        is Block.Quote -> prose(nodes)
        is Block.List -> items.joinToString("\n") { prose(it) }
        is Block.Verses -> verses.joinToString(" ") { prose(it.nodes) }
        is Block.Table, Block.Rule -> ""
    }
}

/** La page d'une ḥuqqah : son titre et ses blocs. */
@Composable
private fun ChuqqahContent(
    chuqqah: Chuqqah,
    typo: ONTTypography,
    preferences: ReadingPreferences,
    onBlock: (Int, LayoutCoordinates) -> Unit,
) {
    ParchmentPage {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(bottom = 24.dp)
                .clearAndSetSemantics {
                    contentDescription = titreBrut(chuqqah.title)
                    heading()
                },
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                AnnotatedString("Ḥuqqah", typo.unitBookHebrew.copy(fontFeatureSettings = "smcp", color = typo.unitBook.color)),
                textAlign = TextAlign.Center,
            )
            Text(
                titreCompose(chuqqah.title, 30f),
                color = typo.display.color,
                lineHeight = (30 * INTERLIGNE_DU_TITRE).sp,
                textAlign = TextAlign.Center,
            )
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            chuqqah.blocks.forEachIndexed { index, bloc ->
                Box(Modifier.fillMaxWidth().onGloballyPositioned { onBlock(index, it) }) {
                    BlocDeFiche(bloc = bloc, typo = typo, preferences = preferences, titresPleins = true)
                }
            }
        }
    }
}

/**
 * La page d'une ḥuqqah telle qu'on la rouvre, sur le bloc retenu — pour la
 * photo d'une carte de Récents (#1274). Elle ne dit rien au modèle.
 */
@Composable
internal fun PhotographedChuqqahPage(chuqqah: Chuqqah, reglages: ReadingPreferences, block: Int?, scroll: ScrollState) {
    val preferences = reglages.horsCorpus()
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(preferences.textSize.toFloat(), theme, preferences.bodyFont, hebrewFace = preferences.interfaceHebrewFont)
    val blocks = remember { mutableMapOf<Int, LayoutCoordinates>() }
    var viewport by remember { mutableStateOf<LayoutCoordinates?>(null) }
    LaunchedEffect(Unit) {
        if (block == null || block <= 0) return@LaunchedEffect
        var frames = 0
        while (blocks[block]?.isAttached != true && frames++ < 60) withFrameNanos {}
        val top = viewport?.takeIf { it.isAttached } ?: return@LaunchedEffect
        val target = blocks[block]?.takeIf { it.isAttached } ?: return@LaunchedEffect
        scroll.scrollTo(scroll.value + (target.positionInRoot().y - top.positionInRoot().y).roundToInt())
    }
    Column(Modifier.fillMaxSize().onGloballyPositioned { viewport = it }.verticalScroll(scroll)) {
        ChuqqahContent(chuqqah, typo, preferences) { index, coordinates -> blocks[index] = coordinates }
    }
}
