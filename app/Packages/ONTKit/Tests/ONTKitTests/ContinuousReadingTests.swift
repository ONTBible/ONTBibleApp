import Foundation
import Testing

@testable import ONTKit

/// **Des paragraphes dans la lecture suivie** (Gloire, 16/12/26, #658).
/// Convenu avec le Vault : un bloc du vault est un paragraphe. Pendant la
/// transition, une unité que le vault n'a pas encore découpée — presque tous
/// ses blocs n'ont qu'un verset — garde la fusion, sans quoi elle deviendrait
/// un verset par ligne.
@Suite("La lecture suivie : les paragraphes du texte, ou la fusion")
struct ContinuousReadingTests {
    private func versets(_ numeros: ClosedRange<Int>) -> Block {
        .verses(numeros.map { Verse(n: $0, nodes: [.text("verset \($0)")]) })
    }
    private let titre = Block.heading(level: 2, nodes: [.text("Une section")])

    private func tailles(_ blocs: [Block]) -> [Int] {
        blocs.compactMap { if case .verses(let v) = $0 { v.count } else { nil } }
    }

    @Test("une unité découpée en paragraphes les garde")
    func aParagraphedUnitKeepsItsParagraphs() {
        let blocs = [versets(1...3), versets(4...4), versets(5...7), titre, versets(8...9)]
        #expect(blocs.isParagraphed)
        #expect(tailles(blocs.continuousReadingBlocks()) == [3, 1, 3, 2])
    }

    @Test("une unité pas encore découpée — un verset par bloc — garde la fusion")
    func anUnparagraphedUnitIsFused() {
        let blocs = [versets(1...1), versets(2...2), versets(3...3), titre, versets(4...4)]
        #expect(!blocs.isParagraphed)
        #expect(tailles(blocs.continuousReadingBlocks()) == [3, 1])
    }

    @Test("un seul bloc groupé parmi des versets isolés ne suffit pas : la fusion reste")
    func oneGroupedBlockIsNotEnough() {
        let blocs = [versets(1...1), versets(2...3), versets(4...4), versets(5...5), versets(6...6)]
        #expect(!blocs.isParagraphed)
        #expect(tailles(blocs.continuousReadingBlocks()) == [6])
    }

    @Test("une unité sans verset n'est pas découpée en paragraphes")
    func anUnitWithoutVersesIsNotParagraphed() {
        #expect(![titre].isParagraphed)
    }
}
