package com.labibleont.ont.data.remote

import android.content.Context
import com.labibleont.ont.data.bundle.AssetChuqqotRepository
import com.labibleont.ont.data.bundle.AssetCorpusRepository
import com.labibleont.ont.data.bundle.AssetGlossaryRepository
import com.labibleont.ont.data.bundle.AssetLoader
import com.labibleont.ont.data.bundle.AssetSearchIndex
import com.labibleont.ont.data.bundle.AssetShemotRepository
import com.labibleont.ont.data.bundle.AssetSourcesRepository
import com.labibleont.ont.data.bundle.SourcesShelf
import com.labibleont.ont.data.bundle.ShemotLanguage
import com.labibleont.ont.data.bundle.ShemotShelf
import com.labibleont.ont.data.bundle.versDomaine
import com.labibleont.ont.data.schema.Book as DtoBook
import com.labibleont.ont.data.schema.ChuqqotFile
import com.labibleont.ont.data.schema.CorpusFile
import com.labibleont.ont.data.schema.GlossaryFile
import com.labibleont.ont.data.schema.OccurrencesFile
import com.labibleont.ont.data.schema.PrononciationFile
import com.labibleont.ont.data.schema.SearchFile
import com.labibleont.ont.data.schema.ontJson
import com.labibleont.ont.kit.corpus.Block
import com.labibleont.ont.kit.corpus.Book
import com.labibleont.ont.kit.corpus.Chuqqah
import com.labibleont.ont.kit.corpus.Corpus
import com.labibleont.ont.kit.corpus.ShemEntry
import com.labibleont.ont.kit.glossary.GlossaryEntry
import com.labibleont.ont.kit.glossary.Occurrence
import com.labibleont.ont.kit.ports.ChuqqotRepository
import com.labibleont.ont.kit.ports.CorpusRepository
import com.labibleont.ont.kit.ports.FeuilleDePrononciation
import com.labibleont.ont.kit.ports.GlossaryRepository
import com.labibleont.ont.kit.ports.PrononciationRepository
import com.labibleont.ont.kit.ports.SearchIndex
import com.labibleont.ont.kit.ports.ShemotRepository
import com.labibleont.ont.kit.ports.SourcesRepository
import com.labibleont.ont.kit.search.SearchRecord
import com.labibleont.ont.kit.sources.BookSources
import com.labibleont.ont.kit.sources.SourceUnit
import java.io.File

/**
 * Le corpus, lu du disque quand il y est, du bundle sinon.
 *
 * ## Le bundle n'est pas un repli, c'est le socle
 *
 * L'app embarque un corpus complet : elle fonctionne au premier lancement, sans
 * réseau, et fonctionnera toujours. **Le disque ne fait que le recouvrir,
 * fichier par fichier.**
 *
 * Un livre téléchargé recouvre son homologue ; les autres continuent de venir du
 * bundle. Un téléchargement raté ne laisse donc aucun trou — il laisse ce qui
 * était là.
 *
 * ## Le recouvrement est par fichier, pas par lot
 *
 * Recouvrir en bloc — « tout le disque ou tout le bundle » — obligerait à
 * décider quoi faire quand sept livres sur huit sont arrivés. Fichier par
 * fichier, la question ne se pose pas : chaque morceau est le plus récent dont
 * on dispose.
 *
 * ## Et le disque ne gagne pas toujours
 *
 * C'est la leçon qui a coûté le plus cher. Le disque l'emportait sans condition,
 * si bien qu'une build neuve se faisait écraser au premier lancement par le
 * corpus publié — plus ancien tant que le site n'avait pas republié. Une build
 * portant 1 913 noms propres en affichait 217.
 *
 * L'arbitrage vit dans [CorpusUpdater.plusRecentQueLeBundle] : le disque n'est
 * rempli que par un manifeste dont on a **prouvé** qu'il est plus récent. Ici,
 * on lit ce qui s'y trouve sans avoir à se reposer la question.
 */
