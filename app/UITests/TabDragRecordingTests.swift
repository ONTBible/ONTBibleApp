import XCTest

/// **Glisser une carte pour la ranger, filmé** — pour le comparer image par
/// image au déplacement des onglets de Safari (#629). Une prise : le
/// simulateur se filme, le test ne fait que le geste, lentement.
final class TabDragRecordingTests: XCTestCase {
    func testDragTheFirstCardOntoTheSecond() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let window = app.windows.firstMatch
        let first = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24))
        let second = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.24))
        first.press(forDuration: 0.7, thenDragTo: second, withVelocity: 300, thenHoldForDuration: 0.4)
        sleep(1)
        // Une prise, mais pas sans filet : le geste ne doit pas emporter l'app.
        XCTAssertEqual(app.state, .runningForeground, "l'app n'est plus au premier plan après le glisser")
        XCTAssertTrue(app.buttons["tab-search-button"].exists, "Récents n'est plus à l'écran après le glisser")
        sleep(2)
    }

    /// **Le geste de Gloire** (vidéo de 22 h 57, 11/12/26) : saisir la
    /// deuxième carte par son bord droit et la porter à moitié sur la
    /// première. Le doigt ne quitte pas la case de départ ; c'est la vignette
    /// qui recouvre la voisine — et les deux cartes doivent s'échanger.
    func testCarryingACardHalfwayOverItsNeighbourSwapsThem() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let cards = app.buttons.matching(identifier: "tab-card")
        XCTAssertGreaterThanOrEqual(cards.count, 2, "il faut deux cartes")
        let firstBefore = cards.element(boundBy: 0).label
        let secondBefore = cards.element(boundBy: 1).label
        XCTAssertNotEqual(firstBefore, secondBefore, "les deux cartes ne se distinguent pas")
        let window = app.windows.firstMatch
        let grip = window.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.24))
        let halfway = window.coordinate(withNormalizedOffset: CGVector(dx: 0.56, dy: 0.24))
        grip.press(forDuration: 0.7, thenDragTo: halfway, withVelocity: 200, thenHoldForDuration: 0.5)
        sleep(2)
        XCTAssertEqual(cards.element(boundBy: 0).label, secondBefore, "la carte portée n'a pas pris la première place")
        XCTAssertEqual(cards.element(boundBy: 1).label, firstBefore, "la carte survolée n'a pas cédé sa place")
    }

    /// **Lâcher sans avoir rien échangé** (vidéo de Gloire, 23 h 09) : la carte
    /// soulevée, à peine déplacée, revient à sa case. Rien ne change de place —
    /// et, au film, la vraie carte ne doit pas se montrer sous la vignette
    /// qui rentre.
    func testLettingGoWithoutSwappingBringsTheCardBack() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let cards = app.buttons.matching(identifier: "tab-card")
        let firstBefore = cards.element(boundBy: 0).label
        let secondBefore = cards.element(boundBy: 1).label
        let window = app.windows.firstMatch
        // Vers le haut : loin du menu de l'appui long, qui s'ouvre sous la
        // carte — y glisser, c'est y choisir une entrée, pas emporter la
        // carte. Assez loin pour que le système lance le glisser (une
        // centaine de points sur le simulateur), sans approcher d'une autre
        // case.
        let grip = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.30))
        let nearby = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.15))
        grip.press(forDuration: 0.7, thenDragTo: nearby, withVelocity: 250, thenHoldForDuration: 0.3)
        sleep(2)
        XCTAssertEqual(cards.element(boundBy: 0).label, firstBefore, "la première carte a bougé")
        XCTAssertEqual(cards.element(boundBy: 1).label, secondBefore, "la carte lâchée n'est pas revenue à sa case")
    }

    /// La carte est logée dans une vue UIKit pour son menu et son glisser :
    /// un toucher doit toujours l'ouvrir.
    func testTappingACardStillOpensIt() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        let select = app.buttons["tab-search-button"]
        XCTAssertTrue(select.waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24)).tap()
        // Récents s'efface derrière la lecture : son bouton n'est plus là.
        var hasOpened = false
        for _ in 0..<25 where !hasOpened {
            if select.exists { usleep(200_000) } else { hasOpened = true }
        }
        XCTAssertTrue(hasOpened, "le toucher n'a pas ouvert la carte")
    }

    /// Deux glissers enchaînés : reprendre une carte aussitôt après en avoir
    /// posé une ne doit pas donner un geste mort.
    func testTwoDragsInARow() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let window = app.windows.firstMatch
        let first = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.24))
        let second = window.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.24))
        first.press(forDuration: 0.6, thenDragTo: second, withVelocity: 400, thenHoldForDuration: 0.1)
        first.press(forDuration: 0.6, thenDragTo: second, withVelocity: 400, thenHoldForDuration: 0.1)
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// **Porter une carte au bord fait défiler la grille** (Gloire, 16/12/26),
    /// comme dans toute liste d'iPhone. Une carte tenue trois secondes au bas
    /// de l'écran fait descendre la grille : le titre du groupe en sort, et la
    /// carte est toujours là.
    ///
    /// La carte saisie est celle de la **deuxième rangée** : le menu d'une
    /// carte du haut s'ouvre sous elle, et un doigt qui descend y choisissait
    /// une entrée — « Fermer l'onglet » — au lieu d'emporter la carte. Il faut
    /// aussi une grille plus haute que l'écran : une dizaine de cartes au
    /// groupe principal du simulateur.
    func testHoldingACardAtTheBottomEdgeScrollsTheGrid() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-search-button"].waitForExistence(timeout: 20), "Récents ne s'est pas ouvert")
        sleep(5)
        let title = app.staticTexts.matching(identifier: "group-title").firstMatch
        XCTAssertTrue(title.isHittable, "le titre du groupe n'est pas visible au départ")
        let cards = app.buttons.matching(identifier: "tab-card")
        let held = cards.element(boundBy: 2).label
        let window = app.windows.firstMatch
        let secondRow = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.62))
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.86))
        secondRow.press(forDuration: 0.7, thenDragTo: bottom, withVelocity: 300, thenHoldForDuration: 3)
        sleep(2)
        XCTAssertFalse(title.isHittable, "la grille n'a pas défilé : le titre est toujours à l'écran")
        let stillThere = app.buttons.matching(NSPredicate(format: "identifier == 'tab-card' AND label == %@", held))
        XCTAssertTrue(stillThere.firstMatch.exists, "la carte portée a disparu")
    }
}
