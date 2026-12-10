import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Ce que devient la session quand son renouvellement échoue.
///
/// # La distinction qui décide de tout
///
/// Un renouvellement **refusé** dit que la session est morte : le serveur ne
/// connaît plus ce jeton long. La jeter est juste, sinon l'app boucle.
///
/// Un renouvellement **injoignable** — réseau coupé, serveur en panne — ne dit
/// rien de la session. La jeter déconnecterait un lecteur parce qu'il a ouvert
/// l'app dans le métro, jeton court expiré : il devrait se reconnecter, et sa
/// synchronisation s'arrêterait sans qu'il l'ait voulu.
///
/// Relevé le 10 décembre 2026, en vérifiant sur iOS le défaut qu'Android venait
/// de trouver chez lui (deux chemins de rafraîchissement, et un coffre effacé).
/// iOS n'avait qu'un chemin — mais ce chemin jetait la session sur **toute**
/// erreur.
@Suite("Renouveler la session sans jeter celle qui vit encore")
struct APIClientRenewalTests {

    /// Un service d'authentification dont seul `refresh` sert, et qui rend ce
    /// qu'on lui dit.
    final class FakeAuth: AuthService, @unchecked Sendable {
        var refreshResult: Result<Session, AccountError>
        private(set) var refreshCalls = 0

        init(_ refreshResult: Result<Session, AccountError>) {
            self.refreshResult = refreshResult
        }

        func refresh(_ precedente: Session) async throws -> Session {
            refreshCalls += 1
            return try refreshResult.get()
        }

        func signIn(provider: AuthProvider, code: String, redirectURI: String, verifier: String?)
            async throws -> Session
        { throw AccountError.offline }

        func identitesLiees(_ session: Session) async throws -> [AuthProvider] { [] }

        func lier(
            provider: AuthProvider, code: String, redirectURI: String, verifier: String?,
            session: Session
        ) async throws -> Bool { false }
    }

    /// Une session dont le jeton court a expiré — `validAccessToken()` la
    /// renouvellera **avant** tout appel, donc même hors ligne.
    private let expired = Session(
        accessToken: "court-expire", refreshToken: "long", expiresAt: .distantPast)

    private func client(_ auth: FakeAuth) -> (APIClient, InMemorySessionStore) {
        let store = InMemorySessionStore(session: expired)
        return (APIClient(baseURL: URL(string: "https://exemple.test")!, store: store, auth: auth), store)
    }

    @Test("hors ligne, un renouvellement ne déconnecte pas")
    func offlineKeepsTheSession() async {
        let (api, store) = client(FakeAuth(.failure(.offline)))
        _ = try? await api.jetonValide()
        #expect(store.session != nil, "la session a été jetée parce que le réseau était coupé")
    }

    @Test("un serveur en panne ne déconnecte pas")
    func serverFailureKeepsTheSession() async {
        let (api, store) = client(FakeAuth(.failure(.server(503))))
        _ = try? await api.jetonValide()
        #expect(store.session != nil, "la session a été jetée sur un 503")
    }

    /// Le témoin inverse : sans lui, une correction qui ne jetterait **jamais**
    /// la session passerait les deux épreuves du dessus — et l'app bouclerait
    /// sur un jeton long que le serveur ne connaît plus.
    @Test("un renouvellement refusé jette la session")
    func refusalDropsTheSession() async {
        let (api, store) = client(FakeAuth(.failure(.providerRefused)))
        _ = try? await api.jetonValide()
        #expect(store.session == nil)
    }

    @Test("un renouvellement réussi remplace la session")
    func successReplacesTheSession() async throws {
        let fresh = Session(accessToken: "neuf", refreshToken: "long-2", expiresAt: .distantFuture)
        let (api, store) = client(FakeAuth(.success(fresh)))
        #expect(try await api.jetonValide() == "neuf")
        #expect(store.session?.refreshToken == "long-2")
    }

    /// Hors ligne, l'erreur doit **dire** « hors ligne » : l'écran en tire
    /// « Pas de connexion », et non « reconnectez-vous ».
    @Test("hors ligne, l'erreur dit hors ligne et non « non autorisé »")
    func offlineSaysOffline() async {
        let (api, _) = client(FakeAuth(.failure(.offline)))
        await #expect(throws: AccountError.offline) { try await api.jetonValide() }
    }
}
