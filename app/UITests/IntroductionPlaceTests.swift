import XCTest

/// Une introduction se rouvre là où on l'a laissée (#1274) : elle n'a pas de
/// versets, et sa place se perdait.
final class IntroductionPlaceTests: XCTestCase {
    func testAnIntroductionReopensWhereItWasLeft() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "bible", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        app.open(URL(string: "ont://read/bereshit/bereshit-0-intro")!)
        let firstLine = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Feuille d'introduction")).firstMatch
        // L'ouverture animée couvre la page : elle existe avant de répondre.
        let isReachable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: firstLine)
        wait(for: [isReachable], timeout: 30)

        app.swipeUp()
        app.swipeUp()
        sleep(2)
        XCTAssertFalse(firstLine.exists && firstLine.isHittable, "la page n'a pas défilé")

        app.tabBars.buttons.element(boundBy: 2).tap()
        sleep(4)
        attach("carte")
        app.buttons.matching(identifier: "tab-card").firstMatch.tap()
        sleep(3)
        attach("rouverte")
        XCTAssertFalse(firstLine.exists && firstLine.isHittable, "l'introduction est revenue à son début")
    }

    private func attach(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
