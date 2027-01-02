package com.labibleont.ont.features.recents

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.automirrored.filled.LibraryBooks
import androidx.compose.material.icons.automirrored.outlined.LibraryBooks
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.material3.LocalTextStyle
import androidx.compose.animation.togetherWith
import androidx.compose.animation.fadeOut
import androidx.compose.animation.fadeIn
import androidx.compose.animation.AnimatedContent
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.produceState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.layout.ColumnScope
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.Toast
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Book
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.FilterNone
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Smartphone
import androidx.compose.material.icons.outlined.Book
import androidx.compose.material.icons.outlined.CalendarToday
import androidx.compose.material.icons.outlined.PanTool
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.LocalPinnableContainer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.labibleont.ont.designsystem.components.ONTConnectedChoice
import com.labibleont.ont.designsystem.components.ONTModalSheet
import com.labibleont.ont.designsystem.components.ONTSearchField
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.surfaces.ontScreen
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R
import com.labibleont.ont.features.chuqqot.excerpt
import com.labibleont.ont.features.chuqqot.titreBrut
import com.labibleont.ont.features.reading.READING_LINE_SHARE
import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.zoneDeSaisie
import com.labibleont.ont.kit.corpus.BookNaming
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.corpus.plainText
import com.labibleont.ont.kit.reader.GroupPaging
import com.labibleont.ont.kit.reader.LienPublic
import com.labibleont.ont.kit.reader.Partage
import com.labibleont.ont.kit.reader.ReadingFont
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.ReadingTabGroup
import com.labibleont.ont.kit.reader.ReadingTabOrder
import com.labibleont.ont.kit.reader.RecentsShelf
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.search.SearchEngine
import java.io.File
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

/*
 * Récents à la Safari (iOS #636, issue #629) — R2 : les cartes, les boutons
 * du haut, la sélection sur plusieurs groupes, les épinglés, les groupes.
 *
 * Le code de référence est `RecentsTab.swift` ; les écarts propres à Android
 * sont dits sur place.
 */

/**
 * L'état de l'écran, **hissé** : les boutons du haut vivent dans la barre de
 * l'app (à côté du ☰) sur téléphone, le contenu dans l'onglet. Les deux
 * lisent et écrivent le même état.
 */
@Stable
public class RecentsUi(
    initialShelf: RecentsShelf = RecentsShelf.CORPUS,
    private val keepShelf: (RecentsShelf) -> Unit = {},
) {
    private var chosenShelf by mutableStateOf(initialShelf)

    /**
     * Le côté montré : corpus ou ḥuqqot. En changer vide la sélection, qui
     * garderait sinon des cartes qu'on ne voit plus.
     */
    public var shelf: RecentsShelf
        get() = chosenShelf
        set(value) {
            if (value == chosenShelf) return
            chosenShelf = value
            keepShelf(value)
            if (selection != null) selection = emptySet()
        }

    /** `null` hors sélection ; sinon les onglets choisis — **de tous les groupes**. */
    public var selection: Set<String>? by mutableStateOf(null)
    public var renaming: Boolean by mutableStateOf(false)
    public var renamedName: String by mutableStateOf("")
    public var managingGroups: Boolean by mutableStateOf(false)
    /** Le nom d'un nouveau groupe est demandé ; [movingToNewGroup] y partira. */
    public var namingGroup: Boolean by mutableStateOf(false)
    public var movingToNewGroup: Set<String> by mutableStateOf(emptySet())
    /** « Rechercher dans les onglets » (R4) : la barre des groupes cède au champ. */
    public var searchingTabs: Boolean by mutableStateOf(false)
    public var tabQuery: String by mutableStateOf("")

    /** La hauteur, en pixels, de la barre flottante des groupes : un message se pose au-dessus. */
    public var floatingBarHeight: Int by mutableIntStateOf(0)
        internal set

    /** La page « Nouveau groupe » est à l'écran et attend son nom (#1311). */
    public var creatingGroup: Boolean by mutableStateOf(false)
        internal set

    /**
     * Où l'on était dans chaque grille, par groupe et par côté : revenir à un
     * groupe le rouvre à sa place, pour la séance (iOS #1323).
     */
    private val grids = HashMap<Pair<String, RecentsShelf>, GridMemory>()

    internal fun gridMemory(groupId: String, shelf: RecentsShelf): GridMemory =
        grids.getOrPut(groupId to shelf) { GridMemory() }

    /** L'image de la carte qu'on vient d'ouvrir, tant que sa page n'est pas posée. */
    public var cover: ArrivalCover? by mutableStateOf(null)

    /** Où commence la page de lecture, sous sa barre — relevé par l'app. */
    public var readingTop: Float? = null

    public fun closeTabSearch() {
        searchingTabs = false
        tabQuery = ""
    }

    public fun toggle(tabId: String) {
        val s = selection ?: return
        selection = if (tabId in s) s - tabId else s + tabId
    }
}

@Composable
public fun rememberRecentsUi(): RecentsUi {
    val context = LocalContext.current
    return remember {
        val kept = context.getSharedPreferences("recents", Context.MODE_PRIVATE)
        val shelf = RecentsShelf.entries.firstOrNull { it.name == kept.getString("shelf", null) } ?: RecentsShelf.CORPUS
        RecentsUi(shelf) { kept.edit().putString("shelf", it.name).apply() }
    }
}

/** Les cartes du groupe courant que le sélecteur montre : les gestes « sur toutes » ne touchent qu'elles. */
private fun RecentsUi.shown(model: RecentsModel): List<ReadingTab> = model.current.tabs.filter(shelf::holds)

/** La Bible revient au sommaire quand plus aucune carte du corpus n'est ouverte. */
private fun RecentsModel.hasNoCorpusTab(): Boolean = current.tabs.none(RecentsShelf.CORPUS::holds)

/**
 * **Le titre de Récents dans la grande barre repliable** (refonte #788) : le nom
 * du groupe courant.
 *
 * Il glissait avec sa page, comme les groupes d'onglets de Safari ; l'idiome
 * Pixel est une barre unique dont le titre change en fondu. Toucher le nom d'un
 * groupe nommé le renomme en place, hors sélection ; ✕, dans la barre, annule.
 */
@Composable
public fun RecentsBarTitle(ui: RecentsUi, model: RecentsModel) {
    // La page qu'on nomme porte son propre titre.
    if (ui.creatingGroup) return
    val groupe = model.current
    if (ui.renaming) {
        val focus = remember { FocusRequester() }
        LaunchedEffect(Unit) { focus.requestFocus() }
        OutlinedTextField(
            value = ui.renamedName,
            onValueChange = { ui.renamedName = it },
            placeholder = { Text(stringResource(R.string.group_name)) },
            singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = {
                model.rename(groupe.id, ui.renamedName)
                ui.renaming = false
            }),
            textStyle = LocalTextStyle.current.copy(fontFamily = ONTFonts.display),
            modifier = Modifier.fillMaxWidth().padding(end = 8.dp).zoneDeSaisie().focusRequester(focus),
        )
        return
    }
    val renommable = !groupe.isMain && ui.selection == null
    // Les ressorts du thème Expressive, que « Réduire les animations » coupe.
    val fondu = MaterialTheme.motionScheme.defaultEffectsSpec<Float>()
    AnimatedContent(
        targetState = titreDe(groupe),
        transitionSpec = { fadeIn(fondu) togetherWith fadeOut(fondu) },
        label = "groupTitle",
    ) { titre ->
        Text(
            titre,
            fontFamily = ONTFonts.display,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier
                .then(
                    if (renommable) {
                        Modifier.clickable {
                            ui.renamedName = groupe.name
                            ui.renaming = true
                        }
                    } else {
                        Modifier
                    },
                )
                .semantics { heading() },
        )
    }
}

@Composable
internal fun titreDe(groupe: ReadingTabGroup): String =
    if (groupe.isMain) stringResource(R.string.recents) else groupe.name

/** Ce que les actions ont besoin de savoir du reste de l'app. */
public class RecentsContexte(
    public val livreDe: (String) -> BookOutline?,
    public val chuqqahDe: (String) -> Chuqqah?,
    public val francaisRecu: Boolean,
    /** Le rang canonique des livres, pour « Trier par › Ordre du canon ». */
    public val rangDesLivres: () -> Map<String, Int>,
    /** Le nom des livres choisi par le lecteur (iOS #674). */
    public val nommage: BookNaming = BookNaming.STANDARD,
    /** Les messages brefs, dans une feuille qui recouvre ceux de l'écran (#1123). */
    public val messagesInSheet: @Composable () -> Unit = {},
)

/** « Genèse 1 : 14 » et son lien — la forme copiée et partagée d'iOS. */
private fun reference(tab: ReadingTab, ctx: RecentsContexte): String {
    // Une ḥuqqah n'a ni adresse ni lien : son titre.
    tab.chuqqahId?.let { return ctx.titleOfChuqqah(it) }
    val livre = ctx.livreDe(tab.bookId)
    val nom = livre?.let { Registre.title(it.ontName(ctx.nommage), it.french, ctx.francaisRecu) } ?: tab.bookId
    val verse = tab.verse.takeUnless { livre?.isIntroduction(tab.chapterId) == true }
    val lien = LienPublic.passage(tab.bookId, tab.chapterId, setOfNotNull(verse))
    return Partage.avecLien(listOf(nom, locator(tab, livre)).filter { it.isNotEmpty() }.joinToString(" "), lien)
}

private fun RecentsContexte.titleOfChuqqah(id: String): String = chuqqahDe(id)?.let { titreBrut(it.title) } ?: id

/** « 7 : 17 ». Vide pour une introduction, dont la place ne s'écrit pas. */
internal fun locator(tab: ReadingTab, livre: BookOutline?): String {
    if (livre?.isIntroduction(tab.chapterId) == true) return ""
    val unit = tab.chapterId.removePrefix("${tab.bookId}-")
    return tab.verse?.let { ReferenceStyle.chapterVerse(unit, it.toString()) } ?: unit
}

private fun copier(context: Context, texte: String) {
    val presse = context.getSystemService(ClipboardManager::class.java) ?: return
    presse.setPrimaryClip(ClipData.newPlainText("ONT", texte))
    // Depuis Android 13, le système confirme lui-même la copie (#1102).
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
        Toast.makeText(context, R.string.copied, Toast.LENGTH_SHORT).show()
    }
}

private fun partager(context: Context, texte: String) {
    context.startActivity(
        Intent.createChooser(Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, texte) }, null),
    )
}

private fun tousLesOnglets(model: RecentsModel): List<ReadingTab> = model.tabs.groups.flatMap { it.tabs }

/**
 * Un bouton d'icône de barre, à l'idiome Material (refonte, #788) : nu au
 * repos, rempli pour l'action qui valide ([plein]). Il remplace le rond de
 * verre copié d'iOS.
 */
@Composable
private fun RondDeBarre(description: String, onClick: () -> Unit, plein: Boolean = false, contenu: @Composable () -> Unit) {
    val theme = LocalReadingTheme.current
    if (plein) {
        FilledIconButton(
            onClick = onClick,
            colors = IconButtonDefaults.filledIconButtonColors(
                containerColor = ONTColors.accent(theme),
                contentColor = ONTColors.screenBackground(theme),
            ),
            modifier = Modifier.semantics { contentDescription = description },
        ) { contenu() }
    } else {
        IconButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = description }) { contenu() }
    }
}

/**
 * Les actions d'une barre, côte à côte, **sans** la capsule de verre d'iOS :
 * sur un Pixel, les actions du haut sont des icônes nues.
 */
@Composable
private fun CapsuleDeBarre(contenu: @Composable RowScope.() -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, content = contenu)
}

/**
 * Les boutons du haut, flottants (iOS #636, point 2) :
 * - au repos, la capsule [… ] (la loupe viendra avec la recherche, R4) ;
 * - en sélection, la capsule « Fermer · Déplacer · … » puis le rond ✓ ;
 * - en renommage, le rond ✓ qui valide.
 */
