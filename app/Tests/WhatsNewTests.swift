import Foundation
import Testing

@testable import YouFeature

/// L'écran « Nouveautés » paraît une fois par version, et jamais à qui vient
/// d'installer l'app.
@MainActor
@Suite("Les nouveautés après une mise à jour")
struct WhatsNewTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "whats-new-\(UUID().uuidString)"))
    }

    private func launch(_ version: String = "1.1.0", hasReadBefore: Bool = true, mayInterrupt: Bool = true)
        -> WhatsNewModel {
        WhatsNewModel(
            version: version, hasReadBefore: hasReadBefore, mayInterrupt: mayInterrupt, defaults: defaults)
    }

    /// Le mois où l'on livre une version sans ses nouveautés, c'est ici que
    /// cela se voit, et non chez les lecteurs.
    @Test("la version en cours a ses nouveautés")
    func runningVersionHasNotes() {
        #expect(ReleaseNotes.running?.highlights.isEmpty == false, "version \(ReleaseNotes.runningVersion)")
    }

    @Test("une mise à jour les montre une fois")
    func onceAfterAnUpdate() {
        let first = launch()
        #expect(first.pending?.version == "1.1.0")
        #expect(first.showIfPending())
        #expect(first.isShown)
        first.close()
        #expect(!first.isShown)
        #expect(!first.showIfPending())
        #expect(launch().pending == nil)
    }

    @Test("quittée avant « Continuer », l'app les montre encore")
    func shownAgainUntilClosed() {
        _ = launch()
        #expect(launch().pending != nil)
    }

    @Test("une installation neuve ne les montre pas, ni ensuite")
    func freshInstallSeesNothing() {
        #expect(launch(hasReadBefore: false).pending == nil)
        #expect(launch(hasReadBefore: true).pending == nil)
    }

    @Test("une version sans nouveautés n'en montre pas d'anciennes")
    func versionWithoutNotes() {
        launch().close()
        #expect(launch("0.0.1").pending == nil)
        #expect(launch("1.1.0").pending != nil)
    }

    @Test("une capture ne montre rien et ne retient rien")
    func automationLeavesNoTrace() {
        #expect(launch(mayInterrupt: false).pending == nil)
        #expect(launch().pending != nil)
    }

    @Test("Le lien mène à la page du site dans la langue de l'app")
    func archiveFollowsTheLanguage() {
        #expect(ReleaseNotes.archive(localizations: ["fr"])?.absoluteString == "https://ontbible.com/fr/updates")
        #expect(ReleaseNotes.archive(localizations: ["zh-Hans"])?.absoluteString == "https://ontbible.com/zh/updates")
    }
}