public class DiskCorpusRepository(
    private val context: Context,
    private val dossier: File = CorpusUpdater.dossierParDefaut(context),
) : CorpusRepository {

    private val bundle = AssetCorpusRepository(context)

    override fun corpora(): kotlin.collections.List<Corpus> =
        lire<CorpusFile>("corpus.json")?.corpora?.map { it.versDomaine() } ?: bundle.corpora()

    override fun book(id: String): Book =
        lire<DtoBook>("books/$id.json")?.versDomaine() ?: bundle.book(id)

    private inline fun <reified T> lire(nom: String): T? = lireDuDisque(dossier, nom)

    /**
     * Rien à oublier : l'arborescence et les livres se relisent **à chaque
     * demande**, là où iOS les garde sous verrou. Posé pour que la composition
     * oublie tous les dépôts d'un même geste (iOS `oublier()`), sans avoir à
     * savoir lesquels mémorisent — le jour où celui-ci mémorisera, l'appel
     * est déjà là.
     */
    public fun oublier() {}
}

/** Le lexique, disque par-dessus bundle. */
public class DiskGlossaryRepository(
    private val context: Context,
    private val dossier: File = CorpusUpdater.dossierParDefaut(context),
) : GlossaryRepository {

    private val bundle = AssetGlossaryRepository(context)

    override fun entries(): kotlin.collections.List<GlossaryEntry> =
        lireDuDisque<GlossaryFile>(dossier, "glossary.json")?.entries?.map { it.versDomaine() } ?: bundle.entries()

    // ## Le demi-mégaoctet était un bon argument, et la paresse le règle
    //
    // Ce bloc disait : « les occurrences restent au bundle tant qu'aucune
    // version téléchargée n'a été lue ». La phrase se contredisait — rien
    // n'allait jamais en lire une. Le fichier fait 492 Ko et la liste du lexique
    // n'en a pas besoin : c'est vrai, et c'est pour ça qu'on ne le charge qu'à
    // la première fiche ouverte, pas pour ça qu'on renonce au corpus à jour.
    //
    // iOS lit du disque depuis toujours, paresseusement lui aussi. Après une
    // mise à jour du corpus, Android servait donc des occurrences périmées
    // pendant que le lexique, lui, était neuf.
    private val duDisque = ForgettableLazy {
        lireDuDisque<OccurrencesFile>(dossier, "occurrences.json")
            ?.byLemma?.mapValues { (_, v) -> v.map { it.versDomaine() } }
    }

    override fun occurrences(lemma: String): kotlin.collections.List<Occurrence> =
        duDisque.value?.get(lemma) ?: bundle.occurrences(lemma)

    /**
     * Vide le cache des occurrences : la prochaine fiche relit le disque. Les
     * entrées, elles, se relisent déjà à chaque demande (iOS `oublier()`).
     */
    public fun oublier() {
        duDisque.forget()
    }
}

/**
 * L'index de recherche, disque par-dessus bundle.
 *
 * ## Il n'existait pas, et rien ne le disait
 *
 * `AssetSearchIndex` était branché directement dans `MainActivity`, sans pendant
 * disque — seul port du corpus dans ce cas. La recherche restait donc sur
 * l'index embarqué à la compilation, quelle que soit la fraîcheur du reste.
 *
 * Le défaut se doublait en amont : `CorpusUpdater` ne déclarait pas
 * `"recherche"`, donc le fichier n'était même pas téléchargé. Réparer un seul
 * des deux n'aurait rien donné — d'où les deux dans le même changement.
 *
 * Chargement paresseux : `search.json` fait 640 Ko, et l'ouverture de l'app n'en
 * a pas besoin.
 */
public class DiskSearchIndex internal constructor(
    private val dossier: File,
    private val bundle: SearchIndex,
) : SearchIndex {

    public constructor(
        context: Context,
        dossier: File = CorpusUpdater.dossierParDefaut(context),
    ) : this(dossier, AssetSearchIndex(context))

    private val duDisque = ForgettableLazy {
        lireDuDisque<SearchFile>(dossier, "search.json")?.records?.map { it.versDomaine() }
    }

    override fun records(): kotlin.collections.List<SearchRecord> =
        duDisque.value ?: bundle.records()

    /** La prochaine recherche relit `search.json` (iOS `oublier()`). */
    public fun oublier() {
        duDisque.forget()
    }
}

