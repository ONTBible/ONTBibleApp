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

    // MARK: - Les noms par sorte et les thèmes (#1109)

    private func natureModel(_ names: [ShemEntry]) -> LexiconModel {
        func word(_ title: String, tagged: Bool, nature: WordNature = .word, theme: WordTheme? = nil)
            -> GlossaryEntry {
            GlossaryEntry(
                lemma: title, title: title, tagged: tagged, forms: [], hebrew: nil, rendering: nil,
                definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "2.5", count: 0,
                bodyCount: 0, glossCount: 0, nature: nature, theme: theme)
        }
        return LexiconModel(
            glossary: Glossary(stored: [
                word("YHWH", tagged: true, nature: .divineName),
                word("shalom", tagged: true),
                word("ozen", tagged: false, theme: .body),
                word("davar", tagged: false, theme: .speech),
            ]),
            shemot: Shemot(stored: names),
            feuilles: NoPronunciation())
    }

    private let sortedNames = [
        ShemEntry(lemma: "Avraham", title: "ʾAvrāhām", natures: [.person]),
        ShemEntry(lemma: "Kenaan", title: "Kənaʿan", natures: [.person, .people, .place]),
        ShemEntry(lemma: "Bavel", title: "Bāvèl", natures: [.place]),
        ShemEntry(lemma: "Mikhael", title: "MīkhāʾÉl", natures: [.messenger]),
        ShemEntry(lemma: "Dagon", title: "Dāgōn", natures: [.foreignGod]),
        ShemEntry(lemma: "Zorea", title: "Zōřéaʿ", natures: [.figure]),
        ShemEntry(lemma: "Gur", title: "Gūř"),
    ]

    /// *Yāh* sortait en blanc parmi les noms dorés (#1212).
    @Test("un nom de YHWH est doré, balisé dans le texte ou non", arguments: [
        (true, WordNature.divineName, true), (false, .divineName, true), (true, .word, true), (false, .word, false),
    ])
    func divineNamesAreGold(tagged: Bool, nature: WordNature, gold: Bool) {
        let entry = GlossaryEntry(
            lemma: "x", title: "x", tagged: tagged, forms: [], hebrew: nil, rendering: nil,
            definition: nil, taggingNote: nil, firstUse: nil, sourceSection: nil, count: 0,
            bodyCount: 0, glossCount: 0, nature: nature)
        #expect(entry.isGold == gold)
    }

    /// « Je veux que les noms de Elohim soient en Shemot, finalement. Pas en
    /// intra » (Gloire, 30/12/26).
    @Test("un nom de YHWH est un Shem, plus un intraduisible ni un mot")
    func divineNamesAreShemot() {
        let model = natureModel(sortedNames)
        #expect(ids(model, .divineNames) == ["terme:YHWH"])
        #expect(ids(model, .shemot).contains("terme:YHWH"))
        #expect(ids(model, .tagged) == ["terme:shalom"])
        #expect(!ids(model, .words).contains("terme:YHWH"))
        #expect(!ids(model, .verbs).contains("terme:YHWH"))
    }

    @Test("un nom paraît sous chacune des sortes que sa fiche déclare")
    func namesByNature() {
        let model = natureModel(sortedNames)
        #expect(ids(model, .places) == ["nom:Kenaan", "nom:Bavel"])
        #expect(ids(model, .persons) == ["nom:Avraham", "nom:Kenaan"])
        #expect(ids(model, .peoples) == ["nom:Kenaan"])
        #expect(ids(model, .figures) == ["nom:Zorea"])
        #expect(ids(model, .messengers) == ["nom:Mikhael"])
        #expect(ids(model, .foreignGods) == ["nom:Dagon"])
        #expect(ids(model, .shemot).contains("nom:Gur"), "sans sorte, il reste un Shem")
    }

    @Test("un filtre que le corpus ne remplit pas ne se propose pas")
    func emptyScopesAreNotOffered() {
        let before = model(names: names)
        #expect(before.availableScopes == [.all, .tagged, .fixed, .verbs, .words, .shemot])
        #expect(before.availableThemes.isEmpty)
        #expect(natureModel(sortedNames).availableScopes == LexiconModel.Scope.allCases)
    }

    @Test("un thème se combine avec les mots, et ne vide pas les noms")
    func themes() {
        let model = natureModel(sortedNames)
        #expect(model.availableThemes == [.body, .speech])
        func ids(_ scope: LexiconModel.Scope) -> [String] {
            model.sections(scope: scope, theme: .body, search: "").flatMap { $0.entrees.map(\.id) }
        }
        #expect(ids(.words) == ["terme:ozen"])
        #expect(ids(.places).count == 2)
    }

    /// Un mot grec cité dans le texte arrive ici comme n'importe quel mot d'or.
    @Test("un mot d'or qui porte une clé grecque ouvre la fiche grecque")
    func goldWordsCanBeGreek() async {
        let model = await sourcesModel()
        #expect(model.isSourceWord("grc-logos"))
        #expect(model.sourceWord("grc-logos") != nil)
        #expect(!model.isSourceWord("qahal"))
        #expect(!model.isSourceWord("mot-inconnu"))
    }

    // MARK: - La feuille de filtre

    /// Le nombre écrit sur une pastille est une promesse : la toucher doit
    /// montrer exactement autant de fiches.
    private func expectEveryCountIsKept(
        _ model: LexiconModel, _ filter: LexiconFilter, search: String = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        func shown(_ filter: LexiconFilter) -> Int {
            model.sections(filter, search: search).reduce(0) { $0 + $1.entrees.count }
        }
        func after(_ edit: (inout LexiconFilter) -> Void) -> Int {
            var next = filter
            edit(&next)
            return shown(next)
        }
        let counts = model.counts(filter, search: search)
        #expect(counts.shown == shown(filter), sourceLocation: sourceLocation)
        for scope in model.availableScopes where scope != .all && scope != filter.scope {
            #expect(counts[scope] == after { $0.toggle(scope) }, "\(scope)", sourceLocation: sourceLocation)
        }
        for language in LexiconModel.LanguageChoice.allCases where language != .all && language != filter.language {
            #expect(counts[language] == after { $0.toggle(language) }, "\(language)", sourceLocation: sourceLocation)
        }
        for theme in model.availableThemes where theme != filter.theme && !filter.scope.showsOnlyNames {
            #expect(counts[theme] == after { $0.toggle(theme) }, "\(theme)", sourceLocation: sourceLocation)
        }
    }

    @Test("chaque pastille annonce ce que la liste montrera")
    func countsAreKept() async {
        let sorted = natureModel(sortedNames)
        let mixed = await sourcesModel()
        for model in [sorted, mixed] {
            for scope in model.availableScopes {
                for language in LexiconModel.LanguageChoice.allCases {
                    for theme in [nil] + model.availableThemes.map(Optional.some) {
                        var filter = LexiconFilter()
                        if scope != .all { filter.toggle(scope) }
                        if language != .all { filter.toggle(language) }
                        if let theme, !scope.showsOnlyNames { filter.toggle(theme) }
                        expectEveryCountIsKept(model, filter)
                        expectEveryCountIsKept(model, filter, search: "a")
                    }
                }
            }
        }
    }

    @Test("toucher un choix le prend, le toucher encore le rend")
    func toggling() {
        var filter = LexiconFilter()
        filter.toggle(.verbs)
        filter.toggle(LexiconModel.LanguageChoice.greek)
        filter.toggle(WordTheme.speech)
        #expect(filter.isActive)
        filter.toggle(.places)
        #expect(filter.theme == nil, "un nom n'a pas de thème")
        #expect(filter.language == .greek)
        filter.toggle(.places)
        filter.toggle(LexiconModel.LanguageChoice.greek)
        #expect(!filter.isActive)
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
            lemma: "qahal", title: "qahal", tagged: false, forms: [], hebrew: "קָהָל", rendering: nil,
            definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "3.1", count: 0,
            bodyCount: 0, glossCount: 0, nature: .wordAndVerb)
        let bara = GlossaryEntry(
            lemma: "bara", title: "bara", tagged: false, forms: [], hebrew: "בָּרָא", rendering: nil,
            definition: nil, taggingNote: nil, firstUse: nil, sourceSection: "3.1", count: 0,
            bodyCount: 0, glossCount: 0, nature: .verb)
        let model = LexiconModel(
            glossary: Glossary(stored: [bara, qahal, term("yom", tagged: false, section: nil)]),
            shemot: Shemot(stored: [
                ShemEntry(lemma: "Avraham", title: "ʾAvrāhām", hebrew: "אַבְרָהָם"),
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

    /// *Zucheus* n'a pas d'autre témoin que le slavon (#1215).
    @Test("un nom slavon se filtre, se cherche par sa forme, et n'est pas dit hébreu")
    func slavonicName() async {
        let zucheus = ShemEntry(
            lemma: "Zucheus", title: "Zucheus", language: SourceLanguage(code: "cu"), slavonic: ["ꙁухе"])
        let model = LexiconModel(
            glossary: Glossary(stored: []), shemot: Shemot(stored: names + [zucheus]),
            feuilles: NoPronunciation())
        await model.prepared()
        #expect(ids(model, .shemot, .slavonic) == ["nom:Zucheus"])
        #expect(!ids(model, .shemot, .hebrew).contains("nom:Zucheus"))
        #expect(ids(model, .all, .all, "ꙁухе") == ["nom:Zucheus"])
        #expect(model.availableLanguages == [.slavonic])
        let withoutSlavonic = await sourcesModel()
        #expect(withoutSlavonic.availableLanguages == [.hebrew, .aramaic, .greek])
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
