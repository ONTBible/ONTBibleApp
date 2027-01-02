package com.labibleont.ont

import androidx.compose.runtime.SideEffect
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.layout.positionInRoot
import com.labibleont.ont.designsystem.motion.BACK_EXIT_MILLIS
import com.labibleont.ont.designsystem.motion.BackGesture
import com.labibleont.ont.designsystem.motion.leavingOnBack
import com.labibleont.ont.designsystem.motion.revealedOnBack
import com.labibleont.ont.designsystem.motion.rememberReducedMotion
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.material3.Surface
import androidx.activity.compose.BackHandler
import androidx.compose.runtime.key
import androidx.compose.animation.core.tween
import androidx.compose.animation.core.animate
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.MutableState
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.text.rememberTextMeasurer
import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.BackEventCompat
import androidx.activity.compose.PredictiveBackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.LibraryBooks
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.FormatSize
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Tab
import androidx.compose.material.icons.filled.Translate
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.material3.rememberTopAppBarState
import androidx.compose.material3.LargeFlexibleTopAppBar
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteDefaults
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteItemColors
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffold
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteScaffoldDefaults
import androidx.compose.material3.adaptive.navigationsuite.NavigationSuiteType
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.zIndex
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.unit.IntOffset
import androidx.compose.animation.fadeOut
import androidx.compose.animation.fadeIn
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.AnimatedVisibility
import com.labibleont.ont.features.recents.ArrivalCoverLayer
import com.labibleont.ont.features.text.LocalPassages
import com.labibleont.ont.features.text.PassageActions
import com.labibleont.ont.features.you.openIn
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.reader.urlIn
import dev.chrisbanes.haze.rememberHazeState
import dev.chrisbanes.haze.hazeSource
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.window.core.layout.WindowSizeClass
import com.labibleont.ont.compte.FluxDeConnexion
import com.labibleont.ont.data.bundle.ShemotLanguage
import com.labibleont.ont.data.account.CoffreDeJetons
import com.labibleont.ont.data.account.ServiceDeCompte
import com.labibleont.ont.data.account.ServiceDeSynchronisation
import com.labibleont.ont.data.account.ServiceDesDroits
import com.labibleont.ont.data.bundle.AssetCorpusRepository
import com.labibleont.ont.data.bundle.AssetGlossaryRepository
import com.labibleont.ont.data.bundle.AssetShemotRepository
import com.labibleont.ont.data.bundle.BridgeCatalog
import com.labibleont.ont.corpus.CorpusReaders
import com.labibleont.ont.corpus.CorpusRefresh
import com.labibleont.ont.data.account.PreferencesExpectedSessionStore
import com.labibleont.ont.data.account.SessionLossWatch
import com.labibleont.ont.data.remote.BackgroundSync
import com.labibleont.ont.data.remote.WorkshopUpdater
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.remote.DiskChuqqotRepository
import com.labibleont.ont.data.remote.DiskCorpusRepository
import com.labibleont.ont.data.remote.DiskDailyVerseRepository
import com.labibleont.ont.widget.redrawDailyVerseWidgets
import com.labibleont.ont.data.remote.ChainedShemotRepository
import com.labibleont.ont.data.remote.DiskGlossaryRepository
import com.labibleont.ont.data.remote.DiskPrononciationRepository
import com.labibleont.ont.data.remote.DiskSearchIndex
import com.labibleont.ont.data.remote.DiskSourceLexiconRepository
import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.data.remote.SourcesUpdater
import com.labibleont.ont.data.store.FileReaderStore
import com.labibleont.ont.data.store.FileArrivalsStore
import com.labibleont.ont.data.store.FileReadingTabsStore
import com.labibleont.ont.designsystem.components.ONTModalSheet
import com.labibleont.ont.designsystem.typography.ONTFonts
import com.labibleont.ont.designsystem.typography.LocalHebreuDInterface
import com.labibleont.ont.designsystem.catalog.DSCatalog
import com.labibleont.ont.designsystem.metrics.ONTRadius
import com.labibleont.ont.designsystem.surfaces.ontScreen
import com.labibleont.ont.designsystem.theme.LocalReadingTheme
import com.labibleont.ont.designsystem.theme.ONTTheme
import com.labibleont.ont.designsystem.tokens.ONTColors
import com.labibleont.ont.designsystem.typography.RoleDHebreu
import com.labibleont.ont.designsystem.typography.hebreu
import com.labibleont.ont.features.R as FeaturesR
import com.labibleont.ont.features.chuqqot.ChuqqotModel
import com.labibleont.ont.features.chuqqot.ChuqqotTab
import com.labibleont.ont.features.lexicon.LinkedEntries
import com.labibleont.ont.features.lexicon.cleDeNom
import com.labibleont.ont.features.lexicon.cleDeTerme
import com.labibleont.ont.features.lexicon.sourceWordRowId
import com.labibleont.ont.features.lexicon.SourceWordSheet
import com.labibleont.ont.features.lexicon.LexiconModel
import com.labibleont.ont.features.lexicon.LexiconTab
import com.labibleont.ont.features.lexicon.PrononciationSheet
import com.labibleont.ont.features.lexicon.ShemSheet
import com.labibleont.ont.features.lexicon.TermSheet
import com.labibleont.ont.features.qahal.QahalModel
import com.labibleont.ont.features.qahal.QahalTab
import com.labibleont.ont.features.reading.HighlightChange
import com.labibleont.ont.features.reading.BibleTab
import com.labibleont.ont.features.reading.ChapterScreen
import com.labibleont.ont.features.reading.GlissementDUnite
import com.labibleont.ont.features.reading.ReadingModel
import com.labibleont.ont.features.reading.ReadingSettingsSheet
import com.labibleont.ont.features.reading.ReferencePicker
import com.labibleont.ont.features.reading.SelectionBar
import com.labibleont.ont.features.reading.SourceVerseSheet
import com.labibleont.ont.features.reading.WordEntry
import com.labibleont.ont.features.recents.RecentsActions
import com.labibleont.ont.features.recents.RecentsBarTitle
import com.labibleont.ont.features.recents.RecentsContexte
import com.labibleont.ont.features.recents.RecentsModel
import com.labibleont.ont.features.recents.RecentsTab
import com.labibleont.ont.features.recents.rememberRecentsUi
import com.labibleont.ont.features.search.SearchModel
import com.labibleont.ont.features.search.SearchScreen
import com.labibleont.ont.features.text.ClavierQuiSeRange
import com.labibleont.ont.features.text.LocalBookNaming
import com.labibleont.ont.features.text.rememberUnitWords
import com.labibleont.ont.features.you.DailyVerseSettings
import com.labibleont.ont.features.printedbible.PrintedBibleScreen
import com.labibleont.ont.features.you.DestinationVous
import com.labibleont.ont.features.you.WhatsNewModel
import com.labibleont.ont.features.you.WhatsNewDialog
import com.labibleont.ont.features.you.WhatsNewContent
import com.labibleont.ont.features.you.ReleaseNotes
import com.labibleont.ont.features.you.OpenSourceLicenses
import com.labibleont.ont.features.you.SourceTextCredits
import com.labibleont.ont.features.you.ParutionsSettings
import com.labibleont.ont.features.you.ReadingSettings
import com.labibleont.ont.features.you.RegistreDesDroits
import com.labibleont.ont.features.you.YouTab
import com.labibleont.ont.kit.account.DroitsAffiches
import com.labibleont.ont.kit.account.Fournisseur
import com.labibleont.ont.kit.account.RetourDAutorisation
import com.labibleont.ont.kit.account.RightsRepository
import com.labibleont.ont.kit.corpus.LibelleDUnite
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.kit.corpus.ontName
import com.labibleont.ont.kit.corpus.plainText
import com.labibleont.ont.kit.ports.DailyVerseRepository
import com.labibleont.ont.kit.ports.ShemotRepository
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.corpus.CibleDuNiveauTrois
import com.labibleont.ont.kit.sources.VersePosition
import com.labibleont.ont.kit.reader.ReadingTab
import com.labibleont.ont.kit.reader.LienProfond
import com.labibleont.ont.kit.reader.LienPublic
import com.labibleont.ont.kit.reader.Partage
import com.labibleont.ont.kit.reader.ReadingPreferences
import com.labibleont.ont.kit.reader.ReadingTheme
import com.labibleont.ont.kit.reader.ReferenceStyle
import com.labibleont.ont.kit.reader.VerseRange
import com.labibleont.ont.notifications.WorkshopNotification
import com.labibleont.ont.notifications.LaunchNotificationPrompt
import com.labibleont.ont.notifications.VersetDuJourWorker
import com.labibleont.ont.observabilite.SentryReporter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

/** Les onglets, dans l'ordre de la liseuse iOS. */
private enum class Onglet {
    QAHAL,
    BIBLE,
    // **Ḥuqqot**, Récents, Lexique (iOS #1181, l'ordre demandé par Gloire le
    // 30/12/26). L'onglet est rangé par son nom (`OngletSaver`) : changer
    // l'ordre ne déplace pas celui du lecteur.
    HUQQOT,
    // Les onglets de lecture, en cartes (iOS #608).
    RECENTS,
    LEXIQUE,
    // La recherche est un onglet depuis le 11 décembre 2026 (iOS, #608), et
    // non plus un écran poussé par une loupe : l'onglet de rôle « recherche »
    // d'iOS 26. Son champ prend le focus à l'arrivée (`SearchScreen`).
    RECHERCHE,
    // Le nom de la constante reste `VOUS` : `OngletSaver` range l'onglet par ce
    // nom, et le renommer renverrait sur Bible quiconque avait l'onglet ouvert
    // au moment de la mise à jour. Seul le **libellé** change — voir `libelle()`.
    VOUS,
}

/**
 * Le libellé affiché sous l'icône.
 *
 * Traduit pour l'onglet Compte — « compte en FR, account en EN », décision de
 * Gloire du 10 décembre 2026. Les trois autres sont des noms que l'iPhone ne
 * traduit pas non plus : `Qahal`, `Bible`, `Lexique` restent tels quels dans
 * les deux langues.
 */
@Composable
private fun Onglet.libelle(): String = when (this) {
    Onglet.QAHAL -> stringResource(FeaturesR.string.tab_qahal)
    Onglet.BIBLE -> stringResource(FeaturesR.string.tab_bible)
    Onglet.RECENTS -> stringResource(FeaturesR.string.recents)
    Onglet.LEXIQUE -> stringResource(FeaturesR.string.tab_lexicon)
    Onglet.HUQQOT -> stringResource(FeaturesR.string.tab_huqqot)
    Onglet.RECHERCHE -> stringResource(FeaturesR.string.search)
    Onglet.VOUS -> stringResource(FeaturesR.string.compte)
}

/**
 * L'onglet se range par son **nom**, jamais par son rang.
 *
 * Un `ordinal` enregistré désignerait un autre onglet le jour où l'ordre
 * changerait — et l'ordre est justement ce qu'on discute, puisqu'il suit
 * aujourd'hui celui de la liseuse iOS. Un nom inconnu retombe sur Bible.
 */
private val OngletSaver: Saver<Onglet, Any> = Saver(
    save = { it.name },
    restore = { nom -> Onglet.entries.firstOrNull { it.name == nom } },
)

/**
 * Où l'on est, au-dessus des onglets.
 *
 * Une pile à un seul étage plutôt qu'un graphe de navigation : l'app n'a que
 * des sous-écrans de premier niveau, et un `NavHost` demanderait de déclarer
 * des routes, de sérialiser des arguments et de tenir un état que trois
 * booléens décrivent déjà. On le prendra quand il y aura de quoi le remplir.
 */
/**
 * Une lecture qu'on a quittée par un renvoi, et où le retour doit ramener.
 *
 * ## Pourquoi une pile à part, et pas `Ecran`
 *
 * `Ecran` dit **quel** écran, jamais *où l'on en était dedans*. Or les deux
 * gestes qui mènent à une unité ne sont pas le même :
 *
 * | geste | ce qu'il fait |
 * |---|---|
 * | widget, carte du jour, lien reçu | **remplace** — on *entre* dans le corpus |
 * | renvoi touché dans une glose | **empile** — on *sort* d'une lecture en cours |
 *
 * Le second doit rendre la lecture d'avant en entier : le bon livre, la bonne
 * unité, les versets qui étaient désignés, **et la hauteur de défilement**.
 * iOS obtient les deux derniers gratuitement — `NavigationStack` garde la vue
 * parente vivante. Ici il n'y a pas de graphe de navigation, seulement une pile
 * à un étage : ce qui n'est pas relevé avant de partir est perdu.
 */
private data class RetourDeLecture(
    val livreId: String,
    val uniteId: String,
    val versets: Set<Int>,
    /** Le premier élément visible, et de combien il dépasse par le haut. */
    val rang: Int,
    val decalage: Int,
)

/** Sur téléphone, la barre ne garde que ceux-ci : Qahal et le compte ont leur panneau. */
private val ONGLETS_DE_LA_BARRE = setOf(Onglet.BIBLE, Onglet.HUQQOT, Onglet.RECENTS, Onglet.LEXIQUE, Onglet.RECHERCHE)

private sealed interface Ecran {
    data object Onglets : Ecran
    data object Lecture : Ecran
    data class Selecteur(val livre: String? = null) : Ecran
    data class Reglage(val ou: DestinationVous) : Ecran
}

/**
 * De quoi faire survivre [Ecran] à une rotation et à la mort du processus.
 *
 * `rememberSaveable` passe par un `Bundle`, qui ne sait pas ranger une
 * interface scellée. On dit donc comment : une étiquette, et l'argument quand
 * il y en a un.
 *
 * ## Pourquoi la restauration ne lève jamais
 *
 * L'état rendu peut avoir été écrit par une **version antérieure de l'app** —
 * le système garde le `Bundle` par-dessus une mise à jour. Une étiquette
 * inconnue, ou un `DestinationVous` qui n'existe plus, ne doit donc pas faire
 * planter au retour. `valueOf` aurait levé.
 *
 * On rend alors `null`, et non l'état de départ écrit à la main. Les deux
 * donnent aujourd'hui le même écran, mais ils ne disent pas la même chose :
 * `null` déclare « je n'ai pas su relire » et laisse la valeur initiale
 * jouer, quelle qu'elle devienne. Écrire `Ecran.Onglets` ici, ce serait
 * réaffirmer une valeur par défaut à un second endroit — et le jour où le
 * premier changerait, celui-ci resterait en arrière sans que rien ne le
 * signale.
 *
 * Un état restauré **faux** est pire qu'un état perdu : le lecteur ne peut
 * pas savoir qu'il a été déplacé.
 */
private val EcranSaver: Saver<Ecran, Any> = listSaver(
    save = { ecran ->
        when (ecran) {
            Ecran.Onglets -> listOf("onglets", null)
            Ecran.Lecture -> listOf("lecture", null)
            is Ecran.Selecteur -> listOf("selecteur", ecran.livre)
            is Ecran.Reglage -> listOf("reglage", ecran.ou.name)
        }
    },
    restore = { enregistre ->
        val argument = enregistre.getOrNull(1)
        when (enregistre.getOrNull(0)) {
            "onglets" -> Ecran.Onglets
            "lecture" -> Ecran.Lecture
            // L'ancien écran poussé : un état enregistré avant l'onglet
            // retombe sur les onglets plutôt que de se perdre.
            "recherche" -> Ecran.Onglets
            "selecteur" -> Ecran.Selecteur(argument)
            "reglage" ->
                DestinationVous.entries.firstOrNull { it.name == argument }
                    ?.let { Ecran.Reglage(it) }
            else -> null
        }
    },
)

private enum class EntryKind { TERM, NAME, SOURCE_WORD }

