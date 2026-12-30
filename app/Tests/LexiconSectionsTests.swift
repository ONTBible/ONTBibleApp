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

    /// `section` : celle du document de référence. Une fiche de mot courant
    /// n'en a pas (#967).
    private func term(
        _ title: String, tagged: Bool, rendering: String? = nil, section: String? = "3.1"
    ) -> GlossaryEntry {
        GlossaryEntry(
            lemma: title, title: title, tagged: tagged, forms: [], hebrew: nil,
            rendering: rendering, definition: nil, taggingNote: nil, firstUse: nil,
            sourceSection: section, count: 0, bodyCount: 0, glossCount: 0)
    }

    private func model(names: [ShemEntry]) -> LexiconModel {
        LexiconModel(
            glossary: Glossary(stored: [
                term("bara", tagged: false, rendering: "orchestrer"),
                term("ʿĀdāh", tagged: true, section: "2.5"),
                term("yom", tagged: false, section: nil),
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
        #expect(
            layout(model, .all)
                == ["A terme:ʿĀdāh,nom:Avraham", "B terme:bara", "M nom:Mikhael", "Y terme:yom"])
        #expect(layout(model, .tagged) == ["A terme:ʿĀdāh"])
        #expect(layout(model, .fixed) == ["B terme:bara"])
        #expect(layout(model, .shemot) == ["A nom:Avraham", "M nom:Mikhael"])
    }

    /// Une fiche de mot courant n'a ni balise ni section : elle est du
    /// lexique, pas du vocabulaire fixé (#967).
    @Test("un mot courant paraît dans « Tout » et pas dans « Vocabulaire fixé »")
    func everydayWordIsNotFixedVocabulary() {
        let model = model(names: [])
        #expect(layout(model, .all).contains("Y terme:yom"))
        #expect(!layout(model, .fixed).joined().contains("yom"))
        #expect(!layout(model, .tagged).joined().contains("yom"))
    }

    @Test("la recherche traverse les accents, les demi-anneaux et le rendu français")
    func search() {
        let model = model(names: names)
        #expect(layout(model, .all, "mikhael") == ["M nom:Mikhael"])
        #expect(layout(model, .all, "orchestrer") == ["B terme:bara"])
        #expect(layout(model, .shemot, "orchestrer").isEmpty)
    }

    // MARK: - Le lexique grec, les natures et les langues (#1063, #1064)

    private struct GreekWords: SourceLexiconRepository {
        let stored: [SourceLexiconEntry]
        func entries() throws -> [SourceLexiconEntry] { stored }
        func definition(of key: String) throws -> [Block] {
            throw SourceLexiconFailure.partMissing(key: key)
        }
    }

    private func greekWord(_ title: String, _ form: String, nature: WordNature = .word) -> SourceLexiconEntry {
        SourceLexiconEntry(
            key: "grc-" + title, title: title, form: form, language: .greek, nature: nature,
            strong: nil, forms: [title], sourceForms: [form])
    }

    private func sourcesModel(greek: [SourceLexiconEntry] = []) async -> LexiconModel {
        let qahal = GlossaryEntry(
            lemma: "qahal", title: "qahal", tagged: false, forms: [], hebrew: nil, rendering: nil,
            definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "3.1", count: 0,
            bodyCount: 0, glossCount: 0, nature: .wordAndVerb)
        let bara = GlossaryEntry(
            lemma: "bara", title: "bara", tagged: false, forms: [], hebrew: nil, rendering: nil,
            definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "3.1", count: 0,
            bodyCount: 0, glossCount: 0, nature: .verb)
        let model = LexiconModel(
            glossary: Glossary(stored: [bara, qahal, term("yom", tagged: false, section: nil)]),
            shemot: Shemot(stored: [
                ShemEntry(lemma: "Avraham", title: "ʾAvrāhām"),
                ShemEntry(lemma: "Kefa", title: "Kefaʾ", language: .aramaic,
                          greek: [GreekForm(strong: "G4074", form: "Πέτρος")]),
                ShemEntry(lemma: "Klopas", title: "Klōpas", language: .greek,
                          greek: [GreekForm(strong: nil, form: "Κλωπᾶς")]),
            ]),
            feuilles: NoPronunciation(),
            sourceLexicon: GreekWords(stored: greek.isEmpty
                ? [greekWord("logos", "λόγος"), greekWord("lambanō", "λαμβάνω", nature: .verb)]
                : greek))
        await model.prepared()
        return model
    }

    private func ids(
        _ model: LexiconModel, _ scope: LexiconModel.Scope,
        _ language: LexiconModel.LanguageChoice = .all, _ search: String = ""
    ) -> Set<String> {
        Set(model.sections(scope: scope, language: language, search: search).flatMap { $0.entrees.map(\.id) })
    }

    /// *qāhāl*, mot et verbe, est dans les deux ; un nom n'est dans aucun.
    @Test("« Verbes » et « Mots » prennent les fiches de mots, des deux langues")
    func verbsAndWords() async {
        let model = await sourcesModel()
        #expect(ids(model, .verbs) == ["terme:bara", "terme:qahal", "source:grc-lambanō"])
        #expect(ids(model, .words) == ["terme:qahal", "terme:yom", "source:grc-logos"])
    }

    /// Le grec est dans « Tout », jamais dans « Intraduisibles » ni dans
    /// « Vocabulaire fixé ».
    @Test("le grec est dans « Tout » et hors des deux populations du projet")
    func greekScopes() async {
        let model = await sourcesModel()
        #expect(ids(model, .all).isSuperset(of: ["source:grc-logos", "source:grc-lambanō"]))
        #expect(!ids(model, .tagged).contains { $0.hasPrefix("source:") })
        #expect(!ids(model, .fixed).contains { $0.hasPrefix("source:") })
    }

    /// Un nom écrit en araméen et en grec paraît sous les deux choix.
    @Test("la langue se combine au filtre, et un nom à deux langues est sous les deux")
    func languageChoice() async {
        let model = await sourcesModel()
        #expect(ids(model, .verbs, .greek) == ["source:grc-lambanō"])
        #expect(ids(model, .verbs, .hebrew) == ["terme:bara", "terme:qahal"])
        #expect(ids(model, .shemot, .greek) == ["nom:Kefa", "nom:Klopas"])
        #expect(ids(model, .shemot, .aramaic) == ["nom:Kefa"])
        #expect(ids(model, .shemot, .hebrew) == ["nom:Avraham"])
    }

    @Test("le grec se cherche sans accents, avec ς ou σ, et un nom par son grec")
    func greekSearch() async {
        let model = await sourcesModel()
        #expect(ids(model, .all, .all, "λογος") == ["source:grc-logos"])
        #expect(ids(model, .all, .all, "λογοσ") == ["source:grc-logos"])
        #expect(ids(model, .all, .all, "lambano") == ["source:grc-lambanō"])
        #expect(ids(model, .all, .all, "πετρος") == ["nom:Kefa"])
    }

    /// L'index grec se lit hors du fil principal : le lancement ne l'attend
    /// pas. Lire la liste avant lui ne doit pas la figer sans le grec.
    @Test("le grec arrive après coup, même si la liste a déjà été lue")
    func greekArrivesAfterTheFirstRead() async {
        let model = LexiconModel(
            glossary: Glossary(stored: [term("bara", tagged: false)]), shemot: Shemot(stored: []),
            feuilles: NoPronunciation(),
            sourceLexicon: GreekWords(stored: [greekWord("logos", "λόγος")]))
        #expect(!model.sourceWordsLoaded)
        #expect(ids(model, .all) == ["terme:bara"])

        await model.prepared()

        #expect(model.sourceWordsLoaded)
        #expect(model.sourceWord("grc-logos") != nil)
        #expect(ids(model, .all) == ["terme:bara", "source:grc-logos"])
    }

    /// ~5 000 mots grecs s'ajoutent aux ~3 800 fiches : la langue et la
    /// recherche filtrent une liste déjà triée, en un passage.
    @Test("5 000 mots grecs : changer de langue ou chercher reste immédiat")
    func greekAtScale() async {
        let syllables = ["a", "be", "ka", "lo", "mi", "pe", "ta", "zo"]
        let model = await sourcesModel(greek: (0..<5_000).map { rank in
            let title = syllables[rank % 8] + syllables[rank / 8 % 8] + "\(rank)"
            return greekWord(title, "λόγος\(rank)", nature: rank.isMultiple(of: 3) ? .verb : .word)
        })
        _ = model.sections(scope: .all, search: "")

        let elapsed = ContinuousClock().measure {
            for language in LexiconModel.LanguageChoice.allCases {
                for scope in LexiconModel.Scope.allCases {
                    _ = model.sections(scope: scope, language: language, search: "")
                    _ = model.sections(scope: scope, language: language, search: "λογοσ4")
                }
            }
        }
        #expect(elapsed < .milliseconds(1_000), "48 lectures en \(elapsed)")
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
