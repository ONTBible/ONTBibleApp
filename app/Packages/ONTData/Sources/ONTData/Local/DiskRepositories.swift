import Foundation
import ONTKit

/// Le corpus, lu du disque quand il y est, du bundle sinon.
///
/// ## Le bundle n'est pas un repli, c'est le socle
///
/// L'app est livrée avec un corpus complet. Il fait marcher une installation
/// neuve **avant** tout réseau — dans un train, dans un avion, sur un forfait
/// épuisé — et il ne disparaît jamais.
///
/// Ce que [`CorpusUpdater`] télécharge vient le **recouvrir**, fichier par
/// fichier. Un livre présent sur le disque est lu du disque ; les autres
/// continuent de venir du bundle. Il n'y a donc aucun état intermédiaire
/// invalide : à tout instant, chaque livre est lisible dans l'une ou l'autre
/// version, jamais dans aucune.
///
/// ## Pourquoi une réalisation de plus, et pas une option dans l'ancienne
///
/// `CorpusRepository` est un **port**. En écrire une seconde réalisation ne
/// touche ni les vues, ni les modèles, ni les tests des autres : c'est
/// exactement ce que cette architecture permettait, et la première fois qu'on
/// s'en sert.
///
/// `@unchecked Sendable` assumé, comme pour le bundle : le cache est protégé
/// par un verrou, et le contenu décodé est immuable.
public final class DiskCorpusRepository: CorpusRepository, @unchecked Sendable {
    private var dossier: URL
    private let socle: any CorpusRepository
    private let lock = NSLock()
    private var cachedCorpora: [Corpus]?
    private var cachedBooks: [String: Book] = [:]

    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        socle: any CorpusRepository = BundleCorpusRepository()
    ) {
        self.dossier = dossier
        self.socle = socle
    }

    public func corpora() throws -> [Corpus] {
        lock.lock()
        defer { lock.unlock() }

        if let cachedCorpora { return cachedCorpora }
        let corpora: [Corpus]
        if let file: ONTSchema.CorpusFile = lire("corpus.json") {
            corpora = file.corpora.map(Corpus.init).sorted { $0.order < $1.order }
        } else {
            corpora = try socle.corpora()
        }
        cachedCorpora = corpora
        return corpora
    }

    public func book(_ id: String) throws -> Book {
        lock.lock()
        defer { lock.unlock() }

        if let cached = cachedBooks[id] { return cached }
        let book: Book
        if let dto: ONTSchema.Book = lire("books/\(id).json") {  // ne se traduit pas : chemin de fichier
            book = Book(dto)
        } else {
            book = try socle.book(id)
        }
        cachedBooks[id] = book
        return book
    }

    /// Lit un fichier du disque, ou rend `nil`.
    ///
    /// **Aucune erreur ne remonte**, et c'est délibéré : un fichier absent est
    /// le cas normal — l'app n'a pas encore téléchargé ce livre — et un fichier
    /// illisible ne doit pas empêcher de lire. Dans les deux cas, le socle
    /// répond.
    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    /// Oublie ce qui est en mémoire, après une mise à jour.
    ///
    /// Sans ça, le corpus fraîchement téléchargé n'apparaîtrait qu'au prochain
    /// lancement : les caches tiennent la version d'avant, et rien ne leur dit
    /// qu'elle a vieilli.
    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        cachedCorpora = nil
        cachedBooks.removeAll()
    }

    /// **Change la source, sans changer le dépôt.**
    ///
    /// Le mode développeur du Mac reconstruit le corpus depuis le vault et
    /// l'écrit à côté du corpus publié. Sans ce point d'entrée, il l'écrivait
    /// et **personne ne le lisait** : le dossier était fixé à la construction.
    ///
    /// Le défaut ne se voyait pas, parce que le bandeau affichait le compte que
    /// le pipeline venait de rendre — un nombre juste, sur un corpus que la
    /// liseuse n'ouvrait pas. C'est l'auteur qui l'a pris, en cherchant le
    /// **chapitre** plutôt que le nombre : « y avait certes écrit 45 mais le
    /// chapitre 20 n'est jamais apparu ».
    ///
    /// On vide les caches dans le même verrou : les rendre séparément
    /// laisserait une fenêtre où le dossier est neuf et le contenu ancien.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        cachedCorpora = nil
        cachedBooks.removeAll()
    }
}

