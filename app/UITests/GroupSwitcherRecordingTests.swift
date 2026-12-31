import XCTest

/// **Le geste de la barre des groupes, filmé** — pour le comparer image par
/// image à celui de Safari (#629). Le simulateur se filme pendant ce test
/// (`simctl io recordVideo`) ; le test ne fait que le geste, lentement, comme
/// le doigt de la vidéo de référence. Il ne vérifie rien : c'est une prise.
final class GroupSwitcherRecordingTests: XCTestCase {
    func testDragAcrossTheGroups() {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "recents"]
        app.launch()
        let capsule = app.descendants(matching: .any)["group-switcher"]
        XCTAssertTrue(capsule.waitForExistence(timeout: 20), "la barre des groupes est introuvable")
        // Le premier lancement analyse le corpus : on laisse l'app se poser.
        sleep(5)
        let start = capsule.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        // Vers la gauche : le défilement est inversé, la sélection recule.
        let left = capsule.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5))
        start.press(forDuration: 0.25, thenDragTo: left, withVelocity: 180, thenHoldForDuration: 0.4)
        // Les trois temps du lâcher durent ~2 s : on les laisse finir.
        sleep(4)
        let right = capsule.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        start.press(forDuration: 0.25, thenDragTo: right, withVelocity: 180, thenHoldForDuration: 0.4)
        sleep(4)
    }
}
