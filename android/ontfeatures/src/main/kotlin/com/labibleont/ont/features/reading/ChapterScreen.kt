package com.labibleont.ont.features.reading

import com.labibleont.ont.designsystem.motion.rememberReducedMotion
import android.os.Build
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.labibleont.ont.designsystem.metrics.ontSpacing
import com.labibleont.ont.designsystem.surfaces.GoldRule
import com.labibleont.ont.designsystem.surfaces.SectionCaption
import com.labibleont.ont.designsystem.text.ONTTextRenderer
import com.labibleont.ont.designsystem.text.plagesDeReference
import com.labibleont.ont.designsystem.text.pointille
import com.labibleont.ont.designsystem.text.pointilleDesReferences
import com.labibleont.ont.designsystem.text.soulignerEnPointille
import com.labibleont.ont.designsystem.text.soulignerLesReferences
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.ONTProse
import com.labibleont.ont.designsystem.typography.ONTTypography
import com.labibleont.ont.designsystem.typography.LocalHebreuDInterface
import com.labibleont.ont.designsystem.typography.interligne
import com.labibleont.ont.features.R
import com.labibleont.ont.kit.sources.VersePosition
import com.labibleont.ont.kit.sources.positionOf
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.BookNaming
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.Footer
import com.labibleont.ont.kit.corpus.Inline
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.Verse
import com.labibleont.ont.kit.corpus.continuousReadingBlocks
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.reader.HighlightColor
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.horsCorpus
import kotlinx.coroutines.delay

/**
 * La lecture d'une unité.
 *
 * ## Deux façons de lire, pas deux goûts
 *
 * En **prose continue**, les versets consécutifs sont réunis avant d'être
 * composés : c'est la lecture suivie, où la découpe en versets est un artefact
 * du XIIIᵉ siècle qui hache une phrase en trois. En **blocs**, chaque verset se
 * tient seul — c'est l'étude, où l'on vise, on annote, on compare.
 *
 * La réunion se fait dans le domaine (`fusingConsecutiveVerses`) et non ici :
 * c'est une question de texte, pas d'affichage. Côté iOS, l'avoir mise dans la
 * vue rendait le mode inopérant partout où le corpus ne groupait pas déjà —
 * 504 blocs d'un seul verset contre 109 qui en groupent plusieurs. Rien ne le
 * signalait : le réglage s'enregistrait, la branche s'exécutait, le rendu ne
 * changeait pas d'un pixel.
 */
