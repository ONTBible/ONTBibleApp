import Foundation
import ONTData
import ONTKit
import Testing

@testable import YouFeature

/// L'entrée « Administration » de l'onglet Compte : quand elle paraît, et
/// surtout quand elle **disparaît**.
///
/// # Le témoin qui compte le plus est négatif
///
/// Une épreuve qui ne vérifierait que « un administrateur voit l'entrée »
/// passerait avec un modèle qui la montre à tout le monde. Les quatre autres
/// gardent donc l'inverse : sans le droit, sur panne, sans session, et après
/// déconnexion, l'entrée n'est pas là.
@MainActor
struct AccountRightsTests {

    /// Un service des droits qui rend ce qu'on lui dit, ou lève, et compte ses
    /// appels — pour pouvoir mesurer qu'une requête **n'a pas** eu lieu.
    final class FakeRights: RightsService, @unchecked Sendable {
        var answer: Result<Set<String>, RightsError>
        private(set) var calls = 0

        init(_ answer: Result<Set<String>, RightsError>) { self.answer = answer }

        func ownRights() async throws -> Set<String> {
            calls += 1
            return try answer.get()
        }

        func registry() async throws -> [RegistryEntry] { [] }

        func setGrantedRights(
            _ rights: Set<String>, for subject: String
        ) async throws -> RightsChange {
            RightsChange(subject: subject, rawKind: "nom", before: [], granted: rights, base: [])
        }

        func journal() async throws -> [RightsJournalEntry] { [] }
    }

    private func model(signedIn: Bool = true, rights: FakeRights) -> AccountModel {
        AccountModel(
            auth: AccountModelTests.FakeAuth(),
            sync: AccountModelTests.FakeSync(),
            store: InMemorySessionStore(
                session: signedIn
                    ? Session(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture)
                    : nil,
                consent: .none
            ),
            highlights: AccountModelTests.FakeHighlights(),
            positions: AccountModelTests.FakePositions(),
            profils: AccountModelTests.FakeProfils(),
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!),
            rights: rights
        )
    }

    @Test("un compte qui porte « administration » voit l'entrée")
    func administratorSeesTheEntry() async {
        let sut = model(rights: FakeRights(.success(["atelier", "administration"])))
        await sut.refreshRights()
        #expect(sut.canAdminister)
    }

    @Test("un compte qui ne porte que l'atelier ne la voit pas")
    func workshopAloneIsNotEnough() async {
        let sut = model(rights: FakeRights(.success(["atelier"])))
        await sut.refreshRights()
        #expect(!sut.canAdminister)
    }

    /// Le cas qui justifie la règle « masquer sur panne » : un droit lu une
    /// première fois ne doit pas **survivre** à une lecture qui échoue. Sinon
    /// l'entrée resterait affichée sur la foi d'une réponse périmée.
    @Test("une panne de /droits retire l'entrée, même déjà affichée")
    func failureHidesAnEntryAlreadyShown() async {
        let rights = FakeRights(.success(["administration"]))
        let sut = model(rights: rights)
        await sut.refreshRights()
        #expect(sut.canAdminister)

        rights.answer = .failure(.offline)
        await sut.refreshRights()
        #expect(!sut.canAdminister)
        #expect(sut.rights.isEmpty)
    }

    @Test("sans session, rien n'est demandé au serveur")
    func signedOutAsksNothing() async {
        let rights = FakeRights(.success(["administration"]))
        let sut = model(signedIn: false, rights: rights)
        await sut.refreshRights()
        #expect(rights.calls == 0)
        #expect(!sut.canAdminister)
    }

    @Test("se déconnecter oublie les droits du compte")
    func signingOutForgetsRights() async {
        let sut = model(rights: FakeRights(.success(["administration"])))
        await sut.refreshRights()
        #expect(sut.canAdminister)

        sut.signOut()
        #expect(!sut.canAdminister)
    }
}