@Composable
public fun RecentsActions(ui: RecentsUi, model: RecentsModel, ctx: RecentsContexte, onRemiseAuSommaire: () -> Unit) {
    val theme = LocalReadingTheme.current
    val contexte = LocalContext.current
    val encre = ONTColors.brandInk(theme)
    val selection = ui.selection
    // En recherche, les boutons du haut s'en vont : flous et remontés, en
    // 0,12 s ; ils reviennent avec un léger rebond (iOS).
    val parti by animateFloatAsState(
        if (ui.searchingTabs) 1f else 0f,
        if (ui.searchingTabs) tween(120) else spring(dampingRatio = 0.85f, stiffness = 440f),
        label = "boutons-du-haut",
    )
    Row(
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .graphicsLayer {
                translationY = -120.dp.toPx() * parti
                alpha = 1f - parti
            }
            .blur(16.dp * parti),
    ) {
        when {
            ui.renaming -> RondDeBarre(stringResource(R.string.ok), onClick = {
                model.rename(model.current.id, ui.renamedName)
                ui.renaming = false
            }, plein = true) { Icon(Icons.Filled.Check, null) }

            selection != null -> {
                val vide = selection.isEmpty()
                CapsuleDeBarre {
                    TextButton(
                        onClick = {
                            model.close(selection)
                            ui.selection = null
                            if (model.hasNoCorpusTab()) onRemiseAuSommaire()
                        },
                        enabled = !vide,
                    ) { Text(stringResource(R.string.close), color = encre.copy(alpha = if (vide) 0.35f else 1f)) }
                    var deplacer by remember { mutableStateOf(false) }
                    Box {
                        TextButton(onClick = { deplacer = true }, enabled = !vide) {
                            Text(stringResource(R.string.move), color = encre.copy(alpha = if (vide) 0.35f else 1f))
                        }
                        MenuDeplacer(deplacer, { deplacer = false }, selection, ui, model)
                    }
                    var options by remember { mutableStateOf(false) }
                    Box {
                        IconButton(onClick = { options = true }, enabled = !vide) {
                            Icon(Icons.Filled.MoreVert, stringResource(R.string.options), tint = encre.copy(alpha = if (vide) 0.35f else 1f))
                        }
                        DropdownMenu(expanded = options, onDismissRequest = { options = false }) {
                            val epingles = tousLesOnglets(model).filter { it.id in selection }.all { it.isPinned }
                            DropdownMenuItem(
                                text = { Text(stringResource(if (epingles) R.string.unpin else R.string.pin)) },
                                leadingIcon = { Icon(if (epingles) Icons.Outlined.PushPin else Icons.Filled.PushPin, null) },
                                onClick = { options = false; selection.forEach { model.setPinned(it, !epingles) } },
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.copy_references)) },
                                leadingIcon = { Icon(Icons.Filled.Link, null) },
                                onClick = {
                                    options = false
                                    copier(contexte, tousLesOnglets(model).filter { it.id in selection }.joinToString("\n\n") { reference(it, ctx) })
                                },
                            )
                        }
                    }
                }
                RondDeBarre(stringResource(R.string.done), onClick = { ui.selection = null }, plein = true) {
                    Icon(Icons.Filled.Check, null)
                }
            }

            else -> {
                var options by remember { mutableStateOf(false) }
                CapsuleDeBarre {
                    // La loupe : « Rechercher dans les onglets » (R4). Rien à
                    // chercher dans un groupe vide.
                    val chercher = stringResource(R.string.search_in_tabs)
                    val vide = ui.shown(model).isEmpty()
                    Box(
                        Modifier
                            .size(width = 52.dp, height = 44.dp)
                            .clickable(enabled = !vide) { ui.searchingTabs = true }
                            .semantics { contentDescription = chercher },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Filled.Search, null, tint = encre.copy(alpha = if (vide) 0.35f else 1f))
                    }
                    // Toute la capsule répond, pas seulement l'icône (iOS #640).
                    val libelle = stringResource(R.string.options)
                    Box(
                        Modifier
                            .size(width = 52.dp, height = 44.dp)
                            .clickable { options = true }
                            .semantics { contentDescription = libelle },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Filled.MoreVert, null, tint = encre)
                        MenuOptions(options, { options = false }, ui, model, ctx)
                    }
                }
            }
        }
    }
}

/** « … » au repos : Gérer les groupes, Sélectionner ; Renommer, Partager, Trier par, Copier les références. */
@Composable
private fun MenuOptions(ouvert: Boolean, fermer: () -> Unit, ui: RecentsUi, model: RecentsModel, ctx: RecentsContexte) {
    val contexte = LocalContext.current
    val tous = ui.shown(model)
    var tri by remember { mutableStateOf(false) }
    DropdownMenu(expanded = ouvert && !tri, onDismissRequest = fermer) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.manage_groups)) },
            leadingIcon = { Icon(Icons.Filled.FilterNone, null) },
            onClick = { fermer(); ui.managingGroups = true },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.select_tabs)) },
            leadingIcon = { Icon(Icons.Outlined.CheckCircle, null) },
            enabled = tous.isNotEmpty(),
            onClick = { fermer(); ui.selection = emptySet() },
        )
        HorizontalDivider()
        if (!model.current.isMain) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.rename_group)) },
                leadingIcon = { Icon(Icons.Filled.Edit, null) },
                onClick = {
                    fermer()
                    ui.renamedName = model.current.name
                    ui.renaming = true
                },
            )
        }
        DropdownMenuItem(
            text = { Text(stringResource(R.string.share)) },
            leadingIcon = { Icon(Icons.Filled.Share, null) },
            enabled = tous.isNotEmpty(),
            onClick = { fermer(); partager(contexte, tous.joinToString("\n\n") { reference(it, ctx) }) },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_by)) },
            leadingIcon = { Icon(Icons.AutoMirrored.Filled.Sort, null) },
            enabled = tous.size >= 2,
            onClick = { tri = true },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.copy_references)) },
            leadingIcon = { Icon(Icons.Filled.ContentCopy, null) },
            enabled = tous.isNotEmpty(),
            onClick = { fermer(); copier(contexte, tous.joinToString("\n\n") { reference(it, ctx) }) },
        )
    }
    // « Trier par › » : le sous-menu d'iOS, en second menu sur Android.
    MenuTri(ouvert && tri, model) { tri = false; fermer() }
}

/** « Trier par › », le même dans les deux menus. La coche dit le tri que le groupe garde (#1270). */
@Composable
private fun MenuTri(ouvert: Boolean, model: RecentsModel, fermer: () -> Unit) {
    val choices = listOf(
        Triple(ReadingTabOrder.LAST_OPENED, R.string.last_opened, Icons.Outlined.Schedule),
        Triple(ReadingTabOrder.DATE_ADDED, R.string.date_added, Icons.Outlined.CalendarToday),
        Triple(ReadingTabOrder.CANON, R.string.canon_order, Icons.Outlined.Book),
        Triple(ReadingTabOrder.MANUAL, R.string.manual_order, Icons.Outlined.PanTool),
    )
    DropdownMenu(expanded = ouvert, onDismissRequest = fermer) {
        for ((order, label, icon) in choices) {
            val kept = model.current.order == order
            DropdownMenuItem(
                text = { Text(stringResource(label)) },
                leadingIcon = { Icon(icon, null) },
                trailingIcon = if (kept) { { Icon(Icons.Filled.Check, null) } } else null,
                modifier = Modifier.semantics { selected = kept },
                onClick = { fermer(); model.arrange(order) },
            )
        }
    }
}

/** « Déplacer vers… » : tous les groupes, coché celui qui tient déjà toute la sélection, puis « Nouveau groupe… ». */
@Composable
private fun MenuDeplacer(ouvert: Boolean, fermer: () -> Unit, ids: Set<String>, ui: RecentsUi, model: RecentsModel) {
    DropdownMenu(expanded = ouvert, onDismissRequest = fermer) {
        Text(
            stringResource(R.string.move_to_ellipsis),
            fontSize = 13.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
        )
        for (g in model.tabs.groups) {
            val tient = g.tabs.map { it.id }.containsAll(ids)
            DropdownMenuItem(
                text = { Text(titreDe(g)) },
                leadingIcon = { Icon(if (tient) Icons.Filled.Check else Icons.Filled.FilterNone, null) },
                enabled = !tient,
                onClick = {
                    fermer()
                    model.move(ids, g.id)
                    ui.selection = null
                },
            )
        }
        DropdownMenuItem(
            text = { Text(stringResource(R.string.new_group_ellipsis)) },
            leadingIcon = { Icon(Icons.Filled.Add, null) },
            onClick = {
                fermer()
                ui.movingToNewGroup = ids
                ui.namingGroup = true
            },
        )
    }
}

