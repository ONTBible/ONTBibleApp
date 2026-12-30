package com.labibleont.ont.corpus

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.labibleont.ont.data.bundle.ShemotLanguage
import com.labibleont.ont.data.remote.BackgroundSync
import com.labibleont.ont.data.remote.CorpusUpdater
import com.labibleont.ont.data.remote.DiskChuqqotRepository
import com.labibleont.ont.data.remote.DiskCorpusRepository
import com.labibleont.ont.data.remote.DiskDailyVerseRepository
import com.labibleont.ont.widget.redrawDailyVerseWidgets
import com.labibleont.ont.data.remote.DiskGlossaryRepository
import com.labibleont.ont.data.remote.DiskPrononciationRepository
import com.labibleont.ont.data.remote.DiskSearchIndex
import com.labibleont.ont.data.remote.ChainedShemotRepository
import com.labibleont.ont.data.remote.DiskSourceLexiconRepository
import com.labibleont.ont.data.remote.DiskSourcesRepository
import com.labibleont.ont.data.remote.SourcesUpdater
import com.labibleont.ont.kit.corpus.Registre
import com.labibleont.ont.observabilite.SentryReporter
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withContext

/**
 * La mise à jour du corpus **sans que l'app soit ouverte** — le pendant de
 * `CorpusRefresh` d'iOS.
 *
 * ## Le problème que ça résout
 *
 * La synchronisation du lancement ne travaille qu'au lancement. Une correction
 * publiée un mardi n'atteint donc un lecteur que le jour où il rouvre l'app — et
 * quelqu'un qui lit chaque soir à la même heure, l'app laissée ouverte en
 * arrière-plan, recevrait toujours le texte de la veille.
 *
 * ## WorkManager plutôt que `BGTaskScheduler`
 *
 * iOS ne connaît qu'une tâche qui s'exécute une fois et disparaît : il faut la
 * replanifier **en premier** à chaque exécution. WorkManager offre un travail
 * **périodique**, que le système relance seul ; la replanification n'a donc
 * pas d'équivalent à écrire ici. Comme sur iOS, l'intervalle est un plancher,
 * pas un rendez-vous : Android regroupe et diffère selon la batterie et l'usage.
 *
 * ## Corpus **et** sources
 *
 * La tâche d'iOS ne synchronise que le corpus. Ici, décision d'iOS du
 * 24 décembre 2026 : les deux, puis l'oubli et les signaux des modèles
 * ([BackgroundSync]).
 */
public object CorpusRefresh {

    private const val WORK_NAME = "corpus-refresh"

    /**
     * Douze heures, comme iOS. Deux fenêtres par jour valent mieux qu'une, et
     * c'est aussi le **premier délai** : sans lui, WorkManager lance la
     * première période aussitôt planifiée — c'est-à-dire au lancement, en même
     * temps que la synchronisation du lancement qu'elle doublerait.
     */
    private const val INTERVAL_HOURS = 12L

    /**
     * Un seul téléchargeur à la fois par dossier. Le lancement et la tâche de
     * fond tournent dans **le même processus** quand l'app est ouverte, et
     * aucun des deux updaters n'a été écrit pour un second écrivain concurrent
     * (le registre d'empreintes du corpus, la génération candidate des sources).
     */
    internal val corpusLock: Any = Any()
    internal val sourcesLock: Any = Any()

    /**
     * Les lecteurs de disque de l'app ouverte — vide quand elle ne l'est pas.
     *
     * ## Pourquoi un registre de processus
     *
     * WorkManager exécute le travail dans le processus de l'app. Si elle est
     * ouverte, ses dépôts et ses modèles sont là, en mémoire : il suffit que le
     * `Worker` les trouve. Si elle ne l'est pas, le registre est vide et il n'y
     * a rien à oublier — le lancement suivant lira le disque.
     *
     * Un ensemble plutôt qu'un champ : rien n'empêche deux lecteurs vivants à
     * la fois (une activité qui se recrée pendant que l'ancienne finit), et
     * oublier chez les deux est sans risque. Pas de référence faible : chaque
     * [CorpusReaders] se retire lui-même à `onCleared`.
     *
     * Un `StateFlow` de « génération du corpus » observé directement par les
     * modèles a été écarté : il les aurait fait dépendre d'un signal du disque,
     * alors qu'ils ne connaissent que des ports — et l'oubli des dépôts doit
     * précéder leur relecture, ce qu'un seul geste ([CorpusReaders.reload])
     * garantit mieux que deux abonnés qui s'ignorent.
     */
    private val openReaders = CopyOnWriteArraySet<CorpusReaders>()

    internal fun attach(readers: CorpusReaders) {
        openReaders.add(readers)
    }

    internal fun detach(readers: CorpusReaders) {
        openReaders.remove(readers)
    }

    /** Fait relire le disque à l'app ouverte, s'il y en a une. */
    internal fun reloadOpenApp() {
        openReaders.forEach { it.reload() }
    }

