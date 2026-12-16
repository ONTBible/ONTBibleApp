import XCTest

/// **Les autres gestes d'une carte de Récents** (#629). Chaque carte est logée
/// dans une vue UIKit pour son menu et son glisser ; ces épreuves gardent ce
/// qu'elle faisait déjà : se fermer d'un balayage, se choisir d'un toucher.
final class TabCardGestureTests: XCTestCase {
    private func openRecents() -> XCUIApplication {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        return app
    }

    /// En sélection, toucher une carte la choisit : la pastille du compte
    /// apparaît sur le titre.
    func testTappingACardInSelectionSelectsIt() {
        let app = openRecents()
        app.buttons["options-menu"].tap()
        let entry = app.buttons["Sélectionner des onglets"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Sélectionner des onglets » n'est pas dans le menu")
        entry.tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5))
        let count = app.staticTexts["selection-count"]
        XCTAssertFalse(count.exists, "le compte s'affiche avant qu'une carte soit choisie")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.30)).tap()
        XCTAssertTrue(count.waitForExistence(timeout: 5), "toucher une carte en sélection ne l'a pas choisie")
    }

    /// Un balayage franc vers la gauche ferme la carte : il en reste une de
    /// moins — la carte « + » remonte sur la première rangée.
    func testSwipingACardClosesIt() {
        let app = openRecents()
        let window = app.windows.firstMatch
        let cards = app.buttons.matching(identifier: "tab-card")
        let before = cards.count
        XCTAssertGreaterThan(before, 0, "aucune carte à fermer")
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: 0.24))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: -0.6, dy: 0.24))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        sleep(2)
        XCTAssertEqual(cards.count, before - 1, "le balayage n'a pas fermé la carte")
    }
}
