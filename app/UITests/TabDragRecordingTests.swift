import XCTest

/// **Glisser une carte pour la ranger, filmé** — pour le comparer image par
/// image au déplacement des onglets de Safari (#629). Une prise : le
/// simulateur se filme, le test ne fait que le geste, lentement.
final class TabDragRecordingTests: XCTestCase {
    func testDragTheFirstCardOntoTheSecond() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["select-tabs-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let window = app.windows.firstMatch
        let first = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24))
        let second = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.24))
        first.press(forDuration: 0.7, thenDragTo: second, withVelocity: 300, thenHoldForDuration: 0.4)
        sleep(1)
        // Une prise, mais pas sans filet : le geste ne doit pas emporter l'app.
        XCTAssertEqual(app.state, .runningForeground, "l'app n'est plus au premier plan après le glisser")
        XCTAssertTrue(app.buttons["select-tabs-button"].exists, "Récents n'est plus à l'écran après le glisser")
        sleep(2)
    }

    /// La carte est logée dans une vue UIKit pour son menu et son glisser :
    /// un toucher doit toujours l'ouvrir.
    func testTappingACardStillOpensIt() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        let select = app.buttons["select-tabs-button"]
        XCTAssertTrue(select.waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24)).tap()
        // Récents s'efface derrière la lecture : son bouton n'est plus là.
        var hasOpened = false
        for _ in 0..<25 where !hasOpened {
            if select.exists { usleep(200_000) } else { hasOpened = true }
        }
        XCTAssertTrue(hasOpened, "le toucher n'a pas ouvert la carte")
    }

    /// Deux glissers enchaînés : reprendre une carte aussitôt après en avoir
    /// posé une ne doit pas donner un geste mort.
    func testTwoDragsInARow() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["select-tabs-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let window = app.windows.firstMatch
        let first = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24))
        let second = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.24))
        first.press(forDuration: 0.6, thenDragTo: second, withVelocity: 400, thenHoldForDuration: 0.1)
        first.press(forDuration: 0.6, thenDragTo: second, withVelocity: 400, thenHoldForDuration: 0.1)
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
