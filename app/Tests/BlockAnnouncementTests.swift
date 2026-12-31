import Foundation
import ONTKit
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

    @Test("un fragment porte son nom, et non un numéro de chapitre")
    func aNamedBlockIsNotCalledAChapter() {
        let fragment = VersetAffiche(
            id: 0, numero: 1, texte: "alpha", mots: [], bloc: "3", blockLabel: "Scroll A, fragment 9")

        #expect(fragment.blockAnnouncement(witness: witness) == "Scroll A, fragment 9 · Example Apocalypse")
        #expect(fragment.blockAnnouncement(witness: nil) == "Scroll A, fragment 9")
    }

    private func candidate(_ key: String, _ texts: [String]) -> SourceWitnessChoice.Candidate {
        let witness = Temoin(cle: key, nom: key, langue: Langue(code: "grc"), attribution: "", degre: nil)
        let verses = texts.enumerated().map { VersetSource(rang: $0.offset, numero: $0.offset + 1, texte: $0.element) }
        return (witness, UniteSource(temoin: witness, unite: "example-1", versets: verses))
    }

    @Test("la feuille s'ouvre sur le témoin qui répond au verset, et tait ceux qui ignorent l'unité")
    func theFirstWitnessShownAnswersTheVerse() {
        let offered = SourceWitnessChoice.offered([
            candidate("silent", ["", ""]), candidate("late", ["", "beta"]), candidate("full", ["alpha", "beta"]),
        ])

        #expect(offered.map(\.witness.cle) == ["late", "full"])
        #expect(SourceWitnessChoice.initial(offered, position: 0) == "full")
        #expect(SourceWitnessChoice.initial(offered, position: 1) == "late")
    }

    @Test("quand aucun témoin ne couvre l'unité, ils restent tous nommés")
    func aSilentUnitStillNamesItsWitnesses() {
        #expect(SourceWitnessChoice.offered([candidate("silent", [""])]).count == 1)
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
