import XCTest

/// **Glisser sur la page de Récents change de groupe**, et tirer après le
/// dernier en crée un (#1305).
final class GroupPagingTests: XCTestCase {
    func testSwipingThePageChangesGroup() throws {
        let app = try launchWithTwoGroups()
        XCTAssertEqual(shown(app), "Récents")
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app), "glisser vers la gauche n'a pas montré le groupe suivant")
        attach("arrivée")
        swipe(app, from: 0.3, to: 0.95)
        XCTAssertTrue(waits(for: "Récents", in: app), "glisser vers la droite n'est pas revenu")
    }

    func testPullingPastTheLastGroupCreatesOne() throws {
        let app = try launchWithTwoGroups()
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(1)
        swipe(app, from: 0.95, to: 0.05)
        let name = app.textFields["new-group-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "aucun nom à écrire")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "le clavier n'est pas là")
        attach("nommer")
        app.typeText("Soir")
        attach("nommé")
        app.buttons["OK"].tap()
        XCTAssertTrue(waits(for: "Soir", in: app), "le groupe n'est pas né")
        sleep(1)
        attach("créé")
        swipe(app, from: 0.3, to: 0.95)
        XCTAssertTrue(waits(for: "Matin", in: app), "le groupe neuf n'est pas après le dernier")
    }

    func testGivingUpCreatesNothing() throws {
        let app = try launchWithTwoGroups()
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(1)
        // Trop court : la page revient.
        swipe(app, from: 0.95, to: 0.75)
        sleep(1)
        XCTAssertFalse(app.textFields["new-group-name"].exists)
        XCTAssertEqual(shown(app), "Matin")
        // Annulé.
        swipe(app, from: 0.95, to: 0.05)
        XCTAssertTrue(app.textFields["new-group-name"].waitForExistence(timeout: 5))
        app.buttons["Annuler"].tap()
        sleep(1)
        XCTAssertFalse(app.textFields["new-group-name"].exists)
        XCTAssertEqual(shown(app), "Matin")
        attach("annulé")
    }

    /// Le premier groupe n'a rien avant lui : le geste reste celui de Qahal.
    func testQahalStillOpensFromTheFirstGroup() throws {
        let app = try launchWithTwoGroups()
        swipe(app, from: 0.3, to: 0.95)
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 5), "Qahal ne s'est pas ouvert")
    }

    func testACardPushedLeftStillCloses() throws {
        let app = try launchWithTwoGroups()
        let cards = app.buttons.matching(identifier: "tab-card")
        let before = cards.count
        let card = cards.firstMatch
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).press(
            forDuration: 0.01, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: -1.2, dy: 0.5)),
            withVelocity: .fast, thenHoldForDuration: 0)
        sleep(2)
        XCTAssertEqual(cards.count, before - 1)
        XCTAssertEqual(shown(app), "Récents")
    }

    /// Pour l'œil : le doigt tient la carte à demi découverte.
    func testThePullHeldHalfway() throws {
        let app = try launchWithTwoGroups()
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(1)
        for (end, label) in [(0.6, "tiers"), (0.35, "deux tiers")] {
            let shot = expectation(description: label)
            DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) {
                let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                image.name = label
                image.lifetime = .keepAlways
                self.add(image)
                shot.fulfill()
            }
            emptyPoint(app, 0.95).press(
                forDuration: 0.05, thenDragTo: emptyPoint(app, end), withVelocity: 400, thenHoldForDuration: 2.5)
            wait(for: [shot], timeout: 10)
            if app.buttons["Annuler"].waitForExistence(timeout: 2) { app.buttons["Annuler"].tap() }
            sleep(1)
        }
    }

    // MARK: -

    /// Sous les cartes, au-dessus de la barre des groupes.
    private func emptyPoint(_ app: XCUIApplication, _ x: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.72))
    }

    private func swipe(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        emptyPoint(app, start).press(
            forDuration: 0.02, thenDragTo: emptyPoint(app, end), withVelocity: 900, thenHoldForDuration: 0)
    }

    private func shown(_ app: XCUIApplication) -> String? {
        app.descendants(matching: .any)["group-switcher"].value as? String
    }

    private func waits(for group: String, in app: XCUIApplication) -> Bool {
        let bar = app.descendants(matching: .any)["group-switcher"]
        let shows = expectation(for: NSPredicate(format: "value == %@", group), evaluatedWith: bar)
        return XCTWaiter().wait(for: [shows], timeout: 5) == .completed
    }

    private func launchWithTwoGroups() throws -> XCUIApplication {
        try XCUIApplication.ontRecents(
            groups: [("", [("bereshit", "bereshit-3")]), ("Matin", [("bereshit", "bereshit-5")])])
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
