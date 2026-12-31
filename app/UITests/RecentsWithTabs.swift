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
    /// The card tests used to assume tabs were already open: on a fresh
    /// simulator they failed with « aucune carte à fermer » before touching
    /// anything, so they guarded nothing (24 December 2026).
    ///
    /// Each card is opened the way a reader does it, by touch alone: the « + »
    /// card, which arms `Router.opensInNewTab`, then a book, a chapter, and
    /// « Tout le chapitre ».
    /// Two shortcuts failed first, and both for a reason worth knowing:
    ///
    /// - `simctl openurl` asks « Open in ONT Bible? » through the springboard,
    ///   an alert nobody answers;
    /// - `XCUIApplication.open(_:)` **relaunches** the app: the armed flag is
    ///   lost, the URL follows the current card, and three openings leave one
    ///   card, rewritten three times.
    static func ontRecentsWithTabs(
        _ chapters: [(book: String, chapter: String)] = chaptersForTabs,
        arguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"] + arguments
        app.launch()
        // Cards survive from one test to the next on the same simulator: open
        // only what is missing, or every test would add three more.
        _ = app.buttons["tab-search-button"].waitForExistence(timeout: 20)
        sleep(2)
        let already = app.buttons.matching(identifier: "tab-card").count
        app.openCards(Array(chapters.dropFirst(already)))
        return app
    }

    /// **Two groups, each with a card, the first one shown** — what
    /// `testSelectionSurvivesSwitchingGroups` needs. The group is made as on
    /// iPhone: hold the group bar, « Gérer les groupes », « Nouveau groupe
    /// vide ». The labels are French, so French is imposed.
    static func ontRecentsWithTwoGroups() -> XCUIApplication {
        let app = ontRecentsWithTabs(arguments: ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"])
        let bar = app.otherElements["group-switcher"]
        guard bar.waitForExistence(timeout: 20) else {
            XCTFail("la barre des groupes est introuvable")
            return app
        }
        bar.press(forDuration: 1.2)
        guard tapWhenThere(app.buttons["Gérer les groupes"], in: app),
              tapWhenThere(app.buttons["Nouveau groupe vide"], in: app)
        else { return app }
        let name = app.alerts.textFields.firstMatch
        guard name.waitForExistence(timeout: 5) else {
            XCTFail("l'alerte « Nouveau groupe » ne s'est pas ouverte")
            return app
        }
        name.typeText("Second")
        app.alerts.buttons["Créer"].tap()
        sleep(2)
        // The new group opens empty: one card in it, then back to the first,
        // with the gesture the test itself uses to go the other way.
        app.openCards([chaptersForTabs[0]])
        let centre = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let right = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        centre.press(forDuration: 0.25, thenDragTo: right, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(2)
        return app
    }

    /// Third in the bar: Bible, Ḥuqqot, Récents, Lexique. By position, since
    /// its name follows the language.
    private var recentsTab: XCUIElement { tabBars.buttons.element(boundBy: 2) }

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

/// Guards the fixture itself: if it ever stops opening cards, every card test
/// would fail for a reason that has nothing to do with what it checks.
final class RecentsWithTabsTests: XCTestCase {
    func testOpensOneCardPerChapter() {
        let app = XCUIApplication.ontRecentsWithTabs()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "recents-apres-montage"
        shot.lifetime = .keepAlways
        add(shot)
        let cards = app.buttons.matching(identifier: "tab-card")
        XCTAssertGreaterThanOrEqual(cards.count, XCUIApplication.chaptersForTabs.count,
                                    "chaque chapitre ouvert devait laisser sa carte dans Récents")
    }
}
