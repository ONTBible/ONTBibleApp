package com.labibleont.ont.features.recents

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.features.chuqqot.PhotographedChuqqahPage
import com.labibleont.ont.features.reading.ChapterScreen
import com.labibleont.ont.features.reading.READING_LINE_SHARE
import com.labibleont.ont.kit.corpus.BookOutline
import com.labibleont.ont.kit.corpus.Chapter
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReadingTab
import java.io.File
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** La forme d'une carte : largeur sur hauteur. */
internal const val CARD_RATIO = 0.72f

/** Le numéro de la façon de photographier : l'augmenter fait reprendre toutes les photos. */
private const val EDITION = 3

/** La page gardée, aux deux tiers : assez pour une carte qui grandit jusqu'à l'écran. */
private const val KEPT_SCALE = 2f / 3f
private const val FACE_WIDTH = 560
private const val FACE_MEMORY = 40 * 1024 * 1024

/** La page photographiée, et ce que la carte coupe en haut, en part de sa largeur. */
internal class PagePicture(val image: ImageBitmap, val headroomShare: Float)

/**
 * **Les photos des cartes de Récents** (iOS #1274) : une par carte, parmi les
 * caches. Une photo périmée reste affichée jusqu'à ce que la neuve soit prise.
 */
internal class CardPictures(private val folder: File) {
    /** Change à chaque photo prise : les cartes visibles relisent la leur. */
    var version by mutableIntStateOf(0)
        private set

    private val faces = object : LruCache<String, ImageBitmap>(FACE_MEMORY) {
        override fun sizeOf(key: String, value: ImageBitmap) = value.asAndroidBitmap().allocationByteCount
    }

    private fun picture(tabId: String) = File(folder, "$tabId.jpg")
    private fun record(tabId: String) = File(folder, "$tabId.txt")

    /** Ce qui a été photographié, et la coupe : « part\nsujet ». */
    private fun read(tabId: String): Pair<Float, String>? {
        val lines = record(tabId).takeIf { it.isFile }?.readText()?.split('\n', limit = 2) ?: return null
        val share = lines.getOrNull(0)?.toFloatOrNull() ?: return null
        return share to lines.getOrElse(1) { "" }
    }

    fun isCurrent(tabId: String, subject: String): Boolean = read(tabId)?.second == subject && picture(tabId).isFile

    /** La face déjà en mémoire, sans toucher au disque. */
    fun cached(tabId: String): ImageBitmap? = faces.get(tabId)

    /** Ce qu'une carte montre de la page, à sa taille. */
    suspend fun face(tabId: String): ImageBitmap? = faces.get(tabId) ?: withContext(Dispatchers.IO) {
        val share = read(tabId)?.first ?: return@withContext null
        val page = BitmapFactory.decodeFile(picture(tabId).path) ?: return@withContext null
        crop(page, share).also { faces.put(tabId, it) }
    }

    /** La photo entière, pour la carte qui s'ouvre. */
    fun fullSize(tabId: String): PagePicture? {
        val share = read(tabId)?.first ?: return null
        val page = BitmapFactory.decodeFile(picture(tabId).path) ?: return null
        return PagePicture(page.asImageBitmap(), share)
    }

    private fun crop(page: Bitmap, headroomShare: Float): ImageBitmap {
        val top = (headroomShare * page.width).toInt().coerceIn(0, page.height - 1)
        val height = (page.width / CARD_RATIO).toInt().coerceAtMost(page.height - top)
        val cut = Bitmap.createBitmap(page, 0, top, page.width, height)
        val width = FACE_WIDTH.coerceAtMost(cut.width)
        return Bitmap.createScaledBitmap(cut, width, (height * width.toFloat() / cut.width).toInt(), true).asImageBitmap()
    }

