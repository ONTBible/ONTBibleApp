import Vision
import XCTest

/// Le titre d'un hero ne se coupe jamais à l'intérieur d'un mot (#1067).
///
/// À la plus grande taille, la colonne du titre devenait plus étroite que son
/// mot le plus long, et le texte se cassait au caractère : « Comme / nt ça se
/// / pro- / nonce », « Pro- / nounced ».
///
/// L'épreuve photographie le titre rendu et le lit par reconnaissance de
/// texte, ligne par ligne : recollées, les lignes doivent redonner les mots du
/// titre. Une césure avec trait d'union est admise ; un mot coupé sans, non.
/// Elle ne dépend pas de la façon dont le hero s'y prend.
///
/// Les langues sans espace entre les mots (japonais, chinois) passent à la
/// ligne entre deux signes quelconques, par nature : elles n'ont rien à
/// éprouver ici. L'hébreu l'est si la reconnaissance du système le lit.
@MainActor
final class HeroWholeWordsTests: XCTestCase {
    /// Le titre du pavé de prononciation au plus grand texte — sa forme
    /// courte (#1119) —, tel que le catalogue le traduit.
    private let titles: [(language: String, title: String)] = [
        ("fr", "Prononciation"),
        ("en", "Pronunciation"),
        ("de", "Aussprache"),
        ("es", "Pronunciación"),
        ("he", "הגייה"),
    ]

    override func setUp() {
        continueAfterFailure = true
    }

    func testPronunciationTitleKeepsWholeWordsAtLargestSize() throws {
        for (language, title) in titles {
            let supported = try VNRecognizeTextRequest().supportedRecognitionLanguages()
            guard supported.contains(where: { $0.hasPrefix(language) }) else { continue }

            let app = XCUIApplication.ont()
            app.launchArguments += [
                "-ongletInitial", "lexicon", "-corpusDuBundle",
                "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
            app.launch()
            // L'écran de lancement couvre le titre un moment, alors qu'il
            // existe déjà : attendre que la barre d'onglets réponde.
            let tab = app.tabBars.buttons.firstMatch
            expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: tab)
            waitForExpectations(timeout: 40)
            let label = app.staticTexts[title].firstMatch
            XCTAssertTrue(label.waitForExistence(timeout: 40), "\(language) : le titre « \(title) » n'apparaît pas")
            guard label.exists else { continue }

            let shot = try screenshotOnceReadable(label, language: language)
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "titre-\(language)"
            attachment.lifetime = .keepAlways
            add(attachment)

            let lines = try recognizedLines(in: shot.image, language: language)
            XCTAssertFalse(lines.isEmpty, "\(language) : rien n'a été lu sur la capture du titre")
            // Recoller les lignes : un espace entre deux lignes, sauf après un
            // trait d'union, qui est une césure dite. Un mot coupé sans trait
            // d'union se recolle alors en deux morceaux, et la suite des mots
            // ne redonne plus le titre.
            var rebuilt = ""
            for line in lines {
                if rebuilt.hasSuffix("-") {
                    rebuilt.removeLast()
                    rebuilt += line
                } else {
                    rebuilt += (rebuilt.isEmpty ? "" : " ") + line
                }
            }
            let expected = title.split(separator: " ").map { normalized(String($0)) }
            let read = rebuilt.split(separator: " ").map { normalized(String($0)) }
            XCTAssertEqual(
                read, expected,
                "\(language) : un mot de « \(title) » est coupé sans trait d'union (lu, ligne par ligne : \(lines))")
            app.terminate()
        }
    }

    /// Le filtre et un mot du lexique tiennent au-dessus de la barre d'onglets,
    /// sans défiler (#1119).
    func testAWordIsVisibleWithoutScrollingAtLargestSize() throws {
        for (language, _) in titles {
            let app = XCUIApplication.ont()
            app.launchArguments += [
                "-ongletInitial", "lexicon", "-corpusDuBundle",
                "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
            app.launch()
            let row = app.buttons["lexicon-row"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 60), "\(language) : aucune rangée")
            _ = try screenshotOnceReadable(row, language: language)
            let tabBar = app.tabBars.firstMatch
            XCTAssertLessThan(row.frame.maxY, tabBar.frame.minY, "\(language) : le premier mot passe sous la barre d'onglets")
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = "lexique-\(language)"
            attachment.lifetime = .keepAlways
            add(attachment)
            app.terminate()
        }
    }

    /// L'écran de lancement couvre l'app un moment, alors que ses éléments
    /// existent déjà et se disent touchables : photographier jusqu'à ce que du
    /// texte se lise, sans quoi l'épreuve regarde la montagne.
    private func screenshotOnceReadable(_ element: XCUIElement, language: String) throws -> XCUIScreenshot {
        var shot = element.screenshot()
        for _ in 0..<20 where try recognizedLines(in: shot.image, language: language).isEmpty {
            sleep(1)
            shot = element.screenshot()
        }
        return shot
    }

    /// Les lignes lues, de haut en bas.
    private func recognizedLines(in image: UIImage, language: String) throws -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = [language]
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
        return (request.results ?? [])
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { $0.topCandidates(1).first?.string }
    }

    /// Sans casse, sans ponctuation ni apostrophe typographique : la lecture
    /// rend « It's » ou « It’s », « Cómo » ou « Como » selon les jours.
    private func normalized(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .punctuationCharacters.subtracting(CharacterSet(charactersIn: "-'")))
    }
}
