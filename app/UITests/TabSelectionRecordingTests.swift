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
        let select = app.buttons["select-tabs-button"]
        XCTAssertTrue(select.waitForExistence(timeout: 20), "le bouton de sélection est introuvable")
        sleep(5)
        select.tap()
        let done = app.buttons["done-selecting-button"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "la sélection ne s'est pas ouverte")
        sleep(3)
        XCTAssertEqual(app.searchFields.count, 0, "le champ de recherche du système est revenu en sélection")
        done.tap()
        XCTAssertTrue(select.waitForExistence(timeout: 5), "la sélection ne s'est pas refermée")
        sleep(3)
    }
}
