import XCTest

/// **Ouvrir la démonstration, puis revenir à ses données** (#1353) : rien de
/// l'une ne passe dans l'autre.
@MainActor
final class SuperUserTests: XCTestCase {
    func testTheDemoOpensAndMyDataComesBack() throws {
        let app = try XCUIApplication.ontRecentsWithTabs([XCUIApplication.chaptersForTabs[1]])
        let lectures = app.tabBars.buttons.element(boundBy: 2)
        let cards = app.buttons.matching(identifier: "tab-card")
        XCTAssertEqual(cards.count, 1)

        choose("demo", in: app)
        lectures.tap()
        sleep(3)
        keep(app, "démonstration")
        XCTAssertGreaterThanOrEqual(cards.count, 3, "la démonstration devait avoir ses lectures")

        choose("empty", in: app)
        lectures.tap()
        sleep(2)
        keep(app, "vide")
        XCTAssertEqual(cards.count, 0, "l'app vide ne devait rien avoir")

        choose("mine", in: app)
        lectures.tap()
        sleep(2)
        keep(app, "mes données")
        XCTAssertEqual(cards.count, 1, "les données d'origine ne sont pas revenues")
    }

    private func choose(_ space: String, in app: XCUIApplication) {
        app.open(URL(string: "ont://onglet/you")!)
        let door = app.accountRow("Super user")
        XCTAssertTrue(door.waitForExistence(timeout: 10), "« Super user » est introuvable")
        door.tap()
        let row = app.buttons["reader-space-\(space)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        sleep(1)
        keep(app, "super user avant \(space)")
        row.tap()
        sleep(4)
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