/// Le lexique, même principe.
///
/// ## Dans la langue de l'interface
///
/// Les entrées viennent de `glossary.json`, en français, du disque ou du
/// socle. Par-dessus, chaque mot d'or prend le titre et le corps de
/// `glossary/<langue>/` quand ils y sont — voir `GlossaryTranslations`. Ce
/// qui ne se traduit pas reste celui du français.
public final class DiskGlossaryRepository: GlossaryRepository, @unchecked Sendable {
    private var dossier: URL
    private let socle: any GlossaryRepository
    private let bundle: Foundation.Bundle
    private let languages: [String]
    private let lock = NSLock()
    private var cachedEntries: [GlossaryEntry]?
    private var cachedOccurrences: [String: [Occurrence]]?

    /// - Parameter languages: les dossiers de mots d'or traduits à lire, du
    ///   plus particulier au plus général ; vide pour le français seul.
    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        socle: any GlossaryRepository = BundleGlossaryRepository(),
        bundle: Foundation.Bundle = .main,
        languages: [String] = ShemotLanguage.chain
    ) {
        self.dossier = dossier
        self.socle = socle
        self.bundle = bundle
        self.languages = languages
    }

    public func entries() throws -> [GlossaryEntry] {
        lock.lock()
        defer { lock.unlock() }

        if let cachedEntries { return cachedEntries }
        let french: [GlossaryEntry]
        if let file: ONTSchema.GlossaryFile = lire("glossary.json") {
            french = file.entries.map(GlossaryEntry.init)
        } else {
            french = try socle.entries()
        }
        // Les étagères sont rebâties à chaque relecture : `oublier()` et
        // `regarder(_:)` vident `cachedEntries`, donc une part descendue ou un
        // dossier changé se voit au chargement suivant.
        let entries = GlossaryTranslations(folder: dossier, bundle: bundle, languages: languages)
            .overlay(french)
        cachedEntries = entries
        return entries
    }

    public func occurrences(of lemma: String) -> [Occurrence] {
        lock.lock()

        if cachedOccurrences == nil, let file: ONTSchema.OccurrencesFile = lire("occurrences.json") {
            cachedOccurrences = file.byLemma.mapValues { $0.map(Occurrence.init) }
        }
        if let table = cachedOccurrences {
            defer { lock.unlock() }
            return table[lemma] ?? []
        }

        // Rien sur le disque : c'est le socle qui répond, et le verrou est
        // rendu **avant** de l'appeler. Le garder exposerait à un interblocage
        // le jour où le socle voudrait, lui aussi, verrouiller quelque chose.
        lock.unlock()
        return socle.occurrences(of: lemma)
    }

    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        cachedEntries = nil
        cachedOccurrences = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)` — le lexique suit le corpus,
    /// sans quoi l'aperçu montrerait des fiches d'un autre texte.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        cachedEntries = nil
        cachedOccurrences = nil
    }
}

/// Les fiches des noms propres, lues du disque quand elles y sont.
///
/// ## Le défaut que ça ferme
///
/// `shemot.json` n'était pas distribué : les fiches restaient celles de
/// l'installation pendant que le texte se corrigeait en minutes. Un lecteur qui
/// touchait un nom en or obtenait la fiche d'il y a trois semaines — et **rien
/// du tout** pour un Shem apparu depuis. Le cas était réel : `gavriel`,
/// `moshe`, `sinai` et `eliyahu` sont nommés dans le corpus sans fiche
/// distribuée.
///
/// Relevé par un audit externe le 8 septembre 2026 — A10.
///
/// ## Pourquoi lire, et non reconstruire
///
/// Reconstruire les fiches ou l'index dans l'app demanderait de réimplémenter
/// l'indexation du pipeline dans **trois liseuses**, avec la certitude qu'elles
/// divergeront. Le pipeline est le seul endroit où la forme se décide ; les
/// liseuses la lisent.
///
/// ## La langue, couche par couche
///
/// Les fiches traduites suivent la même règle, une couche plus loin : **la
/// langue du disque fait foi quand il la porte**, celle du socle sinon. Le
/// site ne publie pas encore les langues — un disque à jour en français ne
/// doit pas pour autant masquer les fiches traduites que le paquet embarque.
/// Et quand le disque porte la langue, une fiche qu'il ne traduit pas reste
/// française : la traduction du paquet serait d'avant la sienne.
///
/// Dans tous les cas, **une fiche n'affiche son titre traduit que si son
/// corps traduit est disponible**, du disque ou du socle — voir
/// `ShemotShelf`.
public final class DiskShemotRepository: ShemotRepository, @unchecked Sendable {
    private var dossier: URL
    private let socle: any ShemotRepository
    private let language: String?
    private let lock = NSLock()
    private var shelf: ShemotShelf
    private var cachedOccurrences: [String: [Occurrence]]?

    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        socle: any ShemotRepository = BundleShemotRepository(),
        language: String? = ShemotLanguage.current
    ) {
        self.dossier = dossier
        self.socle = socle
        self.language = language
        self.shelf = Self.shelf(in: dossier, language: language)
    }

    private static func shelf(in folder: URL, language: String?) -> ShemotShelf {
        ShemotShelf(
            read: { path in try? Data(contentsOf: folder.appendingPathComponent(path)) },
            exists: { path in
                FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path)
            },
            language: language)
    }

    /// L'index du disque, `shemot.json` du disque à défaut, le socle sinon —
    /// chaque fiche sous son titre traduit quand son corps traduit est là —
    /// voir `translatedTitles()`.
    ///
    /// Le verrou est rendu avant d'appeler le socle, comme partout ici.
    public func entries() throws -> [ShemEntry] {
        lock.lock()
        let french = shelf.frenchEntries()
        lock.unlock()
        guard let french else { return try socle.entries() }
        return ShemotShelf.overlay(french, titles: translatedTitles())
    }

    /// Les titres traduits affichables : ceux de l'index du disque dont le
    /// corps est là, sur le disque ou dans le socle ; ceux du socle quand le
    /// disque ne porte pas la langue.
    public func translatedTitles() -> [String: String]? {
        lock.lock()
        let indexOnDisk = shelf.translationIndex()
        let availableOnDisk = shelf.translatedTitles() ?? [:]
        lock.unlock()
        guard let indexOnDisk else { return socle.translatedTitles() }
        let availableInSocle = socle.translatedTitles() ?? [:]
        return indexOnDisk.filter { lemma, _ in
            availableOnDisk[lemma] != nil || availableInSocle[lemma] != nil
        }
    }

    /// Le corps traduit : du disque, ou du socle quand le disque ne porte
    /// pas la langue, ou qu'il la porte sans la part de cette fiche.
    public func translatedDefinition(of lemma: String) -> [Block]? {
        lock.lock()
        let indexOnDisk = shelf.translationIndex()
        let fromDisk = shelf.translatedDefinition(of: lemma)
        lock.unlock()
        if let fromDisk { return fromDisk }
        if let indexOnDisk, indexOnDisk[lemma] == nil { return nil }
        return socle.translatedDefinition(of: lemma)
    }

    /// Le corps d'une fiche, **de la même source que la liste** quand elle le
    /// porte.
    ///
    /// Le socle ne répond que pour ce que le disque ne donne pas : une part
    /// pas encore téléchargée, ou un disque sans fiches. C'est la règle de
    /// tout le corpus — le disque recouvre le bundle fichier par fichier —,
    /// appliquée part par part.
    ///
    /// Le verrou est rendu avant d'appeler le socle, comme pour les
    /// occurrences : il a le sien.
    ///
    /// La traduction passe devant le français, d'où qu'elle vienne : voir
    /// `translatedDefinition(of:)` pour l'ordre de ses sources.
    public func definition(of lemma: String) throws -> [Block] {
        if let translated = translatedDefinition(of: lemma) { return translated }
        lock.lock()
        let fromDisk = shelf.frenchDefinition(of: lemma)
        lock.unlock()
        if let fromDisk { return fromDisk }
        return try socle.definition(of: lemma)
    }

    /// Même partage que `DiskGlossaryRepository.occurrences(of:)` : le disque
    /// d'abord, le socle sinon, et le verrou rendu avant d'appeler le socle.
    public func occurrences(of lemma: String) -> [Occurrence] {
        lock.lock()

        if cachedOccurrences == nil, let file: ONTSchema.OccurrencesFile = lire("occurrences.json") {
            cachedOccurrences = file.byShem.mapValues { $0.map(Occurrence.init) }
        }
        if let table = cachedOccurrences {
            defer { lock.unlock() }
            return table[lemma] ?? []
        }
        lock.unlock()
        return socle.occurrences(of: lemma)
    }

    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    /// Oublie ce qui est en mémoire, après une mise à jour.
    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        shelf = Self.shelf(in: dossier, language: language)
        cachedOccurrences = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)` : les fiches suivent le
    /// corpus, sans quoi l'aperçu montrerait les noms d'un autre texte.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        shelf = Self.shelf(in: nouveau, language: language)
        cachedOccurrences = nil
    }
}