@Composable
public fun ChapterScreen(
    chapitre: Chapter,
    reglages: ReadingPreferences,
    /** Le livre du chapitre, pour un en-tête qui suit le registre (iOS #608). */
    livre: BookOutline? = null,
    onTerme: (String) -> Unit,
    /** Le nom propre touché — voir `Inline.Shem`. */
    onShem: (String) -> Unit = {},
    /**
     * Ce qu'on fait d'un renvoi touché — la **cible**, pas le libellé.
     *
     * Il était coloré sans être touchable : la teinte promettait un ailleurs
     * que le doigt n'obtenait pas, et le lecteur croyait avoir mal visé.
     */
    onRenvoi: (String) -> Unit = {},
    /**
     * La **référence biblique** touchée — le nœud entier, pas sa seule cible.
     *
     * Toutes les références répondent, résolues ou non : l'auteur a arbitré que
     * l'apparence ne se scinde pas, et celle qui ne mène nulle part doit dire
     * pourquoi. C'est le nom du livre qu'elle porte qui permet de l'écrire.
     */
    onReference: (Inline.Reference) -> Unit = {},
    /** Les versets désignés — vide quand le lecteur lit sans rien viser. */
    selection: Set<Int> = emptySet(),
    /**
     * La hauteur de la carte des actions, en px, ou 0 tant qu'elle n'a pas été
     * mesurée. Une fonction et non une valeur : la lire ne recompose pas l'écran.
     */
    cardHeight: () -> Int = { 0 },
    onVerset: (Int) -> Unit = {},
    /**
     * L'appui long sur un verset : sa **position** dans l'unité, pour la feuille
     * du verset d'origine (iOS `sourceDemandee`). Jamais son numéro — une unité
     * à deux chapitres reçus porte deux versets « 1 ».
     */
    onSource: (VersePosition) -> Unit = {},
    /** La couleur posée par le lecteur sur un verset, s'il y en a une. */
    marque: (Int) -> HighlightColor? = { null },
    /**
     * Le verset en tête d'écran quand le défilement s'arrête.
     *
     * Appelé pour la reprise, jamais pendant le geste : on retient où le
     * lecteur *s'est posé*, pas tout ce qu'il a survolé en chemin.
     */
    onPositionLue: (Int, Double?) -> Unit = { _, _ -> },
    /**
     * Le verset qu'on vient **rejoindre**, quand on arrive d'ailleurs.
     *
     * ## Viser sans désigner
     *
     * Ce n'est pas [selection], et l'écart est tout le sujet. Désigner ouvre la
     * barre d'actions par-dessus le texte — c'est juste quand le verset *est* la
     * destination, comme depuis le widget. Un renvoi est un **détour** : le
     * lecteur était dans une glose, il va voir le passage cité, il revient. Lui
     * ouvrir la barre, c'est répondre à une question qu'il n'a pas posée.
     *
     * On fait donc défiler, et rien d'autre. Le constat vient d'iOS, mesuré à
     * l'écran : `pendingVerse` plutôt que `pendingSelection`.
     */
    versetVise: Int? = null,
    /**
     * Où la ligne de lecture tombait dans [versetVise], quand on reprend une
     * place de cet appareil : la page se rouvre alors comme on l'a laissée.
     */
    depthToRestore: Double? = null,
    /**
     * Vrai quand l'arrivée est **visée** — un résultat de recherche, « Reprendre »,
     * un verset choisi dans le sélecteur : [versetVise] reçoit alors le focus
     * d'arrivée (iOS #608). Faux pour un renvoi suivi, qui défile seulement.
     */
    focusVise: Boolean = false,
    /**
     * L'état de défilement, **hissé** parce que quelqu'un d'autre en a besoin.
     *
     * Suivre un renvoi empile : le retour doit rendre la lecture d'avant, au
     * bon chapitre **et à la bonne hauteur**. Rien ne restaure ça tout seul ici
     * — l'app n'a pas de `NavHost` qui garderait la destination parente vivante,
     * mais une pile à un étage tenue à la main. C'est donc l'appelant qui relève
     * la hauteur avant de partir et la repose en revenant, et il lui faut cet
     * état pour le faire.
     *
     * Par défaut il est créé ici : les appelants qui n'empilent rien n'ont rien
     * à savoir.
     */
    etatListe: LazyListState = rememberLazyListState(),
    modifier: Modifier = Modifier,
    /** Vrai tant qu'une image couvre la page : on s'y pose sans mouvement, et le verset ne s'allume qu'ensuite. */
    covered: () -> Boolean = { false },
    /** La page est à la place visée. */
    onSettled: () -> Unit = {},
) {
    // L'introduction d'un livre est hors corpus : gloses et hébreu y restent
    // visibles, quels que soient les réglages (iOS #751).
    val preferences = if (chapitre.n == 0) reglages.horsCorpus() else reglages
    val theme = LocalReadingTheme.current
    val typo = ONTTypography(
        size = preferences.textSize.toFloat(),
        theme = theme,
        face = preferences.bodyFont,
        // L'hébreu du corpus porte les teʿamim ; l'introduction est hors du
        // corpus, et prend la fonte de l'interface (iOS #796).
        hebrewFace = if (chapitre.n == 0) preferences.interfaceHebrewFont else preferences.corpusHebrewFont,
    )
    // Une introduction n'a pas de versets : ses repères sont ses blocs, comptés
    // depuis 1, rangés dans le même champ que le verset (iOS #1274).
    val isIntroduction = chapitre.n == 0
    val blocs = if (preferences.continuous) {
        chapitre.blocks.continuousReadingBlocks()
    } else {
        chapitre.blocks
    }

    val espace = com.labibleont.ont.designsystem.metrics.ontSpacing

    // ## Le suivi de lecture
    //
    // iOS retient le verset le plus haut visible **quand le défilement
    // s'arrête**, et seulement si le lecteur a fait défiler quelque chose. Le
    // détail du procédé et ce qu'il répare sont dans `SuiviDeLecture`.
    val suivi = remember(chapitre.id) { SuiviDeLecture() }
    var fenetre by remember { mutableStateOf(0f to 0f) }
    var readingLine by remember { mutableStateOf(0f) }

    LaunchedEffect(etatListe, chapitre.id) {
        snapshotFlow { etatListe.isScrollInProgress }.collect { enCours ->
            if (enCours) {
                suivi.defile()
                return@collect
            }
            val atTop = etatListe.firstVisibleItemIndex == 0 && etatListe.firstVisibleItemScrollOffset <= 1
            val firstPlace = if (chapitre.n == 0) 1 else chapitre.verses.firstOrNull()?.n ?: 1
            suivi.aRetenir(fenetre.first, fenetre.second, readingLine, atTop, firstPlace)
                ?.let { onPositionLue(it.verse, it.depth) }
        }
    }

    // ## Rejoindre un verset qu'on n'a pas encore sous les yeux
    //
    // Les éléments de la liste sont des **blocs**, pas des versets : on cherche
    // donc le bloc qui porte le verset, et le `+ 1` saute l'en-tête, qui est
    // l'élément 0.
    //
    // Un verset introuvable ne fait rien — et c'est la bonne réponse. `cible`
    // est calculée par le pipeline contre la table des plages du corpus ; elle
    // peut viser un numéro que l'unité ne porte pas si le corpus embarqué est
    // plus ancien que celui qui l'a produite. Défiler vers le vide serait pire
    // que de laisser le lecteur en tête d'unité.
    // ## Le focus d'arrivée (iOS #608, « comme Pinkha »)
    //
    // Une arrivée **visée** amène le verset au tiers haut de l'écran (ancre
    // 0,35), puis, 150 ms plus tard, estompe le reste à 45 % — et le floute de
    // 3 dp là où Android sait flouter (12 et plus) — en 0,35 s ; une seconde
    // visée, sans animation, rattrape la mise en page. Il s'éteint au premier
    // défilement **du doigt**, ou à la première sélection.
    //
    // **Jamais d'estompe ni de flou sur une vue haute** : sur iOS, un flou posé
    // sur une colonne entière dépassait la taille d'une texture et rendait
    // l'écran noir. Ici aussi, verset par verset, et bloc court par bloc court.
    val mouvementReduit = rememberReducedMotion()
    var focus by remember(chapitre.id) { mutableStateOf<Int?>(null) }
    val allumage = remember { Animatable(0f) }

    suspend fun amener(n: Int, anime: Boolean, ancre: Float = ANCRE_DU_FOCUS, depth: Double? = null) {
        // Un lien, le widget ou la notification visent souvent plus bas que
        // l'écran : la liste n'a pas encore composé ce bloc, et le verset n'a
        // pas de bornes.
        val item = blocs.indexOfFirst { it is Block.Verses && it.verses.any { verse -> verse.n == n } } + 1
        if (item > 0 && etatListe.layoutInfo.visibleItemsInfo.none { it.index == item }) {
            etatListe.scrollToItem(item)
        }
        // Un bloc posé ne dit les bornes de ses versets qu'une image ou deux
        // plus tard. Au-delà, le verset n'existe pas dans l'unité.
        var frames = 0
        while (suivi.borne(n) == null && frames++ < FRAMES_TO_WAIT_FOR_A_VERSE) withFrameNanos {}
        val borne = suivi.borne(n) ?: return
        val (haut, bas) = fenetre
        val ecart = if (depth != null) {
            scrollToRestore(borne.start, borne.endInclusive - borne.start, haut, readingLine, depth)
        } else {
            borne.start - (haut + ancre * (bas - haut))
        }
        if (anime) etatListe.animateScrollBy(ecart) else etatListe.scrollBy(ecart)
    }

    // Les éléments de la liste sont des **blocs**, pas des versets : on cherche
    // donc le bloc qui porte le verset, et le `+ 1` saute l'en-tête, qui est
    // l'élément 0. Un verset introuvable ne fait rien — et c'est la bonne
    // réponse : défiler vers le vide serait pire que de rester en tête.
    LaunchedEffect(chapitre.id, versetVise, blocs, focusVise, depthToRestore) {
        val n = versetVise ?: return@LaunchedEffect onSettled()
        if (isIntroduction) {
            // L'en-tête est l'élément 0 : le bloc n est l'élément n. Le premier
            // reste en haut de page, sous le titre, sauf si l'on y était descendu.
            if (n in 1..blocs.size && (n > 1 || depthToRestore != null)) {
                etatListe.scrollToItem(n)
                // Deux images : le bloc se pose, puis dit ses bornes.
                withFrameNanos {}
                withFrameNanos {}
                val bounds = suivi.borne(n) ?: return@LaunchedEffect onSettled()
                etatListe.scrollBy(
                    scrollToRestore(bounds.start, bounds.endInclusive - bounds.start, fenetre.first, readingLine, depthToRestore),
                )
            }
            return@LaunchedEffect onSettled()
        }
        val rang = blocs.indexOfFirst { bloc ->
            bloc is Block.Verses && bloc.verses.any { it.n == n }
        }
        if (rang < 0) return@LaunchedEffect onSettled()
        if (!focusVise) {
            if (depthToRestore == null) {
                etatListe.animateScrollToItem(rang + 1)
            } else {
                etatListe.scrollToItem(rang + 1)
                withFrameNanos {}
                withFrameNanos {}
                amener(n, anime = false, depth = depthToRestore)
            }
            return@LaunchedEffect onSettled()
        }
        focus = null
        allumage.snapTo(0f)
        etatListe.scrollToItem(rang + 1)
        // Deux images : le bloc se pose, puis ses versets disent leurs bornes.
        withFrameNanos {}
        withFrameNanos {}
        val hidden = covered()
        amener(n, anime = !mouvementReduit && !hidden, depth = depthToRestore)
        onSettled()
        // Sous l'image, l'allumage se jouerait sans être vu.
        if (hidden) snapshotFlow { covered() }.first { !it }
        focus = n
        // La pause rythme l'allumage ; sans mouvement, il n'y a rien à rythmer.
        if (!mouvementReduit) delay(150)
        if (mouvementReduit) allumage.snapTo(1f) else allumage.animateTo(1f, tween(350))
        delay(300)
        amener(n, anime = false, depth = depthToRestore)
    }
    // Il s'éteint au premier défilement du doigt — un glissement, pas les
    // défilements que l'app pose elle-même —, et à la première sélection.
    // L'unité fait partie de la clé : `focus` est le sien, et l'écran reste
    // composé quand on en change.
    LaunchedEffect(etatListe, chapitre.id) {
        etatListe.interactionSource.interactions.collect {
            if (it is DragInteraction.Start) focus = null
        }
    }
    // ## Le verset choisi remonte au-dessus de la carte des actions (iOS #769)
    //
    // Le verset vient à 39 % de la hauteur — mesuré sur la capture de Gloire —,
    // là où la carte du bas ne le couvre plus. [versetARemonter] dit quand ;
    // « Réduire les animations » pose le verset sans glissement.
    //
    // ## La place de la carte, prise et rendue sans faire sauter la page (#1069)
    //
    // Sans elle, les dernières lignes d'un chapitre sans pied restaient sous la
    // carte, et aucun défilement ne les en sortait. La prendre ne bouge rien :
    // de la place s'ajoute sous la fin. La rendre d'un coup ramènerait la page
    // à sa vraie fin, le saut que Gloire a vu sur iOS. Elle se rend donc en deux
    // temps : la part hors de l'écran aussitôt, la part visible en 0,7 s, la
    // page redescendant avec elle. Gloire, 25/12/26 : « pour éviter le plus de
    // vide […] plutôt faire un scroll inversé ».
    val cardRoom = remember(chapitre.id) { Animatable(0f) }
    val basePaddingPx = with(LocalDensity.current) { espace(48).toPx() }
    var selectionPrecedente by remember(chapitre.id) { mutableStateOf(emptySet<Int>()) }
    LaunchedEffect(selection) {
        val avant = selectionPrecedente
        selectionPrecedente = selection
        if (selection.isEmpty()) {
            val info = etatListe.layoutInfo
            val last = info.visibleItemsInfo.lastOrNull()?.takeIf { it.index == info.totalItemsCount - 1 }
            val visible = visibleCardRoom(
                lastItemEnd = last?.let { it.offset + it.size },
                basePadding = basePaddingPx,
                viewportEnd = info.viewportEndOffset,
                reserved = cardRoom.value,
            )
            cardRoom.snapTo(visible)
            if (visible > 0f) {
                if (mouvementReduit) cardRoom.snapTo(0f) else cardRoom.animateTo(0f, tween(CARD_ROOM_RETURN_MS))
            }
            return@LaunchedEffect
        }
        focus = null
        // À la toute première sélection, la carte n'est pas encore mesurée.
        val height = withTimeoutOrNull(1_000) { snapshotFlow { cardHeight() }.first { it > 0 } }
        if (height != null && cardRoom.value < height) {
            cardRoom.snapTo(height.toFloat())
            // Une image, pour que la liste sache qu'elle peut aller plus loin.
            withFrameNanos {}
        }
        versetARemonter(avant, selection)?.let { amener(it, anime = !mouvementReduit, ancre = ANCRE_DE_LA_SELECTION) }
    }
    LaunchedEffect(focus) { if (focus == null) allumage.animateTo(0f, tween(200)) }

    CompositionLocalProvider(
        LocalFocusDeLecture provides FocusDeLecture(focus, allumage.value, flou = !mouvementReduit),
    ) {
    LazyColumn(
        state = etatListe,
        // La mesure est bornée, et les marges suivent le curseur
        // d'accessibilité. Au-delà de cette largeur, l'œil ne retrouve plus le
        // début de la ligne suivante — ça vaut surtout sur tablette, où rien ne
        // limiterait sinon.
        modifier = modifier
            .fillMaxWidth()
            .widthIn(max = com.labibleont.ont.designsystem.metrics.ONTLayout.readingWidth)
            // La fenêtre de lecture, en coordonnées de la racine — c'est à elle
            // que les bornes des versets sont comparées.
            .onGloballyPositioned { cadre ->
                val boite = cadre.boundsInRoot()
                fenetre = boite.top to boite.bottom
                // Comptée jusqu'au bas de l'écran, barre d'onglets comprise.
                val screenBottom = cadre.findRootCoordinates().size.height
                readingLine = boite.top + READING_LINE_SHARE * (screenBottom - boite.top)
            },
        contentPadding = androidx.compose.foundation.layout.PaddingValues(
            start = espace.page,
            end = espace.page,
            top = espace.m,
            bottom = espace(48) + with(LocalDensity.current) { cardRoom.value.toDp() },
        ),
    ) {
        item { EnTete(chapitre, typo, livre, preferences.french, preferences.bookNaming) }

        itemsIndexed(blocs) { rank, bloc ->
            // Un titre, un paragraphe, une liste : courts, ils s'estompent en
            // bloc. Un bloc de versets, jamais — ses versets le font seuls.
            val dimming = if (bloc is Block.Verses) Modifier else Modifier.estompeDuFocus(null)
            Box(if (isIntroduction) dimming.tracksParagraph(rank, suivi) else dimming) {
            BlocDeTexte(
                bloc = bloc,
                typo = typo,
                preferences = preferences,
                onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
                selection = selection,
                onVerset = onVerset,
                // La position se lit dans l'unité telle que le corpus la porte,
                // pas dans les blocs réunis de la prose continue.
                onLongVerse = { verset -> chapitre.positionOf(verset)?.let(onSource) },
                marque = marque,
                suivi = suivi.takeUnless { isIntroduction },
            )
            }
        }

        chapitre.footer?.let { pied ->
            item { PiedDUnite(pied, typo, preferences) }
        }
    }
    }
}

