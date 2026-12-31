import XCTest

/// L'écran « Nouveautés » se ferme d'un toucher et se retrouve dans Compte
/// (#1195).
@MainActor
final class WhatsNewScreenTests: XCTestCase {
    func testShownAfterAnUpdateThenClosed() {
        // Sans l'argument de `XCUIApplication.ont()`, qui tait cet écran avec
        // la demande d'autorisation.
        let app = XCUIApplication()
        app.launchArguments = ["-last-release-seen", "1.0.0"]
        app.launch()

        let proceed = app.buttons["whats-new-continue"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 20))
        XCTAssertTrue(proceed.isHittable)
        app.swipeUp(velocity: .fast)
        app.swipeUp(velocity: .fast)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "whats-new-end"
        shot.lifetime = .keepAlways
        add(shot)

        proceed.tap()
        XCTAssertTrue(proceed.waitForNonExistence(timeout: 5))
    }
    func testReadAgainFromTheAccountTab() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "you", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 20), "l'onglet Compte ne s'est pas ouvert")
        XCTAssertFalse(app.buttons["whats-new-continue"].exists, "l'écran s'est montré pendant une épreuve")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Nouveautés'")).firstMatch
        var tries = 0
        while !row.isHittable && tries < 10 { list.swipeUp(); tries += 1 }
        XCTAssertTrue(row.isHittable, "la ligne « Nouveautés » est introuvable")
        row.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'parle grec'"))
            .firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["whats-new-continue"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "whats-new-account"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
