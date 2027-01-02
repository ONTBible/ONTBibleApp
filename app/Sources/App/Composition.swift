import ChuqqotFeature
import ONTData
import ONTDesignSystem
import LexiconFeature
import ONTKit
import QahalFeature
import ReadingFeature
import SearchFeature
import SwiftUI
import YouFeature
import os

/// La composition des dépendances.
///
/// Un objet, construit une fois au lancement, qui câble les implémentations
/// concrètes aux modèles de features. C'est la seule couche qui a le droit de
/// tout connaître.
@MainActor
@Observable
final class Composition {
    let router = Router()

    /// Les données ouvertes. Hors de `.mine`, rien ne sort de l'espace jetable :
    /// ni compte, ni synchronisation, ni rappel, ni widget, ni atelier.
    let space: ReaderSpace
    private let readerDirectory: URL
    private let workshopBridges: [String: [String: String]]

    /// Revenir à cet espace après un autre : les ponts de noms sont communs à
    /// tout le processus.
    func becomeCurrent() { Registre.workshopBridges = workshopBridges }

    /// Ce qu'un espace jetable a écrit s'efface ; les vraies données, jamais.
    func discard() {
        guard space != .mine else { return }
        try? FileManager.default.removeItem(at: readerDirectory)
    }

    let reading: ReadingModel
    /// Les onglets de lecture — « Récents ».
    let recents: RecentsModel
    let lexicon: LexiconModel
    let chuqqot: ChuqqotModel
    let search: SearchModel
    let qahal: QahalModel
    let you: YouModel
    let account: AccountModel
    /// Ce que l'app a à dire de l'atelier — le bandeau, et la génération lue.
    let workshop: WorkshopModel
    /// Lu avant que le corpus soit relevé, qui efface la trace d'une
    /// installation neuve.
    let whatsNew = WhatsNewModel(
        hasReadBefore: NouveautesNotifications.hasRunBefore(),
        mayInterrupt: SystemNotifications.shouldAskAtLaunch())

    /// Le vivier du verset du jour, pour la programmation des rappels.
    private let daily: any DailyVerseRepository

