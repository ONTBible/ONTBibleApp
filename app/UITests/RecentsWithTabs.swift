import XCTest

extension XCUIApplication {
    /// The chapters opened as cards when a test needs some in Récents. Their
    /// book must sit in the first shelf, the Torah, which is the one unfolded;
    /// and it must be published: on 24 December 2026, Bereshit alone is.
    static let chaptersForTabs: [(book: String, chapter: String)] = [
        ("bereshit", "bereshit-1"),
        ("bereshit", "bereshit-2"),
        ("bereshit", "bereshit-3"),
    ]

    /// `count` cards of Bereshit, enough to make the grid taller than the
    /// screen when a test needs it to scroll. The six first units come back
    /// in turn: they are the only ids sure to exist — the seventh already
    /// spans chapters 7 and 8, so `bereshit-8` is no unit at all.
    static func bereshitChapters(_ count: Int) -> [(book: String, chapter: String)] {
        (0..<count).map { ("bereshit", "bereshit-\($0 % 6 + 1)") }
    }

    /// **Récents with cards in it, on any simulator, even a fresh one.**
    ///
    /// The cards are written to a throwaway reader file before the launch.
    /// They used to be opened by touch, one by one: whatever a test left
    /// behind, the shelf shown or a card closed, broke the next ones before
    /// they touched anything (1 January 2027).
    static func ontRecentsWithTabs(
        _ chapters: [(book: String, chapter: String)] = chaptersForTabs,
        arguments: [String] = []
    ) throws -> XCUIApplication {
        try ontRecents(groups: [("", chapters)], arguments: arguments)
    }

    /// **Two groups, each with a card, the first one shown.**
    static func ontRecentsWithTwoGroups() throws -> XCUIApplication {
        try ontRecents(groups: [("", [chaptersForTabs[0]]), ("Second", [chaptersForTabs[1]])])
    }

    /// The first card of each group is the one being read. In French: the
    /// labels the tests read are French.
    static func ontRecents(
        groups: [(name: String, chapters: [(book: String, chapter: String)])], arguments: [String] = []
    ) throws -> XCUIApplication {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func write(_ content: [String: Any], _ name: String) throws {
            try JSONSerialization.data(withJSONObject: content).write(to: directory.appending(path: name))
        }
        let written: [[String: Any]] = groups.map { group in
            let tabs: [[String: Any]] = group.chapters.enumerated().map { rank, place in
                [
                    "id": UUID().uuidString, "bookId": place.book, "chapterId": place.chapter, "verse": 1,
                    "openedAt": 800_000_000 - rank * 60, "isPinned": false,
                ]
            }
            return [
                "id": UUID().uuidString, "name": group.name, "createdAt": 800_000_000, "tabs": tabs,
                "activeTabId": tabs[0]["id"]!,
            ]
        }
        try write(["groups": written, "currentGroupId": written[0]["id"]!], "onglets.json")
        try write(["highlights": [], "preferences": ["theme": "mystique"]], "lecteur.json")

        let app = XCUIApplication.ont()
        app.launchArguments +=
            [
                "-ongletInitial", "recents", "-lecteurJetable", directory.path(), "-recentsShelf", "corpus",
                "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
            ] + arguments
        app.launch()
        // The animated opening covers the screen first.
        let isOpen = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"), object: app.recentsTab)
        XCTAssertEqual(XCTWaiter.wait(for: [isOpen], timeout: 30), .completed, "l'app ne s'est pas ouverte")
        sleep(2)
        return app
    }

    /// Third in the bar: Bible, Ḥuqqot, Récents, Lexique. By position, since
    /// its name follows the language.
    fileprivate var recentsTab: XCUIElement { tabBars.buttons.element(boundBy: 2) }

    /// Opens one card per chapter in the group shown, then comes back to
    /// Récents.
    func openCards(_ chapters: [(book: String, chapter: String)]) {
        for (book, chapter) in chapters {
            recentsTab.tap()
            // Each group is a page, and the pages beside the one shown keep
            // their own « + » card off screen: take the one on screen.
            let newTab = buttons.matching(identifier: "new-tab-card").allElementsBoundByIndex
                .first { $0.frame.minX >= 0 } ?? anyElement("new-tab-card")
            guard Self.tapWhenThere(newTab, in: self) else { return }
            // The books live in folded shelves (« La Torah », « Les Prophètes »).
            // The shelf stays open from one card to the next: unfold it only
            // when the book is not already showing, or the touch would fold it.
            if !anyElement("book-\(book)").waitForExistence(timeout: 3) {
                let firstShelf = descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH 'mode-'")).firstMatch
                guard Self.tapWhenThere(firstShelf, in: self) else { return }
            }
            guard Self.tapWhenThere(anyElement("book-\(book)"), in: self),
                  Self.tapWhenThere(anyElement("chapter-\(chapter)"), in: self),
                  // A chapter row opens the verse picker; its first button reads
                  // the whole chapter.
                  Self.tapWhenThere(anyElement("whole-unit"), in: self)
            else { return }
            sleep(2)
        }
        recentsTab.tap()
        sleep(2)
        // Récents comes back scrolled to the last card opened; a grid of ten
        // hides its own title, which the scrolling test starts by looking at.
        let title = staticTexts.matching(identifier: "group-title").firstMatch
        var swipes = 0
        while !(title.exists && title.isHittable), swipes < 5 {
            swipeDown()
            swipes += 1
        }
    }

    /// Any element with this identifier, whatever its kind: a book row is a
    /// link in one layout and a cell in another.
    func anyElement(_ identifier: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Scrolls until the element shows, then touches it. Fails the test and
    /// answers `false` if it never shows.
    private static func tapWhenThere(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 20) else {
            // Not `element.identifier`: reading a missing element's identifier
            // throws, and the failure would name the query instead of the screen.
            XCTContext.runActivity(named: "écran sans l'élément attendu") { activity in
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.lifetime = .keepAlways
                activity.add(shot)
                let tree = XCTAttachment(string: app.debugDescription)
                tree.lifetime = .keepAlways
                activity.add(tree)
            }
            XCTFail("\(element) n'apparaît pas")
            return false
        }
        var swipes = 0
        while !element.isHittable, swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        element.tap()
        // The screen that answers is animated in; looking for the next
        // element before it settles finds the one leaving.
        sleep(2)
        return true
    }
}

/// **Un onglet neuf, par le toucher** : la carte « + », le livre, le chapitre,
/// « Tout le chapitre » — et la carte est dans Récents.
final class RecentsWithTabsTests: XCTestCase {
    func testTheNewTabCardOpensAnotherCard() throws {
        let app = try XCUIApplication.ontRecentsWithTabs([XCUIApplication.chaptersForTabs[0]])
        let cards = app.buttons.matching(identifier: "tab-card")
        XCTAssertEqual(cards.count, 1)
        app.openCards([XCUIApplication.chaptersForTabs[2]])
        XCTAssertEqual(cards.count, 2, "le chapitre ouvert devait laisser sa carte dans Récents")
    }
}
