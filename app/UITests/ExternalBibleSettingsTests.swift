import XCTest

/// **Choisir une Bible externe** (Gloire, 10/12/26) : dans l'onglet Toi, la
/// section « Bible externe ». Sans app choisie, l'interrupteur est éteint et
/// inerte ; YouVersion choisie et absente du simulateur, l'écran propose de
/// la télécharger.
final class ExternalBibleSettingsTests: XCTestCase {
    func testChoosingAnAppOffersItsDownloadAndUnlocksTheSwitch() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "you", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        // Un sélecteur de liste se présente comme un bouton dont l'intitulé
        // porte aussi sa valeur : « Application, Aucune ».
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Application'")).firstMatch
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 20), "l'onglet Toi ne s'est pas ouvert")
        var tries = 0
        while !picker.isHittable && tries < 8 { list.swipeUp(); tries += 1 }
        XCTAssertTrue(picker.isHittable, "la section « Bible externe » est introuvable")
        let toggle = app.switches["Ouvrir les versets absents"].firstMatch
        XCTAssertFalse(toggle.isEnabled, "l'interrupteur s'allume sans app choisie")

        picker.tap()
        let youVersion = app.buttons["YouVersion"].firstMatch
        XCTAssertTrue(youVersion.waitForExistence(timeout: 5), "YouVersion n'est pas proposée")
        youVersion.tap()
        sleep(1)
        XCTAssertTrue(toggle.isEnabled, "l'interrupteur reste inerte avec une app choisie")
        XCTAssertTrue(app.buttons["Télécharger YouVersion"].waitForExistence(timeout: 3),
                      "l'app absente n'est pas proposée au téléchargement")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)

        // Remise à l'état du départ : aucune app.
        picker.tap()
        app.buttons["Aucune"].firstMatch.tap()
    }
}