/**
 * Récents — les onglets de lecture, en miniatures de page (iOS #636).
 *
 * Une grille dans l'ordre que le groupe garde, les épinglés en pastilles au-dessus, la
 * carte « + » hors sélection. Toucher une carte : la surface couleur de page
 * grandit jusqu'à l'écran, puis la Bible s'ouvre sur le passage, avec le focus.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
public fun RecentsTab(
    ui: RecentsUi,
    model: RecentsModel,
    ctx: RecentsContexte,
    /** L'unité d'une carte, pour sa page — `null` tant qu'elle n'est pas lue. */
    uniteDe: (ReadingTab) -> Chapter?,
    /** Les réglages de lecture : la photo d'une carte est la page telle qu'on la lit. */
    preferences: ReadingPreferences,
    /** Le filtre du champ de l'onglet (en attendant la recherche dans les onglets, R4). */
    filtre: String,
    onFiltre: (String) -> Unit,
    onOuvrir: (ReadingTab) -> Unit,
    /** « Mettre en lecture » : la Bible se prépare sur l'onglet, sans quitter Récents. */
    onPreparer: (ReadingTab) -> Unit,
    onNouvelOnglet: () -> Unit,
    /** « Terminé » sans onglet actif : la Bible, à son sommaire. */
    onBible: () -> Unit,
    /** Côté Ḥuqqot, « + » ouvre leur liste et « Terminé » rend leur onglet tel quel. */
    onHuqqot: (showList: Boolean) -> Unit,
    /** Plus aucun onglet dans le groupe : la Bible revient au sommaire. */
    onRemiseAuSommaire: () -> Unit,
    /** « Compte », depuis la feuille des groupes. */
    onCompte: () -> Unit,
    /** Vrai quand les boutons du haut sont dans la barre de l'app (téléphone). */
    mouvementReduit: Boolean,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    val portee = rememberCoroutineScope()
    val selection = ui.selection
    val groupes = model.tabs.groups
    val indexCourant = groupes.indexOfFirst { it.id == model.current.id }.coerceAtLeast(0)
    val cadresDePage = remember { mutableStateMapOf<String, Rect>() }
    val cadresDeGrille = remember { mutableStateMapOf<String, Rect>() }
    val bookRank = ctx.rangDesLivres()
    LaunchedEffect(bookRank) { model.bookRank = bookRank }
    // La position fractionnaire des pages : la barre la tire pendant un
    // défilement ; sinon elle rejoint le groupe courant sur le ressort des pages.
    val position = remember { Animatable(indexCourant.toFloat()) }
    var defilement by remember { mutableStateOf(false) }
    // Quitter Récents referme la recherche : elle n'a de sens que sous les yeux.
    DisposableEffect(Unit) {
        onDispose {
            ui.closeTabSearch()
            ui.creatingGroup = false
        }
    }
    // Le rang vers lequel une page lâchée vole encore : le doigt peut la rattraper.
    val flight = remember { PageFlight() }
    // Lu hors composition : un geste ne recompose aucune carte. L'index et le
    // geste sont lus ensemble, sans quoi la page repartait un instant en arrière
    // entre le choix du groupe et la recomposition.
    LaunchedEffect(model) {
        snapshotFlow { model.tabs.groups.indexOfFirst { it.id == model.current.id }.coerceAtLeast(0) to defilement }
            .collectLatest { (index, moving) ->
                if (!moving) position.animateTo(index.toFloat(), if (mouvementReduit) snap() else RESSORT_DES_PAGES)
            }
    }
    // ## Derrière le dernier groupe, le prochain (iOS #1305, #1311)
    val attraction = remember { Animatable(0f) }
    var attracted by remember { mutableStateOf(false) }
    var createdName by remember { mutableStateOf("") }
    val drag = remember { PageDrag() }
    fun lastRank(): Int = model.tabs.groups.size - 1
    fun pull(): Float = (position.value - lastRank()).coerceIn(0f, 1f)
    /** Où l'on voit la page : attirée, elle finit de partir sans le doigt. */
    fun shownPosition(): Float {
        val pull = pull()
        return position.value + if (pull > 0f) (1f - pull) * attraction.value else 0f
    }
    LaunchedEffect(model) {
        snapshotFlow { GroupPaging.isAttracted(pull(), attracted) }.collectLatest { caught ->
            attracted = caught
            val target = if (caught) 1f else 0f
            if (mouvementReduit) {
                attraction.snapTo(target)
            } else {
                attraction.animateTo(target, spring(dampingRatio = 1f, stiffness = ATTRACTION_STIFFNESS))
            }
        }
    }
    // Un tic sous le doigt quand le groupe le plus proche change (iOS).
    val haptics = LocalHapticFeedback.current
    LaunchedEffect(model) {
        snapshotFlow {
            if (position.value > lastRank()) lastRank() + (if (attracted) 1 else 0) else position.value.roundToInt()
        }.drop(1).collect { if (drag.held) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick) }
    }

    /** La page se pose, **puis** le groupe courant change — ou le neuf se nomme. */
    fun settle(target: Int, velocity: Float) {
        flight.target = target
        defilement = true
        val creates = target == model.tabs.groups.size
        portee.launch {
            val spec: AnimationSpec<Float> = if (mouvementReduit) {
                snap()
            } else {
                spring(
                    dampingRatio = 1f,
                    stiffness = if (creates) CREATION_STIFFNESS else SETTLE_STIFFNESS,
                    visibilityThreshold = 0.0008f,
                )
            }
            position.animateTo(target.toFloat(), spec, velocity)
            flight.target = null
            if (creates) {
                // Rien n'est créé tant que le nom n'est pas validé : la page
                // reste tenue là.
                ui.creatingGroup = true
            } else {
                model.tabs.groups.getOrNull(target)?.let { if (it.id != model.current.id) model.select(it.id) }
                defilement = false
            }
        }
    }

    /** Le doigt prend la page, là où elle est. */
    fun grab() {
        portee.launch { position.stop() }
        drag.at = position.value
        drag.heading = flight.target ?: drag.at.roundToInt()
        // Un grand geste parti d'un autre groupe s'arrête au dernier.
        drag.creates = ui.selection == null && drag.heading >= lastRank()
        drag.held = true
        flight.target = null
        defilement = true
    }

    fun move(pages: Float) {
        drag.at = (drag.at + pages).coerceIn(0f, (lastRank() + if (drag.creates) 1 else 0).toFloat())
        val target = drag.at
        portee.launch { position.snapTo(target) }
    }

    fun release(velocity: Float) {
        drag.held = false
        val landing = GroupPaging.landing(
            drag.heading, drag.at, velocity, model.tabs.groups.size, isAttracted = attracted, canCreate = drag.creates,
        )
        settle(landing, velocity)
    }

    val defaultGroupName = stringResource(R.string.new_group)
    fun createNamedGroup() {
        // Le groupe naît là où est sa page : le neuf est le dernier.
        model.addGroup(createdName.ifBlank { defaultGroupName }, emptySet(), andOpen = true)
        createdName = ""
        ui.creatingGroup = false
        defilement = false
    }

    fun cancelCreatingGroup() {
        createdName = ""
        ui.creatingGroup = false
        settle(model.tabs.groups.indexOfFirst { it.id == model.current.id }.coerceAtLeast(0), 0f)
    }
    BackHandler(enabled = ui.creatingGroup) { cancelCreatingGroup() }

    // **La lecture suit le groupe courant** (iOS e4a049d3) : en changer, c'est
    // préparer la Bible sur son onglet actif — ou, s'il est vide, la ramener
    // au sommaire. On reste dans Récents ; la Bible le montrera au retour.
    // Pas à l'arrivée dans Récents : seul un changement compte.
    var groupeVu by remember { mutableStateOf(model.current.id) }
    LaunchedEffect(model.current.id) {
        if (model.current.id == groupeVu) return@LaunchedEffect
        groupeVu = model.current.id
        val actif = model.current.activeTab
        if (actif != null) onPreparer(actif) else onRemiseAuSommaire()
    }

    // « Mettre en lecture » : l'onglet devient l'actif, et la Bible se prépare
    // dessus, 0,4 s après la fermeture du menu — le liseré glisse alors seul.
    fun mettreEnLecture(tab: ReadingTab) {
        portee.launch {
            if (!mouvementReduit) delay(400)
            model.activate(tab.id)
            onPreparer(tab)
        }
    }

    val shelf = ui.shelf
    // La carte en lecture de chaque groupe, corpus et ḥuqqot.
    val actifs = groupes.flatMap { g -> RecentsShelf.entries.mapNotNull { it.tabInReading(g)?.id } }.toSet()

    val cadres = remember { mutableStateMapOf<String, Rect>() }
    var ouverture by remember { mutableStateOf<Opening?>(null) }
    val context = LocalContext.current
    val statusBar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val pictures = remember { CardPictures(File(context.cacheDir, "RecentCards")) }
    // Les cartes fermées depuis la dernière visite laissent leur photo.
    LaunchedEffect(model.tabs) { pictures.forget(groupes.flatMap { g -> g.tabs.map { it.id } }.toSet()) }

    // ## Le glisser-déposer des cartes (iOS `beginDragging`, `moveHeldCard`,
    // `autoscrollIfNeeded`, `dropHeldCard`).
    val densite = LocalDensity.current
    val glisser = remember { GlisserDeCarte() }
    val retour = remember { Animatable(Offset.Zero, Offset.VectorConverter) }
    // Lus pendant le geste seulement, jamais à la composition : de simples tables.
    val faces = remember { HashMap<String, Rect>() }
    val etatsDeGrille = remember { HashMap<String, LazyGridState>() }
    val fenetresDeGrille = remember { HashMap<String, Rect>() }

    fun saisir(tab: ReadingTab, doigt: Offset, face: Rect) {
        glisser.geste += 1
        glisser.tenue = tab.id
        glisser.lachee = false
        glisser.titreRevenu = false
        glisser.doigt = doigt
        glisser.prise = face.center - doigt
        glisser.taille = face.size
        glisser.echangeA = 0L
    }

    /**
     * **La case la plus proche de la vignette lui revient** : dès que son centre
     * est plus près d'une autre case que de la sienne, la carte qui s'y trouve
     * lui cède sa place. La vignette, pas le doigt : on saisit rarement une
     * carte par son centre (iOS, vidéo de Gloire du 11/12/26). Un échange au
     * plus toutes les 250 ms : les cadres bougent pendant l'échange, et deux
     * cartes se renverraient la place.
     */
    fun deplacerLaTenue() {
        val tenue = glisser.tenue ?: return
        if (glisser.lachee) return
        val maintenant = System.nanoTime()
        if (maintenant - glisser.echangeA < 250_000_000L) return
        val centre = glisser.doigt + glisser.prise
        val onglets = model.current.tabs
        val proche = onglets.filter { !it.isPinned && ui.shelf.holds(it) }
            .minByOrNull { t -> faces[t.id]?.let { (it.center - centre).getDistance() } ?: Float.MAX_VALUE }
            ?: return
        if (proche.id == tenue || faces[proche.id] == null) return
        glisser.echangeA = maintenant
        model.move(tenue, onglets.indexOfFirst { it.id == proche.id })
    }

    fun deplacer(doigt: Offset) {
        glisser.doigt = doigt
        deplacerLaTenue()
    }

    /**
     * **Le doigt lâche.** La vignette rejoint sa case en 0,3 s ; le titre
     * n'attend pas qu'elle ait fini : il revient 250 ms après le lâcher, comme
     * chez Safari.
     */
    fun lacher() {
        val id = glisser.tenue ?: return
        val geste = glisser.geste
        glisser.lachee = true
        portee.launch {
            if (!mouvementReduit) delay(250)
            if (glisser.geste == geste) glisser.titreRevenu = true
        }
        portee.launch {
            retour.snapTo(glisser.doigt + glisser.prise)
            val cible = faces[id]?.center
            if (cible != null && !mouvementReduit) retour.animateTo(cible, spring(dampingRatio = 1f, stiffness = RAIDEUR_D_ECHANGE))
            if (glisser.geste == geste) {
                glisser.tenue = null
                glisser.lachee = false
            }
        }
    }

    /**
     * La vitesse que le doigt demande, en px/s : négative vers le haut, nulle
     * hors des bords. **Quadratique** : lente à l'entrée de la bande de 72 dp,
     * elle monte à 1 200 dp/s contre le bord.
     */
    fun vitesseAuBord(): Float {
        val fenetre = fenetresDeGrille[model.current.id] ?: return 0f
        val y = glisser.doigt.y
        val zone = with(densite) { 72.dp.toPx() }
        val auPlusVite = with(densite) { 1200.dp.toPx() }
        if (y < fenetre.top + zone) {
            val p = min(1f, (fenetre.top + zone - y) / zone)
            return -auPlusVite * p * p
        }
        if (y > fenetre.bottom - zone) {
            val p = min(1f, (y - (fenetre.bottom - zone)) / zone)
            return auPlusVite * p * p
        }
        return 0f
    }

    // L'autoscroll : une boucle par geste, image par image, tant que la carte
    // est tenue. Les cartes glissent sous un doigt immobile : l'échange suit.
    // Il est retenté à chaque image, défilement ou non : un échange retenu par
    // les 250 ms, ou la grille arrivée en butée, ne doit pas attendre que le
    // doigt bouge.
    LaunchedEffect(glisser.tenue, glisser.lachee) {
        if (glisser.tenue == null || glisser.lachee) return@LaunchedEffect
        var avant = withFrameNanos { it }
        while (true) {
            val maintenant = withFrameNanos { it }
            val vitesse = vitesseAuBord()
            val etat = etatsDeGrille[model.current.id]
            if (vitesse != 0f && etat != null) etat.dispatchRawDelta(vitesse * (maintenant - avant) / 1e9f)
            deplacerLaTenue()
            avant = maintenant
        }
    }
    var fantome by remember { mutableStateOf<Fantome?>(null) }

    fun entrer(cle: String, atterrir: () -> Unit) {
        val depuis = cadres[cle]
        if (mouvementReduit || depuis == null) {
            atterrir()
            return
        }
        // La carte qui s'ouvre fait grandir sa propre image, jusqu'à la place
        // qu'elle aura sur la page de lecture : sa barre est plus basse que
        // celle de Récents, et la ligne de lecture ne monte qu'en partie.
        val picture = pictures.fullSize(cle)
        val screen = cadres["ecran"]
        val readingTop = ui.readingTop ?: with(densite) { statusBar.toPx() + 64.dp.toPx() }
        val shift = if (picture == null || screen == null) {
            0f
        } else {
            (readingTop - screen.top) * if (picture.headroomShare == 0f) 1f else 1f - READING_LINE_SHARE
        }
        val tab = model.current.tabs.firstOrNull { it.id == cle }
        ouverture = Opening(depuis, picture, shift) {
            if (picture != null && screen != null && tab != null) {
                ui.cover = ArrivalCover(
                    picture, screen.left, screen.top + shift, screen.width,
                    chapterId = tab.chapterId.takeIf { tab.chuqqahId == null },
                    chuqqahId = tab.chuqqahId,
                )
            }
            atterrir()
        }
    }

    fun toucher(tab: ReadingTab) {
        if (ui.selection != null) {
            ui.toggle(tab.id)
            return
        }
        entrer(tab.id) {
            model.activate(tab.id)
            onOuvrir(tab)
        }
    }

    fun fermer(ids: Set<String>) {
        if (ids.size == 1) model.close(ids.first()) else model.close(ids)
        if (model.hasNoCorpusTab()) onRemiseAuSommaire()
    }

    fun newTab() {
        if (ui.shelf == RecentsShelf.CHUQQOT) onHuqqot(true) else onNouvelOnglet()
    }

    /** « Terminé » : retour à l'onglet actif du groupe, sinon à la Bible ; côté Ḥuqqot, à leur onglet. */
    fun retourALaLecture() {
        if (ui.shelf == RecentsShelf.CHUQQOT) {
            onHuqqot(false)
            return
        }
        val actif = model.current.activeTab
        if (actif != null) toucher(actif) else onBible()
    }

    /**
     * La page d'un groupe : son titre (qui glisse avec elle, comme dans
     * Safari), le champ, les épinglés et la grille, et son propre liseré.
     */
    @Composable
    fun Page(groupe: ReadingTabGroup) {
        val estCourant = groupe.id == model.current.id
        // Le champ de la recherche dans les onglets prend le pas sur le filtre
        // de l'onglet ; on cherche par tous les noms du livre, comme iOS
        // (`searchableNames`) : ONT, français, pont, nom court.
        val requete = SearchEngine.foldQuery((if (ui.searchingTabs) ui.tabQuery else filtre).trim())
        val shelved = groupe.tabs.filter(shelf::holds)
        val visibles = shelved.filter { tab ->
            if (requete.isEmpty()) return@filter true
            tab.chuqqahId?.let { return@filter SearchEngine.fold(ctx.titleOfChuqqah(it)).contains(requete) }
            val livre = ctx.livreDe(tab.bookId) ?: return@filter true
            listOfNotNull(livre.title, livre.ontName(ctx.nommage), livre.french, Registre.bridge(livre.french), livre.short)
                .any { SearchEngine.fold(it).contains(requete) }
        }
        val epingles = visibles.filter { it.isPinned }
        val grille = visibles.filter { !it.isPinned }
        val repere = remember { RepereDePage() }
        // Posé, le liseré appartient à sa carte ; ailleurs, la page le porte.
        val restingOutline = remember { mutableStateOf<String?>(null) }
        val memory = ui.gridMemory(groupe.id, shelf)
        val etatDeGrille = memory.state
        SideEffect { etatsDeGrille[groupe.id] = etatDeGrille }
        // **Un tri choisi, ou une carte passée en tête, se voit depuis le haut.**
        // La grille reste sinon accrochée à son ancienne première carte, et les
        // nouvelles sont au-dessus, hors champ.
        val firstId = grille.firstOrNull()?.id
        LaunchedEffect(shelf, groupe.order, firstId) {
            // Ce qu'on avait vu survit à la page : une carte passée en tête
            // pendant qu'on lisait se voit encore depuis le haut.
            val (seenOrder, seenFirstId) = memory.seen ?: (groupe.order to firstId)
            memory.seen = groupe.order to firstId
            val chosen = groupe.order != seenOrder
            val reopened = groupe.order == ReadingTabOrder.LAST_OPENED && firstId != seenFirstId
            // Pas pendant qu'on porte une carte : la grille partirait sous le doigt.
            if ((chosen || reopened) && groupe.order != ReadingTabOrder.MANUAL && glisser.tenue == null) {
                etatDeGrille.scrollToItem(0)
            }
        }
        // La rangée des épinglés arrive au-dessus de la première carte : la
        // grille, accrochée à celle-ci, la laisserait hors champ.
        LaunchedEffect(shelf, epingles.isNotEmpty()) {
            // Seulement quand la rangée paraît ou part, pas à chaque retour.
            val changed = memory.hadPinned != null && memory.hadPinned != epingles.isNotEmpty()
            memory.hadPinned = epingles.isNotEmpty()
            if (changed && etatDeGrille.firstVisibleItemIndex <= 1 && glisser.tenue == null) etatDeGrille.scrollToItem(0)
        }
        // Un ordre filtré ou en sélection ne se réarrange pas (iOS `canReorder`).
        val peutGlisser = estCourant && selection == null && !ui.searchingTabs && filtre.isBlank()
        CompositionLocalProvider(LocalRepereDePage provides repere) {
        Box(Modifier.fillMaxSize().onPlaced { repere.coordonnees = it }) {
            Column(Modifier.fillMaxSize()) {
                // Le titre du groupe vit dans la grande barre repliable de la
                // racine (`RecentsBarTitle`, refonte #788), et non plus dans la
                // page qui glisse.
                // Le sélecteur reste hors de la grille : le titre se replie
                // dans la barre, lui s'arrête dessous (iOS #1294).
                val cardsToShow = stringResource(R.string.cards_to_show)
                ONTConnectedChoice(
                    options = RecentsShelf.entries,
                    selected = shelf,
                    onSelect = { ui.shelf = it },
                    label = { stringResource(if (it == RecentsShelf.CORPUS) R.string.corpus else R.string.tab_huqqot) },
                    modifier = Modifier
                        .padding(horizontal = 16.dp)
                        .semantics { contentDescription = cardsToShow },
                )
                ONTSearchField(
                value = filtre,
                onValueChange = onFiltre,
                placeholder = stringResource(R.string.search),
                effacer = stringResource(R.string.clear),
                modifier = Modifier.zoneDeSaisie().fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
            )

                LazyVerticalGrid(
                    state = etatDeGrille,
                    columns = GridCells.Adaptive(150.dp),
                    // L'écart du titre à la grille : 17 sp, à l'échelle du grand titre.
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = with(LocalDensity.current) { 17.sp.toDp() }, bottom = 16.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                    modifier = Modifier.weight(1f).onGloballyPositioned { c ->
                        repere.coordonnees?.takeIf { it.isAttached }?.let { cadresDeGrille[groupe.id] = it.localBoundingBoxOf(c) }
                        fenetresDeGrille[groupe.id] = c.boundsInRoot()
                    },
                ) {
                    // ## Les épinglés, en pastilles, au-dessus des cartes : ils
                    // défilent avec elles, seul le sélecteur reste (iOS #1294).
                    if (epingles.isNotEmpty()) {
                        item(key = "pinned", span = { GridItemSpan(maxLineSpan) }) {
                            LazyRow(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                items(epingles, key = { it.id }) { tab ->
                                    PastilleEpinglee(
                                        tab = tab,
                                        livre = ctx.livreDe(tab.bookId),
                                        chuqqah = tab.chuqqahId?.let(ctx.chuqqahDe),
                                        choisie = selection?.contains(tab.id),
                                        active = selection == null && tab.id == shelf.tabInReading(groupe)?.id,
                                        onCadre = { cadres[tab.id] = it },
                                        onClick = { toucher(tab) },
                                        menu = { ouvert, fermerMenu ->
                                            MenuDeCarte(ouvert, fermerMenu, tab, tab.id in actifs, { mettreEnLecture(tab) }, ui, model, ctx) { fermer(setOf(tab.id)) }
                                        },
                                    )
                                }
                            }
                        }
                    }
                    itemsIndexed(grille, key = { _, tab -> tab.id }) { rang, tab ->
                        // Les cartes qui cèdent leur place glissent en 0,3 s, sans
                        // dépassement ; celles qui restent se resserrent de même.
                        Box(
                            if (mouvementReduit) {
                                Modifier
                            } else {
                                Modifier.animateItem(
                                    fadeInSpec = null,
                                    fadeOutSpec = null,
                                    placementSpec = spring(dampingRatio = 1f, stiffness = RAIDEUR_D_ECHANGE, visibilityThreshold = IntOffset.VisibilityThreshold),
                                )
                            },
                        ) {
                        Apparition(rang, mouvementReduit) {
                            Carte(
                                tab = tab,
                                livre = ctx.livreDe(tab.bookId),
                                chuqqah = tab.chuqqahId?.let(ctx.chuqqahDe),
                                unite = uniteDe(tab),
                                pictures = pictures,
                                francaisRecu = ctx.francaisRecu,
                                // En sélection, le repère de l'onglet actif disparaît.
                                active = selection == null && tab.id in actifs,
                                choisie = selection?.contains(tab.id),
                                outlined = selection == null && tab.id == restingOutline.value,
                                onCadre = { cadres[tab.id] = it },
                                onCadreDePage = { cadresDePage[tab.id] = it },
                                onOuvrir = { toucher(tab) },
                                onFermer = { fermer(setOf(tab.id)) },
                                onPartir = { cadre, decalage ->
                                    // Retirée du modèle tout de suite, une copie s'anime à
                                    // part (le piège de Pinkha).
                                    fantome = Fantome(tab, cadre, decalage)
                                    fermer(setOf(tab.id))
                                },
                                menu = { ouvert, fermerMenu ->
                                    MenuDeCarte(ouvert, fermerMenu, tab, tab.id in actifs, { mettreEnLecture(tab) }, ui, model, ctx) { fermer(setOf(tab.id)) }
                                },
                                mouvementReduit = mouvementReduit,
                                peutGlisser = peutGlisser,
                                tenue = glisser.tenue == tab.id,
                                titreCache = glisser.tenue == tab.id && !glisser.titreRevenu,
                                onFace = { face -> if (face == null) faces.remove(tab.id) else faces[tab.id] = face },
                                onSaisie = { doigt, face -> saisir(tab, doigt, face) },
                                onDeplace = ::deplacer,
                                onLache = ::lacher,
                            )
                        }
                        }
                    }
                    if (selection == null && !ui.searchingTabs) {
                        item(key = "+") {
                            Apparition(grille.size, mouvementReduit) {
                                CarteNouvelle(
                                    label = stringResource(if (shelf == RecentsShelf.CORPUS) R.string.new_tab else R.string.choose_huqqah),
                                    onCadre = { cadres["+"] = it },
                                    onClick = { entrer("+", ::newTab) },
                                )
                            }
                        }
                    }
                    if (shelved.isEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            Text(
                                stringResource(if (shelf == RecentsShelf.CORPUS) R.string.recents_hint else R.string.recents_huqqot_hint),
                                fontSize = 13.sp,
                                color = ONTColors.inkSoft(theme),
                                textAlign = TextAlign.Center,
                                modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp),
                            )
                        }
                    }
                }
            }

            // Le liseré de l'onglet actif : un seul par page, posé sur la carte
            // active, qui glisse de l'une à l'autre (iOS #640).
            val actifDeLaGrille = shelf.tabInReading(groupe)?.id?.takeIf { id -> selection == null && grille.any { it.id == id } }
            // Les cadres sont mesurés **par rapport à la page** : quand elle
            // glisse, ils ne changent pas. Mesurés par rapport à l'écran, le
            // décalage de la page (posé par `offset {}`) ne rafraîchissait pas
            // l'origine de la page, et le liseré se déplaçait deux fois.
            // D'un côté à l'autre, c'est un autre liseré : il ne traverse pas.
            key(shelf) {
                LisereActif(
                    id = actifDeLaGrille,
                    cible = actifDeLaGrille?.let { cadresDePage[it] },
                    fenetre = cadresDeGrille[groupe.id],
                    resting = restingOutline,
                    mouvementReduit = mouvementReduit,
                )
            }
        }
        }
    }

    val sens = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f
    Box(modifier.fillMaxSize().onGloballyPositioned { cadres["ecran"] = it.boundsInRoot() }) {
        // Sous tout le reste : celles qu'on regarde d'abord.
        val current = model.current.tabs
        // Puis les groupes voisins : leurs cartes arrivent sous le doigt.
        val neighbours = listOfNotNull(groupes.getOrNull(indexCourant - 1), groupes.getOrNull(indexCourant + 1))
            .flatMap { it.tabs.filter(shelf::holds) }
        CardPhotographer(
            pictures = pictures,
            tabs = current.filter(shelf::holds) + current.filterNot(shelf::holds) + neighbours,
            appearance = "$preferences|$theme|${LocalDensity.current.fontScale}|${ctx.francaisRecu}|${ctx.nommage}",
            preferences = preferences,
            chapterOf = uniteDe,
            bookOf = ctx.livreDe,
            chuqqahOf = ctx.chuqqahDe,
            isBusy = { ouverture != null || glisser.tenue != null || defilement },
        )
        Column(Modifier.fillMaxSize()) {
            // ## Les pages des groupes, côte à côte : seules celles qui
            // touchent l'écran sont composées ; seule la courante répond.
            // Tant que rien n'est tapé, la grille est floutée et assombrie,
            // comme chez Safari ; dès le premier caractère, elle se montre,
            // filtrée. Toucher le voile referme la recherche.
            val voilee = ui.searchingTabs && ui.tabQuery.isEmpty()
            val flou by animateDpAsState(if (voilee) 16.dp else 0.dp, if (mouvementReduit) snap() else tween(200), label = "flou")
            Box(Modifier.fillMaxWidth().weight(1f)) {
            BoxWithConstraints(Modifier.fillMaxSize().clipToBounds().blur(flou)) {
                val largeurPx = constraints.maxWidth.toFloat()
                // ## Glisser la page change de groupe, 1:1 sous le doigt
                //
                // Posé sur le conteneur, qui ne bouge pas : les cartes et la
                // grille voient le doigt d'abord (passe `Main`), sauf pour
                // rattraper une page en vol. Pas pendant une sélection, une
                // recherche, un glisser de carte ou la saisie d'un nom.
                val glisserLesPages = Modifier.pointerInput(
                    groupes.size, selection == null, ui.searchingTabs, ui.creatingGroup, largeurPx, sens,
                ) {
                    if (selection != null || ui.searchingTabs || ui.creatingGroup) return@pointerInput
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                        val inFlight = flight.target != null
                        if (inFlight) portee.launch { position.stop() }
                        var pass = if (inFlight) PointerEventPass.Initial else PointerEventPass.Main
                        var dx = 0f
                        var dy = 0f
                        var taken = false
                        var travelled = 0f
                        val tracker = VelocityTracker()
                        try {
                            while (true) {
                                val change = awaitPointerEvent(pass).changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) break
                                // Le contact lui-même : une carte le consomme pour
                                // son toucher, et ce n'est pas encore un geste.
                                if (!change.previousPressed) continue
                                val delta = change.positionChange()
                                if (!taken) {
                                    if (glisser.tenue != null || change.isConsumed) break
                                    dx += delta.x
                                    dy += delta.y
                                    if (abs(dx) < viewConfiguration.touchSlop && abs(dy) < viewConfiguration.touchSlop) continue
                                    if (abs(dy) >= abs(dx)) break
                                    // Au premier groupe, vers l'arrière, le geste ouvre Qahal.
                                    if (sens * dx > 0f && position.value <= 0f) break
                                    taken = true
                                    pass = PointerEventPass.Initial
                                    grab()
                                }
                                travelled += delta.x
                                tracker.addPosition(change.uptimeMillis, Offset(travelled, 0f))
                                move(-sens * delta.x / largeurPx)
                                change.consume()
                            }
                        } finally {
                            if (taken) {
                                release(-sens * tracker.calculateVelocity().x / largeurPx)
                            } else if (inFlight) {
                                // Touchée sans être emmenée : elle finit son vol.
                                flight.target?.let { settle(it, 0f) }
                            }
                        }
                    }
                }
                // Seules les pages qui touchent l'écran sont composées, et la
                // liste ne change qu'à leur arrivée ou leur départ.
                val count = groupes.size
                val shown by remember(count) {
                    derivedStateOf { (0 until count).filter { abs(it - shownPosition()) < 1.5f } }
                }
                val revealing by remember(count) { derivedStateOf { position.value > count - 1 + 0.001f } }
                Box(Modifier.fillMaxSize().then(glisserLesPages)) {
                    // Sous les pages, et dans le conteneur : ses touchers lui
                    // parviennent.
                    if (revealing || ui.creatingGroup) {
                        NewGroupPage(
                            pull = ::pull,
                            attraction = { attraction.value },
                            naming = ui.creatingGroup,
                            name = createdName,
                            onName = { createdName = it },
                            onCreate = ::createNamedGroup,
                            onCancel = ::cancelCreatingGroup,
                            reducedMotion = mouvementReduit,
                        )
                    }
                    shown.forEach { i ->
                        val g = groupes.getOrNull(i) ?: return@forEach
                        key(g.id) {
                            // Le dernier groupe a un fond et un bord tant qu'il
                            // couvre le prochain.
                            val covering = revealing && i == count - 1
                            // Les pages sont empilées : seule la courante répond,
                            // sans quoi la voisine, dessinée au-dessus, prenait
                            // chaque toucher (refonte #788).
                            Box(
                                Modifier
                                    .fillMaxSize()
                                    .offset { IntOffset(((i - shownPosition()) * largeurPx).roundToInt(), 0) }
                                    .then(
                                        if (covering) {
                                            Modifier
                                                .graphicsLayer {
                                                    shape = RoundedCornerShape(topEnd = 40.dp, bottomEnd = 40.dp)
                                                    clip = true
                                                    shadowElevation = 16.dp.toPx()
                                                }
                                                .ontScreen()
                                        } else {
                                            Modifier
                                        },
                                    )
                                    .then(if (g.id == model.current.id) Modifier else Modifier.bloquerLesTouchers()),
                            ) { Page(g) }
                        }
                    }
                }
            }
            if (voilee) {
                val annuler = stringResource(R.string.annuler)
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = if (theme.isDark) 0.35f else 0.15f))
                        .clickable { ui.closeTabSearch() }
                        .semantics { contentDescription = annuler },
                )
            }
            }
            // Tirer la barre mène aussi d'un groupe à l'autre, et au prochain.
            // Vers le groupe neuf, le trajet dépend du nom qu'on quitte : la
            // moitié de sa largeur et 48, grossis de 1,14 (iOS).
            val lastName = groupes.lastOrNull()?.let { titreDe(it) }.orEmpty()
            val measurer = rememberTextMeasurer()
            val nameStyle = MaterialTheme.typography.labelLarge
            val lastNameWidth = remember(lastName, nameStyle, LocalDensity.current) {
                measurer.measure(lastName, nameStyle, maxLines = 1).size.width
            }
            val tirerLaBarre = Modifier.pointerInput(groupes.size, selection == null, sens, lastNameWidth) {
                if (selection != null) return@pointerInput
                val stride = BAR_STRIDE.toPx()
                val creationStride = (minOf(lastNameWidth / 2f, 80.dp.toPx()) + 48.dp.toPx()) * 1.14f
                fun strideToward(forward: Boolean): Float =
                    if (drag.creates && (drag.at > lastRank() || forward && drag.at >= lastRank())) creationStride else stride
                val tracker = VelocityTracker()
                // Lu en passe `Initial` : la barre de Material fait défiler son
                // contenu et prendrait le geste avant nous.
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    var dx = 0f
                    var dy = 0f
                    var taken = false
                    var travelled = 0f
                    tracker.resetTracking()
                    try {
                        while (true) {
                            val change = awaitPointerEvent(PointerEventPass.Initial).changes
                                .firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) break
                            val delta = change.positionChange()
                            if (!taken) {
                                dx += delta.x
                                dy += delta.y
                                if (abs(dx) < viewConfiguration.touchSlop && abs(dy) < viewConfiguration.touchSlop) continue
                                if (abs(dy) >= abs(dx)) break
                                taken = true
                                grab()
                            }
                            travelled += delta.x
                            tracker.addPosition(change.uptimeMillis, Offset(travelled, 0f))
                            move(-sens * delta.x / strideToward(-sens * delta.x > 0f))
                            change.consume()
                        }
                    } finally {
                        if (taken) release(-sens * tracker.calculateVelocity().x / strideToward(false))
                    }
                }
            }
            if (ui.creatingGroup) {
                // La page qu'on nomme prend la place.
            } else if (ui.searchingTabs) {
                BarreDeRecherche(ui)
            } else BarreExpressiveDesGroupes(
                position = ::shownPosition,
                reducedMotion = mouvementReduit,
                pull = ::pull,
                attraction = { attraction.value },
                modifier = Modifier.onSizeChanged { ui.floatingBarHeight = it.height }.then(tirerLaBarre),
                model = model,
                newTabLabel = stringResource(if (shelf == RecentsShelf.CORPUS) R.string.new_tab else R.string.choose_huqqah),
                nouvelOnglet = { entrer("+", ::newTab) },
                termine = { retourALaLecture() },
                gererLesGroupes = { ui.managingGroups = true },
                enSelection = selection != null,
                menuDeLaCapsule = { ouvert, fermerMenu ->
                    MenuDeLaCapsule(ouvert, fermerMenu, ui, model, ctx, onRemiseAuSommaire)
                },
            )
        }

        fantome?.let { f -> FantomeQuiPart(f, mouvementReduit) { fantome = null } }

        // La vignette tenue, à pleine taille, sous le doigt — sans la croix,
        // comme la carte soulevée de Safari. Sa position se lit au dessin
        // seulement : le doigt ne recompose rien.
        glisser.tenue?.let { id -> model.current.tabs.firstOrNull { it.id == id } }?.let { tab ->
            val forme = RoundedCornerShape(ONTRadius.card)
            Box(
                Modifier
                    .align(AbsoluteAlignment.TopLeft)
                    .graphicsLayer {
                        val centre = if (glisser.lachee) retour.value else glisser.doigt + glisser.prise
                        val origine = cadres["ecran"]?.topLeft ?: Offset.Zero
                        translationX = centre.x - glisser.taille.width / 2 - origine.x
                        translationY = centre.y - glisser.taille.height / 2 - origine.y
                    }
                    .size(with(densite) { glisser.taille.width.toDp() }, with(densite) { glisser.taille.height.toDp() })
                    .shadow(18.dp, forme)
                    .clip(forme)
                    .background(ONTColors.background(theme))
                    .then(
                        if (tab.id == shelf.tabInReading(model.current)?.id) {
                            Modifier.border(2.dp, ONTColors.accent(theme), forme)
                        } else {
                            Modifier
                        },
                    ),
            ) {
                val face = pictures.cached(tab.id)
                if (face != null) {
                    Image(face, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alignment = Alignment.TopCenter)
                } else {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        ContenuDeLaPage(tab, ctx.livreDe(tab.bookId), tab.chuqqahId?.let(ctx.chuqqahDe), uniteDe(tab), ctx.francaisRecu, choisie = null)
                    }
                }
            }
        }

        ouverture?.let { opening ->
            SurfaceQuiSOuvre(opening.from, cadres["ecran"], ONTColors.background(theme), opening.picture, opening.shift) {
                opening.land()
                portee.launch {
                    delay(250)
                    ouverture = null
                }
            }
        }
    }

    if (ui.namingGroup) {
        var nom by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { ui.namingGroup = false; ui.movingToNewGroup = emptySet() },
            title = { Text(stringResource(R.string.new_group)) },
            text = {
                OutlinedTextField(
                    value = nom,
                    onValueChange = { nom = it },
                    placeholder = { Text(stringResource(R.string.group_name)) },
                    singleLine = true,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        model.addGroup(nom, ui.movingToNewGroup, andOpen = ui.movingToNewGroup.isEmpty())
                        if (ui.movingToNewGroup.isNotEmpty()) ui.selection = null
                        ui.movingToNewGroup = emptySet()
                        ui.namingGroup = false
                    },
                    enabled = nom.isNotBlank(),
                ) { Text(stringResource(R.string.create)) }
            },
            dismissButton = {
                TextButton(onClick = { ui.namingGroup = false; ui.movingToNewGroup = emptySet() }) {
                    Text(stringResource(R.string.annuler))
                }
            },
            containerColor = ONTColors.surface(theme),
        )
    }

    if (ui.managingGroups) {
        FeuilleDesGroupes(ui, model, ctx, onCompte)
    }
}

