import XCTest

extension XCUIApplication {
    /// L'app, prête à être lancée **sans la demande d'autorisation des
    /// notifications**.
    ///
    /// Depuis le 10 décembre 2026, l'app la pose au premier lancement — décision
    /// de Gloire. Une alerte système couvrirait alors l'écran et avalerait les
    /// premiers touchers d'un test ; et sur un simulateur jetable, il n'y a
    /// jamais de réponse en mémoire, donc elle reviendrait à chaque passage.
    /// L'argument est lu par `SystemNotifications.shouldAskAtLaunch`.
    static func ont() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("-noNotificationPrompt")
        return app
    }

    /// **L'écran du compte, avec un verset surligné.** Sur l'iPhone, « Vous »
    /// n'est plus un onglet depuis le tiroir de Qahal (11/12/26) : l'app s'ouvre
    /// dessus par l'argument qui le désigne. Le lecteur est jetable, pour que
    /// rien ne dépende de ce qu'une autre épreuve a laissé.
    static func ontAccount() throws -> XCUIApplication {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let highlight: [String: Any] = [
            "id": UUID().uuidString, "bookId": "bereshit", "chapterId": "bereshit-1", "verse": 3,
            "color": "gold", "updatedAt": 800_000_000, "deleted": false,
        ]
        let reader: [String: Any] = ["highlights": [highlight], "preferences": ["theme": "mystique"]]
        try JSONSerialization.data(withJSONObject: reader).write(to: directory.appending(path: "lecteur.json"))

        let app = ont()
        app.launchArguments += [
            "-ongletInitial", "you", "-lecteurJetable", directory.path(),
            "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR",
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["Compte"].waitForExistence(timeout: 30), "le compte ne s'est pas ouvert")
        sleep(2)
        return app
    }

    /// Une ligne de l'écran du compte, amenée à l'écran : la liste est
    /// paresseuse, ce qui est plus bas n'existe pas encore.
    func accountRow(_ label: String) -> XCUIElement {
        let row = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        for _ in 0..<8 where !(row.exists && row.isHittable) { swipeUp(velocity: .slow) }
        return row
    }
}
