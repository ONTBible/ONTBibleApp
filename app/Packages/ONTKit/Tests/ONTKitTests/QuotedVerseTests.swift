import Testing

@testable import ONTKit

/// Une citation numérotée est un verset de l'unité — `> ⁶³ …` dans le vault.
///
/// Les citations numérotées mesurées le 10 décembre 2026 portent toutes leur
/// numéro en tête de leur premier texte. Ces épreuves gardent la
/// lecture de ce numéro, et le fait que les positions du « verset d'origine »
/// ne bougent pas.
struct QuotedVerseTests {
    @Test("le numéro en tête devient celui du verset, et quitte le texte")
    func theNumberBecomesTheVerseNumber() {
        let block = Block.quote([.text("⁶³ "), .hebrew("בְּרֵאשִׁית"), .text(" — Genèse 1:1")])
        let verset = block.quotedVerse
        #expect(verset?.n == 63)
        // Le seul texte du premier nœud était le numéro : il disparaît, et
        // l'hébreu ouvre le verset.
        #expect(verset?.nodes.first == .hebrew("בְּרֵאשִׁית"))
        #expect(verset?.nodes.count == 2)
    }

    @Test("le texte qui suit le numéro reste, sans son blanc")
    func theFollowingTextStays() {
        let block = Block.quote([.text("⁷⁵\u{00A0}« Au commencement")])
        #expect(block.quotedVerse?.n == 75)
        #expect(block.quotedVerse?.nodes == [.text("« Au commencement")])
    }

    /// `¹`, `²` et `³` vivent dans Latin-1 ; les autres dans le block des
    /// exposants. Un numéro qui mêle les deux tables se lit quand même.
    @Test("les deux tables d'exposants se lisent ensemble")
    func bothTablesAreRead() {
        #expect(Block.quote([.text("¹²³ x")]).quotedVerse?.n == 123)
        #expect(Block.quote([.text("⁴⁰⁹ x")]).quotedVerse?.n == 409)
    }

    @Test("sans numéro, une citation n'est pas un verset")
    func withoutNumberThereIsNoVerse() {
        #expect(Block.quote([.text("Comme il est écrit")]).quotedVerse == nil)
        #expect(Block.quote([.hebrew("בְּרֵאשִׁית")]).quotedVerse == nil)
        #expect(Block.quote([]).quotedVerse == nil)
        #expect(Block.paragraph([.text("⁶³ un paragraphe")]).quotedVerse == nil)
    }

    /// **Les positions du « verset d'origine » ne bougent pas.**
    ///
    /// `verses` ne compte que les blocs de versets ; `versesWithQuotes` y
    /// ajoute les citations, dans l'ordre du texte. Si le premier changeait,
    /// chaque verset qui suit une citation pointerait vers la mauvaise source.
    @Test("verses garde ses positions, versesWithQuotes suit le texte")
    func originPositionsDoNotMove() {
        let unit = Chapter(
            id: "livre-1", bookId: "livre", kind: .chapter, n: 1, title: "Livre 1",
            blocks: [
                .verses([Verse(n: 62, nodes: [.text("Premier verset.")])]),
                .quote([.text("⁶³ "), .text("« Une citation »")]),
                .verses([Verse(n: 64, nodes: [.text("Verset suivant.")])]),
            ])
        #expect(unit.verses.map(\.n) == [62, 64])
        #expect(unit.versesWithQuotes.map(\.n) == [62, 63, 64])
    }
}
