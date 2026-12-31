import XCTest

/// **La recherche dans les onglets, filmée** — pour la comparer image par
/// image à celle de Safari (#629). Comme `GroupSwitcherRecordingTests`, une
/// prise : le simulateur se filme, le test ne fait que les gestes.
final class TabSearchRecordingTests: XCTestCase {
    func testOpenTypeAndCloseTheTabSearch() {
        let app = XCUIApplication.ont()
        // En anglais : « Genesis » n'est que dans le pont traduit — ni dans
        // « Bereshit », ni dans « Genèse ». Le trouver éprouve que la
        // recherche lit le nom que la carte affiche.
        app.launchArguments += ["-ongletInitial", "recents", "-AppleLanguages", "(en)"]
        app.launch()
        let loupe = app.buttons["tab-search-button"]
        XCTAssertTrue(loupe.waitForExistence(timeout: 20), "la loupe des onglets est introuvable")
        sleep(5)
        loupe.tap()
        let close = app.buttons["tab-search-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "le champ de recherche ne s'est pas ouvert")
        sleep(2)
        app.typeText("Genesis")
        sleep(2)
        close.tap()
        sleep(3)
    }
}
