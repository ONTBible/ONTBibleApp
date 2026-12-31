import ONTKit
import Testing

@testable import LexiconFeature

/// Une fiche n'annonce une langue que si elle en montre l'écriture (#1147).
struct DisplayedLanguageTests {
    private static let agabos = GreekForm(strong: "G13", form: "Ἅγαβος")

    @Test("Un nom sans aucune forme n'annonce pas l'hébreu")
    func aNameWithoutAnyFormAnnouncesNothing() {
        let name = ShemEntry(lemma: "l-aveugle", title: "L'aveugle de naissance")
        #expect(name.languages.isEmpty)
        #expect(FicheLanguageLabel.name(name.languages) == nil)
    }

    @Test("Un nom que seul le grec écrit est un nom en grec")
    func aNameWrittenOnlyInGreekIsGreek() {
        let declared = ShemEntry(
            lemma: "agabos", title: "Agabos", language: .greek, greek: [Self.agabos])
        let undeclared = ShemEntry(lemma: "agabos", title: "Agabos", greek: [Self.agabos])
        #expect(declared.languages == [.greek])
        #expect(undeclared.languages == [.greek])
    }

    @Test("L'hébreu et le grec s'annoncent ensemble")
    func bothFormsAreAnnounced() {
        let name = ShemEntry(
            lemma: "balaq", title: "Balaq", hebrew: "בָּלָק", greek: [Self.agabos])
        #expect(name.languages == [.hebrew, .greek])
    }

    @Test("Un nom araméen sans forme hébraïque reste araméen")
    func aramaicIsDeclaredNotGuessed() {
        let name = ShemEntry(
            lemma: "toma", title: "Toma", language: .aramaic, greek: [Self.agabos])
        #expect(name.languages == [.aramaic, .greek])
    }

    @Test("Un mot latin n'est pas un mot hébreu, un nom de YHWH reste nommé")
    func aWordWithoutAnyForm() {
        let latin = Self.word(hebrew: nil)
        #expect(latin.displayedLanguage == nil)
        #expect(FicheLanguageLabel.word(.word, latin.displayedLanguage) == nil)
        #expect(FicheLanguageLabel.word(.divineName, nil) != nil)
        #expect(Self.word(hebrew: "קָהָל").displayedLanguage == .hebrew)
    }

    @Test("Un nom de YHWH dit aussi sa langue")
    func aDivineNameSaysItsLanguage() {
        let unknown = FicheLanguageLabel.word(.divineName, nil)
        let labels = SourceLanguage.allCases.map { FicheLanguageLabel.word(.divineName, $0) }
        #expect(!labels.contains(nil) && !labels.contains(unknown))
        #expect(Set(labels).count == SourceLanguage.allCases.count)
    }

    private static func word(hebrew: String?) -> GlossaryEntry {
        GlossaryEntry(
            lemma: "mot", title: "mot", tagged: false, forms: [], hebrew: hebrew,
            rendering: nil, definition: nil, taggingNote: nil, firstUse: nil,
            sourceSection: nil, count: 0, bodyCount: 0, glossCount: 0)
    }
}
