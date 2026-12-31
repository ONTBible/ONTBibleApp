import XCTest

/// **Le geste que `simctl` n'a pas.** L'affiche du Temple montre les premiers
/// versets de Bə-řéʾshīth une fois la tête de chapitre passée : il faut faire
/// défiler la page d'une distance exacte, puis la photographier.
///
/// Sautée partout ailleurs que dans `scripts/captures.sh`, qui lui donne son
/// chemin de sortie, son lecteur et sa distance par l'environnement.
@MainActor
final class StoreShotTests: XCTestCase {
    func testScrolledVerses() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let output = environment["ONT_SHOT_PATH"],
              let reader = environment["ONT_SHOT_READER"],
              let distance = environment["ONT_SHOT_SCROLL"].flatMap(Double.init)
        else { throw XCTSkip("réservée à scripts/captures.sh") }

        let app = XCUIApplication.ont()
        app.launchArguments += [
            "-corpusDuBundle", "-les-deux-registres",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
            "-lecteurJetable", reader,
            "-ouvrir", "ont://read/bereshit/bereshit-1",
        ]
        app.launch()
        // Le premier lancement analyse le corpus avant d'afficher la page : on
        // attend le titre de la première péricope, pas une durée. Une durée
        // fixe a déjà rendu la table des livres à la place du chapitre.
        let heading = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "sans ordre"))
            .firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 120), "le chapitre ne s'est pas ouvert")
        Thread.sleep(forTimeInterval: 8)

        // Parti du bas, en proportion : la même épreuve sert des écrans de
        // hauteurs très différentes. La distance, elle, est en points.
        let start = app.windows.firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        // Lent et tenu à l'arrivée : pas d'élan, la page s'arrête où le doigt
        // s'arrête.
        start.press(
            forDuration: 0.05,
            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
            withVelocity: .slow,
            thenHoldForDuration: 1
        )
        Thread.sleep(forTimeInterval: 3)

        XCTAssertEqual(app.state, .runningForeground)
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: output))
    }
}
