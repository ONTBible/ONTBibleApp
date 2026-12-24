import Foundation
import Testing

@testable import ONTKit

struct UnbrokenTranscriptionTests {
    private let joiner = "\u{2060}"

    @Test func everyCharacterOfTheTranscriptionIsJoined() {
        let shown = UnbrokenTranscription.display("ʾAvřāhām（アヴラ）")
        #expect(shown == "ʾAvřāhām（\(joiner)ア\(joiner)ヴ\(joiner)ラ\(joiner)）")
    }

    @Test func aBreakStaysPossibleOutsideTheTranscription() {
        let shown = UnbrokenTranscription.display("Alexandros（ア）、Kurēnē（ク）の息子")
        #expect(shown == "Alexandros（\(joiner)ア\(joiner)）、Kurēnē（\(joiner)ク\(joiner)）の息子")
    }

    /// レ゚ et ㇳ゙ sont un kana et une marque combinante : un seul graphème,
    /// que rien ne doit séparer.
    @Test func aCombiningMarkStaysOnItsKana() {
        let shown = UnbrokenTranscription.display("（レ\u{309A}ㇳ\u{3099}）")
        #expect(shown == "（\(joiner)レ\u{309A}\(joiner)ㇳ\u{3099}\(joiner)）")
    }

    @Test func aTitleWithoutTranscriptionIsUntouched() {
        #expect(UnbrokenTranscription.display("YHWH") == "YHWH")
        #expect(UnbrokenTranscription.display("Řūaḥ (souffle)") == "Řūaḥ (souffle)")
    }

    /// Le texte affiché, joints retirés, est le titre d'origine : rien d'autre
    /// n'a bougé.
    @Test func removingTheJoinersGivesBackTheTitle() {
        let title = "Alexandros（娅莱˘克斯娅恩德喽斯），Kurēnē（居唻¯内¯）的儿子"
        let shown = UnbrokenTranscription.display(title)
        #expect(shown.replacingOccurrences(of: joiner, with: "") == title)
    }
}
