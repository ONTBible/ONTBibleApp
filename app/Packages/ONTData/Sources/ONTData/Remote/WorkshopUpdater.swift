import Foundation

/// Le corpus d'atelier, descendu du backend et gardé en local.
///
/// # Ce que ça sert
///
/// 183 unités de l'auteur vivent sous `in-writing/` du vault et ne partent
/// jamais dans `dist/`. Mesuré le 9 décembre 2026 : son corpus réel porte
/// **225 chapitres et 5 873 versets** là où la liseuse en montre 42 et 938.
///
/// Elles arrivent par `GET /atelier`, que le backend ne sert qu'à un compte
/// portant le droit `atelier` — et le corpus n'est jamais publié sur
/// `ontbible.com`, où tout est servi en clair.
///
/// # Trois étages, et c'est la demande de l'auteur
///
/// > « les admin reçoivent instantané par réseau, mais pendant qu'ils ont reçu
/// > par réseau au début c'est donc pas accessible sans internet ; l'idée ce
/// > serait d'en plus l'ajouter en local pendant le temps qu'il faut »
///
/// ```text
/// 1er lancement   le bundle répond          ← on lit tout de suite
///        │
///        └─ en tâche de fond : le manifeste, puis les octets s'il faut
///                   │
///                   └─ dossier candidat → bascule d'un geste
///        ↓
///   bandeau : « atelier mis à jour — actif à la prochaine ouverture »
///        ↓
/// 2e lancement    le disque recouvre        ← les 225 chapitres
///        ↓
///   hors ligne, pour toujours
/// ```
///
/// Les trois quarts du mécanisme existaient déjà : `CorpusUpdater` télécharge,
/// `DiskCorpusRepository(socle:)` fait recouvrir le disque par-dessus le
/// bundle, `CorpusRefresh` travaille app fermée. Ce fichier ajoute la source et
/// le signal.
///
/// # Son dossier est **séparé** de celui du corpus public
///
/// `Application Support/atelier`, et non `corpus`. Écrire l'atelier par-dessus
/// le corpus public serait irréversible sans retéléchargement : un lecteur —
/// l'auteur lui-même — qui voudrait revoir ce que le public voit n'aurait plus
/// de public à voir.
///
/// Deux dossiers, et c'est le lancement qui choisit lequel est lu. ==Un dossier
/// qu'on ne peut plus quitter n'est pas un dossier, c'est une bascule.==
///
/// # Pourquoi l'empreinte décide, et non la date
///
/// `CorpusUpdater` compare des estampilles, parce que la question y est « lequel
/// vient après ». Ici la question est « est-ce le même ? », et deux corpus bâtis
/// depuis le même commit du vault portent la **même estampille** tout en
/// différant — un changement du pipeline suffit.
///
/// L'empreinte répond exactement à la question posée. La date sert au bandeau,
/// où elle dit quelque chose au lecteur ; elle ne décide rien.
public actor WorkshopUpdater {
    /// Ce que le serveur dit de l'atelier sans l'envoyer.
    public struct Manifeste: Codable, Sendable, Equatable {
        /// La date du dernier commit du vault, telle que le pipeline l'a posée.
        /// Vide quand le vault n'est pas un dépôt git — « vide plutôt que
        /// fausse ».
        public let genere: String
        /// Combien d'unités l'atelier porte. Pour que le bandeau dise quelque
        /// chose de vérifiable, et non « prêt ».
        public let unites: Int
        /// L'empreinte des octets servis. C'est elle qui décide du
        /// téléchargement, et elle sert d'`ETag`.
        public let empreinte: String
        public let octets: Int
    }

    /// Ce qu'un passage a produit.
    public enum Resultat: Sendable, Equatable {
        /// Aucun droit, ou pas d'atelier sur ce déploiement. **Pas une erreur** :
        /// c'est l'état de presque tous les comptes.
        case pasConcerne
        /// Le serveur a le même corpus que nous.
        case dejaAJour
        /// Un atelier neuf est posé, et sera lu au prochain lancement.
        case posee(Manifeste)
    }

    public enum Echec: LocalizedError, Equatable {
        case reseau(String)
        case corpusIllisible(String)
        case ecriture(String)
        /// L'estampille manque. Le corpus n'est pas adopté.
        ///
        /// La doctrine du corpus, reprise telle quelle : « refuser plutôt
        /// qu'accepter quand l'ordre est indécidable ». Un atelier sans date ne
        /// peut pas être dit plus récent, et le bandeau ne pourrait rien en
        /// dire au lecteur.
        case sansEstampille

        public var errorDescription: String? {
            switch self {
            case .reseau(let quoi): "L'atelier n'a pas pu être demandé : \(quoi)"  // ne se traduit pas : diagnostic interne
            case .corpusIllisible(let quoi): "L'atelier reçu est illisible : \(quoi)"  // ne se traduit pas : diagnostic interne
            case .ecriture(let quoi): "L'atelier n'a pas pu être écrit : \(quoi)"  // ne se traduit pas : diagnostic interne
            case .sansEstampille: "L'atelier reçu n'est pas daté — il n'a pas été adopté."  // ne se traduit pas : diagnostic interne
            }
        }
    }

    private let origine: URL
    private let dossier: URL
    private let session: URLSession
    /// Ce qui pose l'`Authorization` — le jeton vit dans l'app, pas ici.
    private let jeton: @Sendable () async -> String?

    public init(
        origine: URL,
        dossier: URL? = nil,
        session: URLSession = .shared,
        jeton: @escaping @Sendable () async -> String?
    ) {
        self.origine = origine
        self.dossier = dossier ?? Self.dossierParDefaut()
        self.session = session
        self.jeton = jeton
    }

    /// `Application Support/workshop` — **à côté** de `corpus`, jamais dedans.
    public static func dossierParDefaut() -> URL {
        applicationSupport().appendingPathComponent(folderName, isDirectory: true)
    }

    static let folderName = "workshop"
    /// Le nom du dossier avant le renommage (#929), chez les appareils qui ont
    /// reçu l'atelier d'une version antérieure.
    static let legacyFolderName = "atelier"

    private static func applicationSupport() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    // MARK: - Le dossier d'avant le renommage

    /// **Au lancement, avant tout le reste** : déplace `Application Support/atelier`
    /// et sa marque d'oubli vers leurs noms neufs (#929).
    ///
    /// Un déplacement, et non une copie : sur le même volume, `moveItem` est un
    /// renommage — instantané, sans doubler plusieurs mégaoctets. Si le nom
    /// neuf existe déjà, c'est lui qui fait foi et l'ancien part : il ne peut
    /// être que plus vieux. Se rejoue sans effet.
    ///
    /// Sans ce déplacement, la version renommée ne trouverait pas l'atelier
    /// posé par la précédente, et lirait le corpus public jusqu'au prochain
    /// téléchargement — ou pour toujours, hors réseau.
    public static func migrateLegacyFolder(in base: URL? = nil) {
        let base = base ?? applicationSupport()
        let fichiers = FileManager.default
        for (ancien, neuf) in [
            (legacyFolderName, folderName),
            (legacyFolderName + forgetMarkerSuffix, folderName + forgetMarkerSuffix),
        ] {
            let source = base.appendingPathComponent(ancien)
            let cible = base.appendingPathComponent(neuf)
            guard fichiers.fileExists(atPath: source.path) else { continue }
            if fichiers.fileExists(atPath: cible.path) {
                try? fichiers.removeItem(at: source)
            } else {
                try? fichiers.moveItem(at: source, to: cible)
            }
        }
    }

    // MARK: - L'oubli, au lancement suivant

    /// La marque qui demande d'oublier l'atelier au prochain lancement — à
    /// côté du dossier, pas dedans : le dossier entier part.
    static func marqueDOubli(pour dossier: URL = dossierParDefaut()) -> URL {
        // « workshop-a-oublier » pour le vrai dossier ; un nom propre à chaque
        // dossier d'épreuve, pour que deux épreuves ne partagent pas leur marque.
        dossier.deletingLastPathComponent()
            .appendingPathComponent(dossier.lastPathComponent + forgetMarkerSuffix)
    }

    static let forgetMarkerSuffix = "-a-oublier"

    /// **Oublier l'atelier, mais au lancement suivant** — décision de Gloire
    /// du 16 décembre 2026 : se déconnecter, ou perdre le droit, efface
    /// l'atelier de l'appareil ; une session seulement expirée, non.
    ///
    /// Pourquoi pas tout de suite : le dossier du corpus est choisi **une
    /// fois**, au lancement (`Composition`), et les lecteurs y lisent à la
    /// demande. L'effacer en pleine session les priverait des fichiers qu'ils
    /// n'ont pas encore lus. Une marque, et `appliquerLOubliEnAttente` au
    /// lancement suivant, avant le choix du dossier.
    public static func oublierAuProchainLancement(dossier: URL = dossierParDefaut()) {
        let marque = marqueDOubli(pour: dossier)
        try? FileManager.default.createDirectory(
            at: marque.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: marque.path, contents: Data())
    }

    /// Au lancement, **avant** que `Composition` choisisse le dossier : si un
    /// oubli attend, l'atelier part, et le lancement lit le corpus public.
    /// Rend vrai quand un atelier a été effacé.
    @discardableResult
    public static func appliquerLOubliEnAttente(dossier: URL = dossierParDefaut()) -> Bool {
        let marque = marqueDOubli(pour: dossier)
        guard FileManager.default.fileExists(atPath: marque.path) else { return false }
        try? FileManager.default.removeItem(at: dossier)
        try? FileManager.default.removeItem(at: marque)
        return true
    }

    /// Le dossier lu par les lecteurs de disque, quand il existe.
    public var actif: URL { dossier.appendingPathComponent("actif", isDirectory: true) }

    /// Le manifeste de l'atelier posé, ou `nil` s'il n'y en a pas.
    ///
    /// Lu depuis le disque, synchrone et sans réseau : c'est ce qui permet au
    /// lancement de savoir, **avant** toute requête, s'il a un atelier à lire et
    /// ce qu'il vaut.
    public static func manifestePose(dans dossier: URL? = nil) -> Manifeste? {
        let actif = (dossier ?? dossierParDefaut()).appendingPathComponent("actif", isDirectory: true)
        // Le nom neuf d'abord, puis celui qu'a écrit une génération posée
        // avant le renommage (#929) : elle reste lisible sans retéléchargement.
        for nom in [manifestFileName, legacyManifestFileName] {
            if let octets = try? Data(contentsOf: actif.appendingPathComponent(nom)) {
                return try? JSONDecoder().decode(Manifeste.self, from: octets)
            }
        }
        return nil
    }

    static let manifestFileName = "workshop-manifest.json"
    static let legacyManifestFileName = "atelier-manifeste.json"

    /// Un passage complet : demander, comparer, télécharger s'il faut, basculer.
    ///
    /// ## L'ordre des deux requêtes n'est pas une commodité
    ///
    /// Le manifeste d'abord — deux cents octets — puis les octets seulement s'il
    /// diffère. Demander le corpus directement marcherait, l'`ETag` rendrait
    /// `304`, mais une tâche d'arrière-plan iOS a un budget réseau qu'elle ne
    /// dépense pas pour poser une question.
    ///
    /// ## Ce qui n'est pas une erreur
    ///
    /// `401` et `403` rendent `pasConcerne`, et `503` aussi. Un compte sans
    /// droit n'est pas en panne ; un déploiement sans atelier non plus. Les
    /// traiter en échec ferait remonter une alerte à chaque lancement de chaque
    /// lecteur — et on cesserait de les lire.
    public func synchroniser() async throws -> Resultat {
        guard let jeton = await jeton() else { return .pasConcerne }

        guard let manifeste = try await demanderLeManifeste(jeton: jeton) else {
            return .pasConcerne
        }

        if let pose = Self.manifestePose(dans: dossier),
            pose.empreinte == manifeste.empreinte
        {
            return .dejaAJour
        }

        guard !manifeste.genere.isEmpty else { throw Echec.sansEstampille }

        let enveloppe = try await descendreLeCorpus(jeton: jeton, manifeste: manifeste)
        try poser(enveloppe, manifeste: manifeste)
        return .posee(manifeste)
    }

    // ─────────────────────────────────────────────────────────────────────────

    private func demanderLeManifeste(jeton: String) async throws -> Manifeste? {
        var requete = URLRequest(url: origine.appendingPathComponent(Self.manifestRoute))
        requete.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization")

        let (octets, reponse): (Data, URLResponse)
        do {
            (octets, reponse) = try await session.data(for: requete)
        } catch {
            throw Echec.reseau(error.localizedDescription)
        }

        guard let http = reponse as? HTTPURLResponse else {
            throw Echec.reseau("réponse sans statut")  // ne se traduit pas : diagnostic interne
        }
        switch http.statusCode {
        case 200: break
        // Sans droit, ou pas d'atelier ici. L'app n'a rien à signaler.
        // **403 : le droit a été retiré**, avec une session valide — l'atelier
        // posé n'a plus de lecteur autorisé ; il part au lancement suivant.
        // 401 (session expirée) et 503 ne disent rien du droit : on garde.
        case 403:
            Self.oublierAuProchainLancement(dossier: dossier)
            return nil
        case 401, 503: return nil
        case let autre: throw Echec.reseau("statut \(autre)")
        }

        do {
            return try JSONDecoder().decode(Manifeste.self, from: octets)
        } catch {
            throw Echec.corpusIllisible("manifeste : \(error.localizedDescription)")  // ne se traduit pas : diagnostic interne
        }
    }

    /// Ce que l'app met dans `Accept` pour recevoir l'adresse de l'atelier
    /// plutôt que ses octets. `application/json` suit : un serveur d'avant le
    /// pointeur, ou un paquet servi depuis le zip de la Lambda, rend le corps.
    static let typeDuPointeur = "application/vnd.ont.workshop-pointer+json"
    /// Le même type sous son nom d'avant #929 : un backend non redéployé ne
    /// connaît que lui, et le rend dans sa réponse.
    static let typeDuPointeurDAvant = "application/vnd.ont.atelier-pointer+json"

    /// Les routes, sous leur nom d'avant le renommage (#929). **Elles ne
    /// passeront à `/workshop` qu'une fois le backend déployé** : un backend
    /// d'avant ne connaît pas le nom neuf, et rendrait 404 — l'atelier
    /// cesserait de se mettre à jour sur l'appareil, sans un mot.
    static let packageRoute = "atelier"
    static let manifestRoute = "atelier/manifeste"

    /// La réponse pointeur : une URL S3 signée cinq minutes.
    struct Pointeur: Decodable {
        let url: URL
        let etag: String
    }

    /// Les octets du corpus, **décompressés par `URLSession`**.
    ///
    /// Le serveur sert du gzip avec `Content-Encoding: gzip`, et `URLSession`
    /// le défait de façon transparente — c'est pourquoi le paquet est une
    /// enveloppe JSON et non une archive : iOS ne sait ouvrir ni `tar` ni `zip`
    /// sans dépendance, et le `zlib` d'Apple n'est pas gzip.
    ///
    /// ## Au-delà de 6 Mo, le pointeur — 23 décembre 2026
    ///
    /// Une réponse Lambda plafonne à 6 Mo, base64 compris : le paquet de
    /// 5,87 Mo gzippés en faisait ~7,5. On demande donc l'**adresse**, puis on
    /// télécharge l'objet chez S3, qui force lui aussi
    /// `Content-Encoding: gzip` : la décompression ne change pas.
    private func descendreLeCorpus(jeton: String, manifeste: Manifeste) async throws -> Enveloppe {
        var requete = URLRequest(url: origine.appendingPathComponent(Self.packageRoute))
        requete.setValue("Bearer \(jeton)", forHTTPHeaderField: "Authorization")
        requete.setValue(
            "\(Self.typeDuPointeur), \(Self.typeDuPointeurDAvant), application/json;q=0.5",
            forHTTPHeaderField: "Accept")
        // L'`ETag` que nous avons déjà, s'il y en a un. Le serveur rend `304`
        // quand il est à jour — et ce cas est déjà écarté par la comparaison
        // d'empreintes plus haut, donc le recevoir ici dirait que le manifeste
        // et le corpus ne s'accordent pas.
        if let pose = Self.manifestePose(dans: dossier) {
            requete.setValue("\"\(pose.empreinte)\"", forHTTPHeaderField: "If-None-Match")
        }

        var octets: Data
        let reponse: URLResponse
        do {
            (octets, reponse) = try await session.data(for: requete)
        } catch {
            throw Echec.reseau(error.localizedDescription)
        }

        guard let http = reponse as? HTTPURLResponse, http.statusCode == 200 else {
            let statut = (reponse as? HTTPURLResponse)?.statusCode ?? 0
            throw Echec.reseau("statut \(statut) sur le corpus")  // ne se traduit pas : diagnostic interne
        }

        let typeRecu = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        let typeRecuNormalise = typeRecu.lowercased()
        if [Self.typeDuPointeur, Self.typeDuPointeurDAvant].contains(where: { typeRecuNormalise.hasPrefix($0) }) {
            octets = try await suivreLePointeur(octets)
        }

        do {
            let enveloppe = try JSONDecoder().decode(Enveloppe.self, from: octets)
            // **Le compte reçu doit être celui annoncé.**
            //
            // Sans ce témoin, une enveloppe tronquée — un corpus amputé qui se
            // décode parfaitement — serait adoptée, et le bandeau annoncerait
            // les 225 unités du manifeste pour un disque qui en porte 40.
            guard enveloppe.unites == manifeste.unites else {
                throw Echec.corpusIllisible(
                    "\(enveloppe.unites) unités reçues, \(manifeste.unites) annoncées")  // ne se traduit pas : diagnostic interne
            }
            guard !enveloppe.fichiers.isEmpty else {
                throw Echec.corpusIllisible("enveloppe sans fichier")  // ne se traduit pas : diagnostic interne
            }
            return enveloppe
        } catch let echec as Echec {
            throw echec
        } catch {
            throw Echec.corpusIllisible(error.localizedDescription)
        }
    }

    /// Télécharge l'objet désigné par le pointeur, **sans `Authorization`**.
    ///
    /// L'URL porte déjà sa signature dans ses paramètres ; S3 refuse une requête
    /// qui présente deux mécanismes d'authentification à la fois — mesuré le
    /// 24 décembre 2026 : `400 Bad Request` dès qu'un `Bearer` accompagne l'URL.
    /// D'où une requête neuve, et non la précédente réadressée.
    private func suivreLePointeur(_ corps: Data) async throws -> Data {
        let pointeur: Pointeur
        do {
            pointeur = try JSONDecoder().decode(Pointeur.self, from: corps)
        } catch {
            throw Echec.corpusIllisible("pointeur : \(error.localizedDescription)")  // ne se traduit pas : diagnostic interne
        }

        let (octets, reponse): (Data, URLResponse)
        do {
            (octets, reponse) = try await session.data(for: URLRequest(url: pointeur.url))
        } catch {
            throw Echec.reseau(error.localizedDescription)
        }
        guard let http = reponse as? HTTPURLResponse, http.statusCode == 200 else {
            let statut = (reponse as? HTTPURLResponse)?.statusCode ?? 0
            throw Echec.reseau("statut \(statut) sur l'objet de l'atelier")  // ne se traduit pas : diagnostic interne
        }
        return octets
    }

    /// Écrit dans un candidat, puis bascule d'un seul geste.
    ///
    /// ## Pourquoi un candidat, et non une écriture en place
    ///
    /// C'est la doctrine de `SourcesUpdater`, reprise mot pour mot :
    ///
    /// > **Une génération = un dossier = une estampille.** Sous le plancher on
    /// > purge, on ne fusionne jamais.
    ///
    /// Une écriture en place peut s'interrompre — plus de place, app tuée, iOS
    /// qui reprend la main — et laisser un dossier mi-ancien mi-neuf. C'est le
    /// défaut A08 de l'audit du 8 septembre : « une mise à jour peut laisser un
    /// corpus composé de versions incompatibles ». Il est écarté par
    /// construction, non par vigilance.
    ///
    /// ## Et le manifeste s'écrit en dernier
    ///
    /// Il est la **preuve** que le dossier est complet. Écrit en premier, un
    /// candidat interrompu porterait sa propre attestation de validité — et
    /// `manifestePose` croirait un dossier à moitié rempli.
    private func poser(_ enveloppe: Enveloppe, manifeste: Manifeste) throws {
        let fs = FileManager.default
        let candidat = dossier.appendingPathComponent(
            "candidat-\(UUID().uuidString)", isDirectory: true)

        do {
            try fs.createDirectory(at: candidat, withIntermediateDirectories: true)
        } catch {
            throw Echec.ecriture(error.localizedDescription)
        }
        // Le candidat part, quoi qu'il arrive ensuite — réussite comme échec.
        // Sans ça, chaque passage raté laisserait un dossier de 12 Mo, et le
        // disque de l'auteur est tombé à zéro deux fois cette année.
        defer { try? fs.removeItem(at: candidat) }

        let encodeur = JSONEncoder()
        for (chemin, contenu) in enveloppe.fichiers {
            // Un chemin ne doit pas pouvoir sortir du candidat.
            //
            // `../../` dans une clé d'enveloppe écrirait hors du dossier. Le
            // paquet vient de notre backend, mais une garde qui dépend de la
            // bonne foi de sa source n'est pas une garde — et celle-ci coûte
            // deux lignes.
            guard !chemin.contains(".."), !chemin.hasPrefix("/") else {
                throw Echec.corpusIllisible("chemin refusé : \(chemin)")  // ne se traduit pas : diagnostic interne
            }
            let cible = candidat.appendingPathComponent(chemin)
            do {
                try fs.createDirectory(
                    at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
                try encodeur.encode(contenu).write(to: cible, options: .atomic)
            } catch {
                throw Echec.ecriture("\(chemin) : \(error.localizedDescription)")
            }
        }

        // L'attestation, en dernier.
        do {
            let preuve = try JSONEncoder().encode(manifeste)
            try preuve.write(
                to: candidat.appendingPathComponent(Self.manifestFileName), options: .atomic)
        } catch {
            throw Echec.ecriture("manifeste : \(error.localizedDescription)")  // ne se traduit pas : diagnostic interne
        }

        // ── La bascule ───────────────────────────────────────────────────────
        //
        // `replaceItemAt` est atomique sur APFS : à aucun instant `actif` n'est
        // un mélange de deux générations. Un `removeItem` puis `moveItem`
        // laisserait une fenêtre — courte, mais c'est exactement la fenêtre où
        // l'app relancée ne trouverait aucun corpus.
        do {
            try fs.createDirectory(at: dossier, withIntermediateDirectories: true)
            if fs.fileExists(atPath: actif.path) {
                _ = try fs.replaceItemAt(actif, withItemAt: candidat)
            } else {
                try fs.moveItem(at: candidat, to: actif)
            }
        } catch {
            throw Echec.ecriture("bascule : \(error.localizedDescription)")  // ne se traduit pas : diagnostic interne
        }
    }

    /// Jette l'atelier posé.
    ///
    /// Appelé quand le droit disparaît — compte déconnecté, droit retiré. Sans
    /// ça, un atelier téléchargé resterait lisible hors ligne par qui n'y a plus
    /// droit, et le corpus non relu de l'auteur survivrait à son autorisation.
    public func oublier() throws {
        do {
            try FileManager.default.removeItem(at: dossier)
        } catch CocoaError.fileNoSuchFile {
            // Rien à oublier : c'est un succès, pas une panne.
        } catch {
            throw Echec.ecriture(error.localizedDescription)
        }
    }

    /// L'enveloppe telle que le backend la sert.
    struct Enveloppe: Decodable {
        let genere: String
        let unites: Int
        /// Chaque fichier du corpus, sous son chemin relatif, comme **valeur
        /// JSON** et non comme chaîne échappée.
        let fichiers: [String: JSONValeur]
    }
}

/// Un JSON quelconque, pour transporter un fichier sans le comprendre.
///
/// L'enveloppe porte `corpus.json`, `books/*.json`, `search.json`… — des formes
/// différentes, que ce module n'a aucune raison de connaître. Il les recopie.
///
/// Les décoder dans leurs vrais types obligerait ce fichier à suivre le schéma
/// entier, et à être retouché chaque fois qu'un champ bouge. ==Un transporteur
/// qui lit ce qu'il transporte devient solidaire de son contenu.==
enum JSONValeur: Codable, Sendable {
    case nul
    case booleen(Bool)
    /// Un entier, gardé **entier**.
    ///
    /// ## Pourquoi un cas à part, et non un `Double` pour tous les nombres
    ///
    /// Un `Double` ne représente exactement que les entiers jusqu'à 2⁵³. Au
    /// delà, `9007199254740993` devient `9007199254740992` — et la perte a lieu
    /// **au décodage**, avant tout réencodage. Aucune précaution à l'écriture ne
    /// pourrait la réparer : la valeur est déjà partie.
    ///
    /// Mesuré sur `JSONEncoder` de Foundation : un `Double` valant `4.0` se
    /// réécrit bien `4`, sans décimale. Le premier jet de ce fichier portait
    /// donc une branche d'encodage qui ne servait à rien — et son épreuve ne
    /// rougissait pas quand on la retirait. ==Un garde-fou qu'on croit
    /// protecteur est pire que son absence : on cesse de vérifier.==
    ///
    /// La vraie garde est ici, à la lecture.
    case entier(Int64)
    case nombre(Double)
    case texte(String)
    case liste([JSONValeur])
    case objet([String: JSONValeur])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .nul
        } else if let v = try? c.decode(Bool.self) {
            self = .booleen(v)
        // **`Int64` avant `Double`**, et l'ordre est toute la garde : `Double`
        // accepte aussi les entiers, et les aurait pris en silence.
        } else if let v = try? c.decode(Int64.self) {
            self = .entier(v)
        } else if let v = try? c.decode(Double.self) {
            self = .nombre(v)
        } else if let v = try? c.decode(String.self) {
            self = .texte(v)
        } else if let v = try? c.decode([JSONValeur].self) {
            self = .liste(v)
        } else if let v = try? c.decode([String: JSONValeur].self) {
            self = .objet(v)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "JSON inattendu")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .nul: try c.encodeNil()
        case .booleen(let v): try c.encode(v)
        case .entier(let v): try c.encode(v)
        case .nombre(let v): try c.encode(v)
        case .texte(let v): try c.encode(v)
        case .liste(let v): try c.encode(v)
        case .objet(let v): try c.encode(v)
        }
    }
}
