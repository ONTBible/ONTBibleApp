import Foundation
import ONTData
import ONTKit
import Testing

@testable import YouFeature

/// Le modèle de l'écran des droits : ce qu'il envoie au serveur, et surtout ce
/// qu'il n'envoie pas.
///
/// Les règles pures — ce qui se bascule, ce qu'on envoie — sont éprouvées dans
/// `ONTKit` (`RegistryEditingTests`), contre des mutants. Ici, on éprouve
/// qu'elles sont **branchées** : un modèle qui calculerait juste et enverrait
/// autre chose passerait les épreuves du paquet.
@MainActor
struct RightsEditorTests {
    /// Un service des droits qui retient chaque écriture.
    final class RecordingRights: RightsService, @unchecked Sendable {
        var lines: [RegistryEntry]
        var answer: Result<RightsChange, RightsError>?
        var journalError: RightsError?
        private(set) var sent: [(rights: Set<String>, subject: String)] = []

        init(_ lines: [RegistryEntry]) { self.lines = lines }

        func ownRights() async throws -> Set<String> { [AccountRight.administration] }
        func registry() async throws -> [RegistryEntry] { lines }

        func setGrantedRights(
            _ rights: Set<String>, for subject: String
        ) async throws -> RightsChange {
            sent.append((rights, subject))
            if let answer { return try answer.get() }
            return RightsChange(subject: subject, rawKind: "nom", before: [], granted: rights, base: [])
        }

        func journal() async throws -> [RightsJournalEntry] {
            if let journalError { throw journalError }
            return []
        }
    }

    /// Un service dont l'écriture reste **en vol** jusqu'à ce qu'on la libère :
    /// la seule façon de voir, dans une épreuve, ce que fait l'écran pendant
    /// une requête. Android éprouve la même règle de la même façon.
    final class HeldRights: RightsService, @unchecked Sendable {
        private let lock = NSLock()
        private var gate: CheckedContinuation<Void, Never>?
        private var arrival: CheckedContinuation<Void, Never>?
        private var count = 0
        let lines: [RegistryEntry]

        init(_ lines: [RegistryEntry]) { self.lines = lines }

        var sentCount: Int { lock.withLock { count } }

        func ownRights() async throws -> Set<String> { [AccountRight.administration] }
        func registry() async throws -> [RegistryEntry] { lines }
        func journal() async throws -> [RightsJournalEntry] { [] }

        /// Rend la main dès qu'une écriture est en vol.
        func untilInFlight() async {
            await withCheckedContinuation { continuation in
                let already = lock.withLock { () -> Bool in
                    if gate != nil { return true }
                    arrival = continuation
                    return false
                }
                if already { continuation.resume() }
            }
        }

        func release() {
            let held = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                defer { gate = nil }
                return gate
            }
            held?.resume()
        }