/** Les fiches des noms propres, disque par-dessus bundle. */
public class DiskShemotRepository(
    private val context: Context,
    private val dossier: File = CorpusUpdater.dossierParDefaut(context),
    /** Le code de dossier du vault ([ShemotLanguage]), `null` pour le français. */
    private val langue: String? = null,
) : ShemotRepository {

    private val bundle = AssetShemotRepository(context, langue)

    // L'étagère garde ses propres caches (index, parts) : l'oubli la
    // remplace d'un bloc, comme iOS remplace son `shelf`.
    @Volatile
    private var etagere = nouvelleEtagere()

    private fun nouvelleEtagere() = ShemotShelf(
        lire = { chemin -> runCatching { File(dossier, chemin).takeIf { it.exists() }?.readText() }.getOrNull() },
        existe = { chemin -> File(dossier, chemin).exists() },
        langue = langue,
    )

    private val duDisque = ForgettableLazy {
        etagere.entreesFrancaises()?.let { ShemotShelf.superposer(it, titresTraduits()) }?.associateBy { it.lemma }
    }

    override fun fiche(lemma: String): ShemEntry? =
        duDisque.value?.get(lemma) ?: bundle.fiche(lemma)

    // Le fichier entier, du disque s'il y est : mêler les deux sources
    // rendrait des noms que le corpus publié a retirés.
    override fun all(): kotlin.collections.List<ShemEntry> =
        duDisque.value?.values?.toList() ?: bundle.all()

    // Le corps **de la même source que la liste** quand elle le porte. Le
    // bundle ne répond que pour ce que le disque ne donne pas : une part pas
    // encore téléchargée, ou un disque sans fiches. C'est la règle de tout le
    // corpus — le disque recouvre le bundle fichier par fichier —, appliquée
    // part par part. Le corps traduit passe d'abord, quand il est là.
    override fun definition(lemma: String): kotlin.collections.List<Block>? =
        corpsTraduit(lemma) ?: etagere.definitionFrancaise(lemma) ?: bundle.definition(lemma)

    /**
     * Les titres traduits à afficher. L'index du disque fait foi dès qu'il
     * est là ; une fiche n'y passe que si la part de son corps est là, sur le
     * disque **ou** dans le paquet.
     */
    private fun titresTraduits(): Map<String, String>? {
        val indexDuDisque = etagere.indexTraduit() ?: return bundle.titresTraduits()
        val surLeDisque = etagere.titresTraduits().orEmpty()
        val dansLePaquet = bundle.titresTraduits().orEmpty()
        return indexDuDisque.filterKeys { it in surLeDisque || it in dansLePaquet }
    }

    // Une fiche que l'index du disque ne traduit plus ne reprend pas la
    // traduction d'un paquet plus ancien : l'index du disque fait foi.
    private fun corpsTraduit(lemma: String): kotlin.collections.List<Block>? {
        etagere.corpsTraduit(lemma)?.let { return it }
        val index = etagere.indexTraduit()
        if (index != null && lemma !in index) return null
        return bundle.corpsTraduit(lemma)
    }

    // Le fichier du disque **tout entier** dès qu'il existe, comme pour les
    // fiches : un corpus publié avant `byShem` rend une table vide, et la
    // fiche dit alors « aucune occurrence » plutôt que de servir les passages
    // d'un bundle qui ne correspond plus aux fiches affichées.
    private val passagesDuDisque = ForgettableLazy {
        lireDuDisque<OccurrencesFile>(dossier, "occurrences.json")
            ?.byShem?.mapValues { (_, v) -> v.map { it.versDomaine() } }
    }

    override fun occurrences(lemma: String): kotlin.collections.List<Occurrence> =
        passagesDuDisque.value?.let { it[lemma].orEmpty() } ?: bundle.occurrences(lemma)

    /**
     * L'étagère, les fiches et leurs passages se relisent à la prochaine
     * demande (iOS `oublier()`). L'étagère d'abord : les deux caches qui
     * suivent se recalculent depuis elle.
     */
    public fun oublier() {
        etagere = nouvelleEtagere()
        duDisque.forget()
        passagesDuDisque.forget()
    }
}