/**
 * **Le glisser d'une carte** (R4b, iOS `DragBox`). Tout est compté à l'écran
 * (coordonnées de la racine) : la vignette tenue est dessinée par-dessus les
 * pages, hors de la grille, et la case de la carte reste vide.
 */
private class GlisserDeCarte {
    /** La carte tenue — et, une fois lâchée, celle dont la vignette revient. */
    var tenue by mutableStateOf<String?>(null)
    /** Lâchée : la vignette rejoint sa case. */
    var lachee by mutableStateOf(false)
    var titreRevenu by mutableStateOf(true)
    var doigt by mutableStateOf(Offset.Zero)
    /** Du doigt au centre de la vignette, au moment de la saisie. */
    var prise = Offset.Zero
    var taille = Size.Zero
    /** L'instant du dernier échange, en nanosecondes. */
    var echangeA = 0L
    /** Un numéro par geste : un geste fini n'éteint pas celui qui l'a suivi. */
    var geste = 0
}

/** La page lâchée qui vole vers son rang ; `null` quand elle est posée ou tenue. */
private class PageFlight {
    var target: Int? = null
}

/** La grille d'un groupe, et ce qu'on y avait vu. */
internal class GridMemory {
    val state = LazyGridState()
    var seen: Pair<ReadingTabOrder, String?>? = null
    var hadPinned: Boolean? = null
}

