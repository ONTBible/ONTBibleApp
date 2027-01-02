import XCTest

/// Une carte de Récents rouvre la page comme on l'a laissée (#1274, #1277) :
/// ce qui était au milieu de l'écran y est encore, à la même hauteur.
@MainActor
final class ReadingPlaceTests: XCTestCase {
    func testAnIntroductionReopensAsItWasLeft() throws {
        try reopensAsItWasLeft("ont://read/bereshit/bereshit-0-intro")
    }

    func testAChapterReopensAsItWasLeft() throws {
        try reopensAsItWasLeft("ont://read/bereshit/bereshit-5")
    }

    private func reopensAsItWasLeft(_ address: String) throws {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "bible", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        // Ouvrir une adresse relance l'app, et l'ouverture animée couvre la page
        // alors même qu'elle existe déjà.
        app.open(try XCTUnwrap(URL(string: address)))
        let recentsTab = app.tabBars.buttons.element(boundBy: 2)
        wait(
            for: [expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: recentsTab)],
            timeout: 30)
        sleep(2)
        let first = try textAtMidScreen(app)

        app.swipeUp()
        app.swipeUp()
        sleep(2)
        let left = try textAtMidScreen(app)
        attach("quittée")
        // Un long verset peut tenir encore le milieu : sa hauteur le dit.
        XCTAssertFalse(left.label == first.label && left.frame == first.frame, "la page n'a pas défilé")

        recentsTab.tap()
        sleep(4)
        attach("carte")
        app.buttons.matching(identifier: "tab-card").firstMatch.tap()
        sleep(3)
        attach("rouverte")
        let reopened = try textAtMidScreen(app)
        XCTAssertEqual(reopened.label, left.label)
        XCTAssertEqual(reopened.frame.minY, left.frame.minY, accuracy: 4)
    }

    /// Le texte que traverse le milieu de l'écran.
    private func textAtMidScreen(_ app: XCUIApplication) throws -> (label: String, frame: CGRect) {
        let root = try app.snapshot()
        let middle = root.frame.midY
        var found: [(label: String, frame: CGRect)] = []
        func look(in element: any XCUIElementSnapshot) {
            let isText = element.label.count > 20 && element.frame.width > 100
            if isText, element.frame.minY <= middle, element.frame.maxY >= middle {
                found.append((element.label, element.frame))
            }
            element.children.forEach(look)
        }
        look(in: root)
        return try XCTUnwrap(found.min { $0.frame.height < $1.frame.height }, "aucun texte au milieu de l'écran")
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
