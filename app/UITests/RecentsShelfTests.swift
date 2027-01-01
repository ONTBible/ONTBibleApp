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

    func testTheOutlineFitsAPinnedCard() throws {
        let app = try launchWithBothShelves(pinned: true)
        sleep(2)
        attach("épinglées")
        app.segmentedControls.buttons["Ḥuqqot"].tap()
        sleep(2)
        attach("ḥuqqah épinglée")
    }

    /// Comme chez Apple Music : les cartes défilent derrière lui.
    func testTheSelectorStaysAtTheTopWhileTheCardsScroll() throws {
        let app = try launchWithBothShelves(passages: 12)
        let selector = app.segmentedControls.firstMatch
        let atRest = selector.frame.minY
        app.swipeUp(velocity: .slow)
        sleep(2)
        attach("défilé")
        XCTAssertFalse(app.staticTexts["group-title"].isHittable, "le titre doit défiler")
        let pinned = selector.frame.minY
        XCTAssertLessThan(pinned, atRest)
        let menu = app.buttons["options-menu"].frame.maxY
        XCTAssertTrue((menu...menu + 24).contains(pinned), "le sélecteur est à \(pinned), les boutons finissent à \(menu)")
        app.swipeUp(velocity: .slow)
        sleep(2)
        XCTAssertEqual(selector.frame.minY, pinned, accuracy: 1, "le sélecteur est parti avec les cartes")

        app.segmentedControls.buttons["Ḥuqqot"].tap()
        sleep(2)
        attach("côté court")
        XCTAssertEqual(cards(app), 1)
        app.segmentedControls.buttons["Corpus"].tap()
        sleep(2)
        app.swipeUp(velocity: .slow)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        sleep(2)
        XCTAssertEqual(selector.frame.minY, atRest, accuracy: 1, "revenu en haut, il reprend sa place")
        attach("revenu")
    }

    /// À l'arrivée, l'écran se rafraîchit sans cesse : les pages des cartes se
    /// photographient. Aucun toucher ne doit s'y perdre.
    func testEveryTouchCountsWhileThePicturesAreTaken() throws {
        let app = try launchWithBothShelves()
        for turn in 1...20 {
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

    /// Photographiée en paysage, une page tenait dans le haut de sa carte, et
    /// le reste était vide (#1299).
    func testCardsOpenedInLandscapeAreFilledOnceUpright() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = try launchWithBothShelves()
        sleep(8)
        attach("couché")
        XCUIDevice.shared.orientation = .portrait
        sleep(8)
        attach("redressé")
        let card = app.buttons["tab-card"].firstMatch.frame
        let lowerHalf = CGRect(x: card.minX + 12, y: card.midY, width: card.width - 24, height: card.height / 2 - 16)
        XCTAssertGreaterThan(try brightShare(of: lowerHalf), 0.02, "le bas de la carte est vide")
    }

    /// Côte à côte, l'adresse ne laissait du nom que ses premières lettres
    /// (#1304).
    func testTheAddressGoesUnderTheNameAtLargeTextSizes() throws {
        let app = try launchWithBothShelves(largeText: true)
        sleep(3)
        attach("grand texte, corpus")
        let name = app.staticTexts["tab-card-name"].firstMatch.frame
        let locator = app.staticTexts["tab-card-locator"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(locator.minY, name.maxY - 4, "l'adresse est à côté du nom")
        let tops = app.buttons.matching(identifier: "tab-card").allElementsBoundByIndex.prefix(2).map(\.frame.minY)
        XCTAssertEqual(tops[0], tops[1], accuracy: 1, "les cartes d'une rangée ne sont pas alignées")
        app.segmentedControls.buttons["Ḥuqqot"].tap()
        sleep(2)
        attach("grand texte, ḥuqqot")
    }

    /// La part de points clairs — du texte, sur fond de nuit.
    private func brightShare(of area: CGRect) throws -> Double {
        let screen = XCUIScreen.main.screenshot().image
        let size = CGSize(width: 200, height: 200 * area.height / area.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let crop = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let zoom = size.width / area.width
            screen.draw(
                in: CGRect(
                    x: -area.minX * zoom, y: -area.minY * zoom, width: screen.size.width * zoom,
                    height: screen.size.height * zoom))
        }
        let image = try XCTUnwrap(crop.cgImage)
        var gray = [UInt8](repeating: 0, count: image.width * image.height)
        let context = try XCTUnwrap(
            CGContext(
                data: &gray, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Double(gray.filter { $0 > 90 }.count) / Double(gray.count)
    }

    private func launchWithBothShelves(passages: Int = 2, pinned: Bool = false, largeText: Bool = false) throws -> XCUIApplication {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let places: [(String, String)] = [("chuqqot", "exemple"), ("bereshit", "bereshit-5"), ("bereshit", "bereshit-3")]
            + (2..<max(2, passages)).map { ("bereshit", "bereshit-\($0 + 4)") }
        let tabs: [[String: Any]] = places.enumerated().map { rank, place in
            [
                "id": UUID().uuidString, "bookId": place.0, "chapterId": place.1, "verse": 1,
                "openedAt": 800_000_000 - rank * 60, "isPinned": pinned,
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
        // Deux cartes par rangée encore : au-delà, il n'y en a plus qu'une.
        if largeText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM",
            ]
        }
        app.launch()
        let recentsTab = app.tabBars.buttons.element(boundBy: 2)
        wait(
            for: [expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: recentsTab)],
            timeout: 30)
        // L'ouverture animée finit de s'effacer.
        sleep(1)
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
