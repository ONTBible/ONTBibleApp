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
}
