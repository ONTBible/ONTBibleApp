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
struct AtelierUpdaterTests {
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
    /// D'où `case entier(Int64)`, essayé **avant** `Double` — l'ordre est toute
    /// la garde, puisque `Double` accepte aussi les entiers et les prendrait en
    /// silence.
    @Test("un entier au-delà de 2⁵³ traverse le transport intact")
    func unGrandEntierTraverseIntact() throws {
        // 2⁵³ + 1 : le premier entier qu'un Double ne sait pas représenter.
        let entrant = Data(#"{"verse":4,"n":17,"grand":9007199254740993}"#.utf8)
        let valeur = try JSONDecoder().decode(JSONValeur.self, from: entrant)
        let texte = String(decoding: try JSONEncoder().encode(valeur), as: UTF8.self)

        #expect(
            texte.contains("9007199254740993"),
            "le grand entier a été abîmé par le transport : \(texte)")
        #expect(!texte.contains("9007199254740992"), "\(texte)")
        #expect(!texte.contains(".0"), "\(texte)")
    }

    /// Et les petits entiers aussi, qui sont tout le corpus.
    @Test("les numéros de verset restent entiers")
    func lesPetitsEntiersRestentEntiers() throws {
        let valeur = try JSONDecoder().decode(
            JSONValeur.self, from: Data(#"{"verse":4,"n":17,"zero":0,"negatif":-3}"#.utf8))
        let texte = String(decoding: try JSONEncoder().encode(valeur), as: UTF8.self)

        for attendu in ["\"verse\":4", "\"n\":17", "\"zero\":0", "\"negatif\":-3"] {
            #expect(texte.contains(attendu), "manque \(attendu) dans \(texte)")
        }
    }

    /// Un vrai décimal reste décimal — sinon l'arrondi serait l'autre défaut.
    @Test("un décimal reste décimal")
    func unDecimalResteDecimal() throws {
        let valeur = try JSONDecoder().decode(JSONValeur.self, from: Data(#"{"x":1.5}"#.utf8))
        let texte = String(decoding: try JSONEncoder().encode(valeur), as: UTF8.self)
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
        let valeur = try JSONDecoder().decode(JSONValeur.self, from: Data(entrant.utf8))
        let sortant = try JSONEncoder().encode(valeur)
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
        #expect(AtelierUpdater.manifestePose(dans: d) == nil)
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

        #expect(AtelierUpdater.manifestePose(dans: d) == nil)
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
        ).write(to: actif.appendingPathComponent("atelier-manifeste.json"))

        let lu = AtelierUpdater.manifestePose(dans: d)
        #expect(lu?.unites == 225)
        #expect(lu?.genere == "2026-12-09T12:12:37Z")
        #expect(lu?.empreinte == "abc")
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
        let atelier = AtelierUpdater.dossierParDefaut()
        let corpus = CorpusUpdater.dossierParDefaut()

        #expect(atelier != corpus)
        #expect(
            !atelier.path.hasPrefix(corpus.path + "/"),
            "l'atelier est dans le corpus public : \(atelier.path)")
        #expect(
            !corpus.path.hasPrefix(atelier.path + "/"),
            "le corpus public est dans l'atelier : \(corpus.path)")
        #expect(atelier.lastPathComponent == "atelier")
    }

    /// `oublier` sur un dossier absent est un succès, pas une panne.
    ///
    /// Le cas arrive à chaque déconnexion d'un compte qui n'a jamais eu
    /// l'atelier. Jeter ferait remonter une erreur sur un geste qui a réussi.
    @Test("oublier un atelier absent ne jette pas")
    func oublierUnAtelierAbsent() async throws {
        let d = Self.dossierNeuf()
        try FileManager.default.removeItem(at: d)
        let u = AtelierUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { "j" })
        try await u.oublier()
    }

    /// Et `oublier` emporte vraiment ce qui était posé.
    ///
    /// Sans ça, un atelier téléchargé resterait lisible **hors ligne** par qui
    /// n'y a plus droit, et le corpus non relu de l'auteur survivrait à son
    /// autorisation.
    @Test("oublier emporte l'atelier posé")
    func oublierEmporteLAtelier() async throws {
        let d = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d) }
        let actif = d.appendingPathComponent("actif", isDirectory: true)
        try FileManager.default.createDirectory(at: actif, withIntermediateDirectories: true)
        try Data(#"{"genere":"x","unites":1,"empreinte":"e","octets":1}"#.utf8)
            .write(to: actif.appendingPathComponent("atelier-manifeste.json"))
        #expect(AtelierUpdater.manifestePose(dans: d) != nil)

        let u = AtelierUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { "j" })
        try await u.oublier()

        #expect(AtelierUpdater.manifestePose(dans: d) == nil)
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

        #expect(!AtelierUpdater.appliquerLOubliEnAttente(dossier: d), "effacé sans marque")
        #expect(FileManager.default.fileExists(atPath: actif.path))

        AtelierUpdater.oublierAuProchainLancement(dossier: d)
        #expect(FileManager.default.fileExists(atPath: actif.path), "effacé en pleine session")

        #expect(AtelierUpdater.appliquerLOubliEnAttente(dossier: d))
        #expect(!FileManager.default.fileExists(atPath: d.path))
        #expect(!AtelierUpdater.appliquerLOubliEnAttente(dossier: d), "la marque survit à l'oubli")
    }

    /// **403 : le droit est retiré** — l'atelier part au lancement suivant.
    /// **401 : la session a expiré** — il reste, l'auteur ne le perd pas.
    @Test("un 403 marque l'atelier pour l'oubli, un 401 non")
    func un403MarqueUn401Non() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReseauFigeDeLAtelier.self]
        let session = URLSession(configuration: configuration)

        let d401 = Self.dossierNeuf()
        defer { try? FileManager.default.removeItem(at: d401) }
        ReseauFigeDeLAtelier.statut = 401
        let u401 = AtelierUpdater(
            origine: URL(string: "https://fige.test/")!, dossier: d401, session: session, jeton: { "j" })
        _ = try await u401.synchroniser()
        #expect(!FileManager.default.fileExists(atPath: AtelierUpdater.marqueDOubli(pour: d401).path))

        let d403 = Self.dossierNeuf()
        defer {
            try? FileManager.default.removeItem(at: d403)
            try? FileManager.default.removeItem(at: AtelierUpdater.marqueDOubli(pour: d403))
        }
        ReseauFigeDeLAtelier.statut = 403
        let u403 = AtelierUpdater(
            origine: URL(string: "https://fige.test/")!, dossier: d403, session: session, jeton: { "j" })
        _ = try await u403.synchroniser()
        #expect(FileManager.default.fileExists(atPath: AtelierUpdater.marqueDOubli(pour: d403).path))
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
        let u = AtelierUpdater(
            origine: URL(string: "https://exemple.invalid/")!, dossier: d, jeton: { nil })

        #expect(try await u.synchroniser() == .pasConcerne)
    }
}

/// **Un faux réseau à lui**, et non `ReseauFige` des sources : ce dernier tient
/// un tableau global que les épreuves des sources remettent à zéro, et deux
/// suites qui tournent en parallèle se le volaient — le manifeste répondait
/// 404 une fois sur deux en CI (16/12/26). Une seule adresse, un seul statut.
final class ReseauFigeDeLAtelier: URLProtocol {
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
