import Foundation
import Testing

@testable import ONTKit

@Suite("Les passages d'une fiche")
struct SheetPassagesTests {
    private func occurrence(
        _ chapter: String, _ verse: Int?, _ snippet: String, _ level: Occurrence.Level = .body
    ) -> Occurrence {
        Occurrence(
            bookId: "bereshit", chapterId: chapter, verse: verse, form: "bāsāř", level: level, snippet: snippet)
    }

    @Test("un mot deux fois dans un verset ne fait qu'une ligne")
    func aVerseIsListedOnce() {
        let shown = [
            occurrence("bereshit-2", 17, "premier"),
            occurrence("bereshit-2", 17, "second"),
            occurrence("bereshit-2", 18, "autre verset"),
        ].onePerVerse()
        #expect(shown.map(\.snippet) == ["premier", "autre verset"])
    }

    @Test("le corps et la glose d'un même verset restent deux lignes")
    func bodyAndGlossStayApart() {
        let shown = [
            occurrence("bereshit-2", 17, "corps"), occurrence("bereshit-2", 17, "glose", .gloss),
        ].onePerVerse()
        #expect(shown.count == 2)
    }

    @Test("sans verset, chaque passage d'une introduction reste")
    func introductionPassagesAllStay() {
        let shown = [
            occurrence("bereshit-0-intro", nil, "un"), occurrence("bereshit-0-intro", nil, "deux"),
        ].onePerVerse()
        #expect(shown.count == 2)
    }

    @Test(
        "l'adresse dans le livre ne montre jamais l'identifiant",
        arguments: [
            ("igeret-al-ha-adam", "igeret-al-ha-adam-17", 45 as Int?, "17\u{202F}:\u{202F}45"),
            ("igeret-al-ha-seirim-bet", "igeret-al-ha-seirim-bet-10", nil, "10"),
            ("bereshit", "bereshit-0-intro", nil, "Introduction"),
        ])
    func placeWithinABook(book: String, chapter: String, verse: Int?, expected: String) {
        #expect(
            ReferenceStyle.withinBook(book, chapterId: chapter, verse: verse, introduction: "Introduction")
                == expected)
    }

    @MainActor
    @Test("toucher un passage l'ouvre à son verset et referme la fiche")
    func aPassageOpensAtItsVerse() throws {
        let router = Router()
        router.openedShem = LemmaSelection("devorah")
        let url = try #require(
            Router.crossReference(book: "bereshit", chapter: "bereshit-2", verse: 17))
        #expect(router.open(url))
        #expect(router.openedShem == nil)
        #expect(router.biblePath.last == .chapter(book: "bereshit", chapter: "bereshit-2"))
        #expect(router.pendingVerse?.n == 17)
    }
}
