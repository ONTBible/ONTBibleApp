import Foundation
import ONTKit
import Testing
@testable import ONTDesignSystem

/// Les titres qui reviennent dans les fiches suivent la langue de l'app (#1255).
@Suite struct EntryHeadingTests {
    private func bundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    @Test("un titre qui revient se lit dans la langue de l'app")
    func recurringHeadingIsTranslated() throws {
        #expect(EntryHeading.localized([.text("Prononciation")], bundle: try bundle("en")) == [.text("Pronunciation")])
        #expect(EntryHeading.localized([.text("D’où nous le savons")], bundle: try bundle("en")) == [.text("How we know")])
    }

    @Test("aucun titre de la liste ne manque de traduction", arguments: ["en", "de", "es", "he", "ja", "zh-Hans"])
    func everyHeadingHasATranslation(language: String) throws {
        let translations = try bundle(language)
        for key in EntryHeading.recurring.union([EntryHeading.shemPattern]) {
            #expect(translations.localizedString(forKey: key, value: "MANQUE", table: nil) != "MANQUE", "\(key)")
        }
    }

    @Test("« Le Shém » garde son mot touchable, et rien de vide autour")
    func shemStaysATerm() throws {
        let heading: [Inline] = [.text("Le "), .term("Shém", lemma: "shem")]
        #expect(EntryHeading.localized(heading, bundle: try bundle("en")) == [.text("The "), .term("Shém", lemma: "shem")])
        #expect(EntryHeading.localized(heading, bundle: try bundle("ja")) == [.term("Shém", lemma: "shem")])
    }

    @Test("un titre propre à une fiche reste tel qu'il est écrit")
    func ownHeadingIsLeftAlone() throws {
        let own: [Inline] = [.text("Fils du feu")]
        #expect(EntryHeading.localized(own, bundle: try bundle("en")) == own)
    }
}
