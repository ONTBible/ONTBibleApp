import XCTest

/// **Une carte qui s'ouvre, filmée** (#1272) : la page doit arriver déjà posée
/// sur son verset. Une prise : le simulateur se filme, le test fait le geste,
/// sur une carte lue bien plus bas que le début — c'est là que ça sautait.
final class CardOpeningRecordingTests: XCTestCase {
    func testOpenACardReadFarDown() {
        let app = XCUIApplication.ontRecentsWithTabs(
            arguments: ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"])
        sleep(2)
        let card = app.buttons.matching(identifier: "tab-card").element(boundBy: 0)
        card.tap()
        sleep(2)
        app.swipeUp()
        app.swipeUp()
        sleep(2)
        let recents = app.tabBars.buttons.element(boundBy: 2)
        if !recents.isHittable { app.swipeDown(velocity: .slow) }
        recents.tap()
        sleep(3)
        for _ in 0..<2 {
            app.buttons.matching(identifier: "tab-card").element(boundBy: 0).tap()
            sleep(3)
            app.tabBars.buttons.element(boundBy: 2).tap()
            sleep(3)
        }
        XCTAssertEqual(app.state, .runningForeground)
    }
}
