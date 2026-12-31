import Foundation
import Testing

@testable import ONTData

/// Le corpus d'atelier, descendu et posé.
///
/// ## Ce que ces épreuves gardent
///
/// 183 unités de l'auteur vivent sous `in-writing/` et n'arrivent que par
/// `GET /atelier`, servi au seul compte portant le droit. Entre le serveur et
/// le disque, quatre choses peuvent casser **sans rien casser visiblement** —
/// et ce sont elles qui sont mesurées ici :
///
/// | | ce que ça donnerait |
/// |---|---|
/// | un entier réécrit en décimal | corpus posé illisible, alors que le reçu était juste |
/// | une enveloppe tronquée | 40 unités sur le disque, 225 au bandeau |
/// | un candidat interrompu adopté | corpus mi-ancien mi-neuf — le défaut A08 |
/// | un `401`/`403` traité en erreur | une alerte à chaque lancement de chaque lecteur |
struct WorkshopUpdaterTests {
    // ── Un dossier à soi, nettoyé en sortant ────────────────────────────────

    private static func dossierNeuf() -> URL {
        let d = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ont-atelier-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    // ── Le transport d'un JSON quelconque ───────────────────────────────────

    /// **Un entier traverse le transport sans perdre de précision.**
    ///
    /// ## Ce que mesurait mon premier jet, et qui ne mesurait rien
    ///
    /// L'épreuve cherchait `4.0` dans la sortie, en croyant qu'un `Double`
    /// valant 4 se réécrivait avec sa décimale. Mesuré sur `JSONEncoder` de
    /// Foundation : il écrit `4`. L'épreuve passait donc **aussi quand on
    /// retirait la garde** — elle ne pouvait pas rougir.
    ///
    /// ## Le vrai défaut est au décodage
    ///
    /// Un `Double` ne représente exactement que les entiers jusqu'à 2⁵³.
    /// `9007199254740993` y devient `9007199254740992`, et la perte a lieu
    /// **avant** tout réencodage : aucune précaution à l'écriture ne la
    /// réparerait.
    ///
    /// D'où `JSONSerialization`, qui garde les entiers entiers.
    @Test("un entier au-delà de 2⁵³ traverse le transport intact")
    func unGrandEntierTraverseIntact() throws {
        // 2⁵³ + 1 : le premier entier qu'un Double ne sait pas représenter.
        let entrant = Data(#"{"verse":4,"n":17,"grand":9007199254740993}"#.utf8)
        let texte = String(decoding: try Self.transported(entrant), as: UTF8.self)

        #expect(
            texte.contains("9007199254740993"),
            "le grand entier a été abîmé par le transport : \(texte)")
        #expect(!texte.contains("9007199254740992"), "\(texte)")
        #expect(!texte.contains(".0"), "\(texte)")
    }

    /// Ce qu'un fichier devient une fois passé par l'enveloppe.
    private static func transported(_ file: Data) throws -> Data {
        var envelope = Data(#"{"genere":"2026-12-30T00:00:00Z","unites":1,"fichiers":{"f.json":"#.utf8)
        envelope.append(file)
        envelope.append(Data("}}".utf8))
        return try #require(try WorkshopUpdater.Enveloppe(envelope).fichiers["f.json"])
    }

    @Test("une enveloppe sans ses champs est refusée")
    func anIncompleteEnvelopeIsRefused() {
        for body in ["[]", "{}", #"{"genere":"x","unites":1}"#, "pas du json"] {
            #expect(throws: (any Error).self) { try WorkshopUpdater.Enveloppe(Data(body.utf8)) }
        }
    }

    /// Et les petits entiers aussi, qui sont tout le corpus.
    @Test("les numéros de verset restent entiers")
    func lesPetitsEntiersRestentEntiers() throws {
        let texte = String(
            decoding: try Self.transported(Data(#"{"verse":4,"n":17,"zero":0,"negatif":-3}"#.utf8)),
            as: UTF8.self)

        for attendu in ["\"verse\":4", "\"n\":17", "\"zero\":0", "\"negatif\":-3"] {
            #expect(texte.contains(attendu), "manque \(attendu) dans \(texte)")
        }
    }

    /// Un vrai décimal reste décimal — sinon l'arrondi serait l'autre défaut.
    @Test("un décimal reste décimal")
    func unDecimalResteDecimal() throws {
        let texte = String(
            decoding: try Self.transported(Data(#"{"x":1.5}"#.utf8)), as: UTF8.self)
        #expect(texte.contains("1.5"), "\(texte)")
    }

    /// Les formes que l'enveloppe transporte vraiment, et l'UTF-8 du corpus.
    @Test("le transport ne change ni les formes ni l'hébreu")
    func leTransportNeChangeRien() throws {
        let entrant = #"""
        {"id":"bereshit-1","status":"atelier","nil":null,"vrai":true,
         "blocs":[{"t":"para"},{"t":"verses"}],
         "hebreu":"בְּרֵאשִׁית","savante":"ḥesed ṣedeq š ś ḇ"}
        """#
        let sortant = try Self.transported(Data(entrant.utf8))
        let relu = try JSONSerialization.jsonObject(with: sortant) as? [String: Any]

        #expect(relu?["status"] as? String == "atelier")
        #expect(relu?["vrai"] as? Bool == true)
        #expect(relu?["nil"] is NSNull)
        #expect((relu?["blocs"] as? [Any])?.count == 2)
        #expect(relu?["hebreu"] as? String == "בְּרֵאשִׁית")
        #expect(
            relu?["savante"] as? String == "ḥesed ṣedeq š ś ḇ",
            "les lettres savantes n'ont pas survécu au transport")
    }

    // ── Le manifeste posé ───────────────────────────────────────────────────

    /// Sans atelier posé, pas de manifeste — et surtout, pas de plantage.
    ///
    /// C'est l'état de **tout** lecteur : le lancement interroge cette fonction
    /// avant toute requête, et elle doit répondre sur un disque vide.
    @Test("un dossier vide ne rend aucun manifeste")
    func unDossierVideNeRendRien() {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        #expect(WorkshopUpdater.manifestePose(dans: d) == nil)
    }

    /// Un manifeste illisible ne rend rien, plutôt que de faire tomber le
    /// lancement. Un fichier abîmé ne doit pas empêcher d'ouvrir l'app.
    @Test("un manifeste illisible ne rend rien et ne jette pas")
    func unManifesteIllisibleNeRendRien() throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)
        try Data("{ ceci n'est pas du json".utf8)
            .write(to: actif.appendingPathComponent("atelier-manifeste.json"))

        #expect(WorkshopUpdater.manifestePose(dans: d) == nil)
    }

    @Test("un manifeste posé se relit")
    func unManifestePoseSeRelit() throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)
        try Data(
            #"{"genere":"2026-12-09T12:12:37Z","unites":225,"empreinte":"abc","octets":2700000}"#
                .utf8
        ).write(to: actif.appendingPathComponent("workshop-manifest.json"))

        let lu = WorkshopUpdater.manifestePose(dans: d)
        #expect(lu?.unites == 225)
        #expect(lu?.genere == "2026-12-09T12:12:37Z")
        #expect(lu?.empreinte == "abc")
    }

    /// **Une génération posée avant le renommage se relit** (#929) : son
    /// manifeste porte l'ancien nom. Sans cette lecture, l'atelier déjà sur
    /// l'appareil passerait pour absent, et le lancement lirait le public.
    @Test("le manifeste d'une génération d'avant le renommage se relit")
    func leManifesteDAvantLeRenommageSeRelit() throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)
        try Data(#"{"genere":"ancien","unites":7,"empreinte":"e","octets":1}"#.utf8)
            .write(to: actif.appendingPathComponent("atelier-manifeste.json"))
        #expect(WorkshopUpdater.manifestePose(dans: d)?.genere == "ancien")

        try Data(#"{"genere":"neuf","unites":8,"empreinte":"f","octets":1}"#.utf8)
            .write(to: actif.appendingPathComponent("workshop-manifest.json"))
        #expect(WorkshopUpdater.manifestePose(dans: d)?.genere == "neuf", "le nom neuf ne l'emporte pas")
    }

    // ── Le dossier de l'atelier est séparé du corpus public ─────────────────

    /// **L'atelier ne vit pas dans le dossier du corpus public.**
    ///
    /// Écrire l'atelier par-dessus le corpus public serait irréversible sans
    /// retéléchargement : l'auteur qui voudrait revoir ce que le public voit
    /// n'aurait plus de public à voir.
    ///
    /// ==Un dossier qu'on ne peut plus quitter n'est pas un dossier, c'est une
    /// bascule.==
    @Test("l'atelier et le corpus public ont deux dossiers distincts")
    func deuxDossiersDistincts() {
        let workshop = WorkshopUpdater.dossierParDefaut()
        let corpus = CorpusUpdater.dossierParDefaut()

        #expect(workshop != corpus)
        #expect(
            !workshop.path.hasPrefix(corpus.path + "/"),
            "l'atelier est dans le corpus public : \(workshop.path)")
        #expect(
            !corpus.path.hasPrefix(workshop.path + "/"),
            "le corpus public est dans l'atelier : \(corpus.path)")
        #expect(workshop.lastPathComponent == "workshop")
    }

    // ── Le dossier d'avant le renommage (#929) ──────────────────────────────

    /// **L'atelier posé par une version d'avant le renommage passe sous le
    /// nom neuf**, sa marque d'oubli avec lui — et rien d'autre ne bouge.
    @Test("le dossier et la marque d'avant le renommage passent sous le nom neuf")
    func leDossierDAvantLeRenommageEstDeplace() throws {
        let base = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: base) }
        let fichiers = FileManager.default
        let ancienActif = base.appendingPathComponent("atelier/actif", isDirectory: true)
        try fichiers.createDirectory(at: ancienActif, withIntermediateDirectories: true)
        try Data(#"{"genere":"g","unites":3,"empreinte":"e","octets":1}"#.utf8)
            .write(to: ancienActif.appendingPathComponent("atelier-manifeste.json"))
        fichiers.createFile(atPath: base.appendingPathComponent("atelier-a-oublier").path, contents: Data())
        let voisin = base.appendingPathComponent("corpus", isDirectory: true)
        try fichiers.createDirectory(at: voisin, withIntermediateDirectories: true)

        WorkshopUpdater.migrateLegacyFolder(in: base)

        let neuf = base.appendingPathComponent("workshop", isDirectory: true)
        #expect(WorkshopUpdater.manifestePose(dans: neuf)?.genere == "g")
        #expect(!fichiers.fileExists(atPath: base.appendingPathComponent("atelier").path))
        #expect(fichiers.fileExists(atPath: base.appendingPathComponent("workshop-a-oublier").path))
        #expect(!fichiers.fileExists(atPath: base.appendingPathComponent("atelier-a-oublier").path))
        #expect(fichiers.fileExists(atPath: voisin.path), "le déplacement a touché un voisin")

        // Rejouée, elle ne change rien.
        WorkshopUpdater.migrateLegacyFolder(in: base)
        #expect(WorkshopUpdater.manifestePose(dans: neuf)?.genere == "g")
    }

    /// **Quand les deux existent, le nom neuf fait foi** et l'ancien part :
    /// il ne peut être que plus vieux, et le garder doublerait l'atelier.
    @Test("le nom neuf l'emporte quand les deux dossiers existent")
    func leNomNeufLEmporte() throws {
        let base = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: base) }
        let fichiers = FileManager.default
        for (dossier, genere) in [("atelier", "vieux"), ("workshop", "neuf")] {
            let actif = base.appendingPathComponent("\(dossier)/actif", isDirectory: true)
            try fichiers.createDirectory(at: actif, withIntermediateDirectories: true)
            try Data(#"{"genere":"\#(genere)","unites":1,"empreinte":"e","octets":1}"#.utf8)
                .write(to: actif.appendingPathComponent("workshop-manifest.json"))
        }

        WorkshopUpdater.migrateLegacyFolder(in: base)

        #expect(WorkshopUpdater.manifestePose(dans: base.appendingPathComponent("workshop"))?.genere == "neuf")
        #expect(!fichiers.fileExists(atPath: base.appendingPathComponent("atelier").path))
    }

    /// `oublier` sur un dossier absent est un succès, pas une panne.
    ///
    /// Le cas arrive à chaque déconnexion d'un compte qui n'a jamais eu
    /// l'atelier. Jeter ferait remonter une erreur sur un geste qui a réussi.
    @Test("oublier un atelier absent ne jette pas")
    func forgettingAnAbsentWorkshop() async throws {
        let d = Self.dossierNeuf()
        try FileManager.default.removeItem(at: d)
        let u = WorkshopUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { "j" })
        try await u.oublier()
    }

    /// Et `oublier` emporte vraiment ce qui était posé.
    ///
    /// Sans ça, un atelier téléchargé resterait lisible **hors ligne** par qui
    /// n'y a plus droit, et le corpus non relu de l'auteur survivrait à son
    /// autorisation.
    @Test("oublier emporte l'atelier posé")
    func forgettingRemovesTheWorkshop() async throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)
        try Data(#"{"genere":"x","unites":1,"empreinte":"e","octets":1}"#.utf8)
            .write(to: actif.appendingPathComponent("atelier-manifeste.json"))
        #expect(WorkshopUpdater.manifestePose(dans: d) != nil)

        let u = WorkshopUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { "j" })
        try await u.oublier()

        #expect(WorkshopUpdater.manifestePose(dans: d) == nil)
        #expect(!FileManager.default.fileExists(atPath: actif.path))
    }

    // ── L'oubli au lancement suivant (Gloire, 16/12/26) ──────────────────────

    /// Se déconnecter marque ; le lancement suivant efface, **avant** que le
    /// dossier du corpus soit choisi. Sans marque, rien ne part.
    @Test("la marque d'oubli efface l'atelier au lancement suivant, une fois")
    func laMarqueDOubliEffaceAuLancementSuivant() throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)

        #expect(!WorkshopUpdater.appliquerLOubliEnAttente(dossier: d), "effacé sans marque")
        #expect(FileManager.default.fileExists(atPath: actif.path))

        WorkshopUpdater.oublierAuProchainLancement(dossier: d)
        #expect(FileManager.default.fileExists(atPath: actif.path), "effacé en pleine session")

        #expect(WorkshopUpdater.appliquerLOubliEnAttente(dossier: d))
        #expect(!FileManager.default.fileExists(atPath: d.path))
        #expect(!WorkshopUpdater.appliquerLOubliEnAttente(dossier: d), "la marque survit à l'oubli")
    }

    /// **403 : le droit est retiré** — l'atelier part au lancement suivant.
    /// **401 : la session a expiré** — il reste, l'auteur ne le perd pas.
    @Test("un 403 marque l'atelier pour l'oubli, un 401 non")
    func un403MarqueUn401Non() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FrozenWorkshopNetwork.self]
        let session = URLSession(configuration: configuration)

        let d401 = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d401) }
        FrozenWorkshopNetwork.statut = 401
        let u401 = WorkshopUpdater(
            origine: URL(string: "https://fige.test/")!, dossier: d401, session: session, jeton: { "j" })
        _ = try await u401.synchroniser()
        #expect(!FileManager.default.fileExists(atPath: WorkshopUpdater.marqueDOubli(pour: d401).path))

        let d403 = Self.dossierNeuf()
        defer {
            try? FileManager.default.removeItem(at: d403)
            try? FileManager.default.removeItem(at: WorkshopUpdater.marqueDOubli(pour: d403))
        }
        FrozenWorkshopNetwork.statut = 403
        let u403 = WorkshopUpdater(
            origine: URL(string: "https://fige.test/")!, dossier: d403, session: session, jeton: { "j" })
        _ = try await u403.synchroniser()
        #expect(FileManager.default.fileExists(atPath: WorkshopUpdater.marqueDOubli(pour: d403).path))
    }

    // ── Sans jeton, rien ne se passe ────────────────────────────────────────

    /// **Un compte sans jeton n'est pas en panne.**
    ///
    /// C'est l'état de tout lecteur non connecté. Rendre une erreur ferait
    /// remonter une alerte à chaque lancement — et on cesserait de les lire.
    @Test("sans jeton, le passage ne concerne personne")
    func sansJetonRienNeSePasse() async throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let u = WorkshopUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { nil })

        #expect(try await u.synchroniser() == .pasConcerne)
    }
}

/// **Un faux réseau à lui**, et non `ReseauFige` des sources : ce dernier tient
/// un tableau global que les épreuves des sources remettent à zéro, et deux
/// suites qui tournent en parallèle se le volaient — le manifeste répondait
/// 404 une fois sur deux en CI (16/12/26). Une seule adresse, un seul statut.
final class FrozenWorkshopNetwork: URLProtocol {
    nonisolated(unsafe) static var statut = 404

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        client?.urlProtocol(
            self,
            didReceive: HTTPURLResponse(
                url: request.url!, statusCode: Self.statut, httpVersion: nil, headerFields: nil)!,
            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// **Le pointeur, au-delà de 6 Mo** (23 décembre 2026).
///
/// Sérialisées : les deux épreuves partagent le faux réseau ci-dessous.
@Suite(.serialized)
struct WorkshopPointerTests {
    private static func passage(
        in folder: URL? = nil
    ) async throws -> (WorkshopUpdater.Resultat, URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReseauDuPointeur.self]
        let dossier = folder ?? URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ont-atelier-\(UUID().uuidString)", isDirectory: true)
        let updater = WorkshopUpdater(
            origine: URL(string: "https://api.test/")!, dossier: dossier,
            session: URLSession(configuration: configuration), jeton: { "jeton-du-compte" })
        return (try await updater.synchroniser(), dossier)
    }

    /// **La requête vers S3 ne porte pas `Authorization`.** S3 rend `400` à
    /// une URL signée qui arrive avec un `Bearer` — mesuré le 24 décembre 2026.
    /// Et la requête au backend, elle, demande bien le pointeur.
    @Test("l'objet se télécharge chez S3, sans le jeton du compte")
    func lObjetSeTelechargeSansLeJeton() async throws {
        ReseauDuPointeur.remettre(pointeur: true)
        let (resultat, dossier) = try await Self.passage()
        defer { try? FileManager.default.removeItem(at: dossier) }

        guard case .posee(let manifeste) = resultat else {
            Issue.record("l'atelier n'a pas été posé : \(resultat)")
            return
        }
        #expect(manifeste.unites == 1)

        let requetes = ReseauDuPointeur.requetes()
        let workshop = requetes.first { $0.url?.path == "/workshop" }
        #expect(
            workshop?.value(forHTTPHeaderField: "Accept")?
                .contains(WorkshopUpdater.typeDuPointeur) == true,
            "le backend n'a pas été prié de rendre le pointeur")
        let objet = try #require(
            requetes.first { $0.url?.host == "bucket.test" }, "S3 n'a pas été appelé")
        #expect(
            objet.value(forHTTPHeaderField: "Authorization") == nil,
            "le jeton du compte est parti chez S3")
    }

    /// **L'app parle sous le nom neuf**, et seulement sous lui, depuis le
    /// déploiement du backend du 24 décembre 2026 (#929). Les routes
    /// `/atelier` restent servies aux apps d'avant : c'est le backend qui
    /// garde la compatibilité, et un client neuf qui y retournerait la
    /// prolongerait sans raison.
    @Test("l'atelier se demande sous les routes et le type de workshop")
    func lesRoutesSontCellesDeWorkshop() async throws {
        ReseauDuPointeur.remettre(pointeur: true)
        let (resultat, dossier) = try await Self.passage()
        defer { try? FileManager.default.removeItem(at: dossier) }

        guard case .posee = resultat else {
            Issue.record("l'atelier n'a pas été posé : \(resultat)")
            return
        }
        let chemins = ReseauDuPointeur.requetes()
            .filter { $0.url?.host != "bucket.test" }
            .compactMap { $0.url?.path }
        #expect(chemins == ["/workshop/manifest", "/workshop"], "\(chemins)")
        let accept = ReseauDuPointeur.requetes()
            .first { $0.url?.path == "/workshop" }?
            .value(forHTTPHeaderField: "Accept") ?? ""
        #expect(!accept.contains("atelier-pointer"), "\(accept)")
    }

    /// L'app suspendue puis tuée au milieu d'une écriture laisse son candidat :
    /// une cinquantaine de Mo, qu'aucun passage suivant ne reprendrait.
    @Test("le candidat d'un passage interrompu est jeté")
    func anInterruptedCandidateIsRemoved() async throws {
        ReseauDuPointeur.remettre(pointeur: true)
        let dossier = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ont-atelier-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dossier) }
        try FileManager.default.createDirectory(
            at: dossier.appendingPathComponent("candidat-interrompu"), withIntermediateDirectories: true)

        _ = try await Self.passage(in: dossier)

        #expect(try FileManager.default.contentsOfDirectory(atPath: dossier.path) == ["actif"])
    }

    /// Un serveur d'avant le pointeur — ou un paquet servi depuis le zip — rend
    /// le corps : il est adopté comme hier, sans aller chez S3.
    @Test("un serveur qui rend le corps est lu comme avant")
    func unCorpsEstLuCommeAvant() async throws {
        ReseauDuPointeur.remettre(pointeur: false)
        let (resultat, dossier) = try await Self.passage()
        defer { try? FileManager.default.removeItem(at: dossier) }

        guard case .posee = resultat else {
            Issue.record("l'atelier n'a pas été posé : \(resultat)")
            return
        }
        #expect(!ReseauDuPointeur.requetes().contains { $0.url?.host == "bucket.test" })
    }
}

/// Un backend et un S3 en mémoire, qui retiennent les requêtes reçues.
final class ReseauDuPointeur: URLProtocol {
    private static let verrou = NSLock()
    nonisolated(unsafe) private static var recues: [URLRequest] = []
    nonisolated(unsafe) private static var rendLePointeur = true

    static func remettre(pointeur: Bool) {
        verrou.withLock {
            recues = []
            rendLePointeur = pointeur
        }
    }

    static func requetes() -> [URLRequest] { verrou.withLock { recues } }

    private static let manifeste = Data(
        #"{"genere":"2026-12-23T21:44:00Z","unites":1,"empreinte":"abc","octets":10}"#.utf8)
    private static let enveloppe = Data(
        #"{"genere":"2026-12-23T21:44:00Z","unites":1,"fichiers":{"corpus.json":{"n":1}}}"#.utf8)
    private static let pointeur = Data(
        #"{"url":"https://bucket.test/lambda-atelier/atelier.json.gz?X-Amz-Signature=s","etag":"\"abc\""}"#
            .utf8)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let pointe = Self.verrou.withLock {
            Self.recues.append(request)
            return Self.rendLePointeur
        }
        let (corps, type): (Data, String) =
            switch (request.url?.host, request.url?.path) {
            case ("bucket.test", _): (Self.enveloppe, "application/json")
            case (_, "/workshop/manifest"): (Self.manifeste, "application/json")
            case (_, "/workshop") where pointe: (Self.pointeur, WorkshopUpdater.typeDuPointeur)
            case (_, "/workshop"): (Self.enveloppe, "application/json")
            // Une route que le backend ne sert pas : 404, comme lui.
            default: (Data(), "")
            }
        client?.urlProtocol(
            self,
            didReceive: HTTPURLResponse(
                url: request.url!, statusCode: corps.isEmpty ? 404 : 200, httpVersion: nil,
                headerFields: ["Content-Type": type])!,
            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: corps)
        client?.urlProtocolDidFinishLoading(self)
    }
}
