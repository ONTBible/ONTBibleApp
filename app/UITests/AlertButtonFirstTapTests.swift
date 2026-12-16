import XCTest

/// **Le premier toucher sur un bouton d'alerte compte** (Gloire, 15/12/26) :
/// dans « Nouveau groupe », clavier ouvert, toucher « Créer » ne faisait que
/// ranger le clavier — il fallait toucher deux fois. Le geste de la fenêtre
/// qui range le clavier (`ontKeyboardDismissal`) prenait le toucher de
/// l'alerte.
///
/// L'épreuve touche « Annuler » plutôt que « Créer » : même alerte, même
/// clavier, et rien n'est créé sur le simulateur.
final class AlertButtonFirstTapTests: XCTestCase {
    func testOneTapOnAnAlertButtonIsEnough() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        XCTAssertTrue(app.buttons["options-menu"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        // Ton chemin : « … » › « Gérer les groupes » › « Nouveau groupe vide ».
        // Pas l'appui long d'une carte : tant que son menu est ouvert, l'app
        // n'est jamais au repos, et chaque geste attendait 60 s.
        app.buttons["options-menu"].tap()
        let manage = app.buttons["Gérer les groupes"]
        XCTAssertTrue(manage.waitForExistence(timeout: 5), "« Gérer les groupes » n'est pas dans le menu")
        manage.tap()
        let newGroup = app.buttons["Nouveau groupe vide"]
        XCTAssertTrue(newGroup.waitForExistence(timeout: 5), "« Nouveau groupe vide » est introuvable")
        newGroup.tap()

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "l'alerte « Nouveau groupe » ne s'est pas ouverte")
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText("Essai")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "le clavier n'est pas ouvert")

        alert.buttons["Annuler"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: alert)
        XCTAssertEqual(
            XCTWaiter().wait(for: [gone], timeout: 3), .completed,
            "un toucher n'a pas suffi : l'alerte est restée ouverte")
    }
}