/** La fiche que le volet de détail montre ; [lemme] est la clé `grc-…` d'un mot grec. */
private data class FicheDuVolet(val lemme: String, val kind: EntryKind) {
    val rowId: String
        get() = when (kind) {
            EntryKind.TERM -> cleDeTerme(lemme)
            EntryKind.NAME -> cleDeNom(lemme)
            EntryKind.SOURCE_WORD -> sourceWordRowId(lemme)
        }
}

private val FicheDuVoletSaver: Saver<FicheDuVolet?, Any> = listSaver(
    save = { fiche -> if (fiche == null) emptyList() else listOf(fiche.lemme, fiche.kind.name) },
    restore = { enregistre ->
        val lemme = enregistre.getOrNull(0) as? String
        val kind = EntryKind.entries.firstOrNull { it.name == enregistre.getOrNull(1) }
        if (lemme != null && kind != null) FicheDuVolet(lemme, kind) else null
    },
)

/**
 * Le volet de détail du Lexique sur grande largeur.
 *
 * Une carte posée à droite de la liste, à la couleur des feuilles qu'elle
 * remplace. Vide, il dit quoi faire plutôt que de laisser un trou.
 *
 * Sous `key(lemme)` : une autre entrée repart en haut, au lieu d'hériter du
 * défilement de la précédente.
 */
@Composable
private fun VoletDeFiche(
    fiche: FicheDuVolet?,
    lexique: LexiconModel,
    shemot: ShemotRepository,
    preferences: ReadingPreferences,
    modifier: Modifier = Modifier,
) {
    val theme = LocalReadingTheme.current
    Surface(
        color = ONTColors.surface(theme),
        shape = MaterialTheme.shapes.extraLarge,
        modifier = modifier
            .fillMaxHeight()
            .padding(end = 16.dp, bottom = 16.dp),
    ) {
        when {
            fiche == null -> Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                Text(
                    stringResource(FeaturesR.string.lexicon_pick_an_entry),
                    color = ONTColors.inkSoft(theme),
                    textAlign = TextAlign.Center,
                )
            }
            fiche.kind == EntryKind.NAME -> key(fiche.lemme) {
                shemot.fiche(fiche.lemme)?.let { entree ->
                    LinkedEntries(lexique, shemot, preferences) {
                        ShemSheet(
                            entree = entree,
                            occurrences = remember(fiche.lemme) { shemot.occurrences(fiche.lemme) },
                            reglages = preferences,
                            lireLeCorps = shemot::definition,
                        )
                    }
                }
            }
            fiche.kind == EntryKind.SOURCE_WORD -> key(fiche.lemme) {
                LinkedEntries(lexique, shemot, preferences) {
                    SourceWordSheet(key = fiche.lemme, model = lexique, settings = preferences)
                }
            }
            else -> key(fiche.lemme) {
                LinkedEntries(lexique, shemot, preferences) {
                    TermSheet(lemme = fiche.lemme, model = lexique, reglages = preferences)
                }
            }
        }
    }
}

/** Un geste de retour en cours : où il mène, et le geste lui-même. */
private data class RetourEnCours(
    val destination: Ecran,
    val geste: BackGesture,
)

/**
 * L'écran courant, et pendant un geste de retour celui où il mène, dessous.
 *
 * Chaque écran est rendu sous sa propre `key` : au lâcher, la destination
 * devient l'écran courant **sans être recomposée** — elle garde son
 * défilement et son état, et rien ne clignote. Annuler le geste la retire.
 *
 * La forme suit le retour prédictif de Material 3 : l'écran courant rétrécit
 * jusqu'à 90 %, glisse du côté du geste et s'arrondit ; la destination se
 * dégage d'un voile qui s'éclaircit à mesure.
 */
@Composable
private fun EcransEmpiles(
    ecran: Ecran,
    retour: RetourEnCours?,
    contenu: @Composable (affiche: Ecran, auPremierPlan: Boolean) -> Unit,
) {
    val pile = listOfNotNull(retour?.destination?.takeIf { it != ecran }, ecran)
    Box(Modifier.fillMaxSize()) {
        for (affiche in pile) {
            key(affiche) {
                val auPremierPlan = affiche == ecran
                val geste = retour?.takeIf { auPremierPlan }
                Box(
                    Modifier
                        .fillMaxSize()
                        .leavingOnBack(geste?.geste),
                ) {
                    contenu(affiche, auPremierPlan)
                    if (!auPremierPlan && retour != null) {
                        Box(
                            Modifier
                                .matchParentSize()
                                .revealedOnBack(retour.geste),
                        )
                    }
                }
            }
        }
    }
}

/**
 * L'unique activité, et la racine de composition.
 *
 * C'est **ici** que les implémentations rencontrent les ports : `ontfeatures`
 * ne connaît que des interfaces, et ce sont ces lignes-ci qui décident que
 * derrière il y a des assets et un fichier JSON.
 */
public class MainActivity : ComponentActivity() {

    /** Les annotations que le serveur garde, quand il faut proposer de les retrouver. */
    private val annotationsEnAttente = mutableStateOf<Int?>(null)

    /** Une session perdue sans que le lecteur l'ait demandé, à lui annoncer (iOS #1068). */
    private val sessionPerdue = mutableStateOf(false)

    /**
     * L'adresse qu'on nous demande d'ouvrir, s'il y en a une.
     *
     * ## Pourquoi un flux et pas une lecture de `intent` dans la composition
     *
     * Une `Intent` peut arriver alors que l'activité **existe déjà** — c'est
     * même le cas courant : la notification du verset du jour ou le widget
     * réveillent une app déjà lancée. `onCreate` ne s'exécute alors pas, et un
     * lien lu là ne marcherait qu'à froid. D'où `onNewIntent`, et un flux que
     * la composition observe au lieu d'un champ qu'elle relirait sans savoir
     * qu'il a changé.
     *
     * `null` après consommation : sans ça, revenir sur l'app rejouerait le
     * dernier lien et arracherait le lecteur à sa page.
     */
    private val adresseRecue = MutableStateFlow<String?>(null)

