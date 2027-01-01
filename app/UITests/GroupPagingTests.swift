import XCTest

/// **Glisser sur la page de Récents change de groupe**, et tirer après le
/// dernier en crée un (#1305).
final class GroupPagingTests: XCTestCase {
    func testSwipingThePageChangesGroup() throws {
        let app = try launchWithTwoGroups()
        XCTAssertEqual(shown(app), "Lectures")
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app), "glisser vers la gauche n'a pas montré le groupe suivant")
        attach("arrivée")
        swipe(app, from: 0.3, to: 0.95)
        XCTAssertTrue(waits(for: "Lectures", in: app), "glisser vers la droite n'est pas revenu")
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

    /// Un toucher bref fait gonfler puis rétracter la pastille : la barre doit
    /// s'en remettre, et le toucher suivant compter autant.
    func testShortTapsChangeGroupAndLeaveTheBarAtRest() throws {
        let app = try launchWithTwoGroups()
        let bar = app.descendants(matching: .any)["group-switcher"]
        let first = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let last = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        for _ in 0..<2 {
            last.tap()
            XCTAssertTrue(waits(for: "Matin", in: app), "toucher « Matin » n'y mène pas")
            sleep(2)
            first.tap()
            XCTAssertTrue(waits(for: "Lectures", in: app), "toucher « Lectures » n'y mène pas")
            sleep(2)
        }
        XCTAssertFalse(app.staticTexts["Groupes"].exists, "un toucher sur un autre groupe a ouvert la liste")
        attach("au repos")
        first.tap()
        XCTAssertTrue(app.staticTexts["Groupes"].waitForExistence(timeout: 5), "toucher le groupe choisi n'ouvre pas la liste")
    }

    /// Un nom de trois signes : la pastille triplait au contact, puis se
    /// réduisait à un trait. Cela ne se lit qu'au film.
    func testAShortNameKeepsTheLensInProportion() throws {
        let app = try XCUIApplication.ontRecents(groups: [
            ("lol", [(book: "bereshit", chapter: "bereshit-3")]),
            ("Lectures du matin", [(book: "bereshit", chapter: "bereshit-5")]),
        ])
        XCTAssertTrue(waits(for: "lol", in: app))
        let bar = app.descendants(matching: .any)["group-switcher"]
        let short = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let long = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        long.tap()
        XCTAssertTrue(waits(for: "Lectures du matin", in: app))
        sleep(2)
        short.tap()
        XCTAssertTrue(waits(for: "lol", in: app))
        sleep(2)
        short.tap()
        XCTAssertTrue(app.staticTexts["Groupes"].waitForExistence(timeout: 5), "la liste ne s'ouvre pas")
    }

    /// Une page pleine de cartes ne laisse pas où glisser : la barre, si.
    func testPullingTheBarPastTheLastGroupCreatesOne() throws {
        let app = try launchWithTwoGroups()
        // Un grand geste parti du premier groupe s'arrête au dernier.
        pullBar(app, by: -200)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(2)
        XCTAssertFalse(app.textFields["new-group-name"].exists, "un élan a créé un groupe")
        // Trop court : la page revient.
        pullBar(app, by: -35)
        sleep(1)
        XCTAssertFalse(app.textFields["new-group-name"].exists)
        pullBar(app, by: -150)
        XCTAssertTrue(app.textFields["new-group-name"].waitForExistence(timeout: 5), "aucun nom à écrire")
        attach("nommer, par la barre")
        app.typeText("Soir")
        app.buttons["OK"].tap()
        XCTAssertTrue(waits(for: "Soir", in: app), "le groupe n'est pas né")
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
        XCTAssertEqual(shown(app), "Lectures")
    }

    /// En hébreu, le groupe suivant est à gauche : on glisse vers la droite.
    func testTheGestureFollowsTheReadingDirection() throws {
        let app = try launchWithTwoGroups(arguments: ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"])
        attach("hébreu")
        swipe(app, from: 0.1, to: 0.8)
        XCTAssertTrue(waits(for: "Matin", in: app), "glisser vers la droite n'a pas montré le groupe suivant")
        sleep(1)
        attach("hébreu, second groupe")
        let onScreen = app.buttons.matching(identifier: "tab-card").allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertEqual(onScreen.count, 1, "la page du second groupe n'est pas à l'écran")
        pullBar(app, by: -100)
        sleep(2)
        XCTAssertNotEqual(shown(app), "Matin", "la barre va à l'envers du doigt")
        pullBar(app, by: 100)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(2)
        swipe(app, from: 0.05, to: 0.95)
        XCTAssertTrue(app.textFields["new-group-name"].waitForExistence(timeout: 5), "aucun nom à écrire")
        attach("hébreu, nommer")
    }

    /// Pour l'œil : le doigt tient la carte à demi découverte.
    func testThePullHeldHalfway() throws {
        let app = try launchWithTwoGroups()
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Matin", in: app))
        sleep(1)
        for (end, label) in [(0.6, "tiers"), (0.3, "avant le cran"), (0.08, "attiré")] {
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

    /// **Un nom long se détache aussi** : tirée par la barre, aller puis
    /// retour, pour le film.
    func testALongNameLetsGoOfTheLens() throws {
        let app = try XCUIApplication.ontRecents(groups: [
            ("", [(book: "bereshit", chapter: "bereshit-3")]),
            ("Lectures du matin", [(book: "bereshit", chapter: "bereshit-5")]),
        ])
        swipe(app, from: 0.9, to: 0.2)
        XCTAssertTrue(waits(for: "Lectures du matin", in: app))
        sleep(1)
        let bar = app.descendants(matching: .any)["group-switcher"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for (distance, label) in [(-80.0, "nom long, avant le cran"), (-122, "nom long, attiré")] {
            let shot = expectation(description: label)
            DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) {
                let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                image.name = label
                image.lifetime = .keepAlways
                self.add(image)
                shot.fulfill()
            }
            bar.press(
                forDuration: 0.05, thenDragTo: bar.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: 120,
                thenHoldForDuration: 2)
            wait(for: [shot], timeout: 10)
        }
        XCTAssertTrue(app.buttons["Annuler"].waitForExistence(timeout: 4), "attiré puis lâché, le groupe naît")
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

    private func pullBar(_ app: XCUIApplication, by distance: CGFloat) {
        let bar = app.descendants(matching: .any)["group-switcher"]
            .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        bar.press(
            forDuration: 0.02, thenDragTo: bar.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: 400,
            thenHoldForDuration: 0.1)
    }

    private func shown(_ app: XCUIApplication) -> String? {
        app.descendants(matching: .any)["group-switcher"].value as? String
    }

    private func waits(for group: String, in app: XCUIApplication) -> Bool {
        let bar = app.descendants(matching: .any)["group-switcher"]
        let shows = expectation(for: NSPredicate(format: "value == %@", group), evaluatedWith: bar)
        return XCTWaiter().wait(for: [shows], timeout: 5) == .completed
    }

    private func launchWithTwoGroups(arguments: [String] = []) throws -> XCUIApplication {
        try XCUIApplication.ontRecents(
            groups: [("", [("bereshit", "bereshit-3")]), ("Matin", [("bereshit", "bereshit-5")])],
            arguments: arguments)
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
