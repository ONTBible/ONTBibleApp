import XCTest

/// **Trier par dernière ouverture, et garder ce tri** (#1270) : la carte où
/// l'on vient d'entrer est la première au retour, sans retrier.
final class RecentsSortTests: XCTestCase {
    func testTheCardJustOpenedComesFirst() {
        let app = XCUIApplication.ontRecentsWithTabs(
            arguments: ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"])
        sleep(3)
        openTheSortMenu(in: app)
        XCTAssertTrue(app.buttons["Date d'ajout"].exists, "« Date d'ajout » manque au tri")
        XCTAssertTrue(app.buttons["Ordre du canon"].exists, "« Ordre du canon » manque au tri")
        XCTAssertTrue(app.buttons["Dernière ouverture"].isSelected, "ce n'est pas le tri par défaut")
        keep(app, "menu")
        app.buttons["Dernière ouverture"].tap()
        sleep(2)
        keep(app, "trie")

        let last = app.buttons.matching(identifier: "tab-card").element(boundBy: 2)
        let opened = last.label
        last.tap()
        sleep(3)
        app.tabBars.buttons.element(boundBy: 2).tap()
        sleep(3)
        keep(app, "retour")
        XCTAssertEqual(
            app.buttons.matching(identifier: "tab-card").element(boundBy: 0).label, opened,
            "la carte rouverte n'est pas passée en tête")

        openTheSortMenu(in: app)
        XCTAssertTrue(app.buttons["Dernière ouverture"].isSelected, "la coche n'est pas sur le tri en cours")
        keep(app, "coche")
    }

    /// Déplacer une carte met la coche sur « Manuel » (Gloire, 1/01/27).
    func testMovingACardTurnsTheSortToManual() {
        let app = XCUIApplication.ontRecentsWithTabs(
            arguments: ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"])
        sleep(3)
        openTheSortMenu(in: app)
        app.buttons["Dernière ouverture"].tap()
        sleep(2)
        let cards = app.buttons.matching(identifier: "tab-card")
        let moved = cards.element(boundBy: 1).label
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.24)).press(
            forDuration: 0.7,
            thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.56, dy: 0.24)),
            withVelocity: 200, thenHoldForDuration: 0.5)
        sleep(2)
        XCTAssertEqual(cards.element(boundBy: 0).label, moved, "la carte portée n'a pas gardé sa place")
        openTheSortMenu(in: app)
        XCTAssertTrue(app.buttons["Manuel"].isSelected, "la coche n'est pas passée sur « Manuel »")
        keep(app, "manuel")
    }

    private func openTheSortMenu(in app: XCUIApplication) {
        app.buttons["options-menu"].tap()
        let sort = app.buttons["Trier par"]
        XCTAssertTrue(sort.waitForExistence(timeout: 5), "« Trier par » manque au menu")
        sort.tap()
        XCTAssertTrue(app.buttons["Dernière ouverture"].waitForExistence(timeout: 5), "« Dernière ouverture » manque au tri")
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