/** Les bornes d'un bloc d'introduction, sous son rang — ce que les versets font pour un chapitre. */
@Composable
private fun Modifier.tracksParagraph(rank: Int, suivi: SuiviDeLecture): Modifier {
    DisposableEffect(rank, suivi) { onDispose { suivi.oublier(listOf(rank)) } }
    return onGloballyPositioned {
        val top = it.positionInRoot().y
        suivi.situer(rank, top, top + it.size.height)
    }
}

/** `items` avec le rang, compté depuis 1, sans clé — les blocs n'ont pas d'identité stable. */
private fun androidx.compose.foundation.lazy.LazyListScope.itemsIndexed(
    blocs: kotlin.collections.List<Block>,
    contenu: @Composable (Int, Block) -> Unit,
) {
    items(blocs.size) { i -> contenu(i + 1, blocs[i]) }
}

/**
 * Le titre de l'unité et son sous-titre de référence.
 *
 * Le renvoi biblique — « Genèse 18:1-33 » — est la **seule** trace de la
 * numérotation d'origine. L'ONT découpe en unités fonctionnelles : un bloc se
 * clôt quand une fonction cosmique est accomplie, pas quand un numéro change.
 * Sans ce sous-titre, un lecteur venu d'une autre Bible ne saurait pas où il
 * est.
 */