/// L'index de recherche, lu du disque quand il y est.
///
/// Même raison que les fiches : un index figé à l'installation ne trouve pas
/// ce qui a été écrit depuis. Et il est le plus gros des fichiers du corpus —
/// six cents kilo-octets —, donc le plus susceptible d'échouer sur un lien
/// mauvais. Le bundle répond en attendant, comme partout ailleurs.
///
/// **La clé publiée est `recherche`, et le fichier local `search.json`.** Le
/// premier est le nom du nœud dans le manifeste, écrit en français comme le
/// reste ; le second est le nom que le pipeline donne au fichier depuis le
/// début. Les confondre ferait chercher un fichier qui n'existe pas, et le
/// bundle répondrait à sa place — sans que rien ne le dise.
public final class DiskSearchIndex: SearchIndex, @unchecked Sendable {
    private var dossier: URL
    private let socle: any SearchIndex
    private let lock = NSLock()
    private var cached: [SearchRecord]?

    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        socle: any SearchIndex = BundleSearchIndex()
    ) {
        self.dossier = dossier
        self.socle = socle
    }

    public func records() -> [SearchRecord] {
        lock.lock()
        defer { lock.unlock() }

        if let cached { return cached }
        let records: [SearchRecord]
        if let file: ONTSchema.SearchFile = lire("search.json") {
            records = file.records.map(SearchRecord.init)
        } else {
            records = socle.records()
        }
        cached = records
        return records
    }

    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        cached = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)` : l'index suit le corpus,
    /// sans quoi l'aperçu trouverait les versets d'un autre texte.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        cached = nil
    }
}

/// La feuille de prononciation, du disque quand elle y est, du bundle sinon.
///
/// Même montage que le glossaire, pour la même raison : le texte se corrige, et
/// une feuille figée à l'installation expliquerait la prononciation d'hier.
///
/// ## Dans la langue de l'interface
///
/// Le pipeline émet la feuille traduite sous `prononciation/<langue>.json`.
/// La première langue de la chaîne qui la porte répond — `en-GB`, puis `en` —,
/// du disque puis du paquet ; aucune : la feuille française. **La feuille
/// entière change de langue ou reste française** : elle n'a qu'un corps, donc
/// pas de repli morceau par morceau.
public final class DiskPrononciationRepository: PrononciationRepository, @unchecked Sendable {
    private var dossier: URL
    private let bundle: Foundation.Bundle
    private let languages: [String]
    private let lock = NSLock()
    private var cachee: FeuilleDePrononciation??

    /// - Parameter languages: les langues à essayer, de la plus particulière
    ///   à la plus générale ; vide pour le français seul.
    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        bundle: Foundation.Bundle = .main,
        languages: [String] = ShemotLanguage.chain
    ) {
        self.dossier = dossier
        self.bundle = bundle
        self.languages = languages.filter(ShemotShelf.isSafeLanguage)
    }

    static func translationPath(_ language: String) -> String {
        "prononciation/\(language).json"  // ne se traduit pas : chemin de fichier
    }

    private func translated() -> ONTSchema.PrononciationFile? {
        languages.lazy.compactMap { language -> ONTSchema.PrononciationFile? in
            let path = Self.translationPath(language)
            if let onDisk: ONTSchema.PrononciationFile = self.lire(path) { return onDisk }
            return BundleShemotRepository.read(path, in: self.bundle)
                .flatMap { try? JSONDecoder().decode(ONTSchema.PrononciationFile.self, from: $0) }
        }.first
    }

    public func feuille() -> FeuilleDePrononciation? {
        lock.lock()
        defer { lock.unlock() }

        if let cachee { return cachee }
        let dto: ONTSchema.PrononciationFile? =
            translated()
            ?? lire("prononciation.json")
            ?? (try? BundleLoader.decode("prononciation", bundle: bundle))
        let feuille = dto.map {
            FeuilleDePrononciation(titre: $0.title, blocs: $0.blocks.map(Block.init))
        }
        cachee = feuille
        return feuille
    }

    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        cachee = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)` : la feuille suit le corpus.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        cachee = nil
    }
}