    suspend fun keep(tabId: String, subject: String, page: Bitmap, headroomShare: Float) {
        withContext(Dispatchers.IO) {
            folder.mkdirs()
            val small = Bitmap.createScaledBitmap(page, (page.width * KEPT_SCALE).toInt(), (page.height * KEPT_SCALE).toInt(), true)
            picture(tabId).outputStream().use { small.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            record(tabId).writeText("$headroomShare\n$subject")
            faces.put(tabId, crop(small, headroomShare))
        }
        version += 1
    }

    /** Les cartes fermées n'ont plus besoin de leur photo. */
    suspend fun forget(allBut: Set<String>): Unit = withContext(Dispatchers.IO) {
        folder.listFiles()?.filter { it.nameWithoutExtension !in allBut }?.forEach { it.delete() }
    }
}

/** Tout ce qui change l'aspect d'une page : la photo est à reprendre quand il change. */
internal fun pictureSubject(tab: ReadingTab, appearance: String): String =
    "$EDITION|${tab.bookId}|${tab.chapterId}|${tab.verse}|${tab.depth}|$appearance"

/**
 * **Photographie les pages, une à une, sans les montrer** : la vraie page de
 * lecture est composée derrière Récents, à sa place, et enregistrée dans une
 * couche qui n'est jamais dessinée à l'écran. Elle n'a aucun retour vers les
 * modèles : la photographier ne déplace aucune place retenue.
 *
 * Un téléphone couché ne photographie pas : la page en largeur, tassée dans une
 * carte en hauteur, serait minuscule et coupée (iOS #1299).
 */
@Composable
internal fun CardPhotographer(
    pictures: CardPictures,
    tabs: List<ReadingTab>,
    appearance: String,
    preferences: ReadingPreferences,
    chapterOf: (ReadingTab) -> Chapter?,
    bookOf: (String) -> BookOutline?,
    chuqqahOf: (String) -> Chuqqah?,
    /** Vrai pendant un geste ou une ouverture : on attend. */
    isBusy: () -> Boolean,
) {
    if (LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE) return
    var shooting by remember { mutableStateOf<Shooting?>(null) }
    val busy by rememberUpdatedState(isBusy)
    val layer = rememberGraphicsLayer()
    val wanted = tabs.map { it to pictureSubject(it, appearance) }
    LaunchedEffect(wanted) {
        val stale = withContext(Dispatchers.IO) { wanted.filterNot { (tab, subject) -> pictures.isCurrent(tab.id, subject) } }
        if (stale.isEmpty()) return@LaunchedEffect
        // Ce qui a mené ici finit d'abord de bouger.
        delay(600)
        try {
            for ((tab, subject) in stale) {
                while (busy()) delay(120)
                val shot = Shooting(tab)
                shooting = shot
                val taken = withTimeoutOrNull(4_000) { shot.done.await() }
                if (taken != null) pictures.keep(tab.id, subject, taken.first, taken.second)
                shooting = null
                delay(60)
            }
        } finally {
            shooting = null
        }
    }
    shooting?.let { shot ->
        key(shot.tab.id) {
            HiddenPage(shot, layer, preferences, chapterOf, bookOf, chuqqahOf)
        }
    }
}

private class Shooting(val tab: ReadingTab) {
    /** La page photographiée et la part à couper en haut. */
    val done = CompletableDeferred<Pair<Bitmap, Float>>()
}

@Composable
private fun HiddenPage(
    shot: Shooting,
    layer: GraphicsLayer,
    preferences: ReadingPreferences,
    chapterOf: (ReadingTab) -> Chapter?,
    bookOf: (String) -> BookOutline?,
    chuqqahOf: (String) -> Chuqqah?,
) {
    val theme = LocalReadingTheme.current
    var place by remember { mutableStateOf<LayoutCoordinates?>(null) }

    suspend fun capture(atTop: Boolean) {
        val coordinates = place?.takeIf { it.isAttached } ?: return
        val width = coordinates.size.width.toFloat()
        val height = coordinates.size.height.toFloat()
        if (width <= 0f || height <= 0f) return
        // La carte se centre sur la ligne de lecture ; en haut d'une page, elle
        // en montre le titre.
        val top = coordinates.positionInRoot().y
        val line = READING_LINE_SHARE * (coordinates.findRootCoordinates().size.height - top)
        val cardHeight = width / CARD_RATIO
        val headroom = if (atTop) 0f else (line - cardHeight / 2).coerceIn(0f, (height - cardHeight).coerceAtLeast(0f))
        val bitmap = layer.toImageBitmap().asAndroidBitmap().copy(Bitmap.Config.ARGB_8888, false)
        shot.done.complete(bitmap to headroom / width)
    }

    Box(
        Modifier
            .fillMaxSize()
            // Ni vue, ni touchée, ni lue à voix haute.
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
                }
            }
            .clearAndSetSemantics {},
    ) {
        Box(
            Modifier
                // Sur un téléphone, la largeur exacte de la page : plus étroite, les
                // lignes ne tomberaient pas au même endroit à l'ouverture. Sur une
                // tablette, celle d'un téléphone, sans quoi la carte serait illisible.
                .widthIn(max = if (LocalConfiguration.current.smallestScreenWidthDp < 600) Dp.Unspecified else 412.dp)
                .fillMaxHeight()
                .onGloballyPositioned { place = it }
                .drawWithContent { layer.record { this@drawWithContent.drawContent() } }
                .background(ONTColors.background(theme)),
        ) {
            val tab = shot.tab
            val chuqqahId = tab.chuqqahId
            if (chuqqahId != null) {
                val chuqqah = chuqqahOf(chuqqahId) ?: return@Box
                val scroll: ScrollState = rememberScrollState()
                PhotographedChuqqahPage(chuqqah, preferences, tab.verse, scroll)
                LaunchedEffect(Unit) {
                    delay(500)
                    snapshotFlow { scroll.isScrollInProgress }.first { !it }
                    delay(100)
                    // La page s'ouvre sur le bloc retenu : rien à couper.
                    capture(atTop = true)
                }
            } else {
                val chapter = chapterOf(tab) ?: return@Box
                val list = rememberLazyListState()
                // Comme la vraie page, qui se lit de gauche à droite même dans une
                // interface en hébreu (`GlissementDUnite`).
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    ChapterScreen(
                        chapitre = chapter,
                        reglages = preferences,
                        livre = bookOf(tab.bookId),
                        onTerme = {},
                        versetVise = tab.verse,
                        // Toujours une profondeur : l'arrivée est posée, sans animation.
                        depthToRestore = tab.arrivalDepth,
                        etatListe = list,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                LaunchedEffect(Unit) {
                    delay(500)
                    snapshotFlow { list.isScrollInProgress }.first { !it }
                    delay(100)
                    capture(atTop = list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset <= 1)
                }
            }
        }
    }
}
