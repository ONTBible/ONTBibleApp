import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Ce que l'app lit de `/droits` et de `/administration/droits`.
///
/// # Les deux distinctions que ces épreuves gardent
///
/// - **`designe: null` n'est pas `false`.** Le serveur rend `null` quand la
///   table n'a pas répondu ; le lire comme `false` ferait accuser un sujet
///   juste — « ce nom ne désigne personne » — sur une panne.
/// - **Un refus n'est pas une liste vide.** 403, 401, 404 lèvent ; seul un 200
///   rend une liste. Une liste vide sur panne dirait « aucun droit n'est
///   déclaré » là où la vérité est « on n'a pas pu demander ».
@Suite("Lire les droits et le registre")
struct HTTPRightsServiceTests {

    /// Un service branché sur un serveur feint **qui n'appartient qu'à cette
    /// épreuve** : l'hôte est unique par appel. Swift Testing exécute en
    /// parallèle, et une réponse partagée ferait mesurer à chaque épreuve la
    /// réponse d'une autre — c'est le piège écrit dans `CapacitesServiceTests`.
    private func service(
        token: String? = "jeton",
        _ answer: @escaping @Sendable () -> (Int, Data)
    ) -> HTTPRightsService {
        service(tokenResult: { token }, answer)
    }

    private func service(
        tokenResult: @escaping @Sendable () async throws -> String?,
        _ answer: @escaping @Sendable () -> (Int, Data)
    ) -> HTTPRightsService {
        let host = "\(UUID().uuidString.lowercased()).invalide"
        StubbedRightsServer.register(host, answer)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubbedRightsServer.self]
        return HTTPRightsService(
            origin: URL(string: "https://\(host)")!,
            token: tokenResult,
            session: URLSession(configuration: config)
        )
    }

    @Test("les droits du porteur se lisent")
    func ownRightsAreRead() async throws {
        let sut = service {
            (200, Data(#"{"compte":"u-1","droits":["atelier","administration"]}"#.utf8))
        }
        #expect(try await sut.ownRights() == ["atelier", "administration"])
    }

    @Test("les trois états de « désigne » restent trois")
    func designationKeepsItsThreeStates() async throws {
        let sut = service {
            (200, Data(#"""
            {"sujets":[
              {"sujet":"@gloiiire_","nature":"nom","droits":["atelier"],"designe":true},
              {"sujet":"@gloiiire","nature":"nom","droits":["atelier"],"designe":false},
              {"sujet":"@inconnu","nature":"nom","droits":[],"designe":null}
            ]}
            """#.utf8))
        }
        let entries = try await sut.registry()
        #expect(entries.map(\.designates) == [true, false, nil])
    }

    /// Le piège de `APIClient.decoder` : avec `.convertFromSnakeCase`, la clé
    /// `nom_actuel` serait cherchée sous `nomActuel`, et le champ retomberait à
    /// `nil` sans un mot. Cette épreuve rougit si l'on y rebranche le service.
    @Test("le nom actuel se lit quand le serveur l'écrit, et manque sans bruit sinon")
    func currentNameIsReadWhenPresent() async throws {
        let sut = service {
            (200, Data(#"""
            {"sujets":[
              {"sujet":"u-1","nature":"identifiant","droits":["atelier"],"designe":true,"nom_actuel":"@gloiiire_"},
              {"sujet":"u-2","nature":"identifiant","droits":["atelier"],"designe":true}
            ]}
            """#.utf8))
        }
        let entries = try await sut.registry()
        #expect(entries.map(\.currentName) == ["@gloiiire_", nil])
        #expect(entries.map(\.kind) == [.identifier, .identifier])
    }

    @Test("une nature inconnue reste lisible, sans être devinée")
    func unknownKindIsKeptRaw() async throws {
        let sut = service {
            (200, Data(#"{"sujets":[{"sujet":"x","nature":"groupe","droits":[],"designe":true}]}"#.utf8))
        }
        let entry = try #require(try await sut.registry().first)
        #expect(entry.kind == nil)
        #expect(entry.rawKind == "groupe")
    }

    @Test("sans le droit, le registre lève « interdit », et ne rend pas une liste vide")
    func forbiddenThrows() async {
        let sut = service { (403, Data()) }
        await #expect(throws: RightsError.forbidden) { try await sut.registry() }
    }

    @Test("une session refusée lève « non connecté »")
    func unauthorizedThrows() async {
        let sut = service { (401, Data()) }
        await #expect(throws: RightsError.notSignedIn) { try await sut.ownRights() }
    }

    /// Le cas réel de la fenêtre de promotion : l'app est en avance sur un
    /// backend qui ne connaît pas encore la route.
    @Test("un serveur d'avant la route lève, et ne rend pas « aucun droit »")
    func oldServerThrows() async {
        let sut = service { (404, Data()) }
        await #expect(throws: RightsError.server(404)) { try await sut.ownRights() }
    }

    @Test("un corps illisible lève, et ne rend pas une liste vide")
    func unreadableBodyThrows() async {
        let sut = service { (200, Data(#"{"autre":1}"#.utf8)) }
        await #expect(throws: RightsError.server(200)) { try await sut.registry() }
    }

    /// Le défaut relevé par Android le 10 décembre 2026, et présent ici :
    /// hors ligne, jeton expiré, le renouvellement lève `.offline` — que la
    /// première forme écrasait en `nil`, donc en « La session a expiré ».
    @Test("hors ligne au renouvellement, le registre dit hors ligne")
    func offlineRenewalSaysOffline() async {
        let sut = service(tokenResult: { throw AccountError.offline }) {
            Issue.record("une requête est partie sans jeton")
            return (200, Data())
        }
        await #expect(throws: RightsError.offline) { try await sut.registry() }
    }

    /// Le témoin inverse : un vrai refus reste « non connecté ». Sans lui, une
    /// correction qui rendrait `.offline` sur toute erreur passerait l'épreuve
    /// du dessus — et dirait « le serveur n'a pas répondu » à une session morte.
    @Test("un renouvellement refusé dit « non connecté »")
    func refusedRenewalSaysNotSignedIn() async {
        let sut = service(tokenResult: { throw AccountError.unauthorized }) { (200, Data()) }
        await #expect(throws: RightsError.notSignedIn) { try await sut.ownRights() }
    }

    @Test("une panne du serveur au renouvellement garde son statut")
    func serverFailureAtRenewalKeepsItsStatus() async {
        let sut = service(tokenResult: { throw AccountError.server(503) }) { (200, Data()) }
        await #expect(throws: RightsError.server(503)) { try await sut.ownRights() }
    }

    @Test("sans jeton, rien ne part")
    func noTokenNoRequest() async {
        let sut = service(token: nil) {
            Issue.record("une requête est partie sans jeton")
            return (200, Data())
        }
        await #expect(throws: RightsError.notSignedIn) { try await sut.ownRights() }
    }
}

/// Un serveur feint, une réponse par hôte.
private final class StubbedRightsServer: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var answers: [String: @Sendable () -> (Int, Data)] = [:]

    static func register(_ host: String, _ answer: @escaping @Sendable () -> (Int, Data)) {
        lock.lock()
        defer { lock.unlock() }
        answers[host] = answer
    }

    private static func answer(for host: String) -> (Int, Data) {
        lock.lock()
        let answer = answers[host]
        lock.unlock()
        return answer?() ?? (599, Data())
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, data) = Self.answer(for: request.url?.host ?? "")
        let response = HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