/// Le vivier du verset du jour, du disque quand il y est, du paquet sinon.
///
/// `CorpusUpdater` télécharge `daily.json` à chaque parution, mais jusqu'au
/// 25/12/26 personne ne le lisait : l'app et le widget tiraient leur verset
/// du paquet, figé à la compilation, avec ses anciennes translittérations
/// (relevé par Gloire sur le widget).
public final class DiskDailyVerseRepository: DailyVerseRepository, @unchecked Sendable {
    public static let fileName = "daily.json"  // ne se traduit pas : nom de fichier

    private var folder: URL
    private let fallback: any DailyVerseRepository
    private let lock = NSLock()
    private var cached: (verses: [DailyVerse], file: URL?)?

    public init(folder: URL, fallback: any DailyVerseRepository = BundleDailyVerseRepository()) {
        self.folder = folder
        self.fallback = fallback
    }

    public func pool() -> [DailyVerse] { load().verses }

    /// The downloaded file the pool comes from — the workshop's, else the
    /// published one — and `nil` when it comes from the bundle.
    public var downloadedFile: URL? { load().file }

    private func load() -> (verses: [DailyVerse], file: URL?) {
        lock.lock()
        defer { lock.unlock() }

        if let cached { return cached }
        let file = folder.appendingPathComponent(Self.fileName)
        let loaded: (verses: [DailyVerse], file: URL?) =
            if let verses = Self.decode(file) {
                (verses, file)
            } else if let downloaded = fallback as? DiskDailyVerseRepository {
                downloaded.load()
            } else {
                (fallback.pool(), nil)
            }
        cached = loaded
        return loaded
    }