/** La page sous le doigt, de la page comme de la barre. */
private class PageDrag {
    var at = 0f
    var heading = 0
    /** Parti du dernier groupe : ce geste peut en créer un. */
    var creates = false
    var held = false
}

/** Ce que le doigt parcourt sur la barre pour passer un groupe. */
private val BAR_STRIDE = 160.dp

/** Le groupe neuf passe le cran en 0,4 s, et sa page se pose en 0,6 s (iOS). */
private val ATTRACTION_STIFFNESS = (2 * PI / 0.4).let { (it * it).toFloat() }
private val CREATION_STIFFNESS = (2 * PI / 0.6).let { (it * it).toFloat() }

/** Posée à l'œil au bout de 0,5 s, sans rebond (iOS `GroupPager.landing`). */
private val SETTLE_STIFFNESS = (2 * PI / 0.5).let { (it * it).toFloat() }

/** Les coordonnées de la page d'un groupe, pour y mesurer ses cartes. */
private class RepereDePage {
    var coordonnees: LayoutCoordinates? = null
}

private val LocalRepereDePage = staticCompositionLocalOf { RepereDePage() }

/** Le ressort des échanges de place : 0,3 s, sans dépassement (≈ 0,27 s chez Safari). */
private val RAIDEUR_D_ECHANGE = (2 * PI / 0.3).let { (it * it).toFloat() }

/** Une page qui glisse hors de l'écran ne répond pas : seule la courante le fait. */
private fun Modifier.bloquerLesTouchers(): Modifier = pointerInput(Unit) {
    awaitPointerEventScope {
        while (true) {
            awaitPointerEvent(androidx.compose.ui.input.pointer.PointerEventPass.Initial).changes.forEach { it.consume() }
        }
    }
}

/** Le menu de l'appui long sur une carte (iOS `cardMenu`). */
@Composable
private fun MenuDeCarte(
    ouvert: Boolean,
    fermerMenu: () -> Unit,
    tab: ReadingTab,
    estActif: Boolean,
    mettreEnLecture: () -> Unit,
    ui: RecentsUi,
    model: RecentsModel,
    ctx: RecentsContexte,
    fermerLOnglet: () -> Unit,
) {
    val contexte = LocalContext.current
    var deplacer by remember { mutableStateOf(false) }
    val rouge = MaterialTheme.colorScheme.error
    DropdownMenu(expanded = ouvert && !deplacer, onDismissRequest = fermerMenu) {
        if (!estActif && tab.chuqqahId == null) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.make_active)) },
                leadingIcon = { Icon(Icons.Filled.Book, null) },
                onClick = { fermerMenu(); mettreEnLecture() },
            )
        }
        DropdownMenuItem(
            text = { Text(stringResource(R.string.copy_reference)) },
            leadingIcon = { Icon(Icons.Filled.Link, null) },
            onClick = { fermerMenu(); copier(contexte, reference(tab, ctx)) },
        )
        DropdownMenuItem(
            text = { Text(stringResource(if (tab.isPinned) R.string.unpin else R.string.pin)) },
            leadingIcon = { Icon(if (tab.isPinned) Icons.Outlined.PushPin else Icons.Filled.PushPin, null) },
            onClick = { fermerMenu(); model.setPinned(tab.id, !tab.isPinned) },
        )
        if (tab.canBeDuplicated) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.duplicate)) },
                leadingIcon = { Icon(Icons.Filled.FilterNone, null) },
                onClick = { fermerMenu(); model.duplicate(tab.id) },
            )
        }
        DropdownMenuItem(
            text = { Text(stringResource(R.string.select_tabs)) },
            leadingIcon = { Icon(Icons.Outlined.CheckCircle, null) },
            onClick = { fermerMenu(); ui.selection = setOf(tab.id) },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.move_to)) },
            onClick = { deplacer = true },
        )
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.close_tab), color = rouge) },
            onClick = { fermerMenu(); fermerLOnglet() },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.close_other_tabs), color = rouge) },
            onClick = { fermerMenu(); model.closeOthers(tab.id, ui.shown(model).map { it.id }.toSet()) },
        )
    }
    MenuDeplacer(ouvert && deplacer, { deplacer = false; fermerMenu() }, setOf(tab.id), ui, model)
}

