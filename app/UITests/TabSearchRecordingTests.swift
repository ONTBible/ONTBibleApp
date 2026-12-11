import XCTest

/// **La recherche dans les onglets, filmée** — pour la comparer image par
/// image à celle de Safari (#629). Comme `GroupSwitcherRecordingTests`, une
/// prise : le simulateur se filme, le test ne fait que les gestes.
final class TabSearchRecordingTests: XCTestCase {
    func testOpenTypeAndCloseTheTabSearch() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        let loupe = app.buttons["tab-search-button"]
        XCTAssertTrue(loupe.waitForExistence(timeout: 20), "la loupe des onglets est introuvable")
        sleep(5)
        loupe.tap()
        let close = app.buttons["tab-search-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "le champ de recherche ne s'est pas ouvert")
        sleep(2)
        app.typeText("Ber")
        sleep(2)
        close.tap()
        sleep(3)
    }
}