    /// An empty pool counts as missing: a widget with no verse is worse than
    /// one with yesterday's transliterations.
    static func decode(_ file: URL) -> [DailyVerse]? {
        guard let bytes = try? Data(contentsOf: file),
            let verses = try? JSONDecoder().decode(ONTSchema.DailyFile.self, from: bytes).verses,
            !verses.isEmpty
        else { return nil }
        return verses.map(DailyVerse.init)
    }

    public func forget() {
        lock.lock()
        cached = nil
        lock.unlock()
        (fallback as? DiskDailyVerseRepository)?.forget()
    }

    /// Voir `DiskCorpusRepository.regarder(_:)`.
    public func watch(_ newFolder: URL) {
        lock.lock()
        defer { lock.unlock() }
        folder = newFolder
        cached = nil
    }
}

/// Les **chuqqot**, du disque quand elles y sont, du bundle sinon.
///
/// ## Le défaut que ça ferme
///
/// Le pipeline émet `dist/chuqqot.json` depuis le 11 septembre 2026. **Aucune
/// des trois liseuses ne l'ouvrait**, et l'onglet Chuqqot de l'app affichait en
/// dur « Cet onglet portera les chuqqot. Ils ne sont pas encore écrits. » —
/// pendant que sept étaient écrites et attendaient leur validation.
///
/// Le contrôle `pipeline/src/emissions.rs` l'a nommé le jour même : un fichier
/// émis que personne ne lit part quand même dans le paquet, chez le lecteur, et
/// n'ouvre rien. C'est sa première trouvaille.
///
/// ## Le même montage que la prononciation, et pour la même raison
///
/// Disque d'abord, bundle en secours. Le bundle n'est pas un repli : c'est le
/// socle — il fait marcher une installation neuve avant tout réseau. Ce que
/// `CorpusUpdater` télécharge vient le recouvrir.
///
/// La conséquence vaut d'être dite : une chuqqah validée atteint les lecteurs
/// **en minutes**, sans compilation, sans envoi à Apple, sans revue. C'est
/// exactement ce qu'on veut d'un corpus qui se relit ; et c'est la raison pour
/// laquelle une liste embarquée en dur dans l'app aurait été un contresens,
/// même en attendant.
///
/// ## Pourquoi un tableau, et non le fichier entier
///
/// Le DTO porte `schema`, un numéro de version que le domaine n'a que faire de
/// connaître. On le laisse ici : ce qui remonte est une liste de chuqqot, dans
/// l'ordre. Le jour où une migration devra le lire, elle le lira à cet
/// endroit-ci — le seul où les deux formes se rencontrent.
///
/// `@unchecked Sendable` assumé comme les voisins : le cache est protégé par un
/// verrou, et le contenu décodé est immuable.
public final class DiskChuqqotRepository: ChuqqotRepository, @unchecked Sendable {
    private var dossier: URL
    private let bundle: Foundation.Bundle
    private let lock = NSLock()
    private var cachees: [Chuqqah]?