    /**
     * L'app était déjà là, et on lui demande d'ouvrir autre chose.
     *
     * `super` d'abord : sans lui, `getIntent()` continue de rendre l'ancienne
     * et le lien suivant rouvrirait le précédent.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        adresseRecue.value = intent.dataString
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        adresseRecue.value = intent?.dataString

        // **Écarter d'abord un corpus périmé, avant que quiconque le lise.**
        //
        // Le disque recouvre le bundle sans condition. Une copie téléchargée
        // avant que la garde de `synchroniser` n'existe gagnerait donc sur un
        // bundle plus neuf, et indéfiniment — jusqu'au jour où le site publie
        // plus récent qu'elle. C'est ici, et pas dans le fil de fond : les
        // dépôts ci-dessous lisent dès qu'on les interroge, et une purge qui
        // arrive après eux ne répare que le lancement suivant.
        CorpusUpdater.purgerSiLeBundleEstPlusNeuf(applicationContext)
        // Les langues sources, même règle et même moment : une génération
        // téléchargée sous le plancher du paquet est écartée avant le choix.
        SourcesUpdater.purgeIfBundleIsNewer(applicationContext)

        // **Le nom reçu, dans sa langue** (iOS, #587). La table est celle
        // d'iOS, lue une fois par processus ; la langue d'interface est relue
        // à chaque création, puisqu'un changement de langue recrée l'activité.
        // Sans table, les noms restent en français : rien ne disparaît.
        if (Registre.bridgeNames.isEmpty()) {
            Registre.bridgeNames = runCatching {
                assets.open(BridgeCatalog.ASSET_PATH).bufferedReader().use { BridgeCatalog.parse(it.readText()) }
            }.getOrDefault(emptyMap())
        }
        // Les gloses traduites suivent le même chemin (iOS #710).
        if (Registre.glossNames.isEmpty()) {
            Registre.glossNames = runCatching {
                assets.open(BridgeCatalog.GLOSSES_ASSET_PATH).bufferedReader().use { BridgeCatalog.parse(it.readText()) }
            }.getOrDefault(emptyMap())
        }
        resources.configuration.locales[0].let {
            Registre.interfaceLanguage = Registre.interfaceLanguageOf(it.language, it.script, it.country)
        }

        // **Le disque recouvre le bundle, fichier par fichier.** L'app embarque
        // un corpus complet — elle marche au premier lancement, sans réseau — et
        // ce qui a été téléchargé le recouvre morceau par morceau.
        //
        // ## L'atelier recouvre le corpus publié, quand il est posé
        //
        // Le dossier est choisi **ici, une fois** : la génération d'atelier
        // désignée s'il y en a une, le corpus public sinon. Un atelier posé
        // pendant la lecture n'y change rien ; il sera lu à la prochaine
        // ouverture, ou tout de suite par le toucher de sa notification, qui
        // relance l'app (`WorkshopNotification`). Jamais deux versions d'un verset à
        // l'écran.
        // Le toucher de « Atelier mis à jour » relance l'app : la tâche est
        // neuve, le dossier se choisit à nouveau, et l'ouverture se rejoue
        // pour que la relance se voie (iOS #714). Pas après une rotation,
        // qui recrée l'activité sans `savedInstanceState` nul.
        if (savedInstanceState == null && WorkshopNotification.estUneRelance(intent?.action)) rejouerLOuverture()
        // L'atelier d'avant le renommage passe sous `files/workshop`, avant
        // tout le reste : l'oubli et le choix lisent le nouveau nom.
        WorkshopUpdater.migrerLAncienDossier(applicationContext.filesDir)
        val workshopDir = WorkshopUpdater.dossierParDefaut(applicationContext)
        // Une déconnexion voulue, ou un droit retiré, a marqué l'atelier à
        // oublier : il s'efface ici, avant le choix, et ce lancement lit le
        // public (iOS #717).
        WorkshopUpdater.appliquerLOubli(workshopDir)
        val workshopInUse = WorkshopUpdater.generationActive(workshopDir)
        WorkshopUpdater.purger(workshopDir, lue = workshopInUse)
        val dossierDuCorpus = workshopInUse ?: CorpusUpdater.dossierParDefaut(applicationContext)
        // Les ponts que seul l'atelier porte : ils voyagent dans son paquet
        // privé, jamais dans la table publique.
        Registre.workshopBridges = workshopInUse?.let(WorkshopUpdater::workshopBridges).orEmpty()

        // Les fiches dans la langue de l'interface, quand le vault les traduit
        // (iOS #911) — et sa variante régionale d'abord, `en-GB` puis `en`
        // pour un appareil britannique (iOS #950). La région est celle de
        // l'appareil, pas de la langue choisie pour l'app : voir
        // `ShemotLanguage.deviceRegion`. Les mots d'or suivent la même
        // chaîne (iOS #966).
        val chaineDesFiches = ShemotLanguage.chain(Registre.interfaceLanguage, ShemotLanguage.deviceRegion())
        // Les langues sources : l'atelier s'il en porte, sinon la génération
        // téléchargée par `SourcesUpdater`, sinon l'hébreu du paquet. Choisi
        // ici comme le corpus ; les générations que plus rien ne lit partent
        // après le choix, jamais celle qu'on vient de choisir. Après un oubli
        // (`CorpusRefresh`), le dépôt repose la même question — la génération
        // quittée reste alors sur le disque jusqu'à la purge du lancement
        // suivant.
        val sourcesRoot = SourcesUpdater.defaultDirectory(applicationContext)
        val sourcesDir = SourcesUpdater.directoryToRead(workshopInUse, sourcesRoot, dossierDuCorpus)
        SourcesUpdater.purge(sourcesRoot, inUse = sourcesDir)

        // Les lecteurs de disque, dans le magasin des modèles : ils survivent à
        // une rotation comme eux, et `CorpusRefresh` les trouve pour leur dire
        // d'oublier (voir `CorpusReaders`). La fabrique ne tourne qu'à la
        // première création ; une recréation reprend les mêmes.
        val lecteursDuDisque = ViewModelProvider(
            this,
            fabrique {
                CorpusReaders(
                    corpus = DiskCorpusRepository(applicationContext, dossierDuCorpus),
                    glossary = DiskGlossaryRepository(applicationContext, dossierDuCorpus, chaineDesFiches),
                    prononciation = DiskPrononciationRepository(applicationContext, dossierDuCorpus, chaineDesFiches),
                    shemot = ChainedShemotRepository(applicationContext, dossierDuCorpus, chaineDesFiches),
                    greekLexicon = DiskSourceLexiconRepository(applicationContext, "grc", dossierDuCorpus),
                    sources = DiskSourcesRepository(applicationContext, sourcesDir) {
                        SourcesUpdater.directoryToRead(workshopInUse, sourcesRoot, dossierDuCorpus)
                    },
                    chuqqot = DiskChuqqotRepository(applicationContext, dossierDuCorpus),
                    index = DiskSearchIndex(applicationContext, dossierDuCorpus),
                    // Le vivier de l'atelier lu, à défaut celui du publié, puis
                    // du paquet (iOS #1047).
                    daily = DiskDailyVerseRepository(
                        applicationContext,
                        listOfNotNull(workshopInUse, CorpusUpdater.dossierParDefaut(applicationContext)),
                    ),
                )
            },
        )["lecteurs-du-disque", CorpusReaders::class.java]
        val corpus = lecteursDuDisque.corpus
        val glossaire = lecteursDuDisque.glossary
        val prononciation = lecteursDuDisque.prononciation
        val shemot = lecteursDuDisque.shemot
        val sources = lecteursDuDisque.sources
        val chuqqotDuCorpus = lecteursDuDisque.chuqqot
        val index = lecteursDuDisque.index
        val vivier = lecteursDuDisque.daily
        val rapporteur = SentryReporter()
        val lecteur = FileReaderStore(applicationContext, rapporteur)

        // Le compte. Trois objets, et chacun ne sait qu'une chose : le coffre
        // range, le service parle au backend, le flux ouvre le navigateur.
        val coffre = CoffreDeJetons(applicationContext, rapporteur)
        val compte = ServiceDeCompte(getString(R.string.api_base), coffre)
        // Les droits du compte, et le registre. Le jeton vient de
        // `compte.jetonValide()` — **le seul** chemin de rafraîchissement : le
        // backend n'accepte qu'une présentation de chaque jeton long, et un
        // second chemin aurait pu déconnecter le lecteur.
        val droitsDuCompte = ServiceDesDroits(getString(R.string.api_base), compte::jetonValide)
        val synchronisation = ServiceDeSynchronisation(
            racine = getString(R.string.api_base),
            compte = compte,
            marques = lecteur,
            positions = lecteur,
            consentement = { coffre.consentement },
            rapporteur = rapporteur,
        )
        // Hors du coffre : la marque doit survivre à la perte de ce qu'elle
        // surveille (#1062).
        val surveillance = SessionLossWatch(
            PreferencesExpectedSessionStore(applicationContext),
            vaultReadable = { coffre.readable },
            session = coffre::lire,
        )
        if (surveillance.atLaunch()) sessionPerdue.value = true
        val flux = FluxDeConnexion(
            racineApi = getString(R.string.api_base),
            clientGoogle = getString(R.string.client_google),
            clientGitHub = getString(R.string.client_github),
        )

        // ## Les marques du lecteur, s'il a un compte
        //
        // Au lancement, une fois, et sans rien bloquer. Le corpus et les
        // marques voyagent séparément : l'un vient du site et ne demande aucun
        // compte, l'autre du backend et n'existe que s'il y en a un.
        //
        // `runBlocking` dans un fil à part plutôt qu'une coroutine de l'écran :
        // l'échange doit survivre à une rotation, et une portée liée à la
        // composition l'annulerait au milieu.
        //
        // ## La proposition « Retrouver vos annotations ? » (iOS #877)
        //
        // Sans consentement, l'échange ne fait que compter ce que le serveur
        // garde. S'il garde quelque chose, on le propose : juste après une
        // connexion, et au premier lancement d'une session qui synchronisait
        // avant que le consentement existe — sans quoi elle perdrait sa synchro
        // sans que rien ne le lui dise.
        val lancerLaSynchronisation: (Boolean) -> Unit = { proposer ->
            Thread {
                runCatching {
                    val bilan = kotlinx.coroutines.runBlocking { synchronisation.synchroniser() }
                    // Un renouvellement refusé pendant l'échange vide le coffre :
                    // on le dit tout de suite, sans attendre le lancement suivant.
                    if (surveillance.afterSync()) sessionPerdue.value = true
                    bilan ?: return@runCatching
                    if (proposer && !coffre.consentement) {
                        // La question est posée — ou n'avait pas lieu d'être :
                        // dans les deux cas, on ne la reposera pas au lancement.
                        coffre.consentement = false
                        bilan.enAttenteSurLeServeur.takeIf { it > 0 }?.let { annotationsEnAttente.value = it }
                    }
                }.onFailure { rapporteur.report(it, "synchronisation des marques") }
            }
                .apply { isDaemon = true }
                .start()
        }
        lancerLaSynchronisation(coffre.consentementJamaisDemande())

        // **La mise à jour du corpus, en fond, à chaque lancement.**
        //
        // Une correction de traduction ne devrait pas attendre une revue de
        // Play. Le vault bouge tous les jours ; l'app, bien plus rarement.
        //
        // Sans rien bloquer : l'app a déjà tout ce qu'il lui faut, dans son
        // paquet ou sur son disque. Le corpus s'écrit **en place**, fichier
        // par fichier, et l'oubli qui suit le rend visible tout de suite,
        // comme sur iOS : l'arborescence, le lexique, les ḥuqqot et les
        // sources se relisent (`CorpusReaders.reload`). Le livre et l'unité
        // ouverts ne bougent pas — `corpusChanged()` ne relit que la table des
        // matières ; le texte neuf paraît à la prochaine ouverture d'un livre,
        // que `ReadingModel` relit chaque fois. Rien ne se déplace sous les
        // yeux de quelqu'un qui lit.
        //
        // Une panne de réseau n'est pas une erreur : l'app lit ce qu'elle a.
        // Entre deux ouvertures, la tâche de fond fait le même travail toutes
        // les douze heures (`CorpusRefresh`).
        Thread {
            runCatching {
                synchronized(CorpusRefresh.corpusLock) {
                    CorpusUpdater(applicationContext, rapporteur = rapporteur, languages = chaineDesFiches).synchroniser()
                }
            }
                .onSuccess { remplaces ->
                    if (BackgroundSync.shouldReload(remplaces, null)) {
                        lecteursDuDisque.reload()
                        runBlocking { redrawDailyVerseWidgets(applicationContext) }
                    }
                }
                // La prise la plus large de l'app : elle enveloppait toute la
                // synchronisation et jetait tout. Un corpus qui ne se met
                // jamais à jour se voit — le texte ne bouge plus — mais rien
                // ne dit pourquoi, ni à qui.
                .onFailure { rapporteur.report(it, "synchronisation du corpus") }
        }
            .apply { isDaemon = true }
            .start()

        // ## Les langues sources, en fond, à chaque lancement
        //
        // La génération entière ou rien, désignée d'un geste. **Corpus et
        // sources s'oublient ensemble, dans le même geste** — après la tâche de
        // fond comme ici : une génération désignée fait tout relire, fiches
        // comprises. Les sources doivent basculer au même moment que les
        // fiches : à chaud seules, elles pointeraient vers des fiches d'une
        // autre génération (noach / noaḥ). iOS les applique à chaud aussi
        // (`refreshSources`), sans relire le reste ; relire davantage ne coûte
        // qu'une lecture de disque. « Rien de neuf » et une panne de réseau ne
        // laissent qu'une miette ; les autres refus se remontent — une garde
        // qui refuse sans le dire est un gel programmé (iOS).
        Thread {
            runCatching { synchronized(CorpusRefresh.sourcesLock) { SourcesUpdater(applicationContext).synchronize() } }
                .onSuccess { resultat ->
                    BackgroundSync.reportSources(resultat, rapporteur)
                    if (BackgroundSync.shouldReload(0, resultat)) lecteursDuDisque.reload()
                }
                .onFailure { rapporteur.report(it, "synchronisation des sources") }
        }
            .apply { isDaemon = true }
            .start()

        // ## L'atelier, en fond, à chaque lancement
        //
        // Le manifeste, puis les octets s'ils ont changé, posés dans une
        // génération neuve. Un échec ne remplace jamais ce qui est posé, et ne
        // notifie pas : il est seulement tracé.
        val workshop = WorkshopUpdater(applicationContext, getString(R.string.api_base), compte::jetonValide)
        Thread {
            runCatching { workshop.synchroniser() }
                .onSuccess { resultat ->
                    if (resultat is WorkshopUpdater.Resultat.Posee) {
                        WorkshopNotification.annoncer(applicationContext, resultat.manifeste)
                    }
                }
                .onFailure { rapporteur.report(it, "synchronisation de l'atelier") }
        }
            .apply { isDaemon = true }
            .start()

        setContent {
            val adresse by adresseRecue.collectAsState()
            val lecture: ReadingModel = viewModel(
                key = "lecture",
                factory = fabrique { ReadingModel(corpus, lecteur, lecteur, lecteur) },
            )
            val lexique: LexiconModel = viewModel(
                key = "lexique",
                factory = fabrique {
                    LexiconModel(
                        glossaire, prononciation, shemot, lecteursDuDisque.greekLexicon,
                        arrivals = FileArrivalsStore(File(applicationContext.filesDir, "lexicon-arrivals.json"), rapporteur),
                    )
                },
            )
            val chuqqot: ChuqqotModel = viewModel(
                key = "chuqqot",
                factory = fabrique {
                    ChuqqotModel(
                        chuqqotDuCorpus,
                        arrivals = FileArrivalsStore(File(applicationContext.filesDir, "chuqqot-arrivals.json"), rapporteur),
                    )
                },
            )
            // Les dates du paquet et non un fichier laissé par la version
            // d'avant : une installation neuve n'a jamais été mise à jour.
            val whatsNew: WhatsNewModel = viewModel(
                key = "whats-new",
                factory = fabrique {
                    WhatsNewModel(
                        version = BuildConfig.VERSION_NAME,
                        hasReadBefore = wasUpdated(applicationContext),
                        mayInterrupt = !LaunchNotificationPrompt.isAutomated(intent),
                        lastSeen = StoredLastSeenRelease(applicationContext),
                    )
                },
            )
            val qahal: QahalModel = viewModel(
                key = "qahal",
                factory = fabrique { QahalModel(vivier, corpus) },
            )
            val recherche: SearchModel = viewModel(
                key = "recherche",
                factory = fabrique { SearchModel(index, glossaire, corpus) },
            )
            val recents: RecentsModel = viewModel(
                key = "recents",
                factory = fabrique { RecentsModel(FileReadingTabsStore(applicationContext, rapporteur)) },
            )

            // **Le disque a changé sous nos pieds** : les dépôts ont oublié
            // (`CorpusReaders.reload`), encore faut-il que les modèles relisent
            // — un cache vidé ne change aucun état observé. Sur le fil
            // principal, où vivent les modèles, comme le `@MainActor` d'iOS.
            // La révision déjà dite est gardée par les lecteurs, qui survivent
            // à la rotation : une composition neuve ne la redit pas.
            val revisionDuDisque by lecteursDuDisque.revision.collectAsState()
            LaunchedEffect(revisionDuDisque) {
                if (revisionDuDisque != lecteursDuDisque.signalledRevision) {
                    lecteursDuDisque.signalledRevision = revisionDuDisque
                    lecture.corpusChanged()
                    lexique.glossaryChanged()
                    chuqqot.corpusChanged()
                }
            }

            // Une seule source de vérité pour les réglages : celle du modèle.
            // Une copie locale ici avait paru inoffensive tant que la feuille
            // de réglages était seule à écrire — mais deux états pour un même
            // réglage finissent toujours par diverger, et c'est « Le français
            // reçu » qui l'a montré : l'arborescence lisait l'un, la feuille
            // écrivait l'autre.
            val preferences = lecture.preferences

            // La demande des notifications au lancement (#473). Sa réponse
            // n'a rien à déclencher : le verset du jour est programmé de toute
            // façon, et notifiera dès que la permission sera là.
            val askNotifications = rememberLauncherForActivityResult(
                ActivityResultContracts.RequestPermission(),
            ) {}

            ONTTheme(theme = preferences.theme) {
            // Rempli par la racine, lu par les fiches.
            val passages = remember { mutableStateOf<PassageActions?>(null) }
            CompositionLocalProvider(
                LocalHebreuDInterface provides preferences.interfaceHebrewFont,
                LocalPassages provides passages,
            ) {
              CompositionLocalProvider(LocalBookNaming provides preferences.bookNaming) {
                val askForNotifications = {
                    if (LaunchNotificationPrompt.shouldAsk(this, intent)) {
                        LaunchNotificationPrompt.markAsked(this)
                        askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
                    }
                }
                // Les nouveautés d'abord, s'il y en a ; la demande
                // d'autorisation vient quand on les ferme, et non par-dessus.
                WhatsNewDialog(whatsNew, onClose = askForNotifications)
                AvecOuverture(
                    afterOpening = { if (!whatsNew.showIfPending()) askForNotifications() },
                ) {
                ClavierQuiSeRange {
                Racine(
                    lecture = lecture,
                    lexique = lexique,
                    chuqqot = chuqqot,
                    shemot = shemot,
                    sources = sources,
                    recherche = recherche,
                    recents = recents,
                    qahal = qahal,
                    vivier = vivier,
                    preferences = preferences,
                    onPreferences = { lecture.changerLesPreferences(it) },
                    adresse = adresse,
                    onAdresseSuivie = { adresseRecue.value = null },
                    coffre = coffre,
                    annotationsEnAttente = annotationsEnAttente,
                    sessionPerdue = sessionPerdue,
                    surveillance = surveillance,
                    synchroniser = lancerLaSynchronisation,
                    compte = compte,
                    droitsDuCompte = droitsDuCompte,
                    flux = flux,
                    forgetWorkshop = { Thread { workshop.oublier() }.start() },
                )
                }
                }
              }
            }
            }
        }
    }

    private fun <T : ViewModel> fabrique(creer: () -> T) = object : ViewModelProvider.Factory {
        @Suppress("UNCHECKED_CAST")
        override fun <V : ViewModel> create(modelClass: Class<V>): V = creer() as V
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalMaterial3ExpressiveApi::class)
@Composable
private fun Racine(
    adresse: String?,
    onAdresseSuivie: () -> Unit,
    lecture: ReadingModel,
    lexique: LexiconModel,
    chuqqot: ChuqqotModel,
    shemot: ShemotRepository,
    sources: SourcesRepository,
    recherche: SearchModel,
    recents: RecentsModel,
    qahal: QahalModel,
    vivier: DailyVerseRepository,
    preferences: ReadingPreferences,
    onPreferences: (ReadingPreferences) -> Unit,
    coffre: CoffreDeJetons,
    compte: ServiceDeCompte,
    droitsDuCompte: RightsRepository,
    flux: FluxDeConnexion,
    forgetWorkshop: () -> Unit,
    annotationsEnAttente: MutableState<Int?>,
    sessionPerdue: MutableState<Boolean>,
    surveillance: SessionLossWatch,
    synchroniser: (proposer: Boolean) -> Unit,
) {
    val theme = LocalReadingTheme.current
    val contexte = LocalContext.current
    // Les textes lus hors composition (messages éphémères) : par
    // `LocalResources`, qui suit la langue de l'app.
    val ressources = LocalResources.current
    val haptique = LocalHapticFeedback.current
    // `rememberSaveable` et non `remember` : `configChanges` n'est pas déclaré,
    // donc l'activité est recréée à chaque changement de configuration. Avec un
    // simple `remember`, tourner le téléphone renvoyait le lecteur à l'onglet
    // Bible, en haut de page, quel que soit l'endroit où il lisait.
    //
    // Et ça ne va pas s'arranger tout seul : en `targetSdk 36`, au-delà de
    // 600 dp de large, les fenêtres se redimensionnent librement et chaque
    // redimensionnement recrée l'activité. Ce qui ne se voyait qu'en tournant
    // le téléphone deviendrait une perte ordinaire sur tablette.
    //
    // L'onglet se range par son nom plutôt que par son rang : un `ordinal`
    // enregistré désignerait un autre onglet le jour où l'ordre changerait.
    var onglet by rememberSaveable(stateSaver = OngletSaver) {
        mutableStateOf(Onglet.BIBLE)
    }
    var ecran: Ecran by rememberSaveable(stateSaver = EcranSaver) {
        mutableStateOf(Ecran.Onglets)
    }
    // ## L'onglet Bible garde sa page (#699)
    //
    // Comme la pile de l'onglet Bible d'iOS : on quitte la lecture pour Récents
    // ou le Lexique, et toucher Bible rend la page où l'on était. Le retour,
    // « Terminé » ou toucher Bible pendant qu'on lit la referment : on revient
    // au sommaire. Une carte de Récents ouverte la **remplace** — la pile n'a
    // jamais qu'une page.
    var bibleGardeSaPage by rememberSaveable { mutableStateOf(false) }

    // ## Le panneau Qahal et la feuille du compte, sur téléphone
    //
    // `compact` est la largeur de **fenêtre** sous le seuil moyen — la même
    // mesure que `NavigationSuiteScaffold`, pour que la barre et le panneau
    // basculent ensemble.
    val compact = !currentWindowAdaptiveInfo().windowSizeClass
        .isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)
    // ## La liste et le détail, sur grande largeur (refonte #788)
    //
    // Sur une tablette en largeur « expanded », le Lexique garde sa liste à
    // gauche et ouvre la fiche dans un volet à droite, plutôt qu'en feuille
    // qui masquerait la liste. L'iPad n'a pas cette forme — il empile — :
    // c'est l'idiome de la tablette Android, le contenu reste le même.
    // Ouvertes ailleurs (une glose, la recherche), les fiches restent des
    // feuilles : la liste n'est pas là pour les accueillir.
    val listeEtDetail = currentWindowAdaptiveInfo().windowSizeClass
        .isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND)
    var ficheDuVolet: FicheDuVolet? by rememberSaveable(stateSaver = FicheDuVoletSaver) { mutableStateOf(null) }
    var panneauOuvert by rememberSaveable { mutableStateOf(false) }
    var compteOuvert by rememberSaveable { mutableStateOf(false) }
    // L'onglet de la barre qu'on retrouve quand Qahal ou le compte, visés
    // comme onglet (état enregistré, tablette repliée en téléphone), s'ouvrent
    // en panneau ou en feuille : l'onglet d'avant reste sélectionné.
    var ongletDeLaBarre by rememberSaveable(stateSaver = OngletSaver) { mutableStateOf(Onglet.BIBLE) }
    LaunchedEffect(compact, onglet) {
        when {
            onglet in ONGLETS_DE_LA_BARRE -> ongletDeLaBarre = onglet
            !compact -> Unit
            onglet == Onglet.QAHAL -> {
                panneauOuvert = true
                onglet = ongletDeLaBarre
            }
            onglet == Onglet.VOUS -> {
                compteOuvert = true
                onglet = ongletDeLaBarre
            }
        }
    }
    // Hors de la racine, le panneau n'a pas de sens : un passage ouvert, un
    // réglage poussé le referment.
    LaunchedEffect(ecran) { if (ecran != Ecran.Onglets) panneauOuvert = false }
    var terme: String? by rememberSaveable { mutableStateOf(null) }
    // La feuille de prononciation. Un booléen et non un contenu : la feuille
    // est unique, et son texte vit déjà dans le modèle.
    var prononciationOuverte: Boolean by rememberSaveable { mutableStateOf(false) }
    // Le Shem touché — un état distinct de `terme`. Les deux feuilles ne se
    // remplacent pas : elles ne parlent pas de la même chose, et un lecteur qui
    // ouvre un nom depuis une fiche de concept doit retrouver la sienne en
    // fermant.
    var shem: String? by rememberSaveable { mutableStateOf(null) }
    var sourceWord: String? by rememberSaveable { mutableStateOf(null) }
    // Le verset dont on a demandé la source — sa **position**, jamais son
    // numéro, et le titre de son unité pour l'en-tête de la feuille.
    var sourceDemandee: SourceRequest? by rememberSaveable(stateSaver = SourceRequest.Saver) { mutableStateOf(null) }
    // Le verset qu'un renvoi vient rejoindre — il fait **défiler**. La
    // désignation, elle, passe par `lecture.basculer` : l'auteur a arbitré que
    // le verset visé soit sélectionné comme s'il l'avait touché du doigt.
    // Arriver dans une unité de trente versets sans que rien ne marque celui
    // qu'on venait chercher, c'est arriver nulle part.
    var versetVise: Int? by remember { mutableStateOf(null) }
    // Vrai quand [versetVise] vient d'une arrivée **visée** — recherche,
    // « Reprendre », sélecteur — et reçoit le focus d'arrivée (iOS #608). Un
    // renvoi suivi le remet à faux : il défile, sans focus.
    var focusVise by remember { mutableStateOf(false) }
    // La place de cet appareil qu'on reprend, prise à l'arrivée : la position
    // continue de bouger ensuite, et ne doit pas redéplacer la page.
    var restoredPlace by remember { mutableStateOf<RestoredPlace?>(null) }

    // ## Récents et les champs d'onglet (iOS #608)
    //
    // Un texte **par onglet** : la Bible et Récents gardent chacun le leur, la
    // recherche le sien (`SearchModel`).
    var filtreDeLaBible by rememberSaveable { mutableStateOf("") }
    var filtreDeRecents by rememberSaveable { mutableStateOf("") }
    // Vrai entre un livre touché au sommaire et l'unité choisie : cette
    // arrivée-là crée une carte de Récents, les autres la font suivre.
    var depuisLeSommaire by remember { mutableStateOf(false) }
    val gestionDuFocus = LocalFocusManager.current
    val flouDeLaLecture = rememberHazeState()
    val mouvementReduit = rememberReducedMotion()
    // Tout le reste fait suivre la carte active — changer d'unité, défiler —,
    // dès le lancement : sans carte active, la lecture en devient une.
    LaunchedEffect(lecture.derniereLue) {
        lecture.derniereLue?.let { recents.follow(it.bookId, it.chapterId, it.verse, it.depth) }
    }
    // Une carte n'avance dans « Dernière ouverture » que si sa page arrive à
    // l'écran : ni au lancement, ni par « Mettre en lecture » (iOS #1281).
    val chapterOnScreen = lecture.chapitre?.id?.takeIf { ecran == Ecran.Lecture }
    LaunchedEffect(chapterOnScreen) {
        if (chapterOnScreen != null) recents.enterActiveTab()
    }
    // Une ḥuqqah lue alimente Récents, comme un chapitre (#1288).
    LaunchedEffect(chuqqot.position) {
        chuqqot.position?.let { recents.followChuqqah(it.id, it.block) }
    }

    // ## La pile des renvois suivis
    //
    // `remember` et non `rememberSaveable` : elle ne survit pas à la mort du
    // processus, et c'est assumé. Restaurer une pile de retour dont l'écran
    // d'arrivée a été reconstruit ailleurs donnerait un retour vers un état qui
    // n'existe plus — et un retour **faux** est pire qu'un retour perdu, c'est
    // la règle qu'`EcranSaver` écrit déjà pour `Ecran`.
    val retoursDeRenvoi = remember { mutableStateListOf<RetourDeLecture>() }

    // Hissé hors de `ChapterScreen` : c'est d'ici qu'on relève la hauteur avant
    // de suivre un renvoi, et d'ici qu'on la repose en revenant.
    val etatDeLecture = rememberLazyListState()
    var reglagesOuverts by rememberSaveable { mutableStateOf(false) }
    val messages = remember { SnackbarHostState() }
    // Lu une fois au coffre, tenu en mémoire ensuite : le coffre déchiffre à
    // chaque lecture, et cet état est consulté à chaque recomposition de
    // l'onglet « Vous ».
    var fournisseurConnecte by remember { mutableStateOf(coffre.fournisseur()) }
    var consentement by remember { mutableStateOf(coffre.consentement) }
    val allumerLeConsentement: () -> Unit = {
        coffre.consentement = true
        consentement = true
        synchroniser(false)
    }

    // « Retrouver vos annotations ? » — iOS #877, texte et boutons du catalogue.
    // « Les retrouver » allume le consentement et synchronise ; « Pas
    // maintenant » ne change rien. Les pierres tombales ne sont pas comptées.
    annotationsEnAttente.value?.let { nombre ->
        AlertDialog(
            onDismissRequest = { annotationsEnAttente.value = null },
            title = { Text(stringResource(FeaturesR.string.restore_annotations_title)) },
            text = { Text(pluralStringResource(FeaturesR.plurals.restore_annotations_message, nombre, nombre)) },
            confirmButton = {
                TextButton(onClick = {
                    annotationsEnAttente.value = null
                    allumerLeConsentement()
                }) { Text(stringResource(FeaturesR.string.restore_annotations)) }
            },
            dismissButton = {
                TextButton(onClick = { annotationsEnAttente.value = null }) {
                    Text(stringResource(FeaturesR.string.not_now))
                }
            },
        )
    }

    // Les droits du compte connecté — `GET /droits`. **Vides par défaut, et
    // vides sur toute panne** : ce n'est pas une garde, le serveur refuse le
    // registre en 403 à qui n'a pas le droit. Une panne ne peut donc que
    // masquer l'entrée « Administration », jamais en ouvrir une.
    var droits by remember { mutableStateOf(emptySet<String>()) }

    // ## La session perdue se dit (iOS #1068, #1062)
    //
    // Le coffre est déjà vide : l'écran cesse de montrer un compte ouvert, et
    // l'écran du compte garde « Session expirée » à côté des boutons jusqu'à
    // la reconnexion.
    var sessionExpiree by remember { mutableStateOf(false) }
    LaunchedEffect(sessionPerdue.value) {
        if (sessionPerdue.value) {
            sessionExpiree = true
            fournisseurConnecte = null
            consentement = false
            droits = emptySet()
        }
    }
    if (sessionPerdue.value) {
        val repondre = {
            sessionPerdue.value = false
            surveillance.acknowledged()
        }
        AlertDialog(
            onDismissRequest = repondre,
            title = { Text(stringResource(FeaturesR.string.session_lost_title)) },
            text = { Text(stringResource(FeaturesR.string.session_lost_message)) },
            confirmButton = {
                TextButton(onClick = {
                    repondre()
                    compteOuvert = true
                }) { Text(stringResource(FeaturesR.string.sign_in_again)) }
            },
            dismissButton = {
                TextButton(onClick = repondre) { Text(stringResource(FeaturesR.string.later)) }
            },
        )
    }
    val portee = rememberCoroutineScope()
    val briefMessages = remember(portee) { BriefMessages(portee, messages) }
    // La gomme emporte aussi les notes, sans rien demander : on offre de défaire.
    val confirmHighlight: (HighlightChange?) -> Unit = { change ->
        if (change != null) {
            briefMessages.show(
                ressources.getString(if (change.isRemoval) FeaturesR.string.highlight_removed else FeaturesR.string.highlighted),
                undoLabel = ressources.getString(FeaturesR.string.undo_action),
            ) { lecture.undo(change) }
        }
    }

    LaunchedEffect(Unit) { lecture.chargerLArborescence() }
    // Lus dès le lancement, et non à l'ouverture de leur onglet : le mois d'une
    // nouveauté part du jour où elle arrive sur l'appareil (#1190).
    LaunchedEffect(Unit) {
        lexique.charger()
        chuqqot.charger()
    }

    // ## Suivre une adresse reçue
    //
    // Elle vient d'une notification, d'un widget, ou d'une conversation. On la
    // consomme une fois — `onAdresseSuivie` la remet à null — sinon revenir sur
    // l'app rejouerait le dernier lien et arracherait le lecteur à sa page.
    //
    // La sélection est posée **une fois l'unité visée chargée**, et pas avant :
    // `ouvrir` charge dans une coroutine, et lire `chapitre` tout de suite
    // rendrait celui d'avant. On attend donc `chapitre.id == lien.uniteId` —
    // c'est cette égalité, et non une simple attente, qui garantit que les
    // versets désignés sont ceux de l'unité demandée.
    //
    // (Ce commentaire disait que `ouvrir` remettait la sélection à zéro. Ce
    // n'est plus vrai : `ouvrir` pose `chapitre` sans toucher à la sélection.
    // Vérifié le 10 décembre 2026, quand iOS a trouvé chez lui une course sur
    // la sélection d'un lien — la règle de son #459 est celle-ci.)
    // ## Le retour d'autorisation passe par le même canal que les liens
    //
    // `ont://auth/callback` arrive dans `adresseRecue` comme un renvoi
    // biblique. Il faut donc le reconnaître **avant** `LienProfond.lire`, qui
    // rendrait `null` et le laisserait tomber en silence — le lecteur serait
    // revenu du navigateur sans être connecté, et sans rien pour le dire.
    LaunchedEffect(adresse) {
        val retour = RetourDAutorisation.lire(adresse)
        if (retour != null) {
            val attente = coffre.enAttente()
            // Qu'on réussisse ou qu'on échoue, l'attente est consommée : un
            // vérificateur qui traîne serait réemployé au prochain retour, et
            // un vérificateur réemployé n'en est plus un.
            coffre.oublierLAttente()
            when {
                retour is RetourDAutorisation.Accorde && attente != null -> {
                    runCatching {
                        compte.ouvrir(
                            retour.fournisseur,
                            retour.code,
                            flux.adresseDeRetour(retour.fournisseur),
                            attente.second,
                        )
                    }.onSuccess {
                        coffre.noterLeFournisseur(retour.fournisseur.cle)
                        surveillance.signedIn()
                        sessionExpiree = false
                        fournisseurConnecte = retour.fournisseur.cle
                        consentement = coffre.consentement
                        // Comme iOS `completeSignIn` : un échange tout de suite,
                        // qui pose la proposition si le serveur garde des
                        // annotations que le consentement éteint retient là-bas.
                        synchroniser(true)
                        messages.showSnackbar(ressources.getString(FeaturesR.string.signed_in))
                    }.onFailure {
                        messages.showSnackbar(ressources.getString(FeaturesR.string.sign_in_failed))
                    }
                }
                // Un retour accordé sans vérificateur veut dire que le
                // processus est mort pendant l'aller-retour et que le coffre
                // n'a pas rendu ce qu'on y avait rangé. On ne tente pas
                // l'échange : il échouerait chez le fournisseur, et le message
                // parlerait d'autre chose.
                retour is RetourDAutorisation.Accorde ->
                    messages.showSnackbar(ressources.getString(FeaturesR.string.connection_dropped))
                else -> Unit
            }
            onAdresseSuivie()
            return@LaunchedEffect
        }
        val lien = adresse?.let { LienProfond.lire(it) } ?: return@LaunchedEffect
        when (lien) {
            is LienProfond.Lecture -> {
                onglet = Onglet.BIBLE
                bibleGardeSaPage = false
                ecran = Ecran.Onglets
            }
            is LienProfond.Livre -> {
                onglet = Onglet.BIBLE
                bibleGardeSaPage = false
                ecran = Ecran.Onglets
                lecture.ouvrir(lien.livreId)
            }
            is LienProfond.Unite -> {
                onglet = Onglet.BIBLE
                val opening = lecture.ouvrir(lien.livreId, lien.uniteId)
                ecran = Ecran.Lecture

                // ## Les versets demandés sont bornés à ceux qui existent
                //
                // Une adresse vient du dehors : elle peut avoir été retapée,
                // tronquée, ou bricolée. Sans cette borne, `?v=999` désignait
                // un verset absent — et la position de lecture retenue s'en
                // trouvait empoisonnée : la carte « Reprendre » aurait affiché
                // un renvoi qui n'existe pas, et le lancement suivant aurait
                // visé le vide.
                //
                // Le défaut a été trouvé côté iOS, à la faveur d'une question
                // qu'on s'est posée en accordant le format. Il ne se voit pas
                // dans le cas nominal — c'est exactement ce qu'un portage
                // recopie sans le remarquer.
                if (lien.versets.isNotEmpty()) {
                    // `ouvrir` charge dans une coroutine : on attend sa fin, et non
                    // un délai. Au premier lancement, la lecture du corpus dépasse
                    // cinq secondes, et le verset du lien se perdait (#1120).
                    opening.join()
                    val arrivee = lecture.chapitre?.takeIf { it.id == lien.uniteId }
                    val reels = arrivee?.verses?.map { it.n }?.toSet().orEmpty()
                    val retenus = lien.versets.filter { it in reels }
                    if (retenus.isNotEmpty()) {
                        // Celui d'une arrivée précédente ferait défiler ailleurs.
                        versetVise = null
                        lecture.deselectionner()
                        // Le même lien suivi deux fois : sans ces images, la
                        // sélection paraîtrait inchangée et la page resterait
                        // où le lecteur l'a menée.
                        withFrameNanos {}
                        withFrameNanos {}
                        retenus.forEach { lecture.basculer(it) }
                    }
                }
            }
        }
        onAdresseSuivie()
    }
    LaunchedEffect(onglet) {
        // Vous aussi : sa section « Le corpus » compte les entrées du lexique,
        // et sans ce chargement elle afficherait zéro à qui n'a jamais ouvert
        // l'onglet Lexique. `charger()` est idempotent — il rend la main tout
        // de suite si les entrées sont déjà là.
        if (onglet == Onglet.LEXIQUE || onglet == Onglet.VOUS) lexique.charger()
        if (onglet == Onglet.QAHAL) qahal.choisir()
        // Relu à chaque arrivée : une ḥuqqah validée arrive par le corpus.
        if (onglet == Onglet.HUQQOT) chuqqot.charger()
    }
    LaunchedEffect(panneauOuvert, compteOuvert) {
        if (compteOuvert) lexique.charger()
        if (panneauOuvert) qahal.choisir()
    }

    // ## Relire les droits en ouvrant l'onglet Compte, et à chaque connexion
    //
    // À l'ouverture de l'onglet, pas au lancement de l'app : c'est le seul écran
    // qui s'en sert, et un lecteur qui n'y vient jamais n'a pas à payer un appel
    // réseau. iOS fait de même (`.task(id: account.state)`).
    //
    // Le résultat **remplace** l'ensemble au lieu de s'y ajouter : une lecture
    // qui échoue retire donc une entrée déjà affichée. C'est la règle qui compte
    // le plus, et elle tient par construction — voir `DroitsAffiches`.
    LaunchedEffect(onglet, compteOuvert, fournisseurConnecte) {
        if (onglet != Onglet.VOUS && !compteOuvert) return@LaunchedEffect
        droits = withContext(Dispatchers.IO) {
            DroitsAffiches.lire(connecte = fournisseurConnecte != null, service = droitsDuCompte)
        }
    }

    val demanderLaPermission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) {
        // Refusée est une réponse : on programme quand même. Le travail ne
        // notifiera pas, et le jour où le lecteur change d'avis dans les
        // réglages système, le rappel est déjà là.
        VersetDuJourWorker.programmer(contexte, preferences.daily)
    }

    // Le retour défait une chose à la fois, de la plus fine à la plus large :
    // la sélection, puis l'écran. Fermer le chapitre alors qu'on venait de
    // désigner un verset serait une perte, pas un retour.
    //
    // ## Sauf quand on est arrivé par un renvoi, et alors il dépile d'abord
    //
    // Le renvoi désigne son verset en arrivant — l'auteur l'a arbitré. Cette
    // sélection-là n'est **pas** un geste du lecteur : elle est venue avec le
    // saut. Défaire d'abord ce qu'il n'a pas fait lui coûterait deux retours
    // pour rendre une lecture qu'il n'a quittée qu'une fois, et le premier
    // n'aurait aucun effet visible autre que d'éteindre le repère qu'il venait
    // d'obtenir.
    //
    // Dépiler restaure la lecture **entière** : l'unité, ses versets désignés,
    // et la hauteur où l'œil s'était arrêté.
    // ## Le retour prédictif (refonte #788)
    //
    // Le geste se suit au doigt : l'écran courant rétrécit et s'arrondit, et
    // celui où l'on revient se dessine dessous — `EcransEmpiles`. Seul un
    // changement d'écran se prévisualise : défaire une sélection ou revenir
    // d'un renvoi restent dans la même page, ils s'accomplissent au lâcher.
    // Le bouton retour et la navigation à trois boutons rendent un flux vide,
    // qui accomplit aussitôt.
    // Le volet ouvert, le retour le referme d'abord : c'est la forme d'un
    // détail qu'on quitte, et sans cela le geste sortirait de l'app.
    BackHandler(enabled = ecran == Ecran.Onglets && onglet == Onglet.LEXIQUE && listeEtDetail && ficheDuVolet != null) {
        ficheDuVolet = null
    }
    var retourEnCours by remember { mutableStateOf<RetourEnCours?>(null) }
    val retourAccompli: () -> Unit = {
        when {
            ecran is Ecran.Lecture && retoursDeRenvoi.isNotEmpty() -> {
                val retour = retoursDeRenvoi.removeAt(retoursDeRenvoi.lastIndex)
                lecture.ouvrir(retour.livreId, retour.uniteId)
                versetVise = null
                portee.launch {
                    val arrivee = withTimeoutOrNull(5_000) {
                        snapshotFlow { lecture.chapitre }
                            .filterNotNull()
                            .first { it.id == retour.uniteId }
                    }
                    if (arrivee != null) {
                        lecture.deselectionner()
                        retour.versets.forEach { lecture.basculer(it) }
                        // La hauteur se repose **sans animation** : on ne
                        // rejoue pas le trajet, on rend la page telle qu'elle
                        // était. Un défilement animé donnerait à croire qu'on
                        // avance encore.
                        etatDeLecture.scrollToItem(retour.rang, retour.decalage)
                    }
                }
            }
            lecture.selection.isNotEmpty() -> lecture.deselectionner()
            ecran is Ecran.Selecteur -> ecran = Ecran.Lecture
            else -> {
                bibleGardeSaPage = false
                ecran = Ecran.Onglets
            }
        }
    }
    PredictiveBackHandler(
        enabled = ecran != Ecran.Onglets ||
            lecture.selection.isNotEmpty() ||
            retoursDeRenvoi.isNotEmpty(),
    ) { progression ->
        val destination = when {
            ecran is Ecran.Lecture && retoursDeRenvoi.isNotEmpty() -> null
            lecture.selection.isNotEmpty() -> null
            ecran is Ecran.Selecteur -> Ecran.Lecture
            ecran != Ecran.Onglets -> Ecran.Onglets
            else -> null
        }
        try {
            progression.collect { evenement ->
                if (destination != null) {
                    retourEnCours = RetourEnCours(
                        destination = destination,
                        geste = BackGesture(
                            progress = evenement.progress,
                            fromRightEdge = evenement.swipeEdge == BackEventCompat.EDGE_RIGHT,
                        ),
                    )
                }
            }
            // Au lâcher, l'écran courant finit de s'effacer avant de céder la
            // place : la destination, déjà composée dessous, reste telle quelle.
            retourEnCours?.let { enCours ->
                animate(0f, 1f, animationSpec = tween(BACK_EXIT_MILLIS)) { sortie, _ ->
                    retourEnCours = enCours.copy(geste = enCours.geste.copy(exit = sortie))
                }
            }
            retourAccompli()
        } finally {
            retourEnCours = null
        }
    }


    // L'écran du compte, posé à deux endroits : l'onglet (tablette) et la
    // feuille du compte (téléphone). Une seule écriture, pour qu'ils ne
    // divergent pas.
    val recentsUi = rememberRecentsUi()
    val recentsCtx = RecentsContexte(
        livreDe = lecture::esquisse,
        chuqqahDe = { id -> chuqqot.chuqqot.firstOrNull { it.id == id } },
        francaisRecu = preferences.french,
        nommage = preferences.bookNaming,
        rangDesLivres = { lecture.tousLesLivres().withIndex().associate { (i, l) -> l.id to i } },
        messagesInSheet = { OntSnackbarHost(messages) },
    )
    // « Préparer la Bible » ouvre le chapitre en fond, sans quitter Récents :
    // c'est la page que l'onglet Bible rendra (#699).
    val prepareBible: (ReadingTab) -> Unit = { tab ->
        lecture.ouvrir(tab.bookId, tab.chapterId)
        versetVise = tab.verse
        restoredPlace = RestoredPlace(tab.chapterId, tab.verse, tab.arrivalDepth)
        bibleGardeSaPage = true
    }
    LaunchedEffect(recents) {
        recents.removals.collect { removal ->
            val text = when {
                removal.deletesAGroup -> ressources.getString(FeaturesR.string.group_deleted)
                removal.closedTabCount == 1 -> ressources.getString(FeaturesR.string.tab_closed)
                else -> ressources.getQuantityString(FeaturesR.plurals.tabs_closed, removal.closedTabCount, removal.closedTabCount)
            }
            briefMessages.show(text, undoLabel = ressources.getString(FeaturesR.string.undo_action)) {
                recents.reopen(removal)
                // Fermer le dernier onglet avait vidé la Bible : elle reprend
                // celui qui revient.
                val active = recents.current.activeTab
                if (!bibleGardeSaPage && ecran == Ecran.Onglets && active != null) prepareBible(active)
            }
        }
    }
    val remiseAuSommaire = {
        bibleGardeSaPage = false
        if (ecran == Ecran.Lecture) ecran = Ecran.Onglets
    }
    val ecranDuCompte: @Composable (avecTitre: Boolean) -> Unit = { avecTitre ->
        YouTab(
            avecTitre = avecTitre,
            preferences = preferences,
            slotsRediges = lecture.slotsRediges,
            slotsTotal = lecture.slotsTotal,
            versets = lecture.versets,
            entreesDeLexique = lexique.entrees.size,
            fournisseurConnecte = fournisseurConnecte,
            sessionExpiree = sessionExpiree,
            onPreferences = onPreferences,
            consentement = consentement,
            onConsentement = { allume ->
                if (allume) {
                    allumerLeConsentement()
                } else {
                    coffre.consentement = false
                    consentement = false
                }
            },
            peutAdministrer = DroitsAffiches.peutAdministrer(droits),
            releaseVersion = ReleaseNotes.of(BuildConfig.VERSION_NAME)?.version,
            onAller = {
            // Depuis la feuille du compte : on la referme, et le réglage
            // s'ouvre en plein écran comme depuis l'onglet.
            compteOuvert = false
            panneauOuvert = false
            ecran = Ecran.Reglage(it)
        },
            onConnecter = { cle ->
                val fournisseur = Fournisseur.entries.first { it.cle == cle }
                // Ranger **avant** d'ouvrir : le lecteur quitte l'app,
                // et le processus peut mourir pendant qu'il est chez le
                // fournisseur.
                val pkce = flux.preparer()
                coffre.poserEnAttente(cle, pkce.verificateur)
                flux.ouvrir(contexte, fournisseur, pkce.defi)
            },
            onDeconnecter = {
                compte.fermer()
                surveillance.leftOnPurpose()
                // Le coffre s'efface avec la session, consentement compris.
                consentement = false
                // La déconnexion voulue marque l'atelier à oublier : sans ça, le
                // texte non relu resterait lisible hors ligne après le compte.
                // Le lancement suivant l'efface et lit le public (iOS #717).
                forgetWorkshop()
                fournisseurConnecte = null
                // Les droits appartiennent au compte, pas à l'appareil :
                // un lecteur qui se connecte ensuite ne doit pas hériter,
                // même le temps d'une image, de l'entrée du précédent.
                droits = emptySet()
                portee.launch { messages.showSnackbar(ressources.getString(FeaturesR.string.signed_out)) }
            },
            enDeveloppement = BuildConfig.DEBUG,
            onPasEncore = {
                portee.launch {
                    messages.showSnackbar(
                        ressources.getString(FeaturesR.string.sign_in_with_sync),
                    )
                }
            },
        )
    }

    // ## La barre devient un rail quand l'écran s'élargit
    //
    // C'est le comportement d'iOS, qui pose `.tabViewStyle(.sidebarAdaptable)`
    // et voit sa barre d'onglets se muer en barre latérale sur iPad. Android
    // n'avait **rien** : la barre du bas restait la barre du bas, y compris sur
    // une tablette ou une fenêtre redimensionnée, où elle mange de la hauteur
    // pour rien alors que la largeur abonde.
    //
    // `NavigationSuiteScaffold` décide seul selon la largeur de fenêtre — et
    // c'est bien la **fenêtre**, pas l'écran : sous `targetSdk 36`, au-delà de
    // 600 dp, le lecteur redimensionne librement, et une mesure prise sur
    // l'écran mentirait à chaque poignée déplacée.
    //
    // `None` hors des onglets : en lecture ou dans un sélecteur, il n'y a pas
    // de destination à proposer, et un rail vide sur le côté d'un chapitre
    // n'est qu'une bande perdue.
    val couleursDeSuite = suiteCouleurs(theme)
    // ## Sur téléphone, Qahal et le compte quittent la barre (11 décembre 2026)
    //
    // Décision de Gloire, portée depuis iOS : la barre garde Bible et Lexique ;
    // Qahal devient un panneau découvert sous la vue principale (☰, ou un
    // glissement depuis le bord à la racine), et le compte un bouton rond en
    // bas du panneau, qui ouvre sa feuille. Sur tablette, rien ne change.
    PanneauDecouvert(
        ouvert = panneauOuvert,
        onOuvertChange = { panneauOuvert = it },
        bordActif = compact && ecran == Ecran.Onglets,
        panneau = {
            Box(Modifier.fillMaxSize().ontScreen().windowInsetsPadding(WindowInsets.systemBars)) {
                QahalTab(
                    chapitre = qahal.chapitre,
                    verset = qahal.verset,
                    preferences = preferences,
                    onPartager = { partager(contexte, it) },
                )
                // En bas à gauche, aligné sur le « Q » du titre Qahal, 28 dp
                // au-dessus de la zone sûre (iOS 2fbb3b9). iOS dit 16 dp, sa
                // marge ; ici le titre est à 20 dp (`QahalTab`) — c'est
                // l'alignement qui compte.
                BoutonDuCompte(
                    onClick = { compteOuvert = true },
                    modifier = Modifier.align(Alignment.BottomStart).padding(start = 20.dp, bottom = 28.dp),
                )
            }
        },
    ) {
    val tailleDesLibelles = tailleCommuneDesLibelles(
        Onglet.entries.filter { !compact || it in ONGLETS_DE_LA_BARRE }.map { it.libelle() },
        compact,
    )
    NavigationSuiteScaffold(
        navigationSuiteItems = {
            // La barre reste pendant la lecture, comme sur iOS : c'est par elle
            // qu'on passe à Récents et qu'on revient à sa page.
            if (ecran == Ecran.Onglets || ecran == Ecran.Lecture) {
                // Sur téléphone, Qahal et le compte ont quitté la barre.
                for (o in Onglet.entries.filter { !compact || it in ONGLETS_DE_LA_BARRE }) {
                    item(
                        selected = onglet == o,
                        // Le champ de l'onglet s'éteint **avant** le
                        // changement : sinon le clavier rouvrait dans le
                        // suivant (iOS #608, point 8).
                        onClick = {
                            gestionDuFocus.clearFocus()
                            when {
                                // Toucher l'onglet où l'on est déjà, en lisant :
                                // retour au sommaire, comme sur iOS.
                                o == Onglet.BIBLE && ecran == Ecran.Lecture -> {
                                    bibleGardeSaPage = false
                                    ecran = Ecran.Onglets
                                }
                                o == Onglet.BIBLE && bibleGardeSaPage -> {
                                    onglet = Onglet.BIBLE
                                    ecran = Ecran.Lecture
                                }
                                ecran == Ecran.Lecture -> {
                                    bibleGardeSaPage = true
                                    // La visée est accomplie : rejouée au retour,
                                    // elle ramènerait au verset d'arrivée au lieu
                                    // de la hauteur où l'on s'était arrêté.
                                    versetVise = null
                                    focusVise = false
                                    ecran = Ecran.Onglets
                                    onglet = o
                                }
                                else -> onglet = o
                            }
                        },
                        icon = {
                            Icon(
                                when (o) {
                                    Onglet.QAHAL -> Icons.Filled.Groups
                                    Onglet.BIBLE -> Icons.AutoMirrored.Filled.MenuBook
                                    Onglet.RECENTS -> Icons.Filled.Tab
                                    Onglet.LEXIQUE -> Icons.Filled.Translate
                                    Onglet.HUQQOT -> Icons.AutoMirrored.Filled.LibraryBooks
                                    Onglet.RECHERCHE -> Icons.Filled.Search
                                    Onglet.VOUS -> Icons.Filled.Person
                                },
                                contentDescription = o.libelle(),
                            )
                        },
                        // Un libellé d'onglet ne se coupe jamais au milieu du
                        // mot : à 2×, « Récents » devenait « Récen / ts ». Les
                        // cinq partagent une taille, celle où tient le plus
                        // long (tailleCommuneDesLibelles) : rétrécis chacun de
                        // son côté, « Rechercher » sortait plus petit que les
                        // autres (refonte #788).
                        label = {
                            Text(
                                o.libelle(),
                                maxLines = 1,
                                softWrap = false,
                                fontSize = tailleDesLibelles,
                            )
                        },
                        colors = couleursDeSuite,
                    )
                }
            }
        },
        layoutType = if (ecran == Ecran.Onglets || ecran == Ecran.Lecture) {
            NavigationSuiteScaffoldDefaults.calculateFromAdaptiveInfo(currentWindowAdaptiveInfo())
        } else {
            NavigationSuiteType.None
        },
        containerColor = ONTColors.background(theme),
    ) {
    // Un état par onglet : la barre repliée du Lexique ne replie pas celle de
    // la Bible, et chacune se retrouve comme on l'a laissée.
    val etatsDesBarres = Onglet.entries.associateWith { rememberTopAppBarState() }
    // Récents a son titre à lui — le nom du groupe courant, renommable — que
    // `RecentsBarTitle` dessine dans la même grande barre.
    // Changer de groupe rouvre la barre : la grille du groupe d'arrivée n'a
    // rien à voir avec le défilement du précédent.
    LaunchedEffect(recents.current.id) {
        etatsDesBarres.getValue(Onglet.RECENTS).apply {
            heightOffset = 0f
            contentOffset = 0f
        }
    }
    // ## Un écran, rendu pour lui-même (retour prédictif, refonte #788)
    //
    // Tout ce que l'écran dessine est fonction de **l'écran affiché**, et non
    // de `ecran` : pendant un geste de retour, la destination se rend dessous
    // pendant que l'écran courant suit le doigt. Les écritures, elles, vont
    // toujours à `ecran`. Ce qui n'existe qu'une fois — le flou de la carte,
    // les messages éphémères — ne s'attache qu'à l'instance du premier plan.
    @Composable
    fun CorpsDeLEcran(affiche: Ecran, auPremierPlan: Boolean) {
        // La page réserve cette hauteur en bas tant qu'un verset est choisi
        // (#1069), et un message bref se pose au-dessus. La dernière mesure
        // reste : la carte repart.
        var selectionCardHeight by remember { mutableIntStateOf(0) }
        val titreDeLEcran = when (val e = affiche) {
            Ecran.Lecture -> lecture.livre?.let(lecture::bookTitle).orEmpty()
            is Ecran.Selecteur -> stringResource(FeaturesR.string.go_to)
            is Ecran.Reglage -> when (e.ou) {
                DestinationVous.LECTURE -> stringResource(FeaturesR.string.reading_settings)
                DestinationVous.VERSET_DU_JOUR -> stringResource(FeaturesR.string.daily_verse)
                DestinationVous.PARUTIONS -> stringResource(FeaturesR.string.new_releases)
                DestinationVous.CATALOGUE -> "Design system"
                DestinationVous.REGISTRE_DES_DROITS -> stringResource(FeaturesR.string.registre_titre)
                DestinationVous.PRINTED_BIBLE -> stringResource(FeaturesR.string.printed_bible)
                DestinationVous.SOURCE_TEXTS -> stringResource(FeaturesR.string.source_texts)
                DestinationVous.LICENCES -> stringResource(FeaturesR.string.open_source_licenses)
                DestinationVous.NOUVEAUTES -> stringResource(FeaturesR.string.whats_new)
            }
            Ecran.Onglets -> null
        }
        val titreDeLOnglet: String? = when {
            affiche != Ecran.Onglets -> null
            onglet == Onglet.BIBLE -> stringResource(FeaturesR.string.app_name)
            onglet == Onglet.LEXIQUE -> stringResource(FeaturesR.string.tab_lexicon)
            // Une ḥuqqah ouverte porte son propre en-tête ; son retour est dans
            // la petite barre (`huqqahOuverte`).
            onglet == Onglet.HUQQOT && chuqqot.ouverte == null -> stringResource(FeaturesR.string.tab_huqqot)
            onglet == Onglet.VOUS && !compact -> stringResource(FeaturesR.string.compte)
            else -> null
        }
        val recentsEnGrandeBarre = affiche == Ecran.Onglets && onglet == Onglet.RECENTS
        val huqqahOuverte = affiche == Ecran.Onglets && onglet == Onglet.HUQQOT && chuqqot.ouverte != null
        val repliDeLaBarre = if (titreDeLOnglet != null || recentsEnGrandeBarre) {
            TopAppBarDefaults.exitUntilCollapsedScrollBehavior(etatsDesBarres.getValue(onglet))
        } else {
            null
        }
        Scaffold(
            // Transparent : le fond et son grain sont posés par `ontScreen`, en un
            // seul endroit, pour qu'ils ne puissent ni manquer ni se doubler.
            containerColor = Color.Transparent,
            // Le voile partout, sauf sur la page de lecture (iOS 9e5a350).
            modifier = Modifier
                .ontScreen(voile = affiche != Ecran.Lecture)
                // Branché seulement quand la grande barre est là : sans elle, sa
                // limite de repli n'est pas mesurée, et le comportement avalerait
                // le défilement de l'écran.
                .then(repliDeLaBarre?.let { Modifier.nestedScroll(it.nestedScrollConnection) } ?: Modifier),
            // Au-dessus de ce qui flotte en bas : la barre des groupes de Récents,
            // la carte d'un verset choisi. Leur hauteur suit la taille du texte.
            snackbarHost = {
                if (auPremierPlan) {
                    val floatingHeight = when {
                        affiche == Ecran.Lecture -> if (lecture.selection.isEmpty()) 0 else selectionCardHeight
                        affiche == Ecran.Onglets && onglet == Onglet.RECENTS -> recentsUi.floatingBarHeight
                        else -> 0
                    }
                    OntSnackbarHost(messages, Modifier.padding(bottom = with(LocalDensity.current) { floatingHeight.toDp() }))
                }
            },
            topBar = {
                if (titreDeLEcran != null) {
                    TopAppBar(
                        title = {
                            if (affiche == Ecran.Lecture) {
                                // Une pastille, pas un titre : elle dit où l'on est
                                // **et** elle s'ouvre. C'est le geste de YouVersion
                                // et de Bible Strong. Sans elle, aller de
                                // Bereshit 1 à Bereshit 18 demandait de revenir au
                                // sommaire, replier le livre, le déplier, viser.
                                //
                                // ## Elle suit le registre, et c'est ici que ça
                                // compte le plus
                                //
                                // Elle portait `chapitre.title` — « Bereshit 2 »,
                                // le nom ONT, identique dans les deux registres.
                                // Or c'est le seul endroit où le lecteur croise le
                                // mot **pendant** qu'il lit : le sommaire et le
                                // sélecteur se traversent, celle-ci reste sous les
                                // yeux. Si le réglage doit se voir quelque part,
                                // c'est ici.
                                //
                                // Une introduction garde son titre : elle n'a pas
                                // de rang à traduire.
                                // ## Une ligne, le seul nom du registre (iOS #608)
                                //
                                // Pont allumé : le pont ; éteint : le nom ONT. Puis
                                // le rang seul (« · 9 »), et la sélection en
                                // référence (« · 9 : 5 »). Une introduction porte
                                // le nom du livre selon le registre, sans petites
                                // capitales : c'est un repère, pas un titre (iOS
                                // #725). Seul le nom du livre se coupe.
                                val (livreDeLaPastille, suiteDeLaPastille) = lecture.chapitre?.let { u ->
                                    val livre = lecture.livre
                                    if (u.n <= 0) {
                                        return@let (livre?.let { Registre.title(it.ontName(lecture.preferences.bookNaming), it.french, lecture.preferences.french) } ?: u.title) to ""
                                    }
                                    val nom = when {
                                        livre == null -> ""
                                        Registre.frenchIsTitle(livre.french, lecture.preferences.french) ->
                                            Registre.title(livre.title, livre.french, receivedFrench = true)
                                        // Pont éteint : le nom ONT tel que le lecteur l'a
                                        // choisi — court ou complet, Alef ou 1 (iOS #674).
                                        else -> livre.ontName(lecture.preferences.bookNaming)
                                    }
                                    val rang = " · ${u.n}"
                                    nom to if (lecture.selection.isEmpty()) {
                                        rang
                                    } else {
                                        rang + ReferenceStyle.CHAPTER_VERSE_SEPARATOR + VerseRange.label(lecture.selection)
                                    }
                                } ?: (lecture.livre?.let(lecture::bookTitle).orEmpty() to "")
                                val livreDeLecture = lecture.livre
                                PastilleDeRenvoi(
                                    livre = livreDeLaPastille,
                                    suite = suiteDeLaPastille,
                                    // Le nom ONT est de l'hébreu : le jeton, même ici (#705).
                                    livreEnHebreu = lecture.chapitre != null && livreDeLecture != null &&
                                        !Registre.frenchIsTitle(livreDeLecture.french, lecture.preferences.french),
                                    onClick = { ecran = Ecran.Selecteur() },
                                )
                            } else {
                                Text(titreDeLEcran)
                            }
                        },
                        actions = {
                            if (affiche == Ecran.Lecture) {
                                // On règle la taille du texte quand on bute dessus,
                                // pas quand on y pense. Obliger à quitter le
                                // chapitre pour y aller, c'est garantir que
                                // personne n'y touchera jamais.
                                IconButton(onClick = { reglagesOuverts = true }) {
                                    Icon(
                                        Icons.Filled.FormatSize,
                                        contentDescription = stringResource(FeaturesR.string.reading_settings),
                                    )
                                }
                            }
                        },
                        navigationIcon = {
                            IconButton(
                                onClick = {
                                    // Le sélecteur revient à la lecture, pas au
                                    // sommaire : on l'a ouvert **depuis** un
                                    // chapitre, et le fermer ne doit pas le perdre.
                                    ecran = if (affiche is Ecran.Selecteur) {
                                        Ecran.Lecture
                                    } else {
                                        Ecran.Onglets
                                    }
                                },
                            ) {
                                // Une croix pour **fermer**, une flèche pour
                                // **revenir**. Le sélecteur porte déjà une flèche
                                // qui remonte d'une étape ; deux flèches empilées
                                // qui ne font pas la même chose se lisent comme un
                                // défaut, et on ne sait plus laquelle presser.
                                Icon(
                                    if (affiche is Ecran.Selecteur) {
                                        Icons.Filled.Close
                                    } else {
                                        Icons.AutoMirrored.Filled.ArrowBack
                                    },
                                    contentDescription = stringResource(
                                        if (affiche is Ecran.Selecteur) FeaturesR.string.close_without_changing else FeaturesR.string.back,
                                    ),
                                )
                            }
                        },
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = Color.Transparent,
                            titleContentColor = ONTColors.brandInk(theme),
                            navigationIconContentColor = ONTColors.brandInk(theme),
                            actionIconContentColor = ONTColors.brandInk(theme),
                        ),
                    )
                } else if (repliDeLaBarre != null) {
                    // ## Le grand titre se replie dans la barre (refonte #788)
                    //
                    // Chaque onglet posait son titre dans son propre contenu, à sa
                    // taille — 34, 32, 32 sp — et le Lexique ne l'annonçait même
                    // pas comme un titre. La barre Expressive le porte pour tous :
                    // grand au repos, il se replie au défilement et revient au
                    // moindre retour vers le haut, comme dans les apps Pixel.
                    LargeFlexibleTopAppBar(
                        title = {
                            if (recentsEnGrandeBarre) {
                                RecentsBarTitle(recentsUi, recents)
                            } else Text(
                                titreDeLOnglet.orEmpty(),
                                fontFamily = ONTFonts.display,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.semantics { heading() },
                            )
                        },
                        // « Sélection : N » en sous-titre de la barre, la place que
                        // Material lui donne ; elle était posée à 143 dp dans la page.
                        subtitle = recentsUi.selection
                            ?.takeIf { recentsEnGrandeBarre && it.isNotEmpty() }
                            ?.let { choisis -> { Text(stringResource(FeaturesR.string.selection_count, choisis.size)) } },
                        navigationIcon = {
                            // En renommage d'un groupe de Récents, ✕ prend la place
                            // du ☰ : il annule, comme sur iOS.
                            if (recentsEnGrandeBarre && recentsUi.renaming) {
                                IconButton(onClick = { recentsUi.renaming = false }) {
                                    Icon(Icons.Filled.Close, contentDescription = stringResource(FeaturesR.string.annuler))
                                }
                            } else if (compact && !(recentsEnGrandeBarre && recentsUi.searchingTabs)) {
                                IconButton(onClick = { panneauOuvert = true }) {
                                    Icon(Icons.Filled.Menu, contentDescription = stringResource(FeaturesR.string.tab_qahal))
                                }
                            }
                        },
                        actions = {
                            if (recentsEnGrandeBarre) {
                                RecentsActions(recentsUi, recents, recentsCtx, remiseAuSommaire)
                                Spacer(Modifier.width(8.dp))
                            }
                        },
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = Color.Transparent,
                            // Repliée, la barre passe au-dessus du texte qui défile :
                            // elle prend alors un niveau de surface de la palette ONT.
                            scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainer,
                            titleContentColor = ONTColors.inkStrong(theme),
                            navigationIconContentColor = ONTColors.brandInk(theme),
                            actionIconContentColor = ONTColors.brandInk(theme),
                        ),
                        scrollBehavior = repliDeLaBarre,
                    )
                } else if (compact || huqqahOuverte) {
                    TopAppBar(
                        title = {},
                        navigationIcon = {
                            if (huqqahOuverte) {
                                // Une ḥuqqah ouverte : le retour prend la place du
                                // ☰, dans la barre qui reste, et non plus en haut de
                                // la page, où il partait au premier défilement. Sans
                                // titre à côté (Gloire, 16/12/26). Sur tablette
                                // aussi : la barre n'y paraît que pour lui.
                                IconButton(onClick = { chuqqot.ouverte = null }) {
                                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(FeaturesR.string.tab_huqqot))
                                }
                            } else {
                                // ☰ en tête, à la racine de chaque onglet : il
                                // découvre le panneau Qahal. Son nom pour le lecteur
                                // d'écran est celui du panneau, comme sur iOS.
                                IconButton(onClick = { panneauOuvert = true }) {
                                    Icon(Icons.Filled.Menu, contentDescription = stringResource(FeaturesR.string.tab_qahal))
                                }
                            }
                        },
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = Color.Transparent,
                            navigationIconContentColor = ONTColors.brandInk(theme),
                            actionIconContentColor = ONTColors.brandInk(theme),
                        ),
                    )
                }
            },
        ) { marges ->
            Box(
                modifier = Modifier.fillMaxSize().padding(marges).onGloballyPositioned {
                    if (auPremierPlan && affiche == Ecran.Lecture) recentsUi.readingTop = it.positionInRoot().y
                },
            ) {
                // L'image de la carte ouverte, par-dessus la page tant qu'elle
                // n'est pas posée (#1274).
                recentsUi.cover?.takeIf { auPremierPlan }?.let { cover ->
                    ArrivalCoverLayer(cover, onGone = { recentsUi.cover = null }, Modifier.matchParentSize().zIndex(2f))
                    // Une ḥuqqah est posée quand son onglet a rejoint le bloc.
                    val landed = cover.chuqqahId != null && chuqqot.ouverte?.id == cover.chuqqahId && chuqqot.resume == null
                    LaunchedEffect(cover, landed) { if (landed) cover.settle() }
                }
                // ## La carte arrive et repart, elle ne clignote pas (refonte #788)
                //
                // Elle monte du bas en fondu, sur les ressorts du thème Expressive,
                // et redescend de même ; « Réduire les animations » les coupe. Le
                // renvoi affiché reste le dernier tant que la carte repart : sans
                // lui, elle descendrait vide.
                val carteVisible = affiche == Ecran.Lecture && lecture.selection.isNotEmpty()
                var dernierRenvoi by remember { mutableStateOf("") }
                if (carteVisible) dernierRenvoi = lecture.renvoiAffiche()
                val ressort = MaterialTheme.motionScheme.defaultSpatialSpec<IntOffset>()
                val fondu = MaterialTheme.motionScheme.defaultEffectsSpec<Float>()
                AnimatedVisibility(
                    visible = carteVisible,
                    enter = slideInVertically(ressort) { it } + fadeIn(fondu),
                    exit = slideOutVertically(ressort) { it } + fadeOut(fondu),
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .zIndex(1f)
                        .onSizeChanged { if (it.height > 0) selectionCardHeight = it.height },
                ) {
                    SelectionBar(
                        renvoi = dernierRenvoi,
                        dejaMarquee = lecture.selectionEstMarquee(),
                        onCouleur = { confirmHighlight(lecture.surligner(it)) },
                        onEffacer = { confirmHighlight(lecture.effacerLesMarques()) },
                        onPartager = {
                            val passage = lecture.chapitre?.verses
                                ?.filter { it.n in lecture.selection }
                                ?.joinToString(" ") { it.nodes.plainText() }
                                .orEmpty()
                            // **Le lien manquait, et il ne manquait que chez le
                            // destinataire.** Le texte partagé semblait complet
                            // depuis l'app ; celui qui le recevait n'avait aucun
                            // moyen d'ouvrir ce qu'on lui citait. iOS en pose un
                            // depuis toujours — c'est lui qui produit la carte
                            // d'aperçu avec la vignette de la marque.
                            val lien = lecture.chapitre?.let {
                                LienPublic.passage(it.bookId, it.id, lecture.selection)
                            }
                            // La forme vit dans `Partage`, pas ici. Écrite au
                            // point d'appel, elle s'écrivait deux fois — et les deux
                            // avaient déjà divergé : le verset du jour partait sans
                            // le lien que cet écran-ci y mettait.
                            partager(contexte, Partage.texte(passage, lecture.renvoi(), lien))
                        },
                        onFermer = lecture::deselectionner,
                        // Posée **sur** la page, et non sous elle : la page passe
                        // derrière la carte translucide (iOS #769, refonte #788).
                        pageAFlouter = flouDeLaLecture,
                    )
                }
                // La page de lecture est la source du flou de la carte des actions
                // (Haze, refonte #788) : la carte floute ce qui est dessous.
                Box(Modifier.fillMaxSize().then(if (auPremierPlan) Modifier.hazeSource(flouDeLaLecture) else Modifier)) {
                when {
                    lecture.chargement -> CircularProgressIndicator(
                        color = ONTColors.accent(theme),
                        modifier = Modifier.align(Alignment.Center),
                    )

                    affiche is Ecran.Selecteur -> ReferencePicker(
                        model = lecture,
                        livreCourant = lecture.livre?.id,
                        uniteCourante = lecture.chapitre?.id,
                        livreImpose = affiche.livre,
                        onAller = { livre, unite, verset ->
                            // Un livre ouvert depuis le sommaire crée une carte ;
                            // le reste fait suivre la carte active (iOS #608).
                            if (depuisLeSommaire) recents.open(livre, unite, verset)
                            depuisLeSommaire = false
                            lecture.ouvrir(livre, unite)
                            // Un verset choisi dans le sélecteur est une arrivée
                            // visée : le focus, et non plus une sélection.
                            versetVise = verset
                            restoredPlace = null
                            focusVise = verset != null
                            ecran = Ecran.Lecture
                        },
                    )

                    affiche is Ecran.Reglage -> when (affiche.ou) {
                        DestinationVous.LECTURE -> ReadingSettings(preferences, onPreferences, showsTheme = false)
                        DestinationVous.VERSET_DU_JOUR -> DailyVerseSettings(
                            preferences = preferences,
                            // Hors du fil principal, sur le vivier que l'app a
                            // déjà chargé : celui de l'atelier pèse 1,4 Mo
                            // (iOS #1052), et le décoder pendant la composition
                            // gelait l'écran à son ouverture.
                            apercu = produceState<String?>(null) {
                                value = withContext(Dispatchers.IO) { VersetDuJourWorker.apercu(vivier.pool()) }
                            }.value,
                            onChange = { rappel ->
                                onPreferences(preferences.copy(daily = rappel))
                                if (rappel.enabled &&
                                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                                ) {
                                    demanderLaPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                                } else {
                                    VersetDuJourWorker.programmer(contexte, rappel)
                                }
                            },
                        )
                        DestinationVous.PARUTIONS -> ParutionsSettings()
                        DestinationVous.CATALOGUE -> DSCatalog()
                        DestinationVous.PRINTED_BIBLE -> PrintedBibleScreen()
                        DestinationVous.SOURCE_TEXTS -> SourceTextCredits(sources)
                        DestinationVous.LICENCES -> OpenSourceLicenses()
                        DestinationVous.NOUVEAUTES ->
                            ReleaseNotes.of(BuildConfig.VERSION_NAME)?.let { WhatsNewContent(it) }
                        // Le registre se lit hors du fil principal : le service est
                        // bloquant. Le serveur revérifie le droit à chaque lecture —
                        // un 403 s'affiche, il ne se contourne pas.
                        DestinationVous.REGISTRE_DES_DROITS -> RegistreDesDroits(
                            charger = { withContext(Dispatchers.IO) { droitsDuCompte.registre() } },
                            accorder = { sujet, droits ->
                                withContext(Dispatchers.IO) { droitsDuCompte.accorder(sujet, droits) }
                            },
                            chargerLeJournal = { withContext(Dispatchers.IO) { droitsDuCompte.journal() } },
                        )
                    }

                    affiche is Ecran.Lecture -> {
                        val chapitre = lecture.chapitre
                        if (chapitre == null) {
                            Text(
                                lecture.echec ?: stringResource(FeaturesR.string.nothing_to_read),
                                color = ONTColors.inkSoft(theme),
                                modifier = Modifier.align(Alignment.Center),
                            )
                        } else {
                            GlissementDUnite(
                                peutAllerAvant = lecture.precedente() != null,
                                peutAllerApres = lecture.suivante() != null,
                                uniteCourante = chapitre.id,
                                // Le numéro montré dans le creux, comme sur iOS :
                                // il dit **où l'on va** avant d'y aller.
                                numeroAvant = lecture.precedente()?.n,
                                numeroApres = lecture.suivante()?.n,
                                onAvant = { lecture.precedente()?.let { lecture.aller(it) } },
                                onApres = { lecture.suivante()?.let { lecture.aller(it) } },
                            ) {
                            ChapterScreen(
                                chapitre = chapitre,
                                reglages = preferences,
                                livre = lecture.esquisse(chapitre.bookId),
                                versetVise = versetVise,
                                covered = { recentsUi.cover?.chapterId == chapitre.id },
                                onSettled = { recentsUi.cover?.takeIf { it.chapterId == chapitre.id }?.settle() },
                                depthToRestore = restoredPlace
                                    ?.takeIf { it.chapterId == chapitre.id && it.verse == versetVise }?.depth,
                                focusVise = focusVise,
                                etatListe = etatDeLecture,
                                selection = lecture.selection,
                                cardHeight = { selectionCardHeight },
                                onVerset = { n ->
                                    // Désigner un verset ouvre le mode sélection,
                                    // l'étend, ou le referme. **Trois** sensations
                                    // distinctes, pas deux : le système réserve
                                    // `LongPress` à l'entrée dans un mode,
                                    // `TextHandleMove` au déplacement d'une poignée
                                    // de sélection de texte — ce qu'étendre la
                                    // sélection est exactement —, et `ToggleOff` à
                                    // ce qu'on éteint.
                                    //
                                    // La troisième vient d'iOS, qui l'a posée avant
                                    // nous et pour une raison qui vaut ici :
                                    // **entrer dans un mode demande de l'attention,
                                    // en sortir rend la page.** Tant que fermer et
                                    // retirer un verset se sentaient pareil, c'était
                                    // le seul geste qu'on ne pouvait pas distinguer
                                    // sans regarder — or savoir sans regarder est
                                    // tout l'objet de ces vibrations.
                                    val dernier =
                                        lecture.selection.size == 1 && n in lecture.selection
                                    haptique.performHapticFeedback(
                                        when {
                                            lecture.selection.isEmpty() -> HapticFeedbackType.LongPress
                                            dernier -> HapticFeedbackType.ToggleOff
                                            else -> HapticFeedbackType.TextHandleMove
                                        },
                                    )
                                    lecture.basculer(n)
                                    lecture.retenir(n)
                                },
                                onPositionLue = { n, depth -> lecture.retenir(n, depth) },
                                marque = { verset -> lecture.surlignage(verset)?.color },
                                onShem = { lemme -> shem = lemme },
                                // ## Un renvoi ouvre la ḥuqqah qu'il désigne
                                //
                                // Publiée, sa page s'ouvre dans l'onglet Ḥuqqot
                                // (#273). Pas encore publiée, on dit la vérité, comme
                                // la fiche d'un lemme sans entrée : « pas encore
                                // lisible ici », jamais « introuvable ». Laisser le
                                // renvoi muet serait pire : coloré, donc promettant
                                // un ailleurs, et sourd au doigt.
                                onRenvoi = { cible ->
                                    portee.launch {
                                        val chuqqah = chuqqot.trouver(cible)
                                        if (chuqqah != null) {
                                            chuqqot.ouverte = chuqqah
                                            onglet = Onglet.HUQQOT
                                            // On sort de la lecture comme par la
                                            // barre : la Bible garde sa page.
                                            bibleGardeSaPage = true
                                            ecran = Ecran.Onglets
                                        } else {
                                            messages.showSnackbar(
                                                ressources.getString(FeaturesR.string.chuqqah_not_readable, cible),
                                            )
                                        }
                                    }
                                },
                                // ## Une référence répond toujours, résolue ou non
                                //
                                // L'auteur l'a arbitré à l'écran : toutes portent
                                // l'ambre et le pointillé, et l'apparence ne se
                                // scinde pas. Scinder aurait appris au lecteur à
                                // lire une marque de plus ; ici il touche, et le
                                // vide devient une réponse au lieu d'un silence.
                                //
                                // 208 des 915 références du corpus visent des
                                // livres que personne n'a traduits. Un toucher sans
                                // réponse s'y lit comme une panne de l'app, pas
                                // comme un état de la traduction.
                                onReference = { reference ->
                                    val cible = reference.cible
                                    val external = lecture.preferences.externalBible
                                        ?.takeIf { lecture.preferences.opensMissingVersesExternally }
                                    val externalUrl = external?.let(reference::urlIn)
                                    if (cible == null && external != null && externalUrl != null &&
                                        contexte.openIn(external, externalUrl)
                                    ) {
                                        // Le verset s'est ouvert ailleurs : rien à dire.
                                    } else if (cible == null) {
                                        // Le **nom du livre**, jamais un « ce
                                        // passage » générique : « Ésaïe n'est pas
                                        // encore traduit » dit ce qui manque et où
                                        // en est le projet. « Indisponible » ne dit
                                        // rien et se lit comme une panne.
                                        //
                                        // Un `Snackbar` là où iOS pose une alerte :
                                        // il n'y a rien à consulter, rien à faire
                                        // défiler, et c'est déjà la réponse que le
                                        // renvoi de chuqqah donne dix lignes plus
                                        // haut. Une boîte modale demanderait un
                                        // geste pour refermer ce qui n'a rien à
                                        // offrir.
                                        portee.launch {
                                            messages.showSnackbar(
                                                ressources.getString(FeaturesR.string.not_translated_yet, reference.livre),
                                            )
                                        }
                                    } else {
                                        val depart = lecture.chapitre
                                        // **Ne pas empiler sur soi-même.** Un
                                        // renvoi vise parfois l'unité qu'on lit
                                        // déjà — « voir plus haut au verset 4 » —,
                                        // et le retour ramènerait alors à l'endroit
                                        // d'où l'on n'est jamais parti.
                                        if (depart != null && depart.id != cible.unite) {
                                            retoursDeRenvoi.add(
                                                RetourDeLecture(
                                                    livreId = depart.bookId,
                                                    uniteId = depart.id,
                                                    versets = lecture.selection,
                                                    rang = etatDeLecture.firstVisibleItemIndex,
                                                    decalage =
                                                        etatDeLecture.firstVisibleItemScrollOffset,
                                                ),
                                            )
                                        }
                                        onglet = Onglet.BIBLE
                                        ecran = Ecran.Lecture
                                        lecture.ouvrir(cible.livre, cible.unite)
                                        portee.launch {
                                            // `ouvrir` charge dans une coroutine :
                                            // désigner tout de suite désignerait
                                            // dans l'unité d'avant. On attend celle
                                            // qu'on a demandée — avec une borne de
                                            // temps, faute de quoi un identifiant
                                            // inconnu suspendrait la coroutine pour
                                            // toujours.
                                            val arrivee = withTimeoutOrNull(5_000) {
                                                snapshotFlow { lecture.chapitre }
                                                    .filterNotNull()
                                                    .first { it.id == cible.unite }
                                            }
                                            // ## Le verset demandé est borné à ceux qui existent
                                            //
                                            // `cible` est calculée par le pipeline
                                            // contre la table des plages du corpus.
                                            // Elle peut viser un numéro que l'unité
                                            // ne porte pas si le corpus embarqué est
                                            // plus ancien que celui qui l'a produite
                                            // — et la position de lecture retenue
                                            // s'en trouverait empoisonnée. La leçon
                                            // vient des liens profonds, vingt lignes
                                            // plus haut ; elle vaut mot pour mot ici.
                                            val n = cible.verset
                                            val existe =
                                                arrivee?.verses.orEmpty().any { it.n == n }
                                            lecture.deselectionner()
                                            if (n != null && existe) {
                                                // La sélection **ordinaire**, celle
                                                // qu'un doigt obtient : l'auteur l'a
                                                // arbitré, et ce qu'elle ouvre chez
                                                // nous s'ouvre avec elle.
                                                lecture.basculer(n)
                                                versetVise = n
                                                restoredPlace = null
                                                focusVise = false
                                            } else {
                                                versetVise = null
                                            }
                                        }
                                    }
                                },
                                onTerme = { lemme ->
                                    lexique.charger()
                                    terme = lemme
                                },
                                // L'appui long montre la source. Sa vibration est
                                // celle de l'appui long du système : elle dit qu'un
                                // geste a abouti, pas qu'un verset est désigné.
                                onSource = { position ->
                                    haptique.performHapticFeedback(HapticFeedbackType.LongPress)
                                    lexique.charger()
                                    sourceDemandee = SourceRequest(position, chapitre.title)
                                },
                            )
                            }
                        }
                    }

                    onglet == Onglet.QAHAL -> QahalTab(
                        chapitre = qahal.chapitre,
                        verset = qahal.verset,
                        preferences = preferences,
                        onPartager = { partager(contexte, it) },
                    )

                    onglet == Onglet.BIBLE -> BibleTab(
                        model = lecture,
                        position = lecture.reprendre(),
                        filtre = filtreDeLaBible,
                        onFiltre = { filtreDeLaBible = it },
                        onReprendre = { position ->
                            lecture.ouvrir(position.bookId, position.chapterId)
                            versetVise = position.verse
                            restoredPlace = RestoredPlace(position.chapterId, position.verse, position.depth)
                            focusVise = true
                            ecran = Ecran.Lecture
                        },
                        onOuvrir = { livre, unite ->
                            if (unite == null) {
                                // Toucher un livre montre **ses unités**, il ne
                                // saute pas à la première. C'était le manque :
                                // aucun chemin vers un autre chapitre depuis le
                                // sommaire.
                                depuisLeSommaire = true
                                ecran = Ecran.Selecteur(livre)
                            } else {
                                lecture.ouvrir(livre, unite)
                                ecran = Ecran.Lecture
                            }
                        },
                    )

                    onglet == Onglet.RECENTS -> RecentsTab(
                        ui = recentsUi,
                        model = recents,
                        ctx = recentsCtx,
                        uniteDe = { if (it.chuqqahId == null) lecture.unite(it.bookId, it.chapterId) else null },
                        preferences = preferences,
                        filtre = filtreDeRecents,
                        onFiltre = { filtreDeRecents = it },
                        onOuvrir = { tab ->
                            val huqqah = tab.chuqqahId
                            if (huqqah != null) {
                                portee.launch {
                                    val found = chuqqot.trouver(huqqah)
                                    if (found != null) {
                                        chuqqot.resume = ChuqqotModel.Position(huqqah, tab.verse)
                                        chuqqot.ouverte = found
                                        onglet = Onglet.HUQQOT
                                        ecran = Ecran.Onglets
                                    } else {
                                        messages.showSnackbar(ressources.getString(FeaturesR.string.chuqqah_not_readable, huqqah))
                                    }
                                }
                            } else {
                                lecture.ouvrir(tab.bookId, tab.chapterId)
                                versetVise = tab.verse
                                restoredPlace = RestoredPlace(tab.chapterId, tab.verse, tab.arrivalDepth)
                                focusVise = tab.verse != null
                                onglet = Onglet.BIBLE
                                ecran = Ecran.Lecture
                            }
                        },
                        onPreparer = prepareBible,
                        onBible = {
                            onglet = Onglet.BIBLE
                            bibleGardeSaPage = false
                            ecran = Ecran.Onglets
                        },
                        onNouvelOnglet = {
                            onglet = Onglet.BIBLE
                            bibleGardeSaPage = false
                            ecran = Ecran.Onglets
                        },
                        onHuqqot = { showList ->
                            if (showList) chuqqot.ouverte = null
                            onglet = Onglet.HUQQOT
                            ecran = Ecran.Onglets
                        },
                        onRemiseAuSommaire = remiseAuSommaire,
                        onCompte = { compteOuvert = true },
                        mouvementReduit = mouvementReduit,
                    )

                    onglet == Onglet.RECHERCHE -> SearchScreen(
                        model = recherche,
                        francaisRecu = preferences.french,
                        livresRediges = lecture.slotsRediges,
                        livresTotal = lecture.slotsTotal,
                        onOuvrir = { livre, unite, verset ->
                            // Un résultat de recherche ouvre une carte de Récents.
                            recents.open(livre, unite, verset)
                            lecture.ouvrir(livre, unite)
                            // Le verset du résultat — ou celui qu'ouvre un titre —
                            // reçoit le focus d'arrivée.
                            versetVise = verset
                            restoredPlace = null
                            focusVise = verset != null
                            ecran = Ecran.Lecture
                        },
                    )

                    onglet == Onglet.HUQQOT -> ChuqqotTab(model = chuqqot, preferences = preferences)

                    onglet == Onglet.LEXIQUE && listeEtDetail -> Row(Modifier.fillMaxSize()) {
                        LexiconTab(
                            model = lexique,
                            onOuvrir = { ficheDuVolet = FicheDuVolet(it, EntryKind.TERM) },
                            onOuvrirUnNom = { ficheDuVolet = FicheDuVolet(it, EntryKind.NAME) },
                            onOpenSourceWord = { ficheDuVolet = FicheDuVolet(it, EntryKind.SOURCE_WORD) },
                            onOuvrirLaPrononciation = { prononciationOuverte = true },
                            modifier = Modifier.weight(0.42f),
                            selection = ficheDuVolet?.rowId,
                        )
                        VoletDeFiche(
                            fiche = ficheDuVolet,
                            lexique = lexique,
                            shemot = shemot,
                            preferences = preferences,
                            modifier = Modifier.weight(0.58f),
                        )
                    }

                    onglet == Onglet.LEXIQUE -> LexiconTab(
                        model = lexique,
                        onOuvrir = { terme = it },
                        onOuvrirUnNom = { shem = it },
                        onOpenSourceWord = { sourceWord = it },
                        onOuvrirLaPrononciation = { prononciationOuverte = true },
                    )

                    else -> ecranDuCompte(false)
                }
                }
            }
        }
    }

    EcransEmpiles(ecran = ecran, retour = retourEnCours) { affiche, auPremierPlan ->
        CorpsDeLEcran(affiche, auPremierPlan)
    }
    }
    }

    // La feuille du compte, pleine, qui monte par le bas.
    if (compteOuvert) {
        ONTModalSheet(
            onDismissRequest = { compteOuvert = false },
            containerColor = ONTColors.screenBackground(theme),
        ) {
            ecranDuCompte(true)
        }
    }

    if (reglagesOuverts) {
        ONTModalSheet(
            onDismissRequest = { reglagesOuverts = false },
            containerColor = ONTColors.screenBackground(theme),
        ) {
            ReadingSettingsSheet(
                chapitre = lecture.chapitre,
                preferences = preferences,
                onChange = onPreferences,
            )
        }
    }

    // ## La feuille du verset d'origine
    //
    // Un passage d'une fiche s'ouvre comme un renvoi : il referme les fiches et
    // s'empile sur la lecture en cours (iOS #1333).
    val passages = LocalPassages.current
    val openPassage: (Occurrence) -> Unit = { passage ->
        terme = null
        shem = null
        sourceWord = null
        sourceDemandee = null
        val depart = lecture.chapitre
        if (ecran == Ecran.Lecture && depart != null && depart.id != passage.chapterId) {
            retoursDeRenvoi.add(
                RetourDeLecture(
                    livreId = depart.bookId,
                    uniteId = depart.id,
                    versets = lecture.selection,
                    rang = etatDeLecture.firstVisibleItemIndex,
                    decalage = etatDeLecture.firstVisibleItemScrollOffset,
                ),
            )
        }
        onglet = Onglet.BIBLE
        ecran = Ecran.Lecture
        lecture.ouvrir(passage.bookId, passage.chapterId)
        versetVise = passage.verse
        restoredPlace = null
        focusVise = passage.verse != null
    }
    SideEffect {
        (passages as MutableState<PassageActions?>).value =
            PassageActions(openPassage, recherche::book, preferences.french)
    }

    // Composée **avant** les feuilles de fiche : une fiche ouverte depuis un mot
    // de l'hébreu se pose par-dessus, et la refermer rend le verset.
    sourceDemandee?.let { demande ->
        // Le lexique arrive en fond : la fonction change quand il est là, et les
        // cartes relisent leur fiche.
        val termes = lexique.entrees
        val ficheDUnMot = remember(termes, shemot) {
            { cible: CibleDuNiveauTrois ->
                when (cible) {
                    is CibleDuNiveauTrois.Term -> termes.firstOrNull { it.lemma == cible.lemma }
                        ?.let { WordEntry(it.title, it.hebrew, it.definition.orEmpty()) }
                    // Le corps se lit dans la part de sa lettre ; illisible, la
                    // fiche garde son titre plutôt que de disparaître (iOS).
                    is CibleDuNiveauTrois.Shem -> shemot.fiche(cible.lemma)
                        ?.let { WordEntry(it.title, null, shemot.definition(cible.lemma).orEmpty()) }
                }
            }
        }
        ONTModalSheet(
            onDismissRequest = { sourceDemandee = null },
            containerColor = ONTColors.background(theme),
        ) {
            LinkedEntries(lexique, shemot, preferences) {
                SourceVerseSheet(
                    unitTitle = demande.unitTitle,
                    position = demande.position,
                    sources = sources,
                    reglages = preferences,
                    entryOf = ficheDUnMot,
                    onOpenEntry = { cible ->
                        when (cible) {
                            is CibleDuNiveauTrois.Term -> terme = cible.lemma
                            is CibleDuNiveauTrois.Shem -> shem = cible.lemma
                        }
                    },
                )
            }
        }
    }

    shem?.let { lemme ->
        shemot.fiche(lemme)?.let { entree ->
            ONTModalSheet(
                onDismissRequest = { shem = null },
                containerColor = ONTColors.surface(theme),
            ) {
                LinkedEntries(lexique, shemot, preferences) {
                    ShemSheet(
                        entree = entree,
                        occurrences = remember(lemme) { shemot.occurrences(lemme) },
                        reglages = preferences,
                        lireLeCorps = shemot::definition,
                    )
                }
            }
        }
    }

    sourceWord?.let { key ->
        ONTModalSheet(
            onDismissRequest = { sourceWord = null },
            containerColor = ONTColors.surface(theme),
        ) {
            LinkedEntries(lexique, shemot, preferences) {
                SourceWordSheet(key = key, model = lexique, settings = preferences)
            }
        }
    }

    // La feuille de prononciation, présentée comme ses voisines.
    //
    // Elle ne s'ouvre que si le modèle porte le document : le pavé qui la
    // déclenche disparaît quand il est absent, mais l'état pourrait survivre à
    // une rotation. Le `?.let` rend cet accord explicite plutôt que supposé.
    if (prononciationOuverte) {
        lexique.prononciation?.let { feuille ->
            ONTModalSheet(
                onDismissRequest = { prononciationOuverte = false },
                containerColor = ONTColors.surface(theme),
            ) {
                PrononciationSheet(feuille = feuille, preferences = preferences)
            }
        }
    }

    terme?.let { lemme ->
        ONTModalSheet(
            onDismissRequest = { terme = null },
            containerColor = ONTColors.surface(theme),
        ) {
            LinkedEntries(lexique, shemot, preferences) {
                TermSheet(lemme = lemme, model = lexique, reglages = preferences)
            }
        }
    }
}

/**
 * La pastille de renvoi, dans la barre du haut.
 *
 * Elle dit où l'on est et s'ouvre d'un appui. Le chevron le signale : sans lui,
 * elle se lirait comme un titre, et personne ne penserait à la toucher.
 */
@Composable
private fun PastilleDeRenvoi(livre: String, suite: String, livreEnHebreu: Boolean, onClick: () -> Unit) {
    val theme = LocalReadingTheme.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(RoundedCornerShape(ONTRadius.pill))
            .background(ONTColors.brandInk(theme).copy(alpha = 0.10f))
            .clickable(onClick = onClick)
            .padding(start = 14.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
    ) {
        // **Le nom du livre cède, et seulement lui** (iOS #608) : un nom long —
        // « Apocalypse of Abraham · 2 » — poussait la pastille hors de la barre.
        // Le plafond était 170 dp fixes : avec le texte agrandi, il coupait un
        // nom qui tenait. Il est désormais la place que la barre laisse
        // (refonte #788) ; le rang et la sélection restent entiers.
        Row(Modifier.weight(1f, fill = false), verticalAlignment = Alignment.CenterVertically) {
            Text(
                livre,
                color = ONTColors.brandInk(theme),
                style = if (livreEnHebreu) hebreu(RoleDHebreu.Rappel) else LocalTextStyle.current.copy(fontSize = 16.sp),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            Text(suite, color = ONTColors.brandInk(theme), fontSize = 16.sp, maxLines = 1, softWrap = false)
        }
        Icon(
            Icons.Filled.ExpandMore,
            contentDescription = stringResource(FeaturesR.string.go_to_passage),
            tint = ONTColors.brandInk(theme),
        )
    }
}

/** Le partage système — le même d'un écran à l'autre. */
private fun partager(contexte: android.content.Context, texte: String) {
    contexte.startActivity(
        Intent.createChooser(
            Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, texte)
            },
            null,
        ),
    )
}

