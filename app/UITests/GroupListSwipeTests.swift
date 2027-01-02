import XCTest

/// **Balayer un groupe dans la liste** propose « Renommer » à côté de
/// « Supprimer », comme Safari (#1319).
final class GroupListSwipeTests: XCTestCase {
    func testSwipingAGroupOffersRename() throws {
        let app = try XCUIApplication.ontRecentsWithTwoGroups()
        let options = app.buttons["options-menu"]
        XCTAssertTrue(options.waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        options.tap()
        let manage = app.buttons["Gérer les groupes"]
        XCTAssertTrue(manage.waitForExistence(timeout: 5), "« Gérer les groupes » n'est pas dans le menu")
        manage.tap()

        let row = app.cells.containing(.staticText, identifier: "Second").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "le second groupe n'est pas dans la liste")
        // À mi-course : un balayage entier supprime.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).press(
            forDuration: 0.05, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)),
            withVelocity: 300, thenHoldForDuration: 0.2)
        let rename = app.buttons["Renommer"]
        XCTAssertTrue(rename.waitForExistence(timeout: 3), "« Renommer » n'est pas proposé")
        XCTAssertTrue(app.buttons["Supprimer"].exists, "« Supprimer » a disparu")
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "ligne balayée"
        image.lifetime = .keepAlways
        add(image)
        rename.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "l'alerte ne s'est pas ouverte")
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText(" nom")
        alert.buttons["Renommer"].tap()
        XCTAssertTrue(app.staticTexts["Second nom"].waitForExistence(timeout: 5), "le nom n'a pas changé")
    }
}
