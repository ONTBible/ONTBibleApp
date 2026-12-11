import XCTest

/// **Entrer en sélection et en sortir, filmé** (#629). La barre du système
/// revenait à l'entrée, avec le champ de recherche que Récents n'a plus : la
/// page sautait sous deux titres. Une prise, comme les autres — le simulateur
/// se filme, le test ne fait que les gestes — avec une seule vérification :
/// aucun champ de recherche du système n'apparaît en sélection.
final class TabSelectionRecordingTests: XCTestCase {
    func testEnterAndLeaveSelection() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        let select = app.buttons["options-menu"]
        XCTAssertTrue(select.waitForExistence(timeout: 20), "le menu de Récents est introuvable")
        sleep(5)
        // « Sélectionner » est dans le menu « … », comme chez Safari.
        select.tap()
        let entry = app.buttons["Sélectionner des onglets"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Sélectionner des onglets » n'est pas dans le menu")
        entry.tap()
        let done = app.buttons["done-selecting-button"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "la sélection ne s'est pas ouverte")
        sleep(3)
        XCTAssertEqual(app.searchFields.count, 0, "le champ de recherche du système est revenu en sélection")
        // Une carte choisie : son contour, sa coche, le compte sur le titre.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.30)).tap()
        XCTAssertTrue(app.staticTexts["selection-count"].waitForExistence(timeout: 5), "le compte n'apparaît pas")
        sleep(2)
        done.tap()
        XCTAssertTrue(select.waitForExistence(timeout: 5), "la sélection ne s'est pas refermée")
        sleep(3)
    }
}