    public init(
        dossier: URL = CorpusUpdater.dossierParDefaut(),
        bundle: Foundation.Bundle = .main
    ) {
        self.dossier = dossier
        self.bundle = bundle
    }

    public func chuqqot() -> [Chuqqah] {
        lock.lock()
        defer { lock.unlock() }

        if let cachees { return cachees }
        let dto: ONTSchema.ChuqqotFile? =
            lire("chuqqot.json")
            ?? (try? BundleLoader.decode("chuqqot", bundle: bundle))

        // **Le tri est refait ici, alors que le pipeline trie déjà.**
        //
        // Ce n'est pas une défiance envers lui : c'est que l'ordre de lecture
        // est une propriété du *domaine*, pas de la sérialisation. Un fichier
        // écrit à la main pour une épreuve, un corpus d'aperçu monté par le
        // mode développeur du Mac, une future fusion de deux sources — aucun de
        // ces chemins ne passe par le tri du pipeline, et tous passent par ici.
        //
        // `rang` d'abord, `id` en départage : deux chuqqot sans rang déclaré
        // portent toutes deux `u32::MAX`, et sans second critère leur ordre
        // dépendrait de la stabilité du tri, c'est-à-dire de rien.
        let lues = (dto?.entries ?? []).map(Chuqqah.init)
            .sorted { ($0.rang, $0.id) < ($1.rang, $1.id) }
        cachees = lues
        return lues
    }

    /// Voir `DiskCorpusRepository.lire(_:)` — **aucune erreur ne remonte**, et
    /// c'est le cas normal : le fichier est absent tant que rien n'a été
    /// téléchargé, et le bundle répond alors.
    private func lire<T: Decodable>(_ nom: String) -> T? {
        guard let octets = try? Data(contentsOf: dossier.appendingPathComponent(nom)) else {
            return nil
        }
        return try? JSONDecoder().decode(T.self, from: octets)
    }

    /// Oublie ce qui est en mémoire, après une mise à jour.
    ///
    /// Sans ça, une chuqqah fraîchement validée n'apparaîtrait qu'au prochain
    /// lancement : le cache tient la version d'avant, et rien ne lui dit
    /// qu'elle a vieilli. La prononciation a porté ce trou jusqu'au
    /// 24 décembre 2026 : construite en ligne dans `Composition`, personne ne
    /// pouvait lui dire d'oublier. `DiskReaders` les tient désormais tous.
    public func oublier() {
        lock.lock()
        defer { lock.unlock() }
        cachees = nil
    }

    /// Voir `DiskCorpusRepository.regarder(_:)` : les chuqqot suivent le
    /// corpus, sans quoi l'aperçu montrerait celles du publié.
    public func regarder(_ nouveau: URL) {
        lock.lock()
        defer { lock.unlock() }
        dossier = nouveau
        cachees = nil
    }
}
