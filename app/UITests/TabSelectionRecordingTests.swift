import XCTest

/// **Entrer en sélection et en sortir, filmé** (#629). La barre du système
/// revenait à l'entrée, avec le champ de recherche que Récents n'a plus : la
/// page sautait sous deux titres. Une prise, comme les autres — le simulateur
/// se filme, le test ne fait que les gestes — avec une seule vérification :
/// aucun champ de recherche du système n'apparaît en sélection.
final class TabSelectionRecordingTests: XCTestCase {
    func testEnterAndLeaveSelection() throws {
        let app = try XCUIApplication.ontRecentsWithTabs()
        let select = app.buttons["options-menu"]
        XCTAssertTrue(select.waitForExistence(timeout: 20), "le menu de Récents est introuvable")
        sleep(5)
        // « Sélectionner » est dans le menu « … », comme chez Safari.
        select.tap()
        let entry = app.buttons["Sélectionner des lectures"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Sélectionner des lectures » n'est pas dans le menu")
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

    /// **Une sélection sur deux groupes** (Gloire, 15/12/26) : choisir une
    /// carte, changer de groupe par la barre, en choisir une autre, revenir —
    /// rien ne s'est perdu en route, le compte dit deux.
    ///
    /// Il faut au simulateur deux groupes qui ont chacun une carte. Le
    /// français est imposé : les libellés lus ici ne doivent pas dépendre de
    /// la langue du simulateur.
    func testSelectionSurvivesSwitchingGroups() throws {
        let app = try XCUIApplication.ontRecentsWithTwoGroups()
        let options = app.buttons["options-menu"]
        XCTAssertTrue(options.waitForExistence(timeout: 20), "le menu de Récents est introuvable")
        sleep(5)
        options.tap()
        let entry = app.buttons["Sélectionner des lectures"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "« Sélectionner des lectures » n'est pas dans le menu")
        entry.tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5), "la sélection ne s'est pas ouverte")
        sleep(2)

        let window = app.windows.firstMatch
        let firstCard = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.30))
        let count = app.staticTexts["selection-count"]
        firstCard.tap()
        XCTAssertTrue(count.waitForExistence(timeout: 5), "le compte n'apparaît pas")
        XCTAssertEqual(count.label, "Sélection : 1")

        // Vers le groupe suivant, par la barre — le geste de Safari.
        let bar = app.otherElements["group-switcher"]
        XCTAssertTrue(bar.exists, "la barre des groupes est introuvable")
        let centre = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let right = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        centre.press(forDuration: 0.25, thenDragTo: left, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(2)
        XCTAssertTrue(app.buttons["done-selecting-button"].exists, "changer de groupe a refermé la sélection")
        XCTAssertTrue(count.waitForExistence(timeout: 5), "le compte a disparu en changeant de groupe")
        XCTAssertEqual(count.label, "Sélection : 1", "la carte choisie dans l'autre groupe a été perdue")

        firstCard.tap()
        sleep(1)
        XCTAssertEqual(count.label, "Sélection : 2", "le second groupe n'a pas de carte, ou elle ne s'est pas ajoutée")

        // Retour au premier groupe : sa carte est toujours choisie.
        centre.press(forDuration: 0.25, thenDragTo: right, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(2)
        XCTAssertEqual(count.label, "Sélection : 2", "la sélection s'est perdue au retour")
        // The card on screen, not the first in the tree: each group is a page,
        // and a group to the left keeps its cards off screen.
        let shown = app.buttons.matching(identifier: "tab-card").allElementsBoundByIndex
            .first { $0.frame.minX >= 0 }
        XCTAssertTrue(shown?.isSelected == true, "la carte du premier groupe n'est plus choisie")

        app.buttons["done-selecting-button"].tap()
        sleep(2)
    }

    /// **L'appui long sur la capsule des groupes, comme chez Safari** (Gloire,
    /// 16/12/26) : son menu propose de sélectionner des onglets, et le choix
    /// ouvre la sélection.
    func testLongPressingTheGroupBarOffersSafarisMenu() throws {
        let app = try XCUIApplication.ontRecentsWithTabs()
        let bar = app.otherElements["group-switcher"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "la barre des groupes est introuvable")
        sleep(4)
        bar.press(forDuration: 1.2)
        for entry in ["Gérer les groupes", "Sélectionner des lectures", "Copier les références"] {
            XCTAssertTrue(app.buttons[entry].waitForExistence(timeout: 5), "« \(entry) » manque au menu de la capsule")
        }
        app.buttons["Sélectionner des lectures"].tap()
        XCTAssertTrue(app.buttons["done-selecting-button"].waitForExistence(timeout: 5), "la sélection ne s'est pas ouverte")
        app.buttons["done-selecting-button"].tap()
    }

    /// À l'appui long, la pastille grossit seule : la barre, elle, ne bouge
    /// pas (#1324). Et un simple toucher ouvre toujours « Gérer les groupes ».
    /// **Chaque appui long compte**, pas un sur deux (Gloire, 1/01/27) : le
    /// doigt levé à peine le menu sorti, ou bien après, ou le menu refermé en
    /// choisissant une entrée.
    func testEveryLongPressOpensTheMenu() throws {
        let app = try XCUIApplication.ontRecents(groups: [
            ("", XCUIApplication.chaptersForTabs), ("Matin", [XCUIApplication.chaptersForTabs[1]]),
        ])
        let bar = app.descendants(matching: .any)["group-switcher"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        let lens = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        var missed: [Int] = []
        for (rank, duration) in [0.6, 0.6, 0.8, 1.5, 0.6, 2.5, 0.7, 0.7].enumerated() {
            lens.press(forDuration: duration)
            let entry = app.buttons["Copier les références"]
            guard entry.waitForExistence(timeout: 2) else {
                missed.append(rank + 1)
                continue
            }
            if rank.isMultiple(of: 2) { outside.tap() } else { entry.tap() }
            XCTAssertTrue(entry.waitForNonExistence(timeout: 3), "le menu ne se ferme pas")
        }
        XCTAssertEqual(missed, [], "ces appuis longs n'ont rien ouvert")
    }

    func testLongPressingTheLensLeavesTheBarInPlace() throws {
        let app = try XCUIApplication.ontRecents(groups: [
            ("", XCUIApplication.chaptersForTabs), ("Matin", [XCUIApplication.chaptersForTabs[1]]),
        ])
        let bar = app.otherElements["group-switcher"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        let place = bar.frame
        // Le nom choisi est à gauche de la barre quand d'autres le suivent.
        let lens = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        lens.press(forDuration: 1.5)
        XCTAssertTrue(app.buttons["Copier les références"].waitForExistence(timeout: 5), "le menu n'est pas là")
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "menu de la pastille"
        image.lifetime = .keepAlways
        add(image)
        XCTAssertEqual(bar.frame, place, "la barre a bougé")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        sleep(2)
        // Le menu se rouvre, et le doigt levé ne compte pas pour un toucher.
        lens.press(forDuration: 1.5)
        XCTAssertTrue(app.buttons["Copier les références"].waitForExistence(timeout: 5), "le menu ne se rouvre pas")
        XCTAssertFalse(app.staticTexts["Groupes"].exists, "l'appui long a compté pour un toucher")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        sleep(2)
        lens.tap()
        XCTAssertTrue(app.staticTexts["Groupes"].waitForExistence(timeout: 5), "un toucher n'ouvre plus la liste")
    }
}
