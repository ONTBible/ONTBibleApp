import Foundation
import LexiconFeature
import ONTKit
import Testing

/// Ce que le Lexique montre, et le temps qu'il met à changer de filtre.
@MainActor
struct LexiconSectionsTests {
    private struct Glossary: GlossaryRepository {
        let stored: [GlossaryEntry]
        func entries() throws -> [GlossaryEntry] { stored }
        func occurrences(of lemma: String) -> [Occurrence] { [] }
    }

    private struct Shemot: ShemotRepository {
        let stored: [ShemEntry]
        func entries() throws -> [ShemEntry] { stored }
        func definition(of lemma: String) throws -> [Block] {
            throw ShemDefinitionFailure.unavailable(lemma: lemma)
        }
    }

    private struct NoPronunciation: PrononciationRepository {
        func feuille() -> FeuilleDePrononciation? { nil }
    }

    private func term(_ title: String, tagged: Bool, rendering: String? = nil) -> GlossaryEntry {
        GlossaryEntry(
            lemma: title, title: title, tagged: tagged, forms: [], hebrew: nil,
            rendering: rendering, definition: nil, taggingNote: nil, firstUse: nil,
            sourceSection: nil, count: 0, bodyCount: 0, glossCount: 0)
    }

    private func model(names: [ShemEntry]) -> LexiconModel {
        LexiconModel(
            glossary: Glossary(stored: [
                term("bara", tagged: false, rendering: "orchestrer"),
                term("ʿĀdāh", tagged: true),
            ]),
            shemot: Shemot(stored: names),
            feuilles: NoPronunciation())
    }

    private func layout(_ model: LexiconModel, _ scope: LexiconModel.Scope, _ search: String = "")
        -> [String] {
        model.sections(scope: scope, search: search).map { section in
            section.lettre + " " + section.entrees.map(\.id).joined(separator: ",")
        }
    }

    private let names = [
        ShemEntry(lemma: "Avraham", title: "ʾAvrāhām"),
        ShemEntry(lemma: "Mikhael", title: "Mikhaʾel"),
    ]

    @Test("chaque filtre montre les siens, par lettre")
    func scopes() {
        let model = model(names: names)
        #expect(layout(model, .all) == ["A terme:ʿĀdāh,nom:Avraham", "B terme:bara", "M nom:Mikhael"])
        #expect(layout(model, .tagged) == ["A terme:ʿĀdāh"])
        #expect(layout(model, .fixed) == ["B terme:bara"])
        #expect(layout(model, .shemot) == ["A nom:Avraham", "M nom:Mikhael"])
    }

    @Test("la recherche traverse les accents, les demi-anneaux et le rendu français")
    func search() {
        let model = model(names: names)
        #expect(layout(model, .all, "mikhael") == ["M nom:Mikhael"])
        #expect(layout(model, .all, "orchestrer") == ["B terme:bara"])
        #expect(layout(model, .shemot, "orchestrer").isEmpty)
    }

    /// L'écran relit les rangées à chaque passage : une fois le Lexique
    /// préparé, elles ne doivent plus rien coûter. Le tri refait à chaque
    /// lecture prenait plus d'une seconde (Gloire, 25/12/26).
    @Test("changer de filtre ne retrie pas le Lexique")
    func switchingScopesIsImmediate() {
        let model = model(names: (0..<4_000).map { rank in
            ShemEntry(lemma: "nom-\(rank)", title: "\(["ʾA", "Bə", "Mī", "Shē"][rank % 4])\(rank * 7_919 % 4_000)")
        })
        _ = model.sections(scope: .all, search: "")

        let elapsed = ContinuousClock().measure {
            for _ in 0..<50 {
                for scope in LexiconModel.Scope.allCases {
                    _ = model.sections(scope: scope, search: "")
                }
            }
        }
        #expect(elapsed < .milliseconds(500), "200 lectures en \(elapsed)")
    }
}
