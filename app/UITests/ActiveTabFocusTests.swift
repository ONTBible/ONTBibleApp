import XCTest

/// **« Mettre en lecture » déplace le repère de l'onglet actif** (Gloire,
/// 16/12/26). Filmée : le liseré doit glisser de l'ancienne carte à la
/// nouvelle. Vérifié ici : la carte choisie devient « En lecture ».
final class ActiveTabFocusTests: XCTestCase {
    func testSettingACardAsReadingMovesTheMark() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        XCTAssertTrue(app.buttons["options-menu"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(4)
        let cards = app.buttons.matching(identifier: "tab-card")
        // La première carte qui n'est pas en lecture.
        let target = (0..<min(cards.count, 4)).map { cards.element(boundBy: $0) }
            .first { ($0.value as? String) != "En lecture" }
        let card = try? XCTUnwrap(target, "toutes les cartes sont en lecture")
        guard let card else { return }
        card.press(forDuration: 1.0)
        let entry = app.buttons["Mettre en lecture"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Mettre en lecture » manque au menu de la carte")
        entry.tap()
        sleep(2)
        XCTAssertEqual(card.value as? String, "En lecture", "la carte choisie n'est pas passée en lecture")
    }
}
