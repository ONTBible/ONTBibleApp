import XCTest

/// Le filtre du Lexique en gros texte : chaque choix s'atteint, en entier (#1066).
///
/// Avant, la rangée défilait quand elle ne tenait plus. Dès XXL, « Vocabulaire
/// fixé » était coupé au bord et Shemot sortait de l'écran ; à la plus grande
/// taille, on ne voyait qu'un segment et demi, sans rien qui dise qu'il y avait
/// une suite. Gloire lit en gros texte.
///
/// L'épreuve demande, pour chaque choix, un élément qui porte son libellé, que
/// l'on peut toucher, et dont le cadre tient dans la fenêtre : soit un segment
/// visible, soit une rangée de la feuille qu'ouvre la pastille repliée.
@MainActor
final class LexiconFilterLargeTextTests: XCTestCase {
    /// Les libellés français de `LexiconModel.Scope`, dans leur ordre.
    private let choices = ["Tout", "Intraduisibles", "Vocabulaire fixé", "Shemot", "Verbes", "Mots"]

    override func setUp() {
        continueAfterFailure = false
    }

    func testEveryChoiceIsReachableWholeAtXXL() {
        assertEveryChoiceReachableWhole(size: "UICTContentSizeCategoryXXL")
    }

    func testEveryChoiceIsReachableWholeAtLargestAccessibilitySize() {
        assertEveryChoiceReachableWhole(size: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    private func assertEveryChoiceReachableWhole(size: String) {
        let app = XCUIApplication.ont()
        app.launchArguments += [
            "-ongletInitial", "lexicon", "-corpusDuBundle",
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
            "-UIPreferredContentSizeCategoryName", size,
        ]
        app.launch()
        // L'écran de lancement couvre le Lexique un moment, alors que ses
        // boutons existent déjà : attendre que la barre d'onglets réponde.
        let launched = expectation(
            for: NSPredicate { _, _ in app.buttons["Lexique"].isHittable }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [launched], timeout: 40), .completed, "le Lexique ne s'affiche pas")
        // À la plus grande taille, le pavé de prononciation pousse le filtre
        // sous la barre d'onglets. Il est épinglé en tête de liste : remonter
        // la liste l'amène à l'écran.
        let window = visibleArea(of: app)
        for _ in 0..<4
        where !(isWholeOnScreen(app.buttons["Tout"], in: window)
            || isWholeOnScreen(app.buttons["Filtre"], in: window))
        {
            app.swipeUp()
        }
        attachScreenshot("filtre-\(size)")

        let hidden = choices.filter { !isWholeOnScreen(app.buttons[$0], in: window) }
        guard !hidden.isEmpty else { return }

        // Ce qui n'est pas en segment visible, la feuille des choix doit le
        // porter : la pastille repliée l'ouvre.
        let collapsed = app.buttons["Filtre"]
        XCTAssertTrue(
            isWholeOnScreen(collapsed, in: window),
            "\(hidden) ne sont pas entiers à l'écran en \(size), et rien ne les propose")
        collapsed.tap()
        // La liste de la feuille, pas celle du Lexique derrière elle. Son cadre
        // est celui qui compte : une rangée qu'il rogne n'est pas lisible.
        let sheet = app.collectionViews
            .containing(NSPredicate(format: "label == %@", choices[choices.count - 1]))
            .firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "la feuille des choix ne s'ouvre pas")
        for choice in hidden {
            let entry = sheet.buttons[choice].firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 5), "la feuille ne propose pas « \(choice) »")
            for _ in 0..<4 where !isWholeOnScreen(entry, in: sheet.frame.intersection(app.windows.firstMatch.frame)) {
                sheet.swipeUp()
            }
            attachScreenshot("feuille-\(size)-\(choice)")
            XCTAssertTrue(
                isWholeOnScreen(entry, in: sheet.frame.intersection(app.windows.firstMatch.frame)),
                "« \(choice) » n'est pas entier dans la feuille en \(size) : \(entry.frame) hors de \(sheet.frame)")
        }
    }

    /// La fenêtre, moins la barre d'onglets flottante : ce qui passe dessous
    /// existe et se dit « touchable », mais le lecteur ne le voit pas.
    private func visibleArea(of app: XCUIApplication) -> CGRect {
        var area = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch
        if tabBar.exists, tabBar.frame.minY > area.minY {
            area.size.height = tabBar.frame.minY - area.minY
        }
        return area
    }

    private func isWholeOnScreen(_ element: XCUIElement, in window: CGRect) -> Bool {
        element.exists && element.isHittable && window.contains(element.frame)
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