/**
 * Les couleurs des entrées de navigation, quelle que soit la forme.
 *
 * `NavigationSuiteScaffold` rend une barre, un rail ou un tiroir selon la
 * largeur, et chacun a son propre jeu de couleurs. Les poser une fois ici
 * garantit que le rail d'une tablette ressemble à la barre d'un téléphone —
 * sans quoi la même app aurait deux peaux selon l'appareil.
 *
 * La capsule reste teintée sur fond clair et pleine sur fond sombre, pour la
 * raison mesurée ailleurs : sur la nuit, l'icône et la capsule sont la même
 * couleur, et aucune opacité ne les distingue toutes les deux.
 */
@Composable
private fun suiteCouleurs(theme: ReadingTheme): NavigationSuiteItemColors {
    val capsule = if (theme.isDark) {
        ONTColors.brandInk(theme)
    } else {
        ONTColors.accent(theme).copy(alpha = 0.28f)
    }
    val icone = if (theme.isDark) ONTColors.onBrand(theme) else ONTColors.brandInk(theme)
    return NavigationSuiteDefaults.itemColors(
        navigationBarItemColors = NavigationBarItemDefaults.colors(
            selectedIconColor = icone,
            selectedTextColor = ONTColors.brandInk(theme),
            indicatorColor = capsule,
            unselectedIconColor = ONTColors.inkSoft(theme),
            unselectedTextColor = ONTColors.inkSoft(theme),
        ),
        navigationRailItemColors = NavigationRailItemDefaults.colors(
            selectedIconColor = icone,
            selectedTextColor = ONTColors.brandInk(theme),
            indicatorColor = capsule,
            unselectedIconColor = ONTColors.inkSoft(theme),
            unselectedTextColor = ONTColors.inkSoft(theme),
        ),
        navigationDrawerItemColors = NavigationDrawerItemDefaults.colors(
            selectedIconColor = icone,
            selectedTextColor = ONTColors.brandInk(theme),
            selectedContainerColor = capsule,
            unselectedIconColor = ONTColors.inkSoft(theme),
            unselectedTextColor = ONTColors.inkSoft(theme),
        ),
    )
}

