import XCTest

/// **La lecture suit le groupe courant** (Gloire, 16/12/26) : changer de
/// groupe dans Récents, c'est reprendre l'onglet actif de ce groupe quand on
/// revient à la Bible, comme chez Safari.
///
/// Ce que l'épreuve garde : aller-retour entre les groupes et la Bible, les
/// cartes ne changent pas. Si l'ancienne lecture s'écrivait dans l'onglet
/// actif du nouveau groupe, l'intitulé d'une carte changerait. Ce que la
/// Bible montre se lit sur le film.
final class GroupReadingSyncTests: XCTestCase {
    func testSwitchingGroupsMovesTheReadingWithoutRewritingTabs() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        XCTAssertTrue(app.buttons["options-menu"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let cards = app.buttons.matching(identifier: "tab-card")
        func labels() -> [String] { cards.allElementsBoundByIndex.map { $0.label }.sorted() }
        let before = labels()
        XCTAssertGreaterThanOrEqual(before.count, 2, "il faut des cartes dans deux groupes")

        // L'onglet actif porte son repère — la voix le dit « En lecture » —,
        // et le perd en sélection, où l'or se confondrait avec le contour.
        let active = app.buttons.matching(NSPredicate(format: "identifier == 'tab-card' AND value == 'En lecture'"))
        XCTAssertGreaterThanOrEqual(active.count, 1, "aucune carte ne dit qu'elle est en lecture")
        app.buttons["options-menu"].tap()
        app.buttons["Sélectionner des onglets"].tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertEqual(active.count, 0, "le repère de lecture reste en sélection")
        app.buttons["done-selecting-button"].tap()
        sleep(2)

        let bar = app.otherElements["group-switcher"]
        let centre = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let right = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let bible = app.buttons["Bible"].firstMatch
        let recents = app.buttons["Récents"].firstMatch

        // Vers le second groupe, puis la Bible : elle montre son onglet actif.
        centre.press(forDuration: 0.25, thenDragTo: left, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(2)
        let inSecond = labels()
        bible.tap()
        sleep(4)
        recents.tap()
        sleep(3)
        XCTAssertEqual(labels(), inSecond, "aller à la Bible a réécrit une carte du second groupe")

        // Retour au premier groupe, puis la Bible : elle montre le sien.
        centre.press(forDuration: 0.25, thenDragTo: right, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(2)
        bible.tap()
        sleep(4)
        recents.tap()
        sleep(3)
        XCTAssertEqual(labels(), before, "l'aller-retour a réécrit une carte")
    }
}