/**
 * Une carte : la **miniature de la page** (fond du thème, plus clair que
 * l'écran voilé), puis la ligne de référence.
 *
 * L'onglet actif : référence en or et en gras, livre plein, liseré or de 2 dp.
 * Une carte choisie : contour de 3 dp, et le rond coché dans son coin.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Carte(
    tab: ReadingTab,
    livre: BookOutline?,
    chuqqah: Chuqqah?,
    unite: Chapter?,
    pictures: CardPictures,
    francaisRecu: Boolean,
    active: Boolean,
    choisie: Boolean?,
    /** Le liseré de la lecture en cours est posé sur elle : il bouge avec elle. */
    outlined: Boolean,
    onCadre: (Rect) -> Unit,
    onCadreDePage: (Rect) -> Unit,
    onOuvrir: () -> Unit,
    onFermer: () -> Unit,
    onPartir: (Rect, Float) -> Unit,
    menu: @Composable (Boolean, () -> Unit) -> Unit,
    mouvementReduit: Boolean,
    /** L'ordre se réarrange au doigt : hors sélection, sans filtre. */
    peutGlisser: Boolean,
    /** Sa vignette est sous le doigt : la case reste vide. */
    tenue: Boolean,
    titreCache: Boolean,
    /** La vignette à l'écran ; `null` quand la carte quitte la composition. */
    onFace: (Rect?) -> Unit,
    onSaisie: (doigt: Offset, face: Rect) -> Unit,
    onDeplace: (Offset) -> Unit,
    onLache: () -> Unit,
) {
    val theme = LocalReadingTheme.current
    val forme = RoundedCornerShape(ONTRadius.card)
    var coordonneesDeFace by remember { mutableStateOf<LayoutCoordinates?>(null) }
    // Le geste vit plus longtemps qu'une composition : il lit les dernières
    // fonctions, jamais celles de son départ.
    val face by rememberUpdatedState(onFace)
    val saisie by rememberUpdatedState(onSaisie)
    val deplace by rememberUpdatedState(onDeplace)
    val lache by rememberUpdatedState(onLache)
    DisposableEffect(Unit) { onDispose { face(null) } }
    // Tenue, la carte reste composée même défilée hors de l'écran : son geste
    // vit dans sa composition, et l'autoscroll ne doit pas l'interrompre.
    val epinglage = LocalPinnableContainer.current
    DisposableEffect(tenue) {
        val prise = if (tenue) epinglage?.pin() else null
        onDispose { prise?.release() }
    }
    val opaciteDuTitre by animateFloatAsState(
        if (titreCache) 0f else 1f,
        if (titreCache || mouvementReduit) snap() else tween(200),
        label = "titre",
    )
    val densite = LocalDensity.current
    val vibreur = LocalHapticFeedback.current
    val portee = rememberCoroutineScope()
    val glisse = remember { Animatable(0f) }
    // `glisse` est négative vers le début de la ligne : à droite en hébreu, où
    // `offset` se retourne de lui-même.
    val sens = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f
    var souleve by remember { mutableStateOf(false) }
    var largeur by remember { mutableStateOf(1f) }
    var cadre by remember { mutableStateOf(Rect.Zero) }
    var menuOuvert by remember { mutableStateOf(false) }
    val reperePage = LocalRepereDePage.current
    val enLecture = stringResource(R.string.now_reading)
    val fermerLibelle = stringResource(R.string.close_tab)
    val adresse = locator(tab, livre)
    val or = ONTColors.accent(theme)
    // Choisie, l'or du thème ; sinon un filet du séparateur. La page de la
    // carte et l'écran voilé sont trop proches en sombre pour que la carte
    // se détache d'elle-même (refonte #788).
    val contour = when {
        choisie == true -> BorderStroke(3.dp, or)
        else -> BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
    }
    val echelle = remember { Animatable(1f) }
    // La photo de la page ; tant qu'elle manque, la miniature du texte.
    val photo by produceState(pictures.cached(tab.id), tab.id, pictures.version) { value = pictures.face(tab.id) }
    LaunchedEffect(souleve) { echelle.animateTo(if (souleve) 1.05f else 1f, spring(dampingRatio = 0.8f)) }

    Column(
        Modifier
            .onGloballyPositioned {
                largeur = it.size.width.toFloat()
                cadre = it.boundsInRoot()
                onCadre(cadre)
            }
            .offset { IntOffset(glisse.value.roundToInt(), 0) }
            .graphicsLayer { scaleX = echelle.value; scaleY = echelle.value }
            // **Balayer à gauche ferme** — jamais en sélection, ni après un appui
            // de plus de 0,25 s (c'est alors le menu). Au-delà de 110 % de la
            // largeur, ou d'un geste vif (−700 dp/s, projeté au-delà de la moitié).
            .pointerInput(choisie == null, sens) {
                if (choisie != null) return@pointerInput
                awaitEachGesture {
                    val premier = awaitFirstDown(requireUnconsumed = false)
                    var dx = 0f
                    var dy = 0f
                    var pris = false
                    var passe = false
                    val vitesses = VelocityTracker()
                    while (true) {
                        val ev = awaitPointerEvent()
                        val doigt = ev.changes.firstOrNull { it.id == premier.id } ?: break
                        if (!doigt.pressed) break
                        val d = doigt.positionChange()
                        vitesses.addPosition(doigt.uptimeMillis, doigt.position)
                        if (!pris) {
                            if (doigt.uptimeMillis - premier.uptimeMillis > 250) break
                            dx += sens * d.x
                            dy += d.y
                            if (abs(dx) + abs(dy) < viewConfiguration.touchSlop) continue
                            if (dx < 0f && abs(dx) > 1.5f * abs(dy)) {
                                pris = true
                                souleve = true
                            } else {
                                break
                            }
                        }
                        portee.launch { glisse.snapTo((glisse.value + sens * d.x).coerceAtMost(0f)) }
                        val audela = -glisse.value > largeur * 1.1f
                        if (audela != passe) {
                            passe = audela
                            if (audela) vibreur.performHapticFeedback(HapticFeedbackType.LongPress)
                        }
                        doigt.consume()
                    }
                    if (!pris) return@awaitEachGesture
                    val vx = sens * vitesses.calculateVelocity().x
                    val projete = glisse.value + vx * 0.25f
                    val vif = vx < -700f * densite.density && -projete > largeur * 0.5f
                    portee.launch {
                        if (vif || -glisse.value > largeur * 1.1f) {
                            if (mouvementReduit) onFermer() else onPartir(cadre, glisse.value)
                        } else {
                            souleve = false
                            glisse.animateTo(0f, spring(dampingRatio = 0.88f))
                        }
                    }
                }
            },
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Box {
            Column(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(CARD_RATIO)
                    .onGloballyPositioned { c ->
                        reperePage.coordonnees?.takeIf { it.isAttached }?.let { onCadreDePage(it.localBoundingBoxOf(c)) }
                        coordonneesDeFace = c
                        face(c.boundsInRoot())
                    }
                    .alpha(if (tenue) 0f else 1f)
                    .then(if (outlined) Modifier.goldGlow(ONTColors.accent(theme)) else Modifier)
                    .shadow(if (souleve) 18.dp else 4.dp, forme)
                    .clip(forme)
                    // La page garde le fond du thème : plus claire que l'écran voilé.
                    .background(ONTColors.background(theme))
                    .border(if (outlined) BorderStroke(2.dp, or) else contour, forme)
                    // **L'appui long ouvre le menu ; si le doigt part, le menu se
                    // referme et la carte suit** — comme chez Safari, où les deux
                    // interactions vivent sur la même vue (iOS `CardHost`).
                    .pointerInput(peutGlisser) {
                        if (!peutGlisser) return@pointerInput
                        awaitEachGesture {
                            val bas = awaitFirstDown(requireUnconsumed = false)
                            val avantLAppuiLong = withTimeoutOrNull(viewConfiguration.longPressTimeoutMillis) {
                                while (true) {
                                    val doigt = awaitPointerEvent().changes.firstOrNull { it.id == bas.id }
                                    if (doigt == null || !doigt.pressed) return@withTimeoutOrNull Unit
                                    if ((doigt.position - bas.position).getDistance() > viewConfiguration.touchSlop) return@withTimeoutOrNull Unit
                                }
                            }
                            // Lâchée ou partie avant l'appui long : un toucher, un défilement.
                            if (avantLAppuiLong != null) return@awaitEachGesture
                            var saisie = false
                            while (true) {
                                val doigt = awaitPointerEvent().changes.firstOrNull { it.id == bas.id } ?: break
                                if (!doigt.pressed) break
                                val coordonnees = coordonneesDeFace?.takeIf { it.isAttached } ?: break
                                val aLEcran = coordonnees.localToRoot(doigt.position)
                                if (!saisie && (doigt.position - bas.position).getDistance() > viewConfiguration.touchSlop) {
                                    saisie = true
                                    menuOuvert = false
                                    saisie(aLEcran, coordonnees.boundsInRoot())
                                }
                                if (saisie) {
                                    deplace(aLEcran)
                                    doigt.consume()
                                }
                            }
                            if (saisie) lache()
                        }
                    }
                    .combinedClickable(onClick = onOuvrir, onLongClick = { if (choisie == null) menuOuvert = true })
                    .semantics {
                        if (choisie != null) selected = choisie
                        if (active) stateDescription = enLecture
                        customActions = listOf(CustomAccessibilityAction(fermerLibelle) { onFermer(); true })
                    }
                    .padding(if (photo == null) 12.dp else 0.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                val picture = photo
                if (picture == null) {
                    ContenuDeLaPage(tab, livre, chuqqah, unite, francaisRecu, choisie)
                } else {
                    Image(picture, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alignment = Alignment.TopCenter)
                }
            }
            if (choisie != null) {
                Icon(
                    if (choisie) Icons.Filled.CheckCircle else Icons.Outlined.Circle,
                    contentDescription = null,
                    tint = if (choisie) or else ONTColors.inkSoft(theme),
                    // Sur la photo d'une page, un fond garde le rond lisible.
                    modifier = Modifier.align(Alignment.TopEnd).padding(8.dp)
                        .background(ONTColors.background(theme), CircleShape).size(24.dp),
                )
            }
            menu(menuOuvert) { menuOuvert = false }
        }
        // La ligne de référence : livre plein pour l'onglet actif, creux sinon.
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.padding(horizontal = 4.dp).graphicsLayer { alpha = opaciteDuTitre },
        ) {
            val icon = when {
                tab.chuqqahId != null -> Icons.AutoMirrored.Outlined.LibraryBooks
                active -> Icons.Filled.Book
                else -> Icons.Outlined.Book
            }
            Icon(icon, null, tint = or, modifier = Modifier.size(14.dp))
            val poids = if (active) FontWeight.Bold else FontWeight.SemiBold
            // Aux grandes tailles, l'adresse passe sous le nom, qui ne se coupe
            // plus ; un titre de ḥuqqah prend deux lignes (iOS #1304).
            val largeText = LocalDensity.current.fontScale >= LARGE_TEXT_SCALE
            val name: @Composable (Modifier) -> Unit = { place ->
                Text(
                    tab.chuqqahId?.let { chuqqah?.let { c -> titreBrut(c.title) } ?: it }
                        ?: livre?.let { Registre.title(it.ontName(LocalBookNaming.current), it.french, francaisRecu) }
                        ?: tab.bookId,
                    // **En Jost, l'exception voulue** à l'hébreu en Literata
                    // italique (iOS #714, issue #713) : Gloire, 16 décembre 2026,
                    // « remets en Jost dans la tab Récents les noms des livres ».
                    // Une carte se repère, elle ne se lit pas. La Jost complétée
                    // depuis le 23/12/26 (iOS #835) : l'originale n'a ni ə, ni ʾ ʿ,
                    // ni ḥ.
                    style = TextStyle(fontFamily = ONTFonts.displayTransliterated, fontWeight = poids, fontSize = 14.sp),
                    color = if (active) or else ONTColors.ink(theme),
                    maxLines = if (largeText && tab.chuqqahId != null) 2 else 1,
                    // Un nom seul sur sa ligne et encore trop long rétrécit un peu.
                    autoSize = if (largeText && tab.chuqqahId == null) {
                        TextAutoSize.StepBased(minFontSize = 11.sp, maxFontSize = 14.sp, stepSize = 0.5.sp)
                    } else {
                        null
                    },
                    overflow = TextOverflow.Ellipsis,
                    modifier = place,
                )
            }
            val address: @Composable () -> Unit = {
                if (tab.chuqqahId == null) {
                    Text(adresse, fontSize = 14.sp, fontWeight = poids, color = or, maxLines = 1, softWrap = false)
                }
            }
            if (largeText) {
                Column(Modifier.weight(1f, fill = false)) {
                    name(Modifier)
                    address()
                }
            } else {
                name(Modifier.weight(1f, fill = false))
                address()
            }
        }
    }
}

/** À partir de cette échelle de texte, la légende d'une carte se met sur deux lignes. */
private const val LARGE_TEXT_SCALE = 1.3f