/**
 * La feuille de prononciation, du disque quand elle y est, du bundle sinon.
 *
 * ## Le défaut que ça ferme — #263
 *
 * Le pipeline émet `dist/prononciation.json`, iOS le lit dans sept fichiers, et
 * **Android ne l'ouvrait nulle part**. Le fichier était donc *exclu de la copie*
 * vers les ressources, avec un commentaire disant que c'était un écart de parité
 * et non une décision. Cette classe est ce qui permet de retirer l'exclusion.
 *
 * ## Pourquoi une seule classe et non deux
 *
 * Les autres ports d'ici ont un dépôt bundle et un dépôt disque qui l'enveloppe.
 * Celui-ci suit iOS, où `DiskPrononciationRepository` fait les deux : la feuille
 * est **un seul document**, sans clé ni index, donc il n'y a rien à composer
 * entre les deux sources. Le disque gagne s'il porte le fichier, le bundle
 * répond sinon.
 *
 * ## L'absence est un état, pas un échec
 *
 * `null` quand ni le disque ni le bundle ne portent la feuille : le pipeline
 * n'écrit rien quand le vault ne la porte pas. C'est à l'écran de dire ce qu'il
 * attend, pas à ce lecteur de fabriquer un titre vide — ce qui ferait croire à
 * une panne.
 *
 * Le cache mémorise aussi l'absence, et c'est voulu : sans ça, chaque ouverture
 * de l'onglet retenterait deux lectures de fichier pour rien.
 *
 * ## L'oubli
 *
 * Comme sur iOS, [oublier] vide le cache après une mise à jour du corpus, et
 * ses voisins font de même : la note qui disait « aucun dépôt disque d'Android
 * n'en a » est close depuis le 24 décembre 2026 (`CorpusRefresh`, dans `app`).
 */
public class DiskPrononciationRepository internal constructor(
    private val dossier: File,
    private val duBundle: () -> PrononciationFile?,
) : PrononciationRepository {

    public constructor(
        context: Context,
        dossier: File = CorpusUpdater.dossierParDefaut(context),
    ) : this(
        dossier,
        {
            runCatching {
                AssetLoader.decode<PrononciationFile>(context, "data/prononciation.json")
            }.getOrNull()
        },
    )

    private val feuille = ForgettableLazy {
        val dto = duDisque() ?: duBundle()
        dto?.let { FeuilleDePrononciation(titre = it.title, blocs = it.blocks.map { b -> b.versDomaine() }) }
    }

    private fun duDisque(): PrononciationFile? = lireDuDisque(dossier, "prononciation.json")

    override fun feuille(): FeuilleDePrononciation? = feuille.value

    /** La prochaine ouverture de la feuille relit le disque (iOS `oublier()`). */
    public fun oublier() {
        feuille.forget()
    }
}

/**
 * Les ḥuqqot, disque par-dessus bundle.
 *
 * **Relues à chaque demande**, et non gardées : une ḥuqqah validée arrive par le
 * corpus, en cours de route, et l'écran la redemande quand le corpus change
 * (`ChuqqotModel.corpusChanged`). Le fichier est petit.
 */
public class DiskChuqqotRepository(
    private val context: Context,
    private val dossier: File = CorpusUpdater.dossierParDefaut(context),
) : ChuqqotRepository {

    private val bundle = AssetChuqqotRepository(context)

    override fun chuqqot(): kotlin.collections.List<Chuqqah> =
        lireDuDisque<ChuqqotFile>(dossier, "chuqqot.json")?.versDomaine() ?: bundle.chuqqot()

    /** Rien à oublier — relues à chaque demande ; voir [DiskCorpusRepository.oublier]. */
    public fun oublier() {}
}

/**
 * Les langues sources, lues du disque quand elles y sont, du paquet sinon (iOS
 * `DiskSourcesRepository`).
 *
 * ## Le manifeste se recouvre **en entier**, jamais par moitié
 *
 * C'est la seule différence avec les autres dépôts d'ici, qui recouvrent
 * fichier par fichier — et elle compte. Le manifeste dit à la fois *quels
 * témoins existent* et *où sont leurs fichiers*. Mêler un manifeste du disque
 * et des fichiers du paquet ferait chercher un chemin que l'un des deux ne
 * connaît pas. Donc : si `sources/manifeste.json` est sur le disque, **tout** se
 * lit du disque et le paquet ne répond plus ; sinon, tout vient du paquet.
 *
 * ## Quel disque
 *
 * `CorpusUpdater` ignore `sources/` : c'est [SourcesUpdater] qui les télécharge,
 * en génération entière, sous `files/sources/gen-…`. Le dossier lu d'abord est
 * choisi au lancement par [SourcesUpdater.directoryToRead] — l'atelier s'il
 * porte des sources, sinon la génération téléchargée, sinon le paquet répond.
 * La règle de ce dépôt n'a pas eu à changer.
 *
 * ## L'oubli re-choisit le dossier
 *
 * Sur iOS, la génération active vit toujours au même chemin (`sources/actif`,
 * remplacé d'un geste) : oublier le cache suffit à lire la neuve. Ici, la
 * génération est **un dossier par génération**, désigné par un pointeur
 * ([Generations]) : un dépôt qui garderait son dossier relirait l'ancienne
 * après l'oubli. [oublier] repose donc la question à [resolveDirectory], puis
 * lit de là. Rien n'est effacé : la génération quittée reste sur le disque
 * jusqu'à la purge du lancement suivant.
 */