@Composable
private fun EnTete(chapitre: Chapter, typo: ONTTypography, livre: BookOutline?, francaisRecu: Boolean, nommage: BookNaming) {
    val theme = LocalReadingTheme.current
    // **Les deux noms selon le registre**, et non le titre figé du `.md` :
    // allumé, « Genèse 4 » en titre et le nom ONT dessous ; éteint, l'inverse.
    // Demandé par Gloire le 11 décembre 2026 (iOS #608) : le sommaire suivait
    // le registre, l'en-tête non.
    //
    // **L'introduction porte le nom du livre**, et non le titre brut de son
    // fichier (« CHANOKH », en capitales et dans l'ancienne graphie) :
    // « Ḥanokh », en petites capitales. Gloire, 16 décembre 2026 (iOS #725).
    val nomDuLivre = livre?.let { Registre.title(it.ontName(nommage), it.french, francaisRecu) }
    val titre = when {
        nomDuLivre == null -> chapitre.title
        chapitre.n > 0 -> "$nomDuLivre ${chapitre.n}"
        else -> nomDuLivre
    }
    // Le nom du livre en tête est-il son nom ONT, donc de l'hébreu (#705) ?
    val nomEnHebreu = livre != null && !Registre.frenchIsTitle(livre.french, francaisRecu)
    val livreEnHebreu = chapitre.n > 0 && nomEnHebreu
    val second = if (chapitre.n > 0 && livre != null) {
        Registre.subtitle(livre.ontName(nommage), livre.french, livre.glose, francaisRecu)
    } else {
        null
    }
    Column(
        modifier = Modifier.fillMaxWidth().padding(bottom = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        // ## Annoncé comme un titre, et d'un seul tenant
        //
        // TalkBack propose de sauter d'en-tête en en-tête. Sans cette
        // marque, un lecteur non-voyant traverse un chapitre entier
        // linéairement — quatre cents versets pour atteindre l'intertitre
        // suivant. Et le nom et le numéro, posés sur deux lignes depuis
        // iOS #642, se lisent ensemble : « Genèse 4 », pas « Genèse », puis « 4 ».
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.fillMaxWidth().clearAndSetSemantics {
                contentDescription = titre
                heading()
            },
        ) {
            if (chapitre.n > 0 && livre != null) {
                // Le nom du livre selon le registre, puis le numéro en grand
                // (iOS #642, issue #643) : plus de filet sous l'en-tête.
                Text(
                    AnnotatedString(
                        Registre.title(livre.ontName(nommage), livre.french, francaisRecu),
                        if (livreEnHebreu) typo.unitBookHebrew else typo.unitBook,
                    ),
                    textAlign = TextAlign.Center,
                )
                Text(
                    AnnotatedString(chapitre.n.toString(), typo.unitNumber),
                    textAlign = TextAlign.Center,
                    style = LocalTextStyle.current.copy(fontFeatureSettings = "tnum"),
                )
            } else if (nomDuLivre != null) {
                Text(
                    AnnotatedString(
                        nomDuLivre,
                        (if (nomEnHebreu) typo.unitBookHebrew else typo.unitBook).copy(fontFeatureSettings = "smcp"),
                    ),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )
            } else {
                Text(AnnotatedString(titre, typo.display), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
            }
        }
        chapitre.subtitle?.let { sous ->
            Spacer(Modifier.height(6.dp))
            // ## Le pont de navigation, dans ses trois écritures
            //
            // Le nom français, le nom hébreu, et le renvoi biblique — jamais la
            // désignation principale, qui est le titre juste au-dessus.
            //
            // L'hébreu était **absent** côté Android : le sous-titre ne
            // joignait que le français et le renvoi. Or c'est le seul endroit
            // de l'écran où le nom hébreu de l'unité paraît, et le laisser
            // tomber revenait à publier une liseuse de l'ONT qui tait l'hébreu
            // de son titre.
            //
            // Trois écritures, trois fontes : l'italique dit que le français
            // est une glose du nom, Ezra SIL porte le niqqud à sa place — une
            // fonte système le décrocherait de sa consonne —, et les chiffres à
            // chasse fixe alignent le renvoi.
            Text(
                run {
                    // Le second nom est l'hébreu quand le français est en titre.
                    val styleDuSecond = if (livreEnHebreu) {
                        SpanStyle(fontStyle = FontStyle.Italic)
                    } else {
                        // À la taille de la ligne, que le texte qui l'entoure fixe.
                        SpanStyle(fontFamily = ONTFonts.hebreu, fontStyle = FontStyle.Italic, fontWeight = FontWeight.Normal)
                    }
                    sousTitreDuChapitre(
                        nom = second ?: sous.french,
                        styleDuNom = styleDuSecond,
                        hebreu = sous.hebrew,
                        // Le nom hébreu de l'unité est un titre : fonte de l'interface.
                        styleDeLHebreu = SpanStyle(
                            fontFamily = ONTFonts.hebrewFamily(LocalHebreuDInterface.current),
                            fontSize = (typo.size * 0.8f * ONTFonts.hebrewScale(LocalHebreuDInterface.current)).sp,
                        ),
                        reference = sous.reference,
                    )
                },
                fontSize = (typo.size * 0.8f).sp,
                // La même encre que sur iOS : l'encre du corps à 60 %, et non
                // le jeton d'encre douce. Les deux se ressemblent sur le
                // parchemin et divergent sur la nuit.
                color = ONTColors.ink(theme).copy(alpha = 0.6f),
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
private fun BlocDeTexte(
    bloc: Block,
    typo: ONTTypography,
    preferences: ReadingPreferences,
    onTerme: (String) -> Unit,
    /** Le nom propre touché — voir `Inline.Shem`. */
    onShem: (String) -> Unit = {},
    /**
     * Ce qu'on fait d'un renvoi touché — la **cible**, pas le libellé.
     *
     * Il était coloré sans être touchable : la teinte promettait un ailleurs
     * que le doigt n'obtenait pas, et le lecteur croyait avoir mal visé.
     */
    onRenvoi: (String) -> Unit = {},
    /**
     * La **référence biblique** touchée — le nœud entier, pas sa seule cible.
     *
     * Toutes les références répondent, résolues ou non : l'auteur a arbitré que
     * l'apparence ne se scinde pas, et celle qui ne mène nulle part doit dire
     * pourquoi. C'est le nom du livre qu'elle porte qui permet de l'écrire.
     */
    onReference: (Inline.Reference) -> Unit = {},
    selection: Set<Int> = emptySet(),
    onVerset: (Int) -> Unit = {},
    /** L'appui long sur un verset — le verset lui-même, que l'appelant situe. */
    onLongVerse: (Verse) -> Unit = {},
    marque: (Int) -> HighlightColor? = { null },
    /** Où chaque verset se trouve à l'écran, pour la reprise de lecture. */
    suivi: SuiviDeLecture? = null,
) {
    val theme = LocalReadingTheme.current
    // L'interligne est un multiple de la taille du corps, comme sur iOS : un
    // interligne en points absolus ne suivrait pas le curseur d'accessibilité,
    // et le texte se resserrerait à mesure qu'on l'agrandit.
    val interligne = interligne(preferences.lineSpacing).em

    when (bloc) {
        is Block.Heading -> Column(
            Modifier.padding(top = 22.dp, bottom = 8.dp).semantics { heading() },
        ) {
            Text(
                // `##` à la couleur de marque, `###` à l'encre et à 0,85 —
                // dans toutes les pages de lecture, chapitres compris (iOS #756).
                ONTTextRenderer.compose(
                    bloc.nodes, if (bloc.level <= 2) typo.enIntertitre() else typo.enSousTitre(),
                    showGloss = preferences.showGloss,
                    showLevel3 = preferences.showLevel3,
                ),
                style = ONTProse.francaise.copy(lineHeight = interligne),
            )
        }

        is Block.Verses -> Column(
            // L'écart entre deux versets suit le corps **et** le réglage
            // d'interligne, comme sur iOS — `scaledTextSize × lineSpacing`.
            // Figé à 10 dp, il se refermait à mesure qu'on grossissait le
            // texte : à 34 pt, iOS respire de 17 points là où Android en
            // gardait 10, et les versets finissaient par se toucher.
            //
            // Et il suit la taille du texte du système **une fois**, comme le
            // corps : on passe par des `sp`. En `dp`, il n'en suivait aucune,
            // et à fontScale 2 les versets se rapprochaient de moitié par
            // rapport au texte (vérification de parité d'iOS #886, 23/12/26).
            verticalArrangement = Arrangement.spacedBy(
                with(LocalDensity.current) { (preferences.textSize * preferences.lineSpacing).toFloat().sp.toDp() },
            ),
            modifier = Modifier.padding(vertical = 4.dp),
        ) {
            // En prose continue, le bloc réuni ne contient qu'un enchaînement :
            // on le compose d'un seul tenant pour que les lignes se lient.
            val pointille2 = ONTColors.accent(theme).copy(alpha = 0.8f)
            // La teinte de la référence — celle de son propre fragment, pour
            // que le trait et le mot se lisent comme une seule marque.
            val ambre = ONTColors.renvoi(theme)

            // Quand la liste met ce bloc au rebut, ses versets quittent l'écran
            // sans que rien ne le dise : `onGloballyPositioned` cesse simplement
            // de parler. On le dit ici, sinon leurs bornes restent figées dans
            // la fenêtre et le premier verset gagne pour toujours.
            if (suivi != null) {
                DisposableEffect(bloc) {
                    onDispose { suivi.oublier(bloc.verses.map { it.n }) }
                }
            }

            if (preferences.continuous) {
                // Un seul texte pour que les lignes se lient. La désignation et
                // le surlignage y passent par des fragments — voir le rendu.
                var mise by remember { mutableStateOf<TextLayoutResult?>(null) }
                val plages = remember(bloc, selection, preferences) { mutableMapOf<Int, IntRange>() }
                // Où commence chaque verset dans le texte réuni. C'est ce qui
                // permet de lire ses bornes **réelles** dans la mise en page,
                // là où iOS doit les estimer au prorata des signes affichés.
                val ancres = remember(bloc, preferences) { mutableMapOf<Int, Int>() }
                // Où commence chaque verset, **dans l'ordre et sans clé de
                // numéro** : `ancres` se clé par numéro, et deux versets « 1 »
                // s'y écraseraient. L'appui long a besoin du verset lui-même.
                val debuts = remember(bloc, preferences) { mutableListOf<Pair<Int, Verse>>() }
                var hautDuTexte by remember { mutableStateOf(0f) }

                LaunchedEffect(mise, hautDuTexte, suivi) {
                    val pose = mise ?: return@LaunchedEffect
                    val ou = suivi ?: return@LaunchedEffect
                    val dernier = pose.layoutInput.text.length - 1
                    for ((verset, offset) in ancres) {
                        val premiere = pose.getLineForOffset(offset.coerceAtMost(dernier))
                        val derniere = pose.getLineForOffset(
                            (plages[verset]?.last ?: offset).coerceIn(0, dernier),
                        )
                        ou.situer(
                            verset,
                            hautDuTexte + pose.getLineTop(premiere),
                            hautDuTexte + pose.getLineBottom(derniere),
                        )
                    }
                }

                // ## Pourquoi ce texte est mémorisé
                //
                // Il était rebâti à **chaque recomposition**. En prose
                // continue, un bloc est une section entière : des centaines de
                // fragments, chacun avec son style, ses annotations de lien et
                // son fond de surlignage. Reconstruire tout ça pendant un
                // défilement mettait le fil d'interface à 250 ms par image,
                // pour 16 ms cibles — le GPU, lui, était à 4 ms.
                //
                // Les clés sont exactement ce dont le texte dépend. `marques`
                // en fait partie parce qu'un surlignage change les fonds sans
                // changer le bloc : une liste de valeurs comparables suffit à
                // le rendre visible, là où la lambda `marque` ne le serait pas.
                val marques = bloc.verses.map { marque(it.n) }
                // En prose continue, un seul texte porte tous les versets : pas
                // de flou par verset possible, l'estompe se fait par la couleur.
                val focusContinu = LocalFocusDeLecture.current
                val focusEteintOuAllume = focusContinu.verset to (focusContinu.allumage > 0.5f)
                val texte = remember(bloc, typo, preferences, selection, marques, theme, focusEteintOuAllume) {
                    plages.clear()
                    ancres.clear()
                    debuts.clear()
                    androidx.compose.ui.text.buildAnnotatedString {
                    for (verset in bloc.verses) {
                        val debut = length
                        append(
                            ONTTextRenderer.composeVerse(
                                verset, typo,
                                showGloss = preferences.showGloss,
                                showLevel3 = preferences.showLevel3,
                                onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
                                onVerset = onVerset,
                                fond = fondDe(marque(verset.n), theme),
                                estompe = (selection.isNotEmpty() && verset.n !in selection) ||
                                    (focusContinu.verset != null && focusContinu.allumage > 0.5f && verset.n != focusContinu.verset),
                                fondDuTheme = ONTColors.background(theme),
                            ),
                        )
                        // Le corps commence après le numéro : celui-ci est en
                        // exposant, et un pointillé qui le rejoindrait ferait
                        // un décroché à chaque début de verset.
                        plages[verset.n] = (debut + "${verset.n} ".length) until length
                        // L'ancre vise le **numéro**, pas le corps : c'est là
                        // que le verset commence à l'œil.
                        ancres[verset.n] = debut
                        debuts.add(debut to verset)
                        // Une espace pleine entre deux versets, jamais un
                        // retour à la ligne : c'est toute la différence entre
                        // les deux modes.
                        append(" ")
                    }
                    }
                }

                // Le texte et son pointillé sont **deux nœuds de dessin**.
                //
                // Posé sur la chaîne du `Text`, le pointillé partageait son
                // nœud : l'invalider réenregistrait aussi les glyphes, et sur
                // une section haute de plusieurs écrans ça coûtait 48 ms par
                // image en défilant avec une sélection — pour 16 ms de budget.
                // Un `Canvas` frère se redessine seul.
                Box {
                    Text(
                        texte,
                        style = ONTProse.francaise.copy(lineHeight = interligne),
                        onTextLayout = { mise = it },
                        modifier = Modifier
                            // `positionInRoot` et non `boundsInRoot` : le
                            // second **rogne** aux limites visibles, si bien
                            // qu'un bloc à moitié sorti par le haut se déclare
                            // au bord de la fenêtre. Tous ses versets
                            // paraissaient alors visibles, et le plus petit
                            // numéro gagnait — c'est-à-dire celui qu'on venait
                            // justement de quitter.
                            .onGloballyPositioned { hautDuTexte = it.positionInRoot().y }
                            // **L'appui long, en prose continue.** Il n'y a pas
                            // de vue par verset : on lit le signe sous le doigt
                            // dans la mise en page réelle — là où iOS doit
                            // l'estimer au prorata des signes.
                            .longPressAnywhere(texte) { ou ->
                                val pose = mise ?: return@longPressAnywhere
                                val signe = pose.getOffsetForPosition(ou)
                                debuts.lastOrNull { it.first <= signe }?.second?.let(onLongVerse)
                            },
                    )
                    // **Deux pointillés, deux teintes, un seul nœud de dessin.**
                    //
                    // Celui des références est une propriété du texte : il est
                    // là tant que le texte est là, en ambre. Celui de la
                    // désignation est un geste du lecteur, et il va et vient.
                    // Les tracer dans le même `Canvas` leur épargne à tous deux
                    // le nœud du `Text` — c'est ce qui a fait tomber le coût
                    // d'une image de 48 ms à 16 pendant un défilement.
                    val plagesRef = remember(texte) { texte.plagesDeReference() }
                    if (selection.isNotEmpty() || plagesRef.isNotEmpty()) {
                        val aSouligner = selection.mapNotNull { plages[it] }
                        androidx.compose.foundation.Canvas(Modifier.matchParentSize()) {
                            pointilleDesReferences(mise, texte, ambre)
                            pointille(mise, aSouligner, pointille2)
                        }
                    }
                }
            } else {
                for (verset in bloc.verses) {
                    val estompe = selection.isNotEmpty() && verset.n !in selection
                    val designe = verset.n in selection
                    var mise by remember(verset.n) { mutableStateOf<TextLayoutResult?>(null) }
                    val texte = ONTTextRenderer.composeVerse(
                        verset, typo,
                        showGloss = preferences.showGloss,
                        showLevel3 = preferences.showLevel3,
                        onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
                        fond = fondDe(marque(verset.n), theme),
                    )
                    Text(
                        texte,
                        style = ONTProse.francaise.copy(lineHeight = interligne),
                        onTextLayout = { mise = it },
                        modifier = Modifier
                            .onGloballyPositioned { cadre ->
                                // Non rogné — voir la note du mode continu.
                                val haut = cadre.positionInRoot().y
                                suivi?.situer(verset.n, haut, haut + cadre.size.height)
                            }
                            // `Modifier.alpha` et non une couleur : il efface
                            // le verset **entier**, l'or des intraduisibles et
                            // l'encre douce des gloses comprises.
                            .alpha(if (estompe) ONTColors.DIMMED_OPACITY else 1f)
                            .estompeDuFocus(verset.n)
                            // L'ambre d'abord, la désignation ensuite : deux
                            // `drawBehind` chaînés, chacun sa teinte. Un seul
                            // appel ne pourrait pas porter les deux couleurs.
                            .soulignerLesReferences(
                                layout = mise,
                                texte = texte,
                                couleur = ambre,
                            )
                            .soulignerEnPointille(
                                layout = mise,
                                plages = if (designe) {
                                    listOf("${verset.n} ".length until texte.text.length)
                                } else {
                                    emptyList()
                                },
                                couleur = pointille2,
                            )
                            // Le toucher désigne, l'appui long montre la source
                            // — où qu'il tombe dans le verset, liens compris.
                            .longPressAnywhere(verset) { onLongVerse(verset) }
                            .clickable { onVerset(verset.n) },
                    )
                }
            }
        }

        is Block.Paragraph -> Text(
            ONTTextRenderer.compose(
                bloc.nodes, typo,
                showGloss = preferences.showGloss,
                showLevel3 = preferences.showLevel3,
                onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
            ),
            style = ONTProse.francaise.copy(lineHeight = interligne),
            modifier = Modifier.padding(vertical = 6.dp),
        )

        is Block.Quote -> Text(
            ONTTextRenderer.compose(
                bloc.nodes, typo,
                showGloss = preferences.showGloss,
                showLevel3 = preferences.showLevel3,
                onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
            ),
            style = ONTProse.francaise.copy(lineHeight = interligne),
            modifier = Modifier.padding(start = 16.dp, top = 8.dp, bottom = 8.dp),
        )

        is Block.List -> Column(Modifier.padding(vertical = 6.dp)) {
            bloc.items.forEachIndexed { i, item ->
                Text(
                    androidx.compose.ui.text.buildAnnotatedString {
                        append(if (bloc.ordered) "${i + 1}. " else "• ")
                        append(
                            ONTTextRenderer.compose(
                                item, typo,
                                showGloss = preferences.showGloss,
                                showLevel3 = preferences.showLevel3,
                                onTerme = onTerme,
                onShem = onShem,
                onRenvoi = onRenvoi,
                onReference = onReference,
                            ),
                        )
                    },
                    style = ONTProse.francaise.copy(lineHeight = interligne),
                    modifier = Modifier.padding(start = 8.dp, bottom = 4.dp),
                )
            }
        }

        is Block.Table -> Column(Modifier.padding(vertical = 8.dp)) {
            // Un tableau du lexique — rare, et jamais large. On empile les
            // cellules plutôt que d'imposer un défilement horizontal, qui sur
            // téléphone se dispute toujours avec le geste de page.
            for (ligne in bloc.rows) {
                Text(
                    ligne.joinToString("  ·  ") {
                        ONTTextRenderer.compose(
                            it, typo,
                            showGloss = preferences.showGloss,
                            showLevel3 = preferences.showLevel3,
                        ).text
                    },
                    fontSize = (typo.size * 0.9f).sp,
                    color = ONTColors.ink(theme),
                    modifier = Modifier.padding(bottom = 4.dp),
                )
            }
        }

        // Le filet du Ḥurban — **en or**, pas en séparateur gris.
        //
        // Ce n'est pas un trait de mise en page : c'est une césure du texte,
        // qui marque une rupture dans le corpus. Le rendre en gris comme les
        // séparateurs d'interface le faisait passer pour du mobilier.
        //
        // `GoldRule` existait dans le design system depuis le début — il ne
        // servait qu'au catalogue. Le filet le plus discuté du projet était
        // dessiné, disponible, et jamais posé là où il compte.
        Block.Rule -> GoldRule(
            opacite = 0.6f,
            modifier = Modifier.padding(vertical = 18.dp),
        )
    }
}

/**
 * La teinte réelle d'une marque, avec son opacité.
 *
 * Le domaine ne connaît que le nom de la couleur ; la valeur vit dans le design
 * system, ce qui permet de retoucher la palette sans migrer les surlignages
 * déjà enregistrés chez les lecteurs.
 */
private fun fondDe(
    couleur: HighlightColor?,
    theme: com.labibleont.ont.kit.reader.ReadingTheme,
): androidx.compose.ui.graphics.Color? =
    couleur?.let {
        ONTColors.highlight(it, theme).copy(alpha = ONTColors.HIGHLIGHT_OPACITY)
    }

/**
 * Le pied d'unité — version, verrouillage, décisions terminologiques.
 *
 * ## Ce qu'il porte, et pourquoi ce n'est pas du mobilier
 *
 * Les décisions terminologiques sont du **texte éditorial** : elles disent
 * pourquoi tel mot a été rendu ainsi et pas autrement. Un lecteur qui bute sur
 * un choix de traduction y trouve sa raison. Les taire — ce que faisait
 * Android — revient à publier la traduction sans ses attendus.
 *
 * Le filet d'or les annonce, comme sur iOS : ce qui suit n'appartient plus au
 * corpus.
 */
@Composable
private fun PiedDUnite(pied: Footer, typo: ONTTypography, preferences: ReadingPreferences) {
    val theme = LocalReadingTheme.current
    val espace = ontSpacing
    Column(
        modifier = Modifier.fillMaxWidth().padding(top = espace.m),
        verticalArrangement = Arrangement.spacedBy(espace.m),
    ) {
        GoldRule()

        Row(
            horizontalArrangement = Arrangement.spacedBy(espace.xs),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                if (pied.locked) Icons.Filled.Lock else Icons.Filled.Edit,
                contentDescription = null,
                tint = ONTColors.accent(theme),
                modifier = Modifier.size(espace(14)),
            )
            Text(
                buildString {
                    append(stringResource(if (pied.locked) R.string.locked else R.string.to_validate))
                    pied.version?.let { append(" ").append(stringResource(R.string.version_suffix, it)) }
                },
                fontSize = 12.sp,
                color = ONTColors.accent(theme),
            )
        }

        if (pied.notes.isNotEmpty()) {
            SectionCaption(stringResource(R.string.terminology_decisions))
            pied.notes.forEach { note ->
                Text(
                    ONTTextRenderer.compose(
                        aplatir(note),
                        typo,
                        showGloss = preferences.showGloss,
                        showLevel3 = preferences.showLevel3,
                    ),
                    style = ONTProse.francaise.copy(
                        fontSize = (typo.size * 0.82f).sp,
                        color = ONTColors.inkSoft(theme),
                    ),
                )
            }
        }
    }
}

/**
 * Les nœuds d'un bloc de note, à plat.
 *
 * Une note est un bloc comme un autre, mais elle se rend d'une traite : ni
 * titre, ni puces, ni tableau. On en tire donc le texte, et le reste tombe.
 */
private fun aplatir(bloc: Block): List<Inline> = when (bloc) {
    is Block.Paragraph -> bloc.nodes
    is Block.Heading -> bloc.nodes
    is Block.Quote -> bloc.nodes
    // Un retour à la ligne **entre** les entrées, jamais après la dernière.
    //
    // `flatten()` seul les collait bout à bout : « laissé en hébreu*Ruach »
    // au lieu de deux décisions distinctes. Une liste de décisions
    // terminologiques lue d'un seul tenant ne se lit pas — c'est précisément
    // ce qui la rend consultable qui disparaissait.
    is Block.List -> bloc.items.flatMapIndexed { i, item ->
        if (i == 0) item else listOf(Inline.LineBreak) + item
    }
    else -> emptyList()
}

/** L'état du focus d'arrivée, descendu jusqu'aux versets. */
private class FocusDeLecture(val verset: Int?, val allumage: Float, val flou: Boolean)

private val LocalFocusDeLecture = compositionLocalOf { FocusDeLecture(null, 0f, flou = false) }

/**
 * Estompe ce qui n'est pas le verset du focus : 45 % d'opacité, et un flou de
 * 3 dp sur Android 12 et plus. [n] nul : un bloc qui n'est pas un verset.
 */
@Composable
private fun Modifier.estompeDuFocus(n: Int?): Modifier {
    val f = LocalFocusDeLecture.current
    if (f.verset == null || n == f.verset || f.allumage <= 0f) return this
    val a = f.allumage
    val flou = if (f.flou && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Modifier.blur((3f * a).dp) else Modifier
    return this.alpha(1f - 0.55f * a).then(flou)
}

/** Le focus d'arrivée pose le verset au tiers haut de l'écran (iOS #608). */
private const val ANCRE_DU_FOCUS = 0.35f

private const val FRAMES_TO_WAIT_FOR_A_VERSE = 30

/** Le verset choisi, à 39 % de la hauteur : au-dessus de la carte (iOS #769). */
private const val ANCRE_DE_LA_SELECTION = 0.39f

private const val CARD_ROOM_RETURN_MS = 700

/**
 * La part de la place réservée à la carte que le lecteur voit encore, en px.
 *
 * `lastItemEnd` est la fin du dernier élément de la liste, s'il est à l'écran,
 * dans les coordonnées de `LazyListLayoutInfo` ; `null` au milieu d'un
 * chapitre, où rien de cette place n'est visible.
 */
internal fun visibleCardRoom(lastItemEnd: Int?, basePadding: Float, viewportEnd: Int, reserved: Float): Float =
    if (lastItemEnd == null) 0f else (viewportEnd - (lastItemEnd + basePadding)).coerceIn(0f, reserved)

/**
 * Le verset à remonter au-dessus de la carte quand la sélection change, ou
 * `null` si la page ne doit pas bouger.
 *
 * - **Première sélection** : son premier verset. Un lien partagé en désigne
 *   parfois plusieurs d'un coup.
 * - **Revenue à un seul verset** (on a retiré les autres) : celui qui reste, à
 *   la place qu'il aurait eue choisi seul (Gloire, 25/12/26 ; iOS #1032).
 * - **Étendue**, ou réduite à plusieurs : rien, la page ne saute pas sous le
 *   doigt de qui choisit.
 */
internal fun versetARemonter(avant: Set<Int>, apres: Set<Int>): Int? = when {
    apres.isEmpty() -> null
    avant.isEmpty() -> apres.min()
    avant.size > 1 && apres.size == 1 -> apres.single()
    else -> null
}

/**
 * La ligne sous le titre du chapitre : « Bə-řéʾshīth בְּרֵאשִׁית 1:1 — 2:3 ».
 *
 * Le nom hébreu est **isolé** (U+2068 … U+2069). Sans l'isolation, l'algorithme
 * bidi range la plage qui le suit dans le sens de l'hébreu, et « 1:1 — 2:3 » se
 * lisait « 2:3 — 1:1 » (#830). `SousTitreDuChapitreTest` le vérifie par
 * `java.text.Bidi`, sur le texte que cette fonction rend.
 */
internal fun sousTitreDuChapitre(
    nom: String,
    styleDuNom: SpanStyle,
    hebreu: String,
    styleDeLHebreu: SpanStyle,
    reference: String?,
): AnnotatedString = buildAnnotatedString {
    withStyle(styleDuNom) { append(nom) }
    if (hebreu.isNotBlank()) {
        append(" ")
        withStyle(styleDeLHebreu) {
            append("\u2068")
            append(hebreu)
            append("\u2069")
        }
    }
    reference?.let {
        append(" ")
        withStyle(SpanStyle(fontFeatureSettings = "tnum")) { append(it) }
    }
}
