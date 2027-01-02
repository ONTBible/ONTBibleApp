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

    /// La fiche défile sous le doigt, d'où qu'il parte (Gloire, 1/01/27 :
    /// « le scroll d'une fiche ne marche plus »).
    func testTheSheetScrollsFromAnywhere() {
        let app = XCUIApplication.ont()
        app.launchArguments += [
            "-ongletInitial", "lexicon", "-corpusDuBundle", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
        ]
        app.launch()
        let rows = app.buttons.matching(identifier: "lexicon-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 40))
        sleep(7)
        rows.allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 8))
        sleep(2)
        attach(app, "ouverture")

        let passage = app.buttons.matching(identifier: "sheet-passage").firstMatch
        var drags = 0
        while !(passage.exists && passage.isHittable), drags < 12 {
            drag(app, from: 0.75, to: 0.45)
            drags += 1
        }
        attach(app, "apres-\(drags)-glissements")
        XCTAssertTrue(passage.exists && passage.isHittable, "parti du texte, le doigt ne fait pas défiler")

        app.swipeUp(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        while !(passage.exists && passage.isHittable), drags < 24 {
            drag(app, from: 0.75, to: 0.45)
            drags += 1
        }

        let before = passage.frame.minY
        let finger = passage.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        finger.press(
            forDuration: 0.02, thenDragTo: finger.withOffset(CGVector(dx: 0, dy: -160)), withVelocity: .slow,
            thenHoldForDuration: 0.2)
        sleep(1)
        attach(app, "depuis-un-passage")
        let after = passage.exists ? passage.frame.minY : -.infinity
        XCTAssertLessThan(after, before - 60, "parti d'un passage, le doigt ne fait pas défiler")

        // Et le passage touché s'ouvre à son verset.
        let last = app.buttons.matching(identifier: "sheet-passage").allElementsBoundByIndex.last { $0.isHittable }
        let name = String(last?.label.prefix(20) ?? "")
        last?.tap()
        XCTAssertTrue(app.buttons["Fermer"].waitForNonExistence(timeout: 6))
        sleep(4)
        attach(app, "arrivee-\(name)")
    }

    private func drag(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start)).press(
            forDuration: 0.02, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)),
            withVelocity: .default, thenHoldForDuration: 0.1)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
