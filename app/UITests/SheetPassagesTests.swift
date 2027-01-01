import XCTest

/// Les passages d'une fiche se lisent comme des résultats de recherche, et se
/// touchent comme eux (Gloire, 1/01/27).
@MainActor
final class SheetPassagesTests: XCTestCase {
    func testAPassageOpensTheTextAndClosesTheSheet() {
        let app = XCUIApplication.ont()
        app.launchArguments += [
            "-ongletInitial", "lexicon", "-corpusDuBundle", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
        ]
        app.launch()
        let rows = app.buttons.matching(identifier: "lexicon-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 40))
        sleep(7)
        let row = rows.allElementsBoundByIndex.first { $0.isHittable }
        row?.tap()

        let passage = app.buttons.matching(identifier: "sheet-passage").firstMatch
        for _ in 0..<8 where !(passage.exists && passage.isHittable) { app.swipeUp() }
        XCTAssertTrue(passage.isHittable, "aucun passage dans la fiche")
        app.swipeUp()
        attach(app, "passages")
        XCTAssertFalse(passage.label.contains("bereshit"), "l'identifiant du livre se voit : \(passage.label)")
        let shown = app.buttons.matching(identifier: "sheet-passage").allElementsBoundByIndex
            .first { $0.isHittable }
        shown?.tap()

        XCTAssertTrue(
            app.buttons["Fermer"].waitForNonExistence(timeout: 6), "la fiche couvre encore le texte")
        XCTAssertTrue(app.buttons["Bible"].isSelected, "le passage ne s'est pas ouvert")
        sleep(2)
        attach(app, "texte")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
