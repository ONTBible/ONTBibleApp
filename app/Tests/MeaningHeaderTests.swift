import ONTKit
import Testing

@testable import LexiconFeature

/// L'en-tête « Ce qu'il signifie » ne double pas le titre du corps (#1143).
struct MeaningHeaderTests {
    private let heading = Block.heading(level: 2, nodes: [.text("Prononciation")])
    private let paragraph = Block.paragraph([.text("Un mot.")])

    @Test("Caché quand le corps ouvre par son propre titre")
    func hiddenBeforeAHeading() {
        #expect(!MeaningHeader.isNeeded(for: [heading, paragraph]))
    }

    @Test("Gardé quand le corps ouvre par un paragraphe")
    func keptBeforeAParagraph() {
        #expect(MeaningHeader.isNeeded(for: [paragraph, heading]))
    }

    @Test("Gardé quand la définition manque")
    func keptWithoutADefinition() {
        #expect(MeaningHeader.isNeeded(for: nil))
        #expect(MeaningHeader.isNeeded(for: []))
    }
}