    /// La mise à jour du corpus, détournable en développement.
    ///
    ///     xcrun simctl launch <sim> com.labibleont.ONT -corpus-origine http://localhost:8787/
    ///
    /// Sans cette couture, la seule façon d'éprouver l'arrivée d'un livre
    /// pendant que l'app tourne serait de publier pour de vrai sur
    /// `ontbible.com`. On vérifierait alors le rafraîchissement le jour où il
    /// est trop tard pour le corriger.
    static func miseAJour() -> CorpusUpdater {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "corpus-origine"),
            let origine = URL(string: raw) {
            return CorpusUpdater(origine: origine)
        }
        #endif
        return CorpusUpdater()
    }

    /// Les lecteurs de disque, gardés pour qu'on puisse leur dire d'oublier.
    private let corpusSurDisque: DiskCorpusRepository
    let lexiqueSurDisque: DiskGlossaryRepository
    /// Les fiches des noms propres.
    ///
    /// **Du disque quand il en porte, du bundle sinon** — comme le glossaire.
    ///
    /// Le jour annoncé est arrivé : `shemot.json` et `search.json` voyagent
    /// désormais avec le corpus. Sans ça, les fiches des noms propres et
    /// l'index de recherche restaient ceux de l'installation pendant que le
    /// texte se corrigeait en minutes.
    let shemotSurDisque: ChainedShemotRepository
    /// L'index de recherche, doublé lui aussi.
    ///
    /// Gardé sur la composition pour la seule raison qui vaut : il faut
    /// pouvoir lui dire d'oublier après une mise à jour, comme aux autres.
    private let rechercheSurDisque: DiskSearchIndex
    /// Les chuqqot, doublées comme le reste.
    ///
    /// Une chuqqah validée est précisément l'événement qu'on veut voir
    /// arriver sans relancer l'app.
    private let chuqqotSurDisque: DiskChuqqotRepository
    /// Les langues sources, doublées comme le reste — et gardées pour la même
    /// raison : il faut pouvoir leur dire d'oublier, et leur faire regarder
    /// l'aperçu du Mac.
    ///
    /// Sans ce dernier point, le mode développeur reconstruirait le vault et la
    /// feuille du verset d'origine continuerait d'afficher l'hébreu du corpus
    /// publié — un texte juste, à côté d'une traduction qui ne l'est plus. Le
    /// défaut se lit comme un accord entre les deux.
    private let sourcesSurDisque: DiskSourcesRepository
    /// Tous les lecteurs ci-dessus, et la prononciation, sous un seul
    /// `forgetAll()` — voir `DiskReaders`.
    private let lecteursDuDisque: DiskReaders

    var dailyPool: [DailyVerse] { daily.pool() }

    /// Lit le vivier hors du fil principal ; `dailyPool` le rend ensuite sans
    /// attendre. Celui de l'atelier dépasse le mégaoctet.
    func loadDailyPool() async {
        let pool = lecteursDuDisque.daily
        await Task.detached(priority: .userInitiated) { _ = pool.pool() }.value
    }

    /// Les références des versets des deux prochains mois, selon le registre
    /// du lecteur. Au-delà, le widget retombe sur le nom ONT : personne ne
    /// reste deux mois sans ouvrir l'app en gardant le widget sous les yeux.
    var upcomingDailyReferences: [String: String] {
        reading.displayReferences(DailySelection.upcoming(days: 60, in: dailyPool))
    }

    #if os(iOS)
        /// Recopie pour le widget le vivier que l'app lit — voir `SharedDailyPool`.
        /// iOS seul : le Mac n'a ni widget ni groupe d'apps, et y demander le
        /// conteneur du groupe ferait surgir l'alerte d'accès aux données des
        /// autres apps.
        func shareDailyPoolWithWidget() async {
            let pool = lecteursDuDisque.daily
            await Task.detached(priority: .userInitiated) {
                SharedDailyPool.share(pool.downloadedFile)
            }.value
        }
    #endif

    /// Les nouveautés d'abord, s'il y en a ; la demande d'autorisation vient
    /// quand on les ferme, et non par-dessus.
    func afterOpening() async {
        if !whatsNew.showIfPending() { await SystemNotifications.askAtLaunch() }
    }

    init(space: ReaderSpace = .mine) {
        self.space = space
        let isMine = space == .mine
        // En premier : une erreur pendant le chargement du corpus doit déjà
        // pouvoir être remontée.
        // **Le port fait son office.** `Reporter` est une interface d'`ONTKit` ;
        // iOS y branche Sentry, le Mac le silence. Rien d'autre ne change,
        // parce que rien d'autre ne connaît Sentry — c'est précisément ce que
        // le port permettait, et la première fois qu'on s'en sert ainsi.
        #if os(iOS)
            if isMine { Observability.start() }
            let reporter: any Reporter = SentryReporter()
        #else
            // On n'instrumente pas une liseuse avant qu'elle ait un lecteur.
            let reporter: any Reporter = SilentReporter()
        #endif

        // Le corpus vient du bundle de l'app. En développement, un argument
        // de lancement permet de le faire échouer pour de bon — c'est ainsi
        // qu'on vérifie que la chaîne de remontée fonctionne de bout en bout,
        // sans fabriquer un faux événement qui contournerait le vrai chemin.
        #if DEBUG
        let source = ProcessInfo.processInfo.arguments.contains("-corpus-absent")
            ? Foundation.Bundle(for: NSString.self)  // ne contient aucun corpus
            : Foundation.Bundle.main
        #else
        let source = Foundation.Bundle.main
        #endif

        // Le corpus est lu du **disque** quand il y est, du bundle sinon.
        //
        // Le bundle n'est pas un repli : c'est le socle. Il fait marcher une
        // installation neuve avant tout réseau, et il ne disparaît jamais. Ce
        // que `CorpusUpdater` télécharge vient le recouvrir, fichier par
        // fichier — donc à tout instant chaque livre est lisible dans l'une ou
        // l'autre version, jamais dans aucune.
        //
        // C'est ce qui permet à une correction de verset d'atteindre les
        // lecteurs en minutes, sans compilation, sans envoi à Apple, sans
        // revue, et sans qu'ils aient à installer quoi que ce soit.
        // **Avant de lire le disque, on écarte ce qui y est périmé.**
        //
        // Le disque recouvre le bundle sans condition. Une copie téléchargée
        // avant que l'estampille existe gagnerait donc sur un bundle plus
        // neuf, et pour toujours : la 1.0.5 embarquait les Shemot et n'en
        // affichait aucun, parce que le corpus de l'avant-veille répondait à
        // sa place.
        //
        // Ici et pas plus tard : après la construction, le dépôt aurait déjà
        // ouvert des fichiers qu'on s'apprête à retirer.
        if isMine {
            CorpusUpdater.purgerSiLeBundleEstPlusNeuf()
            SourcesUpdater.purgerSiLeBundleEstPlusNeuf()
        }

        // **En mode capture, le corpus est celui du bundle — et il le faut.**
        //
        // Le disque recouvre le bundle, et `purgerSiLeBundleEstPlusNeuf()` ne
        // le rattrape que si l'**estampille** du bundle est postérieure. Or
        // l'estampille date le *vault*, pas la compilation : une glose
        // retouchée dans le pipeline laisse l'estampille où elle était, et le
        // corpus téléchargé continue de répondre.
        //
        // Mesuré le 1er décembre 2026 : le bundle portait « l'annonce royale
        // de l'accompli », la vitrine a montré « les besorot — annonce royale
        // d'un acte accompli ». Le bon binaire, le bon bundle, et l'ancien
        // libellé à l'écran — parce que la question que pose l'estampille
        // n'est pas celle qu'on croit lui poser.
        //
        // On ne purge pas : ce dossier est celui du vrai lecteur, partagé avec
        // l'app installée. On **pointe ailleurs**, comme `-lecteurJetable` le
        // fait pour les surlignages — un dossier vide, donc le bundle répond.
        //
        // **Les sept dépôts, pas cinq.** Les langues sources et la
        // prononciation gardaient le dossier réel dans le premier jet. La
        // scène de fiche rend une prononciation : elle venait du disque
        // pendant que tout le reste venait du bundle. Un drapeau qui tient
        // cinq questions sur sept fait cesser de vérifier les deux autres.
        // ## L'atelier recouvre le corpus publié, quand il est là
        //
        // Mesuré le 9 décembre 2026 : l'auteur a **225 chapitres et 5 873
        // versets** là où la liseuse en montre 42 et 938. Les 183 unités
        // manquantes vivent sous `in-writing/` du vault et n'arrivent que par
        // `GET /atelier`, servi au seul compte portant le droit.
        //
        // ### Le choix a lieu **ici**, une fois, et c'est ce qui fait le bandeau
        //
        // Ce dossier est passé à sept lecteurs de disque, construits juste en
        // dessous. Basculer à chaud demanderait de les reconstruire tous, de
        // vider l'index de recherche et de rafraîchir chaque vue ouverte — pour
        // une donnée qui change au plus quelques fois par jour.
        //
        // Et le risque serait celui qu'on ne voit pas : un écran gardant une
        // référence vers l'ancien corpus pendant qu'un autre lit le neuf, donc
        // deux versions d'un même verset affichées en même temps.
        //
        // **Un état qu'on ne recharge qu'au démarrage est un état qu'on ne peut
        // pas trouver à moitié rechargé.** D'où « actif à la prochaine
        // ouverture » dans le bandeau : ce n'est pas une excuse, c'est la
        // propriété qu'on a choisie.
        //
        // ### L'atelier est un dossier **à côté**, jamais par-dessus
        //
        // `Application Support/atelier` et `…/corpus` coexistent. Écrire l'un
        // dans l'autre serait irréversible sans retéléchargement : l'auteur qui
        // voudrait revoir ce que le public voit n'aurait plus de public à voir.
        // Un oubli en attente — déconnexion voulue, droit retiré — s'applique
        // ici, avant le choix du dossier : ce lancement lit alors le public.
        // Le dossier d'avant le renommage (#929) d'abord : l'oubli en attente
        // et le manifeste posé se lisent ensuite sous le nom neuf.
        WorkshopUpdater.migrateLegacyFolder()
        if isMine { WorkshopUpdater.appliquerLOubliEnAttente() }
        let installedWorkshop = isMine ? WorkshopUpdater.manifestePose() : nil
        let dossierDuCorpus: URL =
            if ProcessInfo.processInfo.arguments.contains("-corpusDuBundle") {
                URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("ont-vitrine-corpus-\(UUID().uuidString)",
                                            isDirectory: true)
            } else if installedWorkshop != nil,
                !ProcessInfo.processInfo.arguments.contains("-withoutWorkshop")
            {
                WorkshopUpdater.dossierParDefaut()
                    .appendingPathComponent("actif", isDirectory: true)
            } else {
                CorpusUpdater.dossierParDefaut()
            }

        // Un atelier neuf ne se relit sans relancement que si les lecteurs
        // tiennent déjà `actif` : la bascule remplace ce dossier-là, et aucun
        // autre. Voir `AtelierModel`.
        let readsWorkshop = dossierDuCorpus == WorkshopUpdater.dossierParDefaut()
            .appendingPathComponent("actif", isDirectory: true)

        // Les ponts traduits des sections que seul l'atelier porte : ils
        // voyagent dans son paquet privé, jamais dans la table publique.
        workshopBridges = readsWorkshop
            ? Registre.workshopBridges(from: dossierDuCorpus.appendingPathComponent("ponts.json"))  // ne se traduit pas : nom de fichier
            : [:]
        Registre.workshopBridges = workshopBridges

        let corpus = DiskCorpusRepository(
            dossier: dossierDuCorpus, socle: BundleCorpusRepository(bundle: source))
        // **Qui lit l'atelier reçoit son vivier**, qui couvre tout le corpus
        // (Gloire, 25/12/26) ; à défaut, celui du publié, puis du paquet.
        let dailyOnDisk = DiskDailyVerseRepository(
            folder: dossierDuCorpus,
            fallback: readsWorkshop
                ? DiskDailyVerseRepository(folder: CorpusUpdater.dossierParDefaut())
                : BundleDailyVerseRepository())
        daily = dailyOnDisk
        let glossary = DiskGlossaryRepository(dossier: dossierDuCorpus)
        self.corpusSurDisque = corpus
        self.lexiqueSurDisque = glossary
        // Un étage par dossier de langue : `en-GB` puis `en` pour un lecteur
        // britannique, un seul partout ailleurs.
        let shemot = ChainedShemotRepository(dossier: dossierDuCorpus, bundle: source)
        self.shemotSurDisque = shemot
        let index = DiskSearchIndex(
            dossier: dossierDuCorpus, socle: BundleSearchIndex(bundle: source))
        self.rechercheSurDisque = index
        let chuqqotDuDisque = DiskChuqqotRepository(
            dossier: dossierDuCorpus, bundle: source)
        self.chuqqotSurDisque = chuqqotDuDisque
        // Le même montage que le corpus : le disque recouvre, le bundle porte.
        // `source` et non `.main`, pour que `-corpus-absent` prive aussi les
        // langues sources — sinon la feuille répondrait encore sur une app
        // qu'on éprouve précisément sans corpus.
        let sources = DiskSourcesRepository(
            dossier: Self.sourcesFolder(corpusFolder: dossierDuCorpus, readsWorkshop: readsWorkshop),
            socle: BundleSourcesRepository(bundle: source))
        self.sourcesSurDisque = sources
        let prononciation = DiskPrononciationRepository(dossier: dossierDuCorpus, bundle: source)
        self.lecteursDuDisque = DiskReaders(
            corpus: corpus, glossary: glossary, shemot: shemot, search: index,
            chuqqot: chuqqotDuDisque, sources: sources, pronunciation: prononciation,
            daily: dailyOnDisk,
            sourceLexicon: DiskSourceLexiconRepository(
                dossier: dossierDuCorpus, socle: BundleSourceLexiconRepository(bundle: source)))
        // **En mode capture, le lecteur est neuf — et c'est le seul moyen.**
        //
        // Une vitrine ne doit dépendre d'aucun état de la machine : ni de
        // l'onglet quitté, ni de la barre repliée, ni du thème de la dernière
        // séance. Sur simulateur, la session iOS ferme la famille entière d'un
        // geste — elle désinstalle avant d'installer, et le conteneur repart
        // vide.
        //
        // **Ce remède ne traverse pas.** Le conteneur du Mac est le *vrai*
        // lecteur de l'auteur : `lecteur.json` y tient ses surlignages, ses
        // notes, sa position et ses réglages. L'effacer pour une campagne de
        // captures détruirait son travail. Et le domaine des arguments de
        // lancement — qui porte déjà `-tailleDeCapture` et `-tab` — ne
        // l'atteint pas : ces réglages-ci viennent d'un JSON, pas de
        // `UserDefaults`.
        //
        // D'où ce geste, qui est l'autre moitié du même énoncé : **pointer
        // ailleurs plutôt qu'effacer.** Le store part dans un dossier jetable,
        // l'auteur garde tout, et la vitrine montre ce qu'un lecteur neuf voit
        // — c'est-à-dire les valeurs par défaut, qui sont la seule référence
        // qu'une vitrine puisse avoir.
        //
        // Le défaut que ça ferme, mesuré le 19 septembre : mes affiches
        // disaient « Parashiot » quand celles de l'iPhone disaient
        // « Chapitres ». Ni l'une ni l'autre n'était fausse — la mienne portait
        // le réglage « français reçu » de la machine de l'auteur, l'autre le
        // défaut d'un conteneur neuf. La fiche montrait donc l'app dans deux
        // langues, et aucun contrôle ne pouvait le dire.
        let readerDirectory =
            isMine
            ? UserDefaults.standard.string(forKey: "lecteurJetable").map { URL(fileURLWithPath: $0) }
                ?? space.makeDirectory()
            : space.makeDirectory()
        self.readerDirectory = readerDirectory
        let store = FileReaderStore(directory: readerDirectory)
        // Un fichier à part : le profil se supprime avec le compte, les
        // réglages de lecture survivent à une déconnexion.
        let profils = isMine ? FileProfilStore() : FileProfilStore(directory: readerDirectory)
        // Les onglets de lecture, dans le même dossier que le lecteur — le
        // dossier jetable des captures compris, pour qu'une capture parte
        // d'onglets connus.
        let tabsStore = FileReadingTabsStore(directory: readerDirectory)
        if space == .demo { DemoReader.fill(store, tabs: tabsStore) }
        recents = RecentsModel(store: tabsStore)

        reading = ReadingModel(
            corpus: corpus,
            highlights: store,
            positions: store,
            preferences: store,
            sources: sources
        )
        lexicon = LexiconModel(
            glossary: glossary, shemot: shemotSurDisque,
            feuilles: prononciation,
            sourceLexicon: lecteursDuDisque.sourceLexicon,
            arrivals: FileArrivalsStore(directory: readerDirectory, name: "lexicon-arrivals.json"),
            bookOutline: { bookId in corpus.allBooks().first { $0.id == bookId } })
        search = SearchModel(index: index, glossary: glossary, corpus: corpus)
        chuqqot = ChuqqotModel(
            depot: chuqqotDuDisque,
            arrivals: FileArrivalsStore(directory: readerDirectory, name: "chuqqot-arrivals.json"))
        qahal = QahalModel(corpus: corpus, daily: daily)
        you = YouModel(corpus: corpus, glossary: glossary)

        // Le compte. L'adresse du backend vient du Info.plist : elle change
        // entre développement et production, et n'a rien à faire dans le code.
        // La tâche d'arrière-plan doit être **enregistrée au lancement**, avant
        // que l'app ne finisse de démarrer : iOS lève une exception s'il tente
        // de lancer une tâche qui ne l'a pas été, et il le fait des heures plus
        // tard, dans un processus que personne ne regarde.
        // **iOS seulement.** Voir `CorpusRefresh` : le Mac n'a pas de
        // `BGTaskScheduler`, et la mise à jour à l'ouverture — juste en
        // dessous, et commune aux deux — lui suffit.
        #if os(iOS)
            // Le consentement aux parutions sans inscription au serveur est
            // un silence : on redemande un jeton. Voir `PushDistant`.
            if isMine {
                PushDistant.reprendreSiBesoin()

                CorpusRefresh.register { [lecteursDuDisque, corpusSurDisque, lexiqueSurDisque, reading, lexicon, chuqqot] in
                    lecteursDuDisque.forgetAll()
                    // Le réveil d'arrière-plan n'est pas sur l'acteur principal, et les
                    // modèles y vivent : on repasse par lui pour le dire aux vues.
                    Task { @MainActor in
                        reading.corpusChanged()
                        lexicon.glossaryChanged()
                        // Sans cette ligne, l'oubli juste au-dessus ne se verrait
                        // pas : un cache vidé ne change aucune propriété observée.
                        chuqqot.corpusChanged()
                    }
                    // **C'est ici que la notification a du sens.** Au lancement, le
                    // lecteur a l'app sous les yeux — il verra le livre. Réveillé par
                    // iOS, il ne saura rien sans qu'on le lui dise.
                    Task { await NouveautesNotifications.verifier(corpusSurDisque, lexique: lexiqueSurDisque) }
                }
                CorpusRefresh.schedule()
            }
        #endif

        Task { [sourcesSurDisque, reporter] in
            guard isMine else { return }
            await Self.refreshSources(sourcesSurDisque, reporter: reporter)
        }

        Task { [lecteursDuDisque, corpusSurDisque, lexiqueSurDisque, reading, lexicon, chuqqot] in
            // La mise à jour du corpus, en arrière-plan, une fois l'app posée.
            //
            // Elle ne bloque **rien** : l'app a déjà tout ce qu'il lui faut,
            // dans son bundle ou sur son disque. Ce qui arrive ici ne fait que
            // recouvrir, et si le réseau manque, il ne se passe simplement
            // rien.
            //
            // Le cas le plus fréquent est « rien de neuf », et il ne coûte
            // qu'une requête de huit cents octets.
            guard isMine, let neufs = try? await Self.miseAJour().synchroniser(), neufs > 0 else { return }

            // Sans cet oubli, le corpus fraîchement écrit n'apparaîtrait qu'au
            // prochain lancement : les caches en mémoire tiennent la version
            // d'avant, et rien ne leur dit qu'elle a vieilli.
            lecteursDuDisque.forgetAll()

            // Et sans ces trois lignes, l'oubli ne se voit pas non plus.
            //
            // Un cache vidé ne change aucune propriété observée : les vues ne
            // relisent donc rien, et le livre neuf attend le prochain
            // lancement — sur le disque, mais nulle part à l'écran. C'est
            // exactement ce que faisait la table des matières avant qu'on
            // pose des livres dans la barre latérale de l'iPad, où le trou
            // devient visible.
            reading.corpusChanged()
            lexicon.glossaryChanged()
            chuqqot.corpusChanged()

            // Un slot qui cesse d'être vide est une parution, et le lecteur
            // veut le savoir. Après l'oubli des caches, jamais avant : c'est
            // le dépôt relu qui porte l'état neuf.
            await NouveautesNotifications.verifier(corpusSurDisque, lexique: lexiqueSurDisque)
        }

        let sessions: any SessionStore = isMine ? KeychainSessionStore() : SealedSessionStore()
        let base = isMine ? Bundle.main.object(forInfoDictionaryKey: "ONTAPIBaseURL") as? String ?? "" : ""
        let baseURL = URL(string: base) ?? URL(string: "https://invalide.local")!

        let auth = HTTPAuthService(baseURL: baseURL)
        let api = APIClient(baseURL: baseURL, store: sessions, auth: auth)

        account = AccountModel(
            auth: auth,
            sync: HTTPSyncService(client: api),
            store: sessions,
            highlights: store,
            positions: store,
            profils: profils,
            flow: SignInFlow(baseURL: baseURL),
            // Ce que **ce serveur-là** sait faire. Sans session : l'app doit
            // pouvoir le demander avant de savoir si la connexion est possible.
            capacites: HTTPCapacitesService(baseURL: baseURL),
            reporter: reporter,
            // ## La disponibilité du nom d'usage
            //
            // Le jeton vient d'`APIClient.jetonValide()`, comme l'atelier et
            // pour la même raison : un second chemin de rafraîchissement aurait
            // ses propres courses, et le `refreshTask` qui en garde une seule à
            // la fois ne protégerait plus que la moitié des appels.
            //
            // Le service rend `.silence` sur toute panne — réseau coupé, jeton
            // expiré, corps illisible. Jamais un refus : **le client guide, le
            // serveur garde**, et c'est le serveur qui réserve les noms.
            disponibiliteDuNom: { [api] nom in
                await NomsService(
                    origine: baseURL,
                    jeton: { try? await api.jetonValide() }
                ).disponibilite(de: nom)
            },
            // ## Les droits du compte, et le registre
            //
            // Même jeton, même raison : `APIClient.jetonValide()` est le seul
            // chemin de rafraîchissement. Sans session il rend `nil`, et le
            // service lève `notSignedIn` — l'entrée « Administration » reste
            // alors masquée, ce qui est vrai.
            rights: HTTPRightsService(
                origin: baseURL,
                // Sans `try?` : une coupure doit rester une coupure jusqu'à
                // l'écran, qui dit alors « Le serveur n'a pas répondu » et non
                // « La session a expiré ».
                token: { [api] in try await api.jetonValide() }
            )
        )

        // ## L'atelier, et son bandeau
        //
        // Le jeton vient d'`APIClient.jetonValide()`, qui renouvelle s'il a
        // expiré. Un second chemin de rafraîchissement aurait ses propres
        // courses, et le `refreshTask` qui en garde une seule à la fois ne
        // protégerait plus que la moitié des appels.
        //
        // `lu:` porte le manifeste relevé **avant** le montage des lecteurs —
        // c'est la génération réellement affichée. Celle que `synchroniser`
        // posera ensuite n'est active qu'au prochain lancement, et les
        // confondre ferait annoncer comme actif un corpus que personne ne lit.
        // Le geste de la mise à jour du corpus public au lancement, à
        // l'identique : oublier les caches, puis le dire aux vues. Typé à part :
        // en ternaire avec `nil`, la fermeture faisait renoncer le compilateur
        // (« failed to produce diagnostic for expression »).
        let reloadWorkshop: @MainActor () -> Void = {
            [lecteursDuDisque, reading, lexicon, chuqqot] in
            lecteursDuDisque.forgetAll()
            reading.corpusChanged()
            lexicon.glossaryChanged()
            chuqqot.corpusChanged()
        }
        workshop = WorkshopModel(
            updater: WorkshopUpdater(
                origine: baseURL,
                jeton: { [api] in try? await api.jetonValide() }
            ),
            lu: installedWorkshop,
            reloadFromDisk: readsWorkshop ? reloadWorkshop : nil
        )
        // Se déconnecter, c'est quitter l'atelier : il part au lancement suivant.
        if isMine { account.onVoluntarySignOut = { WorkshopUpdater.oublierAuProchainLancement() } }

        // Le corpus est embarqué : s'il ne se charge pas, c'est un défaut de
        // build, pas un incident réseau. Silencieux jusqu'ici — donc invisible.
        do {
            _ = try corpus.corpora()
        } catch {
            reporter.report(error, context: "chargement du corpus")
        }
    }
    /// **Fait lire à la liseuse un corpus d'aperçu, ou la ramène au publié.**
    ///
    /// Le mode développeur du Mac reconstruit depuis le vault et écrit à côté
    /// du corpus publié — dans `Application Support/vault-apercu`, jamais dans
    /// `dist/` : un aperçu de brouillon n'a rien à faire dans un arbre de
    /// travail git.
    ///
    /// Il l'écrivait déjà. **Personne ne le lisait.** Le dossier des dépôts
    /// était fixé à la construction, et la boucle que le README décrit —
    /// « on désigne le vault, il surveille, il reconstruit, l'app recharge » —
    /// s'arrêtait avant son dernier mot.
    ///
    /// Le défaut se cachait derrière un nombre juste : le bandeau affichait le
    /// compte que le pipeline venait de rendre, sur un corpus que la liseuse
    /// n'ouvrait pas. L'auteur l'a pris en cherchant le **chapitre** plutôt que
    /// le compte.
    ///
    /// `nil` ramène au corpus publié — c'est ce que fait « Cesser de suivre ».
    /// **Où se lisent les langues sources.**
    ///
    /// Elles ne vivent pas dans le dossier du corpus : `SourcesUpdater` les
    /// télécharge par générations entières dans `Application Support/sources`,
    /// et la génération active est `actif/`. Jusqu'au 24/12/26, personne
    /// n'appelait ce téléchargeur, et ce dépôt lisait le dossier du corpus, où
    /// rien n'écrit `sources/` : les sources venaient donc toujours du bundle.
    /// Dès que le corpus publié était plus neuf que le bundle, une graphie
    /// renommée (`noach` → `noaḥ`) laissait les mots du verset source sans
    /// fiche. Relevé par Android en portant la feuille (#957).
    ///
    /// L'atelier garde la main quand il emporte ses propres sources ; sinon on
    /// lit les sources publiques, comme on lit le bundle sous le corpus. En
    /// mode vitrine (`-corpusDuBundle`) et sans corpus (`-corpus-absent`), les
    /// sources suivent le dossier du corpus, vide ou ignoré, pour que le
    /// bundle réponde seul.
    nonisolated static func sourcesFolder(corpusFolder: URL, readsWorkshop: Bool) -> URL {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-corpusDuBundle") || arguments.contains("-corpus-absent") {
            return corpusFolder
        }
        let workshopManifest = corpusFolder.appendingPathComponent("sources/manifeste.json")
        if readsWorkshop, FileManager.default.fileExists(atPath: workshopManifest.path) {
            return corpusFolder
        }
        return SourcesUpdater.dossierParDefaut().appendingPathComponent("actif", isDirectory: true)
    }

    /// **Télécharge une génération de sources plus neuve, et la lit aussitôt.**
    ///
    /// Aussitôt, et non au lancement suivant : le corpus se recharge à chaud
    /// (la tâche voisine), et des sources qui attendraient le prochain
    /// lancement rouvriraient, entre les deux, l'écart qu'on referme ici.
    ///
    /// Un refus autre que le réseau (date indécidable, empreinte fausse,
    /// génération incomplète…) remonte : ce sont des défauts du publieur ou
    /// du build, jamais des aléas.
    private static func refreshSources(
        _ sources: DiskSourcesRepository, reporter: any Reporter
    ) async {
        do {
            let resultat = try await SourcesUpdater().synchroniser()
            switch resultat {
            case .installee:
                sources.oublier()
            case .rienDeNeuf, .manifesteInjoignable:
                break
            case .dateIndecidable, .plancherIllisible, .generationIncomplete, .basculeRefusee:
                reporter.report(SourcesRefreshRefused(resultat: resultat), context: "langues sources")
            }
        } catch {
            reporter.report(error, context: "langues sources")
        }
    }

    func regarderLApercu(_ dossier: URL?) {
        let cible = dossier ?? CorpusUpdater.dossierParDefaut()
        // Les langues sources suivent le corpus, sans quoi l'aperçu montrerait
        // l'hébreu du publié sous une traduction reconstruite — deux textes
        // justes, un accord faux, et rien à l'écran pour le dire.
        lecteursDuDisque.watchAll(
            cible,
            sources: dossier ?? Self.sourcesFolder(corpusFolder: cible, readsWorkshop: false))
        reading.corpusChanged()
        lexicon.glossaryChanged()
        chuqqot.corpusChanged()
    }

}

/// Un refus de `SourcesUpdater` porté comme une erreur, pour Sentry.
struct SourcesRefreshRefused: LocalizedError {
    let resultat: SourcesUpdater.Resultat
    var errorDescription: String? { "sources refresh refused: \(resultat)" }  // ne se traduit pas : message pour Sentry
}
