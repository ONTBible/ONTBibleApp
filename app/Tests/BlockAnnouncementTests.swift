import Foundation
import SwiftUI
import Testing

@testable import ReadingFeature

/// Un texte plus large que le verset doit se dire, et nommer son œuvre.
///
/// Les exemples sont inventés. Ce que ces épreuves gardent : un verset qui
/// porte un `bloc` ne paraît jamais sans libellé, et le libellé prend le nom
/// du témoin là où le manifeste l'écrit.
struct BlockAnnouncementTests {
    private let witness = TemoinAffiche(id: "grc-example", nom: "Example Apocalypse", langue: "grc")

    private func verse(text: String = "alpha beta", block: String? = nil) -> VersetAffiche {
        VersetAffiche(id: 0, numero: 1, texte: text, mots: [], bloc: block)
    }

    @Test("un verset qui montre un chapitre entier l'annonce, avec le nom de l'œuvre")
    func aBlockIsAnnouncedWithItsWork() throws {
        let announcement = try #require(verse(block: "12").blockAnnouncement(witness: witness))

        #expect(announcement.contains("12"))
        #expect(announcement.contains("Example Apocalypse"))
    }

    @Test("sans témoin connu, le chapitre est annoncé quand même")
    func aBlockIsAnnouncedEvenWithoutWitness() throws {
        let announcement = try #require(verse(block: "12").blockAnnouncement(witness: nil))

        #expect(announcement.contains("12"))
    }

    @Test("un témoin grec, latin ou guèze se lit de gauche à droite ; l'hébreu et le syriaque, non")
    func theDirectionFollowsTheWitnessLanguage() {
        for code in ["grc", "lat", "gez"] {
            #expect(TemoinAffiche(id: code, nom: code, langue: code).script.direction == .leftToRight, "\(code)")
        }
        for code in ["he", "arc", "syr"] {
            #expect(TemoinAffiche(id: code, nom: code, langue: code).script.direction == .rightToLeft, "\(code)")
        }
    }

    @Test("seuls l'hébreu et l'araméen prennent la police hébraïque")
    func onlyHebrewScriptTakesTheHebrewFace() {
        #expect(SourceScript(languageCode: "he").usesHebrewFace)
        #expect(SourceScript(languageCode: "arc").usesHebrewFace)
        #expect(!SourceScript(languageCode: "grc").usesHebrewFace)
        #expect(!SourceScript(languageCode: "syr").usesHebrewFace)
    }

    @Test("un verset ordinaire n'annonce rien")
    func anOrdinaryVerseAnnouncesNothing() {
        #expect(verse().blockAnnouncement(witness: witness) == nil)
    }

    @Test("un verset vide se reconnaît ; un verset ou un bloc qui a du texte, non")
    func onlyAnEmptyVerseIsWithoutCounterpart() {
        #expect(verse(text: "").isWithoutCounterpart)
        #expect(!verse().isWithoutCounterpart)
        #expect(!verse(block: "12").isWithoutCounterpart)
    }
}
