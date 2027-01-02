import XCTest

/// **Les autres gestes d'une carte de Récents** (#629). Chaque carte est logée
/// dans une vue UIKit pour son menu et son glisser ; ces épreuves gardent ce
/// qu'elle faisait déjà : se fermer d'un balayage, se choisir d'un toucher.
final class TabCardGestureTests: XCTestCase {
    private func openRecents() throws -> XCUIApplication {
        let app = try XCUIApplication.ontRecentsWithTabs()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        return app
    }

    /// En sélection, toucher une carte la choisit : la pastille du compte
    /// apparaît sur le titre.
    func testTappingACardInSelectionSelectsIt() throws {
        let app = try openRecents()
        app.buttons["options-menu"].tap()
        let entry = app.buttons["Sélectionner des lectures"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Sélectionner des lectures » n'est pas dans le menu")
        entry.tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5))
        let count = app.staticTexts["selection-count"]
        XCTAssertFalse(count.exists, "le compte s'affiche avant qu'une carte soit choisie")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.30)).tap()
        XCTAssertTrue(count.waitForExistence(timeout: 5), "toucher une carte en sélection ne l'a pas choisie")
    }

    /// Un balayage franc vers la gauche ferme la carte : il en reste une de
    /// moins — la carte « + » remonte sur la première rangée.
    func testSwipingACardClosesIt() throws {
        let app = try openRecents()
        let window = app.windows.firstMatch
        let cards = app.buttons.matching(identifier: "tab-card")
        let before = cards.count
        XCTAssertGreaterThan(before, 0, "aucune carte à fermer")
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: 0.34))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: -0.6, dy: 0.34))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        sleep(2)
        XCTAssertEqual(cards.count, before - 1, "le balayage n'a pas fermé la carte")
    }

    /// Le liseré de la lecture en cours suit sa carte : appui bref, menu,
    /// balayage retenu (#1334). Cela ne se lit qu'au film.
    func testTheOutlineFollowsItsCard() throws {
        let app = try openRecents()
        let card = app.buttons.matching(identifier: "tab-card")
            .matching(NSPredicate(format: "value == %@", "En lecture")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "aucune carte en lecture")
        let finger = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        finger.press(forDuration: 1.2)
        let pin = app.buttons["Épingler"]
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "le menu ne s'ouvre pas")
        sleep(1)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.08)).tap()
        XCTAssertTrue(pin.waitForNonExistence(timeout: 5))
        sleep(2)
        let left = card.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        finger.press(forDuration: 0.05, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.5)
        sleep(2)
        XCTAssertTrue(card.exists, "retenue, la carte s'est fermée")
        card.tap()
        sleep(3)
    }
}
