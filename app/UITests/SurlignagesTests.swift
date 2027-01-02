import XCTest

/// La page des surlignages, telle qu'elle s'affiche.
///
/// Aucune route d'URL ne mène à un onglet — `ont://` ne connaît que les
/// passages, les termes et les partages. On y va donc comme le lecteur : en
/// touchant.
@MainActor
final class SurlignagesTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = try XCUIApplication.ontAccount()
    }

    func testLaPageMontreCeQuiAEteMarque() {
        let entree = app.accountRow("Surlignages")
        XCTAssertTrue(
            entree.waitForExistence(timeout: 5),
            "l'entrée « Surlignages » manque à l'onglet Vous — à l'écran : "
                + "\(Array(app.descendants(matching: .any).allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty }.prefix(30)))")
        entree.tap()
        Thread.sleep(forTimeInterval: 2)

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "mes-surlignages"
        vue.lifetime = .keepAlways
        add(vue)

        // Le livre en en-tête, et un verset marqué dessous.
        XCTAssertTrue(
            app.staticTexts["Bə-řéʾshīth"].waitForExistence(timeout: 5),
            "le livre ne fait pas d'en-tête — à l'écran : "
                + "\(Array(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(25)))")
    }
}
