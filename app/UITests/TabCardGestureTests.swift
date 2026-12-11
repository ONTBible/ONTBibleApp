import XCTest

/// **Les autres gestes d'une carte de Récents** (#629). Chaque carte est logée
/// dans une vue UIKit pour son menu et son glisser ; ces épreuves gardent ce
/// qu'elle faisait déjà : se fermer d'un balayage, se choisir d'un toucher.
final class TabCardGestureTests: XCTestCase {
    private func openRecents() -> XCUIApplication {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["select-tabs-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        return app
    }

    /// En sélection, toucher une carte la choisit : le titre compte.
    func testTappingACardInSelectionSelectsIt() {
        let app = openRecents()
        app.buttons["select-tabs-button"].tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5))
        let empty = app.staticTexts["Sélectionner des onglets"]
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "le titre de la sélection est introuvable")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24)).tap()
        var hasCounted = false
        for _ in 0..<25 where !hasCounted {
            if empty.exists { usleep(200_000) } else { hasCounted = true }
        }
        XCTAssertTrue(hasCounted, "toucher une carte en sélection ne l'a pas choisie")
    }

    /// Un balayage franc vers la gauche ferme la carte : il en reste une de
    /// moins — la carte « + » remonte sur la première rangée.
    func testSwipingACardClosesIt() {
        let app = openRecents()
        let window = app.windows.firstMatch
        let closeButtons = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Fermer'"))
        let before = closeButtons.count
        XCTAssertGreaterThan(before, 0, "aucune carte à fermer")
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: 0.24))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: -0.6, dy: 0.24))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        sleep(2)
        XCTAssertEqual(closeButtons.count, before - 1, "le balayage n'a pas fermé la carte")
    }
}
