import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Les mots d'or dans la langue de l'interface, **fiche par fiche**.
///
/// `berit` est traduit en anglais et en britannique, `nefesh` en anglais
/// seulement, `shalom` nulle part. Les textes sont des exemples écrits pour
/// l'épreuve.
struct GlossaryTranslationsTests {
    static let englishIndex = #"""
        {"schema":1,"entries":{"berit":{"title":"bəřīth (en)","part":"b"},"nefesh":{"title":"nèfèsh (en)","part":"n"}}}
        """#

    static let englishPartB = #"""
        {"schema":1,"definitions":{"berit":[{"t":"para","nodes":[{"t":"text","v":"A word given, in color."}]}]}}
        """#

    static let englishPartN = #"""
        {"schema":1,"definitions":{"nefesh":[{"t":"para","nodes":[{"t":"text","v":"The living being."}]}]}}
        """#

    static let britishIndex = #"""
        {"schema":1,"entries":{"berit":{"title":"bəřīth (en-GB)","part":"b"}}}
        """#

    static let britishPartB = #"""
        {"schema":1,"definitions":{"berit":[{"t":"para","nodes":[{"t":"text","v":"A word given, in colour."}]}]}}
        """#

    static let english = [
        "glossary/en/index.json": englishIndex,
        "glossary/en/b.json": englishPartB,
        "glossary/en/n.json": englishPartN,
    ]

    static func word(_ lemma: String, _ title: String, _ body: String) -> GlossaryEntry {
        GlossaryEntry(
            lemma: lemma, title: title, tagged: true, forms: [title], hebrew: "עברית",
            rendering: "rendu", definition: [.paragraph([.text(body)])], taggingNote: nil,
            firstUse: "Bereshit 6:18", sourceSection: "3.2", count: 7, bodyCount: 5, glossCount: 2)
    }

    static let french = [
        word("berit", "bəřīth", "Une parole donnée."),
        word("nefesh", "nèfèsh", "L'être vivant."),
        word("shalom", "shālōm", "La plénitude."),
    ]

    /// Le français tel que le paquet le rendrait.
    struct French: GlossaryRepository {
        func entries() throws -> [GlossaryEntry] { GlossaryTranslationsTests.french }
        func occurrences(of lemma: String) -> [Occurrence] { [] }
    }

    static func repository(
        disk: [String: String] = [:], bundle: [String: String] = [:], languages: [String]
    ) throws -> DiskGlossaryRepository {
        DiskGlossaryRepository(
            dossier: ShemotPartsTests.folder(disk), socle: French(),
            bundle: try Self.bundle(bundle), languages: languages)
    }

    /// Un paquet qui porte `files` — et rien qui traduise, quand il est vide.
    static func bundle(_ files: [String: String] = [:]) throws -> Foundation.Bundle {
        try ShemotPartsTests.bundle(files.isEmpty ? ["empty.json": "{}"] : files)
    }

    static func text(_ entry: GlossaryEntry?) -> String? {
        entry?.definition?.map { block in
            guard case .paragraph(let nodes) = block else { return "" }
            return nodes.map { node in
                if case .text(let v) = node { v } else { "" }
            }.joined()
        }.joined()
    }

    static func entry(_ repository: DiskGlossaryRepository, _ lemma: String) throws -> GlossaryEntry? {
        try repository.entries().first { $0.lemma == lemma }
    }

    @Test("un mot d'or traduit s'ouvre dans la langue, titre et corps")
    func aTranslatedWordReadsInTheLanguage() throws {
        let repository = try Self.repository(bundle: Self.english, languages: ["en"])
        let berit = try Self.entry(repository, "berit")
        #expect(berit?.title == "bəřīth (en)")
        #expect(Self.text(berit) == "A word given, in color.")
        // Ce qui ne se traduit pas reste celui du français.
        let french = Self.french[0]
        #expect(berit?.hebrew == french.hebrew)
        #expect(berit?.forms == french.forms)
        #expect(berit?.rendering == french.rendering)
        #expect(berit?.firstUse == french.firstUse)
        #expect(berit?.count == 7)
        #expect(berit?.bodyCount == 5)
        #expect(berit?.glossCount == 2)
        // Et l'ordre de la liste aussi.
        #expect(try repository.entries().map(\.lemma) == ["berit", "nefesh", "shalom"])
    }

    @Test("un mot d'or que la langue ne traduit pas reste français")
    func anUntranslatedWordStaysFrench() throws {
        let repository = try Self.repository(bundle: Self.english, languages: ["en"])
        let shalom = try Self.entry(repository, "shalom")
        #expect(shalom == Self.french[2])
    }

    @Test("en français, rien ne change, même quand une langue est là")
    func frenchInterfaceReadsFrench() throws {
        let repository = try Self.repository(
            disk: Self.english, bundle: Self.english, languages: [])
        #expect(try repository.entries() == Self.french)
    }

    /// La règle de #911 : un titre traduit ne s'affiche jamais sur un corps
    /// français. C'est le cas d'une langue dont le paquet n'embarque que
    /// l'index.
    @Test("sans la part de son corps, la fiche reste entièrement française")
    func withoutItsPartTheCardStaysFrench() throws {
        let repository = try Self.repository(
            bundle: [
                "glossary/en/index.json": Self.englishIndex,
                "glossary/en/n.json": Self.englishPartN,
            ], languages: ["en"])
        #expect(try Self.entry(repository, "berit") == Self.french[0])
        // Sa voisine, dont la part est là, passe à la langue.
        #expect(try Self.entry(repository, "nefesh")?.title == "nèfèsh (en)")
    }

    @Test("une part descendue fait basculer ses fiches au chargement suivant")
    func aDownloadedPartSwitchesItsCards() throws {
        let folder = ShemotPartsTests.folder(["glossary/en/index.json": Self.englishIndex])
        let repository = DiskGlossaryRepository(
            dossier: folder, socle: French(),
            bundle: try Self.bundle(), languages: ["en"])
        #expect(try Self.entry(repository, "berit") == Self.french[0])

        try Data(Self.englishPartB.utf8).write(
            to: folder.appendingPathComponent("glossary/en/b.json"))
        repository.oublier()

        #expect(try Self.entry(repository, "berit")?.title == "bəřīth (en)")
        #expect(Self.text(try Self.entry(repository, "berit")) == "A word given, in color.")
    }

    @Test("le disque l'emporte sur le paquet, et son index fait foi")
    func theDiskWinsOverTheBundle() throws {
        let corrected = #"""
            {"schema":1,"definitions":{"berit":[{"t":"para","nodes":[{"t":"text","v":"Corrected."}]}]}}
            """#
        // Le disque ne nomme plus `nefesh` : sa traduction a été retirée.
        let onlyBerit = #"""
            {"schema":1,"entries":{"berit":{"title":"bəřīth (corrected)","part":"b"}}}
            """#
        let repository = try Self.repository(
            disk: ["glossary/en/index.json": onlyBerit, "glossary/en/b.json": corrected],
            bundle: Self.english, languages: ["en"])
        #expect(try Self.entry(repository, "berit")?.title == "bəřīth (corrected)")
        #expect(Self.text(try Self.entry(repository, "berit")) == "Corrected.")
        #expect(try Self.entry(repository, "nefesh") == Self.french[1])
    }

    @Test("une part du disque pas encore descendue se lit dans le paquet")
    func aMissingDiskPartFallsBackToTheBundle() throws {
        let repository = try Self.repository(
            disk: ["glossary/en/index.json": Self.englishIndex],
            bundle: Self.english, languages: ["en"])
        #expect(Self.text(try Self.entry(repository, "berit")) == "A word given, in color.")
    }

    @Test("le britannique d'abord, puis l'anglais, puis le français")
    func britishThenEnglishThenFrench() throws {
        var files = Self.english
        files["glossary/en-GB/index.json"] = Self.britishIndex
        files["glossary/en-GB/b.json"] = Self.britishPartB
        let repository = try Self.repository(bundle: files, languages: ["en-GB", "en"])
        #expect(try Self.entry(repository, "berit")?.title == "bəřīth (en-GB)")
        #expect(Self.text(try Self.entry(repository, "berit")) == "A word given, in colour.")
        #expect(try Self.entry(repository, "nefesh")?.title == "nèfèsh (en)")
        #expect(try Self.entry(repository, "shalom") == Self.french[2])
    }

    @Test("une variante sans sa part laisse répondre sa langue")
    func aVariantWithoutItsPartLeavesItsLanguage() throws {
        var files = Self.english
        files["glossary/en-GB/index.json"] = Self.britishIndex
        let repository = try Self.repository(bundle: files, languages: ["en-GB", "en"])
        #expect(try Self.entry(repository, "berit")?.title == "bəřīth (en)")
    }

    @Test("une clé de part qui sortirait du dossier est écartée")
    func anUnsafePartKeyIsIgnored() throws {
        let hostile = #"""
            {"schema":1,"entries":{"berit":{"title":"bəřīth (en)","part":"../b"}}}
            """#
        let repository = try Self.repository(
            bundle: ["glossary/en/index.json": hostile, "glossary/b.json": Self.englishPartB],
            languages: ["en"])
        #expect(try Self.entry(repository, "berit") == Self.french[0])
    }

    @Test("le français du disque porte les traductions lui aussi")
    func frenchFromDiskIsOverlaidToo() throws {
        let glossary = #"""
            {"schema":1,"entries":[{"lemma":"berit","title":"bəřīth","tagged":true,"forms":[],"count":3,"bodyCount":3,"glossCount":0,"definition":[{"t":"para","nodes":[{"t":"text","v":"Du disque."}]}]}]}
            """#
        var disk = Self.english
        disk["glossary.json"] = glossary
        let repository = try Self.repository(disk: disk, languages: ["en"])
        let berit = try Self.entry(repository, "berit")
        #expect(berit?.title == "bəřīth (en)")
        #expect(berit?.count == 3)
        #expect(try repository.entries().count == 1)
    }
}

// MARK: - Le téléchargement

@Suite("Le téléchargement des mots d'or traduits")
struct GlossaryTranslationsDownloadTests {
    typealias Downloads = ShemotDownloadTests
    typealias Fixtures = GlossaryTranslationsTests

    /// Un manifeste qui porte les mots d'or de deux langues.
    static func publishTwoLanguages(_ site: Downloads.Site) {
        var published = Downloads.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8)])
        // swiftlint:disable:next force_try force_cast
        var root = try! JSONSerialization.jsonObject(with: published.manifest) as! [String: Any]
        var languages: [String: Any] = [:]
        let spanishIndex = #"{"schema":1,"entries":{"berit":{"title":"bəřīth (es)","part":"b"}}}"#
        for (language, index, parts) in [
            ("en", Fixtures.englishIndex, ["b": Fixtures.englishPartB, "n": Fixtures.englishPartN]),
            ("es", spanishIndex, ["b": Fixtures.englishPartB]),
        ] {
            let indexData = Data(index.utf8)
            let indexPath = "glossary/\(language)/index.\(CorpusUpdater.empreinte(indexData)).json"
            published.files[indexPath] = indexData
            var partEntries: [String: Any] = [:]
            for (key, content) in parts {
                let data = Data(content.utf8)
                let path = "glossary/\(language)/\(key).\(CorpusUpdater.empreinte(data)).json"
                published.files[path] = data
                partEntries[key] = Downloads.entry(path, data)
            }
            languages[language] = ["index": Downloads.entry(indexPath, indexData), "parts": partEntries]
        }
        root["glossary"] = ["languages": languages]
        // swiftlint:disable:next force_try
        published.manifest = try! JSONSerialization.data(withJSONObject: root)
        Downloads.publish(site, published)
    }

    @Test("seuls les mots d'or de la langue de l'interface descendent")
    func onlyTheInterfaceLanguageIsDownloaded() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publishTwoLanguages(site)

        _ = try await ShemotTranslationsDownloadTests.updater(site, folder, language: "en")
            .synchroniser()

        let fm = FileManager.default
        for file in ["index", "b", "n"] {
            #expect(fm.fileExists(
                atPath: folder.appendingPathComponent("glossary/en/\(file).json").path))
        }
        #expect(!fm.fileExists(atPath: folder.appendingPathComponent("glossary/es").path))
        #expect(!site.requested.contains { $0.contains("/glossary/es/") })
        // Et ce qui est posé se lit dans la langue.
        let repository = DiskGlossaryRepository(
            dossier: folder, socle: Fixtures.French(),
            bundle: try Fixtures.bundle(), languages: ["en"])
        #expect(try Fixtures.entry(repository, "nefesh")?.title == "nèfèsh (en)")
    }

    @Test("en français, aucun mot d'or traduit ne descend")
    func frenchDownloadsNoTranslation() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publishTwoLanguages(site)

        _ = try await ShemotTranslationsDownloadTests.updater(site, folder, language: nil)
            .synchroniser()

        #expect(!site.requested.contains { $0.contains("/glossary/") })
        #expect(!FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("glossary").path))
    }

    /// Le site d'aujourd'hui : un manifeste sans `glossary`.
    @Test("un manifeste sans mots d'or traduits se lit comme avant")
    func manifestWithoutGlossaryStillReads() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Downloads.publish(site, Downloads.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8)]))

        let replaced = try await ShemotTranslationsDownloadTests.updater(
            site, folder, language: "en"
        ).synchroniser()

        #expect(replaced == 2)
        #expect(!site.requested.contains { $0.contains("/glossary/") })
    }
}