/**
 * La taille commune des libellés de la barre : celle où le plus long tient
 * sur une ligne dans la largeur d'un onglet, sans dépasser `labelMedium` ni
 * descendre sous [PLANCHER_DES_LIBELLES].
 *
 * Mesuré en gras, pour que l'onglet choisi tienne aussi. Hors téléphone, le
 * rail laisse la place : la taille du thème.
 */
@Composable
private fun tailleCommuneDesLibelles(libelles: List<String>, compact: Boolean): TextUnit {
    val style = MaterialTheme.typography.labelMedium
    val densite = LocalDensity.current
    val mesureur = rememberTextMeasurer()
    val largeurDeLaFenetre = LocalWindowInfo.current.containerSize.width
    return remember(libelles, compact, largeurDeLaFenetre, densite, style) {
        if (!compact || libelles.isEmpty() || largeurDeLaFenetre == 0) return@remember style.fontSize
        val disponible = largeurDeLaFenetre / libelles.size - with(densite) { (MARGE_DES_LIBELLES * 2).roundToPx() }
        val plancher = with(densite) { PLANCHER_DES_LIBELLES.toSp() }.value
        fun plusLargeA(taille: Float) = libelles.maxOf {
            mesureur.measure(
                it,
                style.copy(fontSize = taille.sp, fontWeight = FontWeight.Bold),
                softWrap = false,
                maxLines = 1,
            ).size.width
        }
        // Mesuré à chaque taille, pas par une règle de trois : l'espacement des
        // lettres de `labelMedium` est fixe et ne rétrécit pas avec la fonte.
        var taille = style.fontSize.value
        while (taille > plancher && plusLargeA(taille) > disponible) taille -= 0.5f
        maxOf(plancher, taille).sp
    }
}

