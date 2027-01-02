import XCTest

/// Ce qui se presse répond, et se laisse toujours défiler.
@MainActor
final class FluidPressTests: XCTestCase {
    func testRowsGiveWayUnderAFingerThatStaysNotUnderOneThatScrolls() {
        let app = XCUIApplication.ont()
        app.launch()
        Thread.sleep(forTimeInterval: 7)
        app.buttons["Lexique"].firstMatch.tap()
        let rows = app.buttons.matching(identifier: "lexicon-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 30))

        let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.6))
        middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -220)))
        Thread.sleep(forTimeInterval: 1)
        guard let row = rows.allElementsBoundByIndex.first(where: { $0.frame.minY > 400 && $0.isHittable }) else {
            return XCTFail("un défilement a ouvert une fiche")
        }

        // Long, bref : les deux ouvrent, et le film montre les deux.
        for duration in [0.7, 0.03] {
            row.press(forDuration: duration)
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertFalse(row.isHittable, "la ligne pressée \(duration) s n'a pas ouvert sa fiche")
            let back = app.navigationBars.buttons.firstMatch
            if back.exists, back.isHittable { back.tap() } else { app.swipeDown(velocity: .fast) }
            Thread.sleep(forTimeInterval: 1.5)
        }
    }
}
