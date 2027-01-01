import XCTest

/// Récents montre le corpus ou les ḥuqqot, au choix (#1286), et ses gestes ne
/// touchent que les cartes montrées.
@MainActor
final class RecentsShelfTests: XCTestCase {
    func testTheSelectorShowsOneShelfAtATime() throws {
        let app = try launchWithBothShelves()
        XCTAssertEqual(cards(app), 2, "le corpus doit s'ouvrir en premier")
        attach("corpus")
        let selector = app.segmentedControls.firstMatch.frame
        XCTAssertEqual(selector.midX, app.frame.midX, accuracy: 2, "le sélecteur n'est pas centré")

        app.segmentedControls.buttons["Ḥuqqot"].tap()
        sleep(3)
        XCTAssertEqual(cards(app), 1)
        XCTAssertEqual(app.buttons["tab-card"].firstMatch.value as? String, "En lecture")
        attach("ḥuqqot")

        app.buttons["options-menu"].tap()
        app.buttons["Sélectionner des onglets"].tap()
        sleep(1)
        attach("sélection")
    }

    /// À l'arrivée, l'écran se rafraîchit sans cesse : les pages des cartes se
    /// photographient. Aucun toucher ne doit s'y perdre.
    func testEveryTouchCountsWhileThePicturesAreTaken() throws {
        let app = try launchWithBothShelves()
        for turn in 1...10 {
            let isChuqqot = turn.isMultiple(of: 2) == false
            app.segmentedControls.buttons[isChuqqot ? "Ḥuqqot" : "Corpus"].tap()
            let count = expectation(
                for: NSPredicate(format: "count == %d", isChuqqot ? 1 : 2),
                evaluatedWith: app.buttons.matching(identifier: "tab-card"))
            wait(for: [count], timeout: 3)
        }
    }

    func testClosingEverythingSparesTheOtherShelf() throws {
        let app = try launchWithBothShelves()
        app.segmentedControls.buttons["Ḥuqqot"].tap()
        sleep(1)
        app.otherElements["group-switcher"].press(forDuration: 1.2)
        app.buttons["Fermer tous les onglets"].tap()
        sleep(2)
        XCTAssertEqual(cards(app), 0)
        attach("vide")

        app.descendants(matching: .any)["new-tab-card"].firstMatch.tap()
        sleep(3)
        attach("liste")
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).isSelected, "« + » doit mener aux ḥuqqot")

        app.tabBars.buttons.element(boundBy: 2).tap()
        sleep(2)
        app.segmentedControls.buttons["Corpus"].tap()
        sleep(2)
        XCTAssertEqual(cards(app), 2, "les cartes qu'on ne voyait pas ont été fermées")
    }

    private func launchWithBothShelves() throws -> XCUIApplication {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let places = [("chuqqot", "exemple"), ("bereshit", "bereshit-5"), ("bereshit", "bereshit-3")]
        let tabs: [[String: Any]] = places.enumerated().map { rank, place in
            [
                "id": UUID().uuidString, "bookId": place.0, "chapterId": place.1, "verse": 1,
                "openedAt": 800_000_000 - rank * 60,
            ]
        }
        let group: [String: Any] = [
            "id": UUID().uuidString, "name": "", "createdAt": 800_000_000, "tabs": tabs,
            "activeTabId": tabs[1]["id"]!,
        ]
        try write(["groups": [group], "currentGroupId": group["id"]!], to: directory, "onglets.json")
        try write(["highlights": [], "preferences": ["theme": "mystique"]], to: directory, "lecteur.json")

        let app = XCUIApplication.ont()
        app.launchArguments += [
            "-ongletInitial", "recents", "-lecteurJetable", directory.path(),
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
        ]
        app.launch()
        let recentsTab = app.tabBars.buttons.element(boundBy: 2)
        wait(
            for: [expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: recentsTab)],
            timeout: 30)
        // Le choix est retenu d'une épreuve à l'autre.
        app.segmentedControls.buttons["Corpus"].tap()
        sleep(1)
        return app
    }

    private func write(_ content: [String: Any], to directory: URL, _ name: String) throws {
        try JSONSerialization.data(withJSONObject: content).write(to: directory.appending(path: name))
    }

    private func cards(_ app: XCUIApplication) -> Int {
        app.buttons.matching(identifier: "tab-card").count
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
