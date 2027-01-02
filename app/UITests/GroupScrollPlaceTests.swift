import XCTest

/// **Revenir à un groupe le rouvre là où on l'avait laissé** (#1322).
final class GroupScrollPlaceTests: XCTestCase {
    func testAGroupKeepsItsPlace() throws {
        let one = [XCUIApplication.chaptersForTabs[1]]
        let app = try XCUIApplication.ontRecents(groups: [
            ("", XCUIApplication.bereshitChapters(16)), ("Matin", one), ("Midi", one), ("Soir", one),
        ])
        app.swipeUp()
        app.swipeUp()
        sleep(2)
        let left = place(app)
        attach(app, "laissé")
        XCTAssertLessThan(left, -200, "la grille n'a pas défilé")

        pullBar(app, toward: -1)
        sleep(2)
        XCTAssertGreaterThan(place(app, group: "Matin"), 0, "le second groupe n'est pas en haut")
        pullBar(app, toward: 1)
        sleep(2)
        attach(app, "retour du voisin")
        XCTAssertEqual(place(app), left, accuracy: 2, "revenu du groupe voisin, la page a bougé")

        choose("Soir", in: app)
        XCTAssertGreaterThan(place(app, group: "Soir"), 0)
        choose("Lectures", in: app)
        attach(app, "retour de loin")
        XCTAssertEqual(place(app), left, accuracy: 2, "revenu d'un groupe éloigné, la page a bougé")
    }

    /// La hauteur du titre, qui défile avec la page.
    private func place(_ app: XCUIApplication, group: String = "Lectures") -> CGFloat {
        app.staticTexts.matching(
            NSPredicate(format: "identifier == 'group-title' AND label == %@", group)
        ).firstMatch.frame.minY
    }

    private func pullBar(_ app: XCUIApplication, toward side: CGFloat) {
        let centre = app.otherElements["group-switcher"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        centre.press(
            forDuration: 0.05, thenDragTo: centre.withOffset(CGVector(dx: side * 90, dy: 0)), withVelocity: 300,
            thenHoldForDuration: 0.1)
    }

    private func choose(_ group: String, in app: XCUIApplication) {
        app.buttons["options-menu"].tap()
        app.buttons["Gérer les groupes"].tap()
        let row = app.cells.containing(NSPredicate(format: "label BEGINSWITH %@", group)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "« \(group) » n'est pas dans la liste")
        row.tap()
        sleep(3)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
