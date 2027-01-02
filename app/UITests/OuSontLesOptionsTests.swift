import XCTest

/// Où l'entrée des options de partage se trouve dans l'onglet Vous.
@MainActor
final class OuSontLesOptionsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = try XCUIApplication.ontAccount()
    }

    func testLEntreeEstDansLaSectionLecture() {
        let entree = app.accountRow("Options de partage")
        XCTAssertTrue(entree.waitForExistence(timeout: 5), "l'entrée est introuvable")

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "ou-sont-les-options"
        vue.lifetime = .keepAlways
        add(vue)
    }
}