public class DiskSourcesRepository internal constructor(
    initialDirectory: File,
    /** Le dossier à lire **après** un oubli — re-demandé à chaque [oublier]. */
    private val resolveDirectory: () -> File,
    private val bundle: SourcesRepository,
) : SourcesRepository {

    internal constructor(dossier: File, bundle: SourcesRepository) : this(dossier, { dossier }, bundle)

    public constructor(
        context: Context,
        dossier: File = CorpusUpdater.dossierParDefaut(context),
    ) : this(dossier, { dossier }, AssetSourcesRepository(context))

    /** [dossier] est lu d'abord ; [resolveDirectory] dit où lire après chaque [oublier]. */
    public constructor(
        context: Context,
        dossier: File,
        resolveDirectory: () -> File,
    ) : this(dossier, resolveDirectory, AssetSourcesRepository(context))

    // `@Volatile` et remplacée d'un bloc : chaque appel la lit une fois, et un
    // appel commencé avant l'oubli finit sur la génération où il a commencé.
    @Volatile
    private var disk: SourcesShelf = shelfIn(initialDirectory)

    override fun sources(book: String): BookSources =
        disk.sources(book) ?: bundle.sources(book)

    override fun unit(book: String, witness: String, unit: String): SourceUnit? {
        val shelf = disk
        return if (shelf.hasManifest()) shelf.unit(book, witness, unit) else bundle.unit(book, witness, unit)
    }

    /** Re-choisit le dossier et vide le cache : la prochaine feuille lit la génération désignée. */
    public fun oublier() {
        disk = shelfIn(resolveDirectory())
    }

    private fun shelfIn(dossier: File) = SourcesShelf { chemin ->
        runCatching { File(dossier, chemin).takeIf { it.isFile }?.readText() }.getOrNull()
    }
}

/**
 * **Le seul décodeur du disque.** Un fichier absent ou illisible rend `null`,
 * et chaque dépôt retombe alors sur le bundle.
 *
 * ## Avec `ontJson`, et jamais un `Json` à soi
 *
 * Jusqu'au 16 décembre 2026, chaque dépôt construisait le sien :
 * `Json { ignoreUnknownKeys = true }`. Ce `Json` cherche le discriminant
 * `type` ; le schéma écrit `t`. Tout fichier à blocs ou à inlines — livres,
 * glossaire, Shemot, recherche — échouait donc, et `runCatching` retombait **en
 * silence** sur le bundle : le corpus téléchargé n'était jamais lu, et rien ne
 * le disait (#696). Une seule fonction, un seul réglage : un dépôt de plus ne
 * peut plus le rater.
 */
internal inline fun <reified T> lireDuDisque(dossier: File, nom: String): T? = runCatching {
    val f = File(dossier, nom)
    if (!f.exists()) null else ontJson.decodeFromString<T>(f.readText())
}.getOrNull()

/**
 * **Un `lazy` qu'on peut oublier** — le pendant du cache sous verrou des dépôts
 * d'iOS (`cachedEntries = nil` dans `oublier()`).
 *
 * `by lazy` ne s'oublie pas : une fois calculée, la valeur reste jusqu'à la fin
 * du processus. Ici, [forget] pose un `lazy` neuf ; la lecture suivante relit
 * donc le disque.
 *
 * ## Pourquoi un `lazy` remplacé, et pas un champ remis à `null`
 *
 * Un champ nullable ne distingue pas « pas encore lu » de « lu, et absent » —
 * or l'absence se mémorise aussi (la feuille de prononciation que le vault ne
 * porte pas). Et une lecture commencée avant l'oubli finit dans l'**ancien**
 * `lazy`, qu'on ne regarde plus : elle ne peut pas réécrire une valeur périmée
 * par-dessus l'oubli. Sans oubli, le comportement est exactement celui de
 * `lazy(SYNCHRONIZED)`, le défaut de `by lazy`.
 */
internal class ForgettableLazy<T>(private val initializer: () -> T) {

    @Volatile
    private var current: Lazy<T> = lazy(LazyThreadSafetyMode.SYNCHRONIZED, initializer)

    val value: T get() = current.value

    fun forget() {
        current = lazy(LazyThreadSafetyMode.SYNCHRONIZED, initializer)
    }
}