/** Ce que montre la page d'une carte : le second nom, puis jusqu'à huit versets, numéros en or. */
@Composable
private fun ColumnScope.ContenuDeLaPage(
    tab: ReadingTab,
    livre: BookOutline?,
    chuqqah: Chuqqah?,
    unite: Chapter?,
    francaisRecu: Boolean,
    choisie: Boolean?,
) {
    val theme = LocalReadingTheme.current
    val or = ONTColors.accent(theme)
    if (livre != null) {
        Registre.subtitle(livre.ontName(LocalBookNaming.current), livre.french, livre.glose, francaisRecu)?.let { second ->
            Text(
                second,
                style = if (Registre.frenchIsTitle(livre.french, francaisRecu)) {
                    hebreu(RoleDHebreu.LegendeFine)
                } else {
                    TextStyle(fontSize = 11.sp)
                },
                color = ONTColors.inkSoft(theme).copy(alpha = 0.8f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(end = if (choisie == null) 0.dp else 28.dp),
            )
        }
    }
    if (tab.chuqqahId != null) {
        Text(
            "Ḥuqqah",
            style = hebreu(RoleDHebreu.LegendeFine),
            color = ONTColors.inkSoft(theme).copy(alpha = 0.8f),
            maxLines = 1,
        )
    }
    val page = remember(unite, chuqqah, tab.verse, theme) {
        buildAnnotatedString {
            chuqqah?.let { append(it.excerpt(tab.verse ?: 0)) }
            val versets = unite?.verses.orEmpty()
            val debut = versets.indexOfFirst { it.n == tab.verse }.coerceAtLeast(0)
            for (v in versets.drop(debut).take(8)) {
                withStyle(SpanStyle(color = or)) { append("${v.n} ") }
                append(v.nodes.plainText() + " ")
            }
        }
    }
    // La page s'efface vers le bas au lieu d'être tranchée au milieu d'une
    // ligne : comme la vignette d'un onglet de Chrome, on voit qu'elle
    // continue (refonte #788).
    val fond = ONTColors.background(theme)
    Box(Modifier.weight(1f).fillMaxWidth().clipToBounds()) {
        Text(
            page,
            fontFamily = ONTFonts.family(ReadingFont.LITERATA),
            fontSize = 12.sp,
            lineHeight = 16.sp,
            color = ONTColors.ink(theme).copy(alpha = 0.85f),
            overflow = TextOverflow.Clip,
            modifier = Modifier.wrapContentHeight(Alignment.Top, unbounded = true),
        )
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(HAUTEUR_DU_FONDU)
                .background(Brush.verticalGradient(listOf(fond.copy(alpha = 0f), fond))),
        )
    }
}

/** La hauteur où la page d'une carte s'efface : trois lignes et demie. */
private val HAUTEUR_DU_FONDU = 56.dp

/** Une pastille épinglée : nom court, adresse, punaise — sur l'encre du thème. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PastilleEpinglee(
    tab: ReadingTab,
    livre: BookOutline?,
    chuqqah: Chuqqah?,
    choisie: Boolean?,
    /** La carte que la Bible reprend : le liseré épouse sa capsule (iOS #1294). */
    active: Boolean,
    onCadre: (Rect) -> Unit,
    onClick: () -> Unit,
    menu: @Composable (Boolean, () -> Unit) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val fond = ONTColors.background(theme)
    var menuOuvert by remember { mutableStateOf(false) }
    val enLecture = stringResource(R.string.now_reading)
    val adresse = if (tab.chuqqahId == null) locator(tab, livre) else ""
    Box {
        Row(
            Modifier
                .onGloballyPositioned { onCadre(it.boundsInRoot()) }
                // Autour de la capsule, sur le fond : posé dessus, l'or se perd
                // sur son encre claire.
                .then(if (active) Modifier.border(2.dp, ONTColors.accent(theme), RoundedCornerShape(50)).padding(4.dp) else Modifier)
                .clip(RoundedCornerShape(50))
                .background(ONTColors.ink(theme))
                .then(if (choisie == true) Modifier.border(2.dp, ONTColors.accent(theme), RoundedCornerShape(50)) else Modifier)
                .combinedClickable(onClick = onClick, onLongClick = { if (choisie == null) menuOuvert = true })
                .semantics {
                    if (choisie != null) selected = choisie
                    if (active) stateDescription = enLecture
                }
                .padding(start = 14.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            val icon = if (tab.chuqqahId == null) Icons.Filled.Book else Icons.AutoMirrored.Filled.LibraryBooks
            // Aucun or sur la capsule claire : tout y prend la couleur du nom (iOS #1297).
            Icon(icon, null, tint = fond, modifier = Modifier.size(14.dp))
            // Récents garde la Jost ONT pour ses noms de livres — l'exception
            // de Gloire à « toute translittération en Literata » (iOS #854).
            Text(
                tab.chuqqahId?.let { chuqqah?.let { c -> titreBrut(c.title) } ?: it }
                    ?: livre?.ontName(LocalBookNaming.current) ?: tab.bookId,
                color = fond,
                fontFamily = ONTFonts.displayTransliterated,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
            )
            Text(adresse, color = fond, fontWeight = FontWeight.SemiBold, maxLines = 1, softWrap = false)
            Box(
                Modifier.size(26.dp).clip(CircleShape).background(fond.copy(alpha = 0.18f)),
                contentAlignment = Alignment.Center,
            ) {
                Icon(if (choisie == true) Icons.Filled.Check else Icons.Filled.PushPin, null, tint = fond, modifier = Modifier.size(14.dp))
            }
        }
        menu(menuOuvert) { menuOuvert = false }
    }
}

/**
 * « Gérer les groupes » — la feuille « Groupes d'onglets » (iOS `GroupsList`).
 *
 * Choisir un groupe ; en « Modifier », chaque groupe a son menu et se
 * réordonne (flèches haut / bas : le geste de poignée de la liste d'iOS n'a
 * pas d'équivalent simple et accessible en Compose, le principal reste en
 * tête) ; puis les deux nouveaux groupes, et « Compte ».
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun FeuilleDesGroupes(ui: RecentsUi, model: RecentsModel, ctx: RecentsContexte, onCompte: () -> Unit) {
    val theme = LocalReadingTheme.current
    val contexte = LocalContext.current
    var modifier by remember { mutableStateOf(false) }
    var renommer by remember { mutableStateOf<ReadingTabGroup?>(null) }
    var nouveau by remember { mutableStateOf<Boolean?>(null) } // vrai : avec les onglets ouverts
    val or = ONTColors.accent(theme)
    val fermerFeuille = { ui.managingGroups = false }
    // Le groupe tiré par sa poignée, et de combien il a quitté sa rangée.
    var tire by remember { mutableStateOf<String?>(null) }
    var decalage by remember { mutableFloatStateOf(0f) }
    val hauteurs = remember { HashMap<String, Int>() }
    val monter = stringResource(R.string.move_up)
    val descendre = stringResource(R.string.move_down)

    ONTModalSheet(
        onDismissRequest = fermerFeuille,
        containerColor = ONTColors.screenBackground(theme),
    ) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { modifier = !modifier }) {
                    Text(stringResource(if (modifier) R.string.ok else R.string.edit))
                }
                Text(
                    stringResource(R.string.tab_groups),
                    fontFamily = ONTFonts.display,
                    fontSize = 18.sp,
                    color = ONTColors.inkStrong(theme),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = fermerFeuille, enabled = !modifier) { Text(stringResource(R.string.ok)) }
            }
            val groupes = model.tabs.groups
            groupes.forEachIndexed { i, g ->
                // Une composition par groupe, qui suit son groupe quand il change
                // de rang : le geste de la poignée n'est pas interrompu.
                key(g.id) {
                var menu by remember(g.id) { mutableStateOf(false) }
                // Balayer un groupe vers la gauche le supprime (iOS #640), vers la
                // droite le renomme (iOS #1319) — jamais le principal.
                val balayage = rememberSwipeToDismissBoxState()
                val retour = rememberCoroutineScope()
                SwipeToDismissBox(
                    modifier = Modifier
                        .onSizeChanged { hauteurs[g.id] = it.height }
                        .zIndex(if (tire == g.id) 1f else 0f)
                        .graphicsLayer {
                            if (tire == g.id) {
                                translationY = decalage
                                shadowElevation = 8.dp.toPx()
                            }
                        },
                    state = balayage,
                    onDismiss = { valeur ->
                        if (!g.isMain && valeur == SwipeToDismissBoxValue.EndToStart) model.delete(g.id)
                        if (!g.isMain && valeur == SwipeToDismissBoxValue.StartToEnd) {
                            renommer = g
                            // La rangée reprend sa place : elle reste dans la liste.
                            retour.launch { balayage.reset() }
                        }
                    },
                    enableDismissFromStartToEnd = !g.isMain,
                    enableDismissFromEndToStart = !g.isMain,
                    backgroundContent = {
                        val renames = balayage.dismissDirection == SwipeToDismissBoxValue.StartToEnd
                        val colors = MaterialTheme.colorScheme
                        Box(
                            Modifier
                                .fillMaxSize()
                                .background(if (renames) colors.secondaryContainer else colors.error)
                                .padding(horizontal = 20.dp),
                            contentAlignment = if (renames) Alignment.CenterStart else Alignment.CenterEnd,
                        ) {
                            if (renames) {
                                Icon(Icons.Filled.Edit, stringResource(R.string.rename), tint = colors.onSecondaryContainer)
                            } else {
                                Icon(Icons.Filled.Delete, stringResource(R.string.delete), tint = colors.onError)
                            }
                        }
                    },
                ) {
                Box(Modifier.background(ONTColors.screenBackground(theme))) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .combinedClickableSiPossible(
                                actif = !modifier,
                                onClick = { model.select(g.id); fermerFeuille() },
                                onLongClick = { menu = true },
                            )
                            // En mode Modifier, TalkBack lit la rangée d'un bloc — le
                            // nom du groupe — et y propose « Monter » et « Descendre »,
                            // qui remplacent la poignée.
                            .then(
                                if (modifier && !g.isMain) {
                                    Modifier.semantics(mergeDescendants = true) {
                                        customActions = listOfNotNull(
                                            CustomAccessibilityAction(monter) { model.moveGroups(setOf(i), i - 1); true }.takeIf { i > 1 },
                                            CustomAccessibilityAction(descendre) { model.moveGroups(setOf(i), i + 2); true }.takeIf { i < groupes.size - 1 },
                                        )
                                    }
                                } else {
                                    Modifier
                                },
                            )
                            .padding(vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Icon(if (g.isMain) Icons.Filled.Smartphone else Icons.Filled.FilterNone, null, tint = or, modifier = Modifier.width(32.dp))
                        Text(
                            titreDe(g) + if (g.isMain) " — ${g.tabs.size}" else "",
                            fontSize = 17.sp,
                            color = ONTColors.ink(theme),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        if (modifier) {
                            IconButton(onClick = { menu = true }) { Icon(Icons.Filled.MoreHoriz, stringResource(R.string.options), tint = or) }
                            // **La poignée** (iOS `.onMove`) : tirée, la rangée suit le
                            // doigt et prend la place de sa voisine dès qu'elle en a
                            // franchi la moitié. Le groupe principal reste en tête.
                            if (!g.isMain) {
                                Icon(
                                    Icons.Filled.DragHandle,
                                    contentDescription = null,
                                    tint = ONTColors.inkSoft(theme),
                                    modifier = Modifier
                                        .size(40.dp)
                                        .padding(8.dp)
                                        .pointerInput(Unit) {
                                            detectDragGestures(
                                                onDragStart = { tire = g.id; decalage = 0f },
                                                onDragEnd = { tire = null; decalage = 0f },
                                                onDragCancel = { tire = null; decalage = 0f },
                                            ) { doigt, pas ->
                                                doigt.consume()
                                                decalage += pas.y
                                                val rangs = model.tabs.groups
                                                val rang = rangs.indexOfFirst { it.id == g.id }
                                                val dessous = rangs.getOrNull(rang + 1)?.let { hauteurs[it.id] }
                                                val dessus = rangs.getOrNull(rang - 1)?.takeIf { rang > 1 }?.let { hauteurs[it.id] }
                                                if (dessous != null && decalage > dessous / 2f) {
                                                    model.moveGroups(setOf(rang), rang + 2)
                                                    decalage -= dessous
                                                } else if (dessus != null && decalage < -dessus / 2f) {
                                                    model.moveGroups(setOf(rang), rang - 1)
                                                    decalage += dessus
                                                }
                                            }
                                        },
                                )
                            }
                        } else if (g.id == model.current.id) {
                            Icon(Icons.Filled.Check, null, tint = or)
                        }
                    }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        val texte = g.tabs.joinToString("\n\n") { reference(it, ctx) }
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.share)) },
                            leadingIcon = { Icon(Icons.Filled.Share, null) },
                            enabled = g.tabs.isNotEmpty(),
                            onClick = { menu = false; partager(contexte, texte) },
                        )
                        DropdownMenuItem(
                            text = { Text(stringResource(R.string.copy_references)) },
                            leadingIcon = { Icon(Icons.Filled.Link, null) },
                            enabled = g.tabs.isNotEmpty(),
                            onClick = { menu = false; copier(contexte, texte) },
                        )
                        if (!g.isMain) {
                            HorizontalDivider()
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.rename)) },
                                leadingIcon = { Icon(Icons.Filled.Edit, null) },
                                onClick = { menu = false; renommer = g },
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.delete), color = MaterialTheme.colorScheme.error) },
                                leadingIcon = { Icon(Icons.Filled.Delete, null, tint = MaterialTheme.colorScheme.error) },
                                onClick = { menu = false; model.delete(g.id) },
                            )
                        }
                    }
                }
                }
                HorizontalDivider(color = ONTColors.separator(theme))
                }
            }
            Spacer(Modifier.height(16.dp))
            LigneDeFeuille(Icons.Filled.Add, stringResource(R.string.new_empty_group)) { nouveau = false }
            LigneDeFeuille(Icons.Filled.Add, stringResource(R.string.new_group_with_open_tabs), actif = model.current.tabs.isNotEmpty()) { nouveau = true }
            Spacer(Modifier.height(16.dp))
            LigneDeFeuille(Icons.Filled.Person, stringResource(R.string.compte)) { fermerFeuille(); onCompte() }
            Spacer(Modifier.height(24.dp))
        }
        ctx.messagesInSheet()
    }

    renommer?.let { g ->
        var nom by remember(g.id) { mutableStateOf(g.name) }
        AlertDialog(
            onDismissRequest = { renommer = null },
            title = { Text(stringResource(R.string.rename_group)) },
            text = { OutlinedTextField(value = nom, onValueChange = { nom = it }, placeholder = { Text(stringResource(R.string.group_name)) }, singleLine = true) },
            confirmButton = { TextButton(onClick = { model.rename(g.id, nom); renommer = null }, enabled = nom.isNotBlank()) { Text(stringResource(R.string.rename)) } },
            dismissButton = { TextButton(onClick = { renommer = null }) { Text(stringResource(R.string.annuler)) } },
            containerColor = ONTColors.surface(theme),
        )
    }
    nouveau?.let { avecLesOuverts ->
        var nom by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { nouveau = null },
            title = { Text(stringResource(R.string.new_group)) },
            text = { OutlinedTextField(value = nom, onValueChange = { nom = it }, placeholder = { Text(stringResource(R.string.group_name)) }, singleLine = true) },
            confirmButton = {
                TextButton(
                    onClick = {
                        val ids = if (avecLesOuverts) model.current.tabs.map { it.id }.toSet() else emptySet()
                        model.addGroup(nom, ids, andOpen = true)
                        nouveau = null
                        fermerFeuille()
                    },
                    enabled = nom.isNotBlank(),
                ) { Text(stringResource(R.string.create)) }
            },
            dismissButton = { TextButton(onClick = { nouveau = null }) { Text(stringResource(R.string.annuler)) } },
            containerColor = ONTColors.surface(theme),
        )
    }
}

@Composable
private fun LigneDeFeuille(icone: androidx.compose.ui.graphics.vector.ImageVector, texte: String, actif: Boolean = true, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    Row(
        Modifier.fillMaxWidth().clickable(enabled = actif, onClick = onClick).padding(vertical = 12.dp).alpha(if (actif) 1f else 0.4f),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Icon(icone, null, tint = ONTColors.accent(theme), modifier = Modifier.width(32.dp))
        Text(texte, fontSize = 17.sp, color = ONTColors.ink(theme))
    }
}

@OptIn(ExperimentalFoundationApi::class)
private fun Modifier.combinedClickableSiPossible(actif: Boolean, onClick: () -> Unit, onLongClick: () -> Unit): Modifier =
    if (actif) this.combinedClickable(onClick = onClick, onLongClick = onLongClick) else this

/** Une carte qui part : la copie animée, hors de la grille. */
/** Une carte qui s'ouvre : d'où elle part, son image, et ce qu'on fait à l'arrivée. */
private class Opening(val from: Rect, val picture: PagePicture?, val shift: Float, val land: () -> Unit)