/** En dp, pas en sp : en sp le plancher grandirait avec l'échelle, et à 2× « Rechercher » ne tiendrait plus. */
private val PLANCHER_DES_LIBELLES = 10.dp

/** L'air laissé de chaque côté d'un libellé, dans la largeur de son onglet. */
private val MARGE_DES_LIBELLES = 4.dp

/**
 * La demande de la feuille du verset d'origine : **où** — la position, jamais le
 * numéro — et le titre ONT de l'unité pour son en-tête. Sauvegardée comme les
 * autres feuilles : une rotation recrée l'activité, et le lecteur doit retrouver
 * la feuille qu'il lisait.
 */
private data class SourceRequest(val position: VersePosition, val unitTitle: String) {
    companion object {
        val Saver: androidx.compose.runtime.saveable.Saver<SourceRequest?, Any> =
            androidx.compose.runtime.saveable.listSaver(
                save = { r -> r?.let { listOf(it.position.book, it.position.unit, it.position.position, it.unitTitle) }.orEmpty() },
                restore = { l ->
                    if (l.size < 4) {
                        null
                    } else {
                        SourceRequest(VersePosition(l[0] as String, l[1] as String, l[2] as Int), l[3] as String)
                    }
                },
            )
    }
}

private data class RestoredPlace(val chapterId: String, val verse: Int?, val depth: Double?)