    /**
     * Planifie la tâche, **sans la replanifier** si elle existe déjà : `KEEP`.
     *
     * Appelé à chaque démarrage du processus ([com.labibleont.ont.ONTApplication]).
     * `REPLACE` ou `UPDATE` remettraient le premier délai à zéro à chaque
     * ouverture, et quelqu'un qui ouvre l'app plus d'une fois par douze heures
     * ne verrait jamais la tâche s'exécuter.
     */
    public fun schedule(context: Context) {
        val request = PeriodicWorkRequestBuilder<CorpusRefreshWorker>(INTERVAL_HOURS, TimeUnit.HOURS)
            .setInitialDelay(INTERVAL_HOURS, TimeUnit.HOURS)
            // Sans réseau, la tâche n'aurait rien à faire : autant que le
            // système ne la réveille pas pour rien.
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context)
            .enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.KEEP, request)
    }
}

/**
 * La tâche elle-même : une passe de [BackgroundSync], puis l'oubli chez l'app
 * ouverte si quelque chose de neuf est posé.
 */
public class CorpusRefreshWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val reporter = SentryReporter()
        // La langue des fiches traduites, lue comme `MainActivity` la lit.
        // Pas `Registre.interfaceLanguage` : sans activité dans ce processus,
        // il vaut son défaut (« fr ») et ferait télécharger les fiches d'une
        // autre langue que celle de l'interface.
        val languages = applicationContext.resources.configuration.locales[0].let {
            ShemotLanguage.chain(Registre.interfaceLanguageOf(it.language, it.script, it.country), ShemotLanguage.deviceRegion())
        }
        val changed = BackgroundSync.run(
            syncCorpus = {
                synchronized(CorpusRefresh.corpusLock) {
                    CorpusUpdater(applicationContext, rapporteur = reporter, languages = languages).synchroniser()
                }
            },
            syncSources = {
                synchronized(CorpusRefresh.sourcesLock) { SourcesUpdater(applicationContext).synchronize() }
            },
            reporter = reporter,
        )
        reporter.breadcrumb("corpus rafraîchi en arrière-plan : ${if (changed) "neuf" else "rien de neuf"}")
        if (changed) {
            CorpusRefresh.reloadOpenApp()
            redrawDailyVerseWidgets(applicationContext)
        }
        // Succès même quand rien n'a changé, comme iOS : la tâche a fait ce
        // qu'on lui demandait. `retry()` ferait relancer une passe qui n'a
        // rien à rattraper — les pannes sont déjà remontées, et la période
        // suivante réessaiera de toute façon.
        Result.success()
    }
}

/**
 * **Les lecteurs de disque de l'app**, gardés d'une recréation de l'activité à
 * l'autre — et le seul endroit qui sait les faire oublier.
 *
 * ## Pourquoi un `ViewModel`
 *
 * Les modèles d'écran sont des `ViewModel` : ils survivent à une rotation, et
 * gardent les dépôts que leur fabrique leur a donnés à la **première**
 * création. Des dépôts recréés à chaque `onCreate` auraient donc deux vies :
 * ceux des modèles, d'avant la rotation, et ceux de l'activité, d'après. Un
 * oubli n'aurait atteint que l'une. Les tenir ici, dans le même magasin que
 * les modèles, n'en laisse qu'une.
 *
 * ## L'ordre : oublier, puis dire
 *
 * [reload] vide les caches **puis** avance [revision], dans le même fil ; la
 * composition observe [revision] et appelle `corpusChanged()` /
 * `glossaryChanged()` sur le fil principal. Les modèles relisent donc des
 * dépôts déjà oubliés — l'ordre d'iOS (`oublier()` puis `Task { @MainActor }`).
 */
internal class CorpusReaders(
    val corpus: DiskCorpusRepository,
    val glossary: DiskGlossaryRepository,
    val prononciation: DiskPrononciationRepository,
    val shemot: ChainedShemotRepository,
    val greekLexicon: DiskSourceLexiconRepository,
    val sources: DiskSourcesRepository,
    val chuqqot: DiskChuqqotRepository,
    val index: DiskSearchIndex,
    val daily: DiskDailyVerseRepository,
) : ViewModel() {

    private val changes = MutableStateFlow(0)

    /** Avance d'un cran à chaque [reload] : la composition s'en sert pour prévenir les modèles. */
    val revision: StateFlow<Int> = changes.asStateFlow()

    /**
     * La dernière [revision] dont les modèles ont été prévenus. Ici et non dans
     * la composition : elle survit à la rotation, et une composition neuve ne
     * re-prévient pas pour un changement déjà dit.
     */
    @Volatile
    var signalledRevision: Int = 0

    init {
        CorpusRefresh.attach(this)
    }

    /**
     * Le geste d'iOS, à l'identique : corpus, lexique, prononciation, fiches,
     * recherche, ḥuqqot **et** sources oubliés ensemble. Sûr depuis n'importe
     * quel fil.
     */
    fun reload() {
        corpus.oublier()
        glossary.oublier()
        prononciation.oublier()
        shemot.oublier()
        greekLexicon.oublier()
        index.oublier()
        chuqqot.oublier()
        sources.oublier()
        daily.oublier()
        changes.update { it + 1 }
    }

    override fun onCleared() {
        CorpusRefresh.detach(this)
    }
}
