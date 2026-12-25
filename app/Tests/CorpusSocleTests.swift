import Foundation
import Testing

@testable import ONTData

/// **Ce que l'app embarque ne se retélécharge pas** (#1077).
///
/// Le registre d'empreintes ne nomme que ce qui a été écrit sur le disque. Il
/// partait donc vide, et le premier corpus publié plus neuf que le bundle
/// faisait tout retélécharger, y compris l'inchangé. Avec le lexique grec
/// (#1063), cela aurait fait 3,4 Mo de parts déjà embarquées.
///
/// Sans réseau : un faux protocole par épreuve, qui note ce qu'on lui demande.
@Suite("Le socle embarqué")
struct CorpusSocleTests {
    /// `{}` et `[]` : deux octets chacun, deux empreintes.
    private static let accolades = "44136fa355b3"
    private static let crochets = "4f53cda18c2b"

    private static let manifeste = #"""
        {"schema":2,"genere":"2026-12-25T12:00:00Z",
         "fichiers":{},
         "livres":{
           "a":{"chemin":"a.44136fa355b3.json","empreinte":"44136fa355b3","octets":2},
           "b":{"chemin":"b.4f53cda18c2b.json","empreinte":"4f53cda18c2b","octets":2}}}
        """#

    private struct Montage {
        let updater: CorpusUpdater
        let dossier: URL
        let hote: String
        var demandes: [String] { ReseauQuiNote.demandes(hote) }
    }

    private func montage(socle: [String: String]) throws -> Montage {
        let hote = "socle-\(UUID().uuidString.lowercased()).invalide"
        ReseauQuiNote.servir(hote, [
            "manifeste.json": Data(Self.manifeste.utf8),
            "a.44136fa355b3.json": Data("{}".utf8),
            "b.4f53cda18c2b.json": Data("[]".utf8),
        ])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReseauQuiNote.self]
        let dossier = FileManager.default.temporaryDirectory
            .appendingPathComponent("socle-\(UUID().uuidString)", isDirectory: true)
        let updater = CorpusUpdater(
            origine: try #require(URL(string: "https://\(hote)/corpus/")),
            dossier: dossier,
            session: URLSession(configuration: config),
            estampilleEmbarquee: CorpusUpdater.Estampille("2026-12-01T00:00:00Z"),
            empreinteDuSocle: { socle[$0] })
        return Montage(updater: updater, dossier: dossier, hote: hote)
    }

    @Test("un fichier identique à l'embarqué n'est pas retéléchargé, celui qui a changé l'est")
    func seulLeChangeArrive() async throws {
        // Le bundle porte `{}` pour les deux livres ; le publié a changé `b`.
        let m = try montage(socle: ["books/a.json": Self.accolades, "books/b.json": Self.accolades])
        #expect(try await m.updater.synchroniser() == 1)
        #expect(!m.demandes.contains("a.44136fa355b3.json"), "a est identique au bundle")
        #expect(m.demandes.contains("b.4f53cda18c2b.json"), "b a changé")
        // Le manifeste est entier — `a` par le bundle, `b` par le disque —,
        // donc l'estampille est posée.
        let estampille = m.dossier.appendingPathComponent("estampille.txt")
        #expect(FileManager.default.fileExists(atPath: estampille.path))
    }

    /// L'inverse, sans lequel « un seul téléchargement » pourrait venir d'un
    /// actualiseur qui ne télécharge plus rien : un bundle plus ancien, ou
    /// qui ne porte pas le fichier, reçoit tout ce qui diffère.
    @Test("un bundle qui ne porte pas le publié reçoit tout ce qui diffère")
    func unBundlePlusVieuxRecoitTout() async throws {
        let m = try montage(socle: ["books/a.json": Self.crochets])
        #expect(try await m.updater.synchroniser() == 2)
    }

    /// Un fichier sur le disque sans entrée au registre (une coupure entre
    /// l'écriture et le registre) est ce que le lecteur montre, pas le
    /// bundle : il ne compte pas comme tenu.
    @Test("un fichier du disque hors registre recouvre le bundle")
    func leDisqueRecouvreLeSocle() async throws {
        let m = try montage(socle: ["books/a.json": Self.accolades, "books/b.json": Self.crochets])
        let livres = m.dossier.appendingPathComponent("books", isDirectory: true)
        try FileManager.default.createDirectory(at: livres, withIntermediateDirectories: true)
        try Data("[1]".utf8).write(to: livres.appendingPathComponent("a.json"))
        #expect(try await m.updater.synchroniser() == 1)
        #expect(m.demandes.contains("a.44136fa355b3.json"))
        #expect(!m.demandes.contains("b.4f53cda18c2b.json"))
    }

    @Test("l'empreinte embarquée se lit dans data/, comme BundleLoader")
    func empreinteEmbarqueeAbsente() {
        // Le bundle de l'hôte des tests ne porte pas le corpus : rien, et pas
        // d'erreur.
        #expect(CorpusUpdater.empreinteEmbarquee("books/inexistant.json", bundle: .main) == nil)
    }
}

/// Un faux réseau par hôte : chaque épreuve a le sien, donc elles peuvent
/// tourner en même temps sans se voler leurs réponses.
final class ReseauQuiNote: URLProtocol, @unchecked Sendable {
    private static let verrou = NSLock()
    nonisolated(unsafe) private static var reponses: [String: [String: Data]] = [:]
    nonisolated(unsafe) private static var notees: [String: [String]] = [:]

    static func servir(_ hote: String, _ fichiers: [String: Data]) {
        verrou.withLock { reponses[hote] = fichiers }
    }

    static func demandes(_ hote: String) -> [String] {
        verrou.withLock { notees[hote] ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let hote = url.host else { return }
        let nom = url.lastPathComponent
        let corps = Self.verrou.withLock {
            Self.notees[hote, default: []].append(nom)
            return Self.reponses[hote]?[nom]
        }
        let code = corps == nil ? 404 : 200
        if let reponse = HTTPURLResponse(
            url: url, statusCode: code, httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]) {
            client?.urlProtocol(self, didReceive: reponse, cacheStoragePolicy: .notAllowed)
        }
        if let corps { client?.urlProtocol(self, didLoad: corps) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
