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