        func setGrantedRights(
            _ rights: Set<String>, for subject: String
        ) async throws -> RightsChange {
            await withCheckedContinuation { continuation in
                let waiting = lock.withLock { () -> CheckedContinuation<Void, Never>? in
                    count += 1
                    gate = continuation
                    defer { arrival = nil }
                    return arrival
                }
                waiting?.resume()
            }
            return RightsChange(subject: subject, rawKind: "nom", before: [], granted: rights, base: [])
        }
    }

    private func model(_ rights: any RightsService) -> AccountModel {
        AccountModel(
            auth: AccountModelTests.FakeAuth(),
            sync: AccountModelTests.FakeSync(),
            store: InMemorySessionStore(
                session: Session(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture),
                consent: .none
            ),
            highlights: AccountModelTests.FakeHighlights(),
            positions: AccountModelTests.FakePositions(),
            profils: AccountModelTests.FakeProfils(),
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!),
            rights: rights
        )
    }

    private func line(_ name: String, base: Set<String>?, granted: Set<String>?) -> RegistryEntry {
        RegistryEntry(
            subject: name,
            rawKind: "nom",
            rights: Array((base ?? []).union(granted ?? [])).sorted(),
            designates: true,
            baseRights: base,
            grantedRights: granted
        )
    }

    @Test("un droit du socle ne part jamais au serveur")
    func baseRightIsNeverSent() async {
        let rights = RecordingRights([line("lecteur", base: [AccountRight.workshop], granted: [])])
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        await sut.set(AccountRight.workshop, to: false, for: sut.entries[0], using: account)
        #expect(rights.sent.isEmpty)
    }

    @Test("une ligne qui ne dit pas son socle ne part pas au serveur")
    func unknownBaseSendsNothing() async {
        let rights = RecordingRights([line("ancien", base: nil, granted: nil)])
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        await sut.set(AccountRight.workshop, to: true, for: sut.entries[0], using: account)
        #expect(rights.sent.isEmpty)
    }

    @Test("activer envoie l'état voulu, au nom écrit avec son arobase")
    func enablingSendsTheWantedState() async {
        let rights = RecordingRights([line("lecteur", base: [], granted: [AccountRight.workshop])])
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        await sut.set(AccountRight.administration, to: true, for: sut.entries[0], using: account)
        #expect(rights.sent.count == 1)
        #expect(rights.sent.first?.subject == "@lecteur")
        #expect(rights.sent.first?.rights == [AccountRight.workshop, AccountRight.administration])
        #expect(sut.entries[0].grantedRights == [AccountRight.workshop, AccountRight.administration])
        #expect(!sut.isBusy(sut.entries[0]))
    }

    @Test("un refus laisse la ligne où elle était, et dit pourquoi")
    func refusalKeepsTheLine() async {
        let rights = RecordingRights([line("lecteur", base: [], granted: [])])
        rights.answer = .failure(.refused("sujet refusé"))
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        await sut.set(AccountRight.workshop, to: true, for: sut.entries[0], using: account)
        #expect(sut.entries[0].grantedRights == [])
        #expect(!sut.isOn(AccountRight.workshop, for: sut.entries[0]))
        #expect(sut.failures[sut.entries[0].id] == .refused("sujet refusé"))
    }

    @Test("ajouter une personne déjà présente garde ses accords")
    func addingKeepsGrants() async {
        let rights = RecordingRights([line("lecteur", base: [], granted: [AccountRight.workshop])])
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        let accepted = await sut.add(subject: "@Lecteur", rights: [AccountRight.administration], using: account)
        #expect(accepted)
        #expect(rights.sent.first?.rights == [AccountRight.workshop, AccountRight.administration])
    }

    @Test(
        "une requête à la fois par personne : la seconde bascule ne part pas",
        .timeLimit(.minutes(1))
    )
    func oneRequestPerPerson() async {
        let rights = HeldRights([line("lecteur", base: [], granted: [])])
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        let entry = sut.entries[0]

        let first = Task {
            await sut.set(AccountRight.workshop, to: true, for: entry, using: account)
        }
        await rights.untilInFlight()
        #expect(sut.isBusy(entry))
        #expect(sut.isOn(AccountRight.workshop, for: entry), "la position demandée s'affiche pendant le vol")

        await sut.set(AccountRight.administration, to: true, for: entry, using: account)
        #expect(rights.sentCount == 1, "la seconde bascule serait partie du même état, et l'aurait effacée")

        rights.release()
        await first.value
        #expect(!sut.isBusy(entry))
        #expect(sut.entries[0].grantedRights == [AccountRight.workshop])
    }

    @Test("une panne du journal ne cache pas le registre")
    func journalFailureKeepsTheRegistry() async {
        let rights = RecordingRights([line("lecteur", base: [], granted: [])])
        rights.journalError = .offline
        let account = model(rights)
        let sut = RightsEditor()
        await sut.reload(using: account)
        #expect(sut.load == .loaded)
        #expect(sut.entries.count == 1)
        #expect(sut.journalFailure == .offline)
    }
}
