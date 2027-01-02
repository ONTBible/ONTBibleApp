import XCTest

/// **Ce qui ne se voit pas se dit** (#1351) : copier, déplacer vers un autre
/// groupe, écrire une note. Et ce qui part se défait.
@MainActor
final class BriefMessagesTests: XCTestCase {
    func testMovingACardSaysWhereAndComesBack() throws {
        let app = try XCUIApplication.ontRecentsWithTwoGroups()
        let card = app.buttons.matching(identifier: "tab-card").firstMatch
        card.press(forDuration: 1.2)
        app.buttons["Déplacer vers"].firstMatch.tap()
        app.buttons["Second"].firstMatch.tap()

        expectMessage("Déplacé vers Second", in: app)
        app.buttons["brief-message-undo"].tap()
        sleep(2)
        keep(app.screenshot(), named: "défait")
        XCTAssertTrue(card.isHittable, "la carte n'est pas revenue dans son groupe")
    }

    func testCopyingAReferenceSaysSo() throws {
        let app = try XCUIApplication.ontRecentsWithTabs()
        app.buttons.matching(identifier: "tab-card").firstMatch.press(forDuration: 1.2)
        app.buttons["Copier la référence"].firstMatch.tap()
        expectMessage("Copié", in: app)
    }

    func testWritingANoteSaysSo() throws {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        app.open(URL(string: "ont://read/bereshit/bereshit-17")!)
        // L'ouverture animée couvre la page, et avale les touchers.
        sleep(10)
        app.swipeUp()
        sleep(2)
        let write = app.buttons["Noter"].firstMatch
        for height in [0.45, 0.35, 0.55] where !write.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)).tap()
            _ = write.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(write.exists, "« Noter » est introuvable")
        write.tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("un mot \(Int.random(in: 1...9999))")
        app.buttons["Enregistrer"].tap()
        expectMessage("Note enregistrée", in: app)
    }

    private func expectMessage(_ text: String, in app: XCUIApplication) {
        let message = app.staticTexts[text]
        XCTAssertTrue(message.waitForExistence(timeout: 4), "« \(text) » ne s'est pas dit")
        keep(app.screenshot(), named: text)
    }

    private func keep(_ screenshot: XCUIScreenshot, named name: String) {
        let shot = XCTAttachment(screenshot: screenshot)
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
