import XCTest

/// **Le haut d'une unité : le nom du livre, puis son numéro en grand**
/// (Gloire, 16/12/26). La voix doit lire l'en-tête d'un seul tenant —
/// « Genèse 2 » —, comme un titre, et non le nom puis un nombre isolé.
final class ChapterHeaderTests: XCTestCase {
    func testTheHeaderReadsAsOneTitle() throws {
        let app = XCUIApplication.ont()
        app.launchArguments += ["-ongletInitial", "bible", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        sleep(6)
        let unit = ProcessInfo.processInfo.environment["ONT_UNIT"] ?? "bereshit/bereshit-4"
        app.open(try XCTUnwrap(URL(string: "ont://read/\(unit)")))
        sleep(5)
        if let path = ProcessInfo.processInfo.environment["ONT_CAPTURE"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: path))
            // Une seconde capture, le texte défilé sous les boutons.
            app.swipeUp()
            sleep(2)
            try? app.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: path.replacingOccurrences(of: ".png", with: "-defile.png")))
            app.swipeDown()
            sleep(2)
        }
        let header = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES %@", "^[^0-9]+ [0-9]+$")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 10), "l'en-tête ne se lit pas « Livre N »")
    }
}