private class Fantome(val tab: ReadingTab, val cadre: Rect, val decalage: Float)

/** La cascade d'apparition : chaque carte un peu après la précédente. */
@Composable
private fun Apparition(rang: Int, mouvementReduit: Boolean, contenu: @Composable () -> Unit) {
    val montee = remember { Animatable(if (mouvementReduit) 1f else 0f) }
    LaunchedEffect(Unit) {
        if (!mouvementReduit) {
            delay(40L * rang.coerceAtMost(12))
            montee.animateTo(1f, spring(dampingRatio = 0.8f, stiffness = Spring.StiffnessMediumLow))
        }
    }
    Box(Modifier.graphicsLayer { alpha = montee.value; translationY = (1f - montee.value) * 24.dp.toPx() }) { contenu() }
}

@Composable
private fun CarteNouvelle(label: String, onCadre: (Rect) -> Unit, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    val hauteurMin = (170f * LocalDensity.current.fontScale).dp
    val encre = ONTColors.ink(theme).copy(alpha = 0.18f)
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = hauteurMin)
            .onGloballyPositioned { onCadre(it.boundsInRoot()) }
            .clip(RoundedCornerShape(ONTRadius.card))
            // Le pointillé : la carte à remplir.
            .drawBehind {
                val r = ONTRadius.card.toPx()
                drawRoundRect(
                    color = encre,
                    cornerRadius = CornerRadius(r, r),
                    style = Stroke(width = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                )
            }
            .clickable(onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.Add, contentDescription = null, tint = ONTColors.accent(theme), modifier = Modifier.size(34.dp))
    }
}

/** La copie d'une carte qui part vers la gauche et s'efface. */
@Composable
private fun BoxScope.FantomeQuiPart(f: Fantome, mouvementReduit: Boolean, fin: () -> Unit) {
    val sens = if (LocalLayoutDirection.current == LayoutDirection.Rtl) -1f else 1f
    val theme = LocalReadingTheme.current
    val densite = LocalDensity.current
    val x = remember { Animatable(f.decalage) }
    LaunchedEffect(f) {
        if (!mouvementReduit) x.animateTo(-f.cadre.width * 1.2f, tween(180))
        fin()
    }
    with(densite) {
        Box(
            Modifier
                .align(AbsoluteAlignment.TopLeft)
                .absoluteOffset { IntOffset((f.cadre.left + sens * x.value).roundToInt(), f.cadre.top.roundToInt()) }
                .width(f.cadre.width.toDp())
                .heightIn(min = f.cadre.height.toDp())
                .alpha(1f - (-x.value / f.cadre.width).coerceIn(0f, 1f) * 0.6f)
                .clip(RoundedCornerShape(ONTRadius.card))
                .background(ONTColors.surface(theme)),
        )
    }
}

/** La surface couleur de page qui grandit de la carte jusqu'à l'écran. */
@Composable
private fun SurfaceQuiSOuvre(
    depuis: Rect,
    ecran: Rect?,
    couleur: androidx.compose.ui.graphics.Color,
    picture: PagePicture?,
    /** De combien l'image finit au-dessus du haut de l'écran, comme sur la page. */
    shift: Float,
    arrivee: () -> Unit,
) {
    val cible = ecran ?: return
    val densite = LocalDensity.current
    val avance = remember { Animatable(0f) }
    LaunchedEffect(depuis) {
        avance.animateTo(1f, spring(dampingRatio = 0.86f, stiffness = Spring.StiffnessMediumLow))
        arrivee()
    }
    val a = avance.value.coerceIn(0f, 1f)
    fun mix(x: Float, y: Float) = x + (y - x) * a
    val gauche = mix(depuis.left, cible.left) - cible.left
    val haut = mix(depuis.top, cible.top) - cible.top
    with(densite) {
        Box(
            Modifier
                .offset { IntOffset(gauche.roundToInt(), haut.roundToInt()) }
                .width(mix(depuis.width, cible.width).toDp())
                .height(mix(depuis.height, cible.height).toDp())
                .clip(RoundedCornerShape((ONTRadius.card.value * (1f - a)).dp))
                .background(couleur)
                // L'image part de la coupe de la carte et rejoint le haut de la page.
                .drawWithContent {
                    val page = picture ?: return@drawWithContent
                    val scale = size.width / page.image.width
                    val offset = -page.headroomShare * size.width * (1f - a) + shift * a
                    drawImage(
                        page.image,
                        dstOffset = IntOffset(0, offset.roundToInt()),
                        dstSize = IntSize(size.width.roundToInt(), (page.image.height * scale).roundToInt()),
                    )
                },
        )
    }
}

/**
 * L'appui long sur la capsule des groupes (iOS #640) : Gérer les groupes,
 * Sélectionner ; Trier par › ; Copier les références ; puis « Fermer tous
 * les onglets », en rouge.
 */
@Composable
private fun MenuDeLaCapsule(
    ouvert: Boolean,
    fermer: () -> Unit,
    ui: RecentsUi,
    model: RecentsModel,
    ctx: RecentsContexte,
    onRemiseAuSommaire: () -> Unit,
) {
    val contexte = LocalContext.current
    val tous = ui.shown(model)
    val rouge = MaterialTheme.colorScheme.error
    val gold = ONTColors.accent(LocalReadingTheme.current)
    var tri by remember { mutableStateOf(false) }
    DropdownMenu(expanded = ouvert && !tri, onDismissRequest = fermer) {
        DropdownMenuItem(
            text = { Text(stringResource(R.string.manage_groups)) },
            leadingIcon = { Icon(Icons.Filled.FilterNone, null, tint = gold) },
            onClick = { fermer(); ui.managingGroups = true },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.select_tabs)) },
            leadingIcon = { Icon(Icons.Outlined.CheckCircle, null, tint = gold) },
            enabled = tous.isNotEmpty(),
            onClick = { fermer(); ui.selection = emptySet() },
        )
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.sort_by)) },
            leadingIcon = { Icon(Icons.AutoMirrored.Filled.Sort, null, tint = gold) },
            enabled = tous.size >= 2,
            onClick = { tri = true },
        )
        DropdownMenuItem(
            text = { Text(stringResource(R.string.copy_references)) },
            leadingIcon = { Icon(Icons.Filled.Link, null, tint = gold) },
            enabled = tous.isNotEmpty(),
            onClick = { fermer(); copier(contexte, tous.joinToString("\n\n") { reference(it, ctx) }) },
        )
        HorizontalDivider()
        DropdownMenuItem(
            text = { Text(stringResource(R.string.close_all_tabs), color = rouge) },
            leadingIcon = { Icon(Icons.Filled.Close, null, tint = rouge) },
            enabled = tous.isNotEmpty(),
            onClick = {
                fermer()
                model.close(tous.map { it.id }.toSet())
                if (model.hasNoCorpusTab()) onRemiseAuSommaire()
            },
        )
    }
    MenuTri(ouvert && tri, model) { tri = false; fermer() }
}

/** Le trait d'or et sa lueur. */
private fun goldStroke(gold: Color, width: Float, glow: Float): android.graphics.Paint =
    android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        style = android.graphics.Paint.Style.STROKE
        strokeWidth = width
        color = gold.toArgb()
        setShadowLayer(glow, 0f, 0f, gold.copy(alpha = 0.55f).toArgb())
    }

/** La lueur autour de la carte qui porte le liseré, hors de son rognage. */
private fun Modifier.goldGlow(gold: Color): Modifier = drawWithCache {
    val width = 2.dp.toPx()
    val radius = ONTRadius.card.toPx()
    val paint = goldStroke(gold, width, 8.dp.toPx())
    onDrawBehind {
        drawIntoCanvas {
            it.nativeCanvas.drawRoundRect(width / 2, width / 2, size.width - width / 2, size.height - width / 2, radius, radius, paint)
        }
    }
}

/**
 * Le liseré de l'onglet actif, 2 dp d'or et une lueur or à 55 %. **Posé, c'est
 * sa carte qui le porte** : il la suit sous l'appui, le balayage et le menu
 * (iOS #1334). La page ne le dessine que pendant le trajet.
 *
 * Quand l'actif change, il glisse de l'ancienne carte à la nouvelle (ressort
 * 0,6 s, rebond 0,25 : raideur (2π / 0,6)² ≈ 110, amortissement 0,75).
 * Le défilement, lui, ne s'anime pas : le liseré suit la carte au pixel.
 */
@Composable
private fun LisereActif(
    id: String?,
    cible: Rect?,
    fenetre: Rect?,
    /** La carte qui le porte au repos ; `null` tant qu'il voyage. */
    resting: MutableState<String?>,
    mouvementReduit: Boolean,
) {
    val theme = LocalReadingTheme.current
    val or = ONTColors.accent(theme)
    val densite = LocalDensity.current
    val position = remember { Animatable(Rect.Zero, Rect.VectorConverter) }
    var dernier by remember { mutableStateOf<String?>(null) }
    var visible by remember { mutableStateOf(false) }
    var enVol by remember { mutableStateOf(false) }
    LaunchedEffect(id, cible) {
        if (id == null || cible == null) {
            visible = false
            resting.value = null
            dernier = id
            return@LaunchedEffect
        }
        val change = id != dernier
        dernier = id
        if ((change && visible && !mouvementReduit) || enVol) {
            enVol = true
            resting.value = null
            position.animateTo(cible, spring(dampingRatio = 0.75f, stiffness = 110f))
            enVol = false
        } else {
            position.snapTo(cible)
            visible = true
        }
        resting.value = id
    }

    if (!visible || resting.value == id) return
    val rayon = with(densite) { ONTRadius.card.toPx() }
    val trait = with(densite) { 2.dp.toPx() }
    val lueur = with(densite) { 8.dp.toPx() }
    val pinceau = remember(or, trait, lueur) { goldStroke(or, trait, lueur) }
    Canvas(Modifier.fillMaxSize()) {
        val r = position.value
        val bord = fenetre
        // Hors de la grille (sous le titre, sous la barre), il ne se montre pas.
        val dessin = {
            drawIntoCanvas {
                it.nativeCanvas.drawRoundRect(
                    r.left + trait / 2, r.top + trait / 2, r.right - trait / 2, r.bottom - trait / 2,
                    rayon, rayon, pinceau,
                )
            }
        }
        if (bord != null) clipRect(bord.left - lueur * 2, bord.top, bord.right + lueur * 2, bord.bottom) { dessin() } else dessin()
    }
}
