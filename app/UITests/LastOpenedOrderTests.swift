import XCTest

/// « Dernière ouverture » range les cartes selon le moment où le lecteur y est
/// entré, et rien d'autre : ni le lancement de l'app, ni un changement de
/// groupe, qui préparent une page sans la montrer, ne font avancer une carte.
@MainActor
final class LastOpenedOrderTests: XCTestCase {
    func testOnlyOpeningACardMovesItToTheFront() throws {
        let app = try launchWithTwoGroups()
        XCTAssertEqual(order(app), ["5", "3"], "le lancement a fait avancer la carte en lecture")

        showGroup(toTheRight: true, app)
        XCTAssertEqual(order(app), ["4", "2"], "changer de groupe a fait avancer la carte en lecture")
        showGroup(toTheRight: false, app)
        XCTAssertEqual(order(app), ["5", "3"], "revenir au groupe a fait avancer la carte en lecture")

        cards(app)[1].tap()
        sleep(3)
        app.tabBars.buttons.element(boundBy: 2).tap()
        sleep(3)
        XCTAssertEqual(order(app), ["3", "5"], "la carte ouverte n'est pas passée en tête")

        // La Bible est construite maintenant : elle prépare la page du groupe.
        showGroup(toTheRight: true, app)
        XCTAssertEqual(order(app), ["4", "2"], "la page préparée a fait avancer sa carte")
    }

    /// Dans chaque groupe, la carte en lecture est la plus ancienne des deux.
    private func launchWithTwoGroups() throws -> XCUIApplication {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let first = group(named: "", chapters: [5, 3]), second = group(named: "Second", chapters: [4, 2])
        try write(["groups": [first, second], "currentGroupId": first["id"]!], to: directory, "onglets.json")
        let position: [String: Any] = [
            "bookId": "bereshit", "chapterId": "bereshit-3", "chapterTitle": "Bereshit 3", "verse": 1,
            "date": 800_000_000,
        ]
        try write(["highlights": [], "preferences": [:], "position": position], to: directory, "lecteur.json")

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
        sleep(2)
        return app
    }

    private func group(named name: String, chapters: [Int]) -> [String: Any] {
        let tabs: [[String: Any]] = chapters.enumerated().map { rank, chapter in
            [
                "id": UUID().uuidString, "bookId": "bereshit", "chapterId": "bereshit-\(chapter)", "verse": 1,
                "openedAt": 800_000_000 - rank * 60,
            ]
        }
        return [
            "id": UUID().uuidString, "name": name, "createdAt": 800_000_000, "tabs": tabs,
            "activeTabId": tabs[1]["id"]!,
        ]
    }

    private func write(_ content: [String: Any], to directory: URL, _ name: String) throws {
        try JSONSerialization.data(withJSONObject: content).write(to: directory.appending(path: name))
    }

    private func showGroup(toTheRight: Bool, _ app: XCUIApplication) {
        let bar = app.otherElements["group-switcher"]
        let centre = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let side = bar.coordinate(withNormalizedOffset: CGVector(dx: toTheRight ? 0.1 : 0.9, dy: 0.5))
        centre.press(forDuration: 0.25, thenDragTo: side, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(3)
    }

    /// Les cartes à l'écran : la page du groupe voisin garde les siennes.
    private func cards(_ app: XCUIApplication) -> [XCUIElement] {
        app.buttons.matching(identifier: "tab-card").allElementsBoundByIndex
            .filter { $0.frame.minX >= 0 && $0.frame.minX < app.frame.width }
            .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
    }

    /// Les chapitres des cartes, dans l'ordre affiché.
    private func order(_ app: XCUIApplication) -> [String] {
        let openings = [
            "2": "Voici les engendrements", "3": "Or le serpent", "4": "hā-ʾĀdām connut", "5": "Voici le livre",
        ]
        return cards(app).map { card in openings.first { card.label.hasPrefix($0.value) }?.key ?? card.label }
    }
}
