import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Les fiches de Shem traduites : dans la langue de l'interface quand la fiche
/// l'est, en français sinon — **fiche par fiche**.
///
/// Le pipeline émet `shemot/<langue>/index.json` (les titres des seules
/// fiches traduites) et `shemot/<langue>/<part>.json` (leurs corps, sous la
/// clé de part du français). Les exemples sont des noms publics de Bereshit.
struct ShemotTranslationsTests {
    // MARK: - Les fixtures

    /// `ʾavram` est traduit ; `ḥanokh` ne l'est pas.
    static let englishIndex = #"""
        {"schema":1,"titles":{"ʾavram":"ʾAvram, the high father"}}
        """#

    static let englishPartA = #"""
        {"schema":1,"definitions":{"ʾavram":[{"t":"para","nodes":[{"t":"text","v":"High father."}]}]}}
        """#

    static func frenchAndEnglish(englishParts: Bool = true) -> [String: String] {
        var files = [
            "shemot/index.json": ShemotPartsTests.index,
            "shemot/a.json": ShemotPartsTests.partA,
            "shemot/h.json": ShemotPartsTests.partH,
            "shemot/en/index.json": Self.englishIndex,
        ]
        if englishParts { files["shemot/en/a.json"] = Self.englishPartA }
        return files
    }

    private static func text(_ blocks: [Block]) -> String {
        blocks.map { block in
            guard case .paragraph(let nodes) = block else { return "" }
            return nodes.map { node in
                if case .text(let v) = node { v } else { "" }
            }.joined()
        }.joined()
    }

    private static func titles(_ entries: [ShemEntry]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: entries.map { ($0.lemma, $0.title) })
    }

    // MARK: - Le repli, fiche par fiche

    @Test("une fiche traduite s'ouvre dans la langue, une autre en français")
    func eachFicheFallsBackOnItsOwn() throws {
        let repository = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()), language: "en")
        let titles = Self.titles(try repository.entries())
        #expect(titles["ʾavram"] == "ʾAvram, the high father")
        #expect(titles["ḥanokh"] == "Ḥanokh")
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "High father.")
        #expect(Self.text(try repository.definition(of: "ḥanokh")) == "Dédié.")
        // Ce qui ne change pas avec la langue reste celui de l'index français.
        let avram = try #require(try repository.entries().first { $0.lemma == "ʾavram" })
        #expect(avram.hebrew == "אַבְרָם")
        #expect(avram.bodyCount == 61)
    }

    /// Le paquet n'embarque que l'index d'une langue trop lourde. Un titre
    /// anglais sur un corps français serait une fiche incohérente : sans sa
    /// part traduite, la fiche reste **entièrement** française.
    @Test("un index de langue sans la part laisse la fiche entièrement en français")
    func indexWithoutPartsKeepsTheWholeFicheFrench() throws {
        let repository = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish(englishParts: false)),
            language: "en")
        #expect(Self.titles(try repository.entries())["ʾavram"] == "ʾAvram")
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Père élevé.")
        #expect(repository.translatedTitles()?["ʾavram"] == nil)
    }

    /// La même chose une couche plus loin : le disque porte l'index anglais
    /// sans la part, et le paquet ne l'a pas non plus.
    @Test("un index de langue sur le disque sans part nulle part laisse la fiche en français")
    func diskIndexWithoutAnyPartKeepsTheFicheFrench() throws {
        let bundle = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish(englishParts: false)),
            language: "en")
        let disk = DiskShemotRepository(
            dossier: ShemotPartsTests.folder([
                "shemot/index.json": ShemotPartsTests.index,
                "shemot/a.json": ShemotPartsTests.partA,
                "shemot/en/index.json": Self.englishIndex,
            ]),
            socle: bundle, language: "en")
        #expect(Self.titles(try disk.entries())["ʾavram"] == "ʾAvram")
        #expect(Self.text(try disk.definition(of: "ʾavram")) == "Père élevé.")
        // La part arrive dans le paquet : la fiche bascule, titre et corps.
        let withPart = DiskShemotRepository(
            dossier: ShemotPartsTests.folder([
                "shemot/index.json": ShemotPartsTests.index,
                "shemot/a.json": ShemotPartsTests.partA,
                "shemot/en/index.json": Self.englishIndex,
            ]),
            socle: BundleShemotRepository(
                bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()), language: "en"),
            language: "en")
        #expect(Self.titles(try withPart.entries())["ʾavram"] == "ʾAvram, the high father")
        #expect(Self.text(try withPart.definition(of: "ʾavram")) == "High father.")
    }

    // MARK: - Le français, et les langues que le vault ne porte pas

    @Test("le français et une langue inconnue donnent le français")
    func frenchAndUnknownLanguagesReadFrench() throws {
        #expect(ShemotLanguage.vaultCode(for: "fr") == nil)
        #expect(ShemotLanguage.vaultCode(for: "fr-CA") == nil)
        #expect(ShemotLanguage.vaultCode(for: "pt-BR") == nil)
        #expect(ShemotLanguage.vaultCode(for: "zh-Hant") == nil)
        #expect(ShemotLanguage.vaultCode(for: nil) == nil)
        for localization in ["fr", "pt-BR"] {
            let repository = BundleShemotRepository(
                bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()),
                language: ShemotLanguage.vaultCode(for: localization))
            #expect(Self.titles(try repository.entries())["ʾavram"] == "ʾAvram")
            #expect(Self.text(try repository.definition(of: "ʾavram")) == "Père élevé.")
        }
    }

    @Test("une localisation se ramène au code de dossier du vault")
    func localizationsMapToVaultCodes() {
        #expect(ShemotLanguage.vaultCode(for: "en") == "en")
        #expect(ShemotLanguage.vaultCode(for: "en-GB") == "en")
        #expect(ShemotLanguage.vaultCode(for: "de_DE") == "de")
        #expect(ShemotLanguage.vaultCode(for: "es-419") == "es")
        #expect(ShemotLanguage.vaultCode(for: "he") == "he")
        #expect(ShemotLanguage.vaultCode(for: "iw") == "he")
        #expect(ShemotLanguage.vaultCode(for: "ja") == "ja")
        #expect(ShemotLanguage.vaultCode(for: "zh-Hans") == "zh-Hans")
        #expect(ShemotLanguage.vaultCode(for: "zh-Hans-CN") == "zh-Hans")
    }

    @Test("une langue que la source ne porte pas laisse tout en français")
    func missingLanguageReadsFrench() throws {
        let repository = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()), language: "de")
        #expect(repository.translatedTitles() == nil)
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Père élevé.")
    }

    // MARK: - Le disque et son socle

    /// Le cas de tout appareil déjà synchronisé, tant que le site ne publie
    /// pas les langues : le disque porte le français à jour, le paquet la
    /// traduction. Le disque ne doit pas la masquer.
    @Test("un disque sans la langue laisse répondre la traduction du paquet")
    func diskWithoutTheLanguageUsesTheBundleTranslation() throws {
        let bundle = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()), language: "en")
        let disk = DiskShemotRepository(
            dossier: ShemotPartsTests.folder([
                "shemot/index.json": ShemotPartsTests.index,
                "shemot/a.json": ShemotPartsTests.partA,
                "shemot/h.json": ShemotPartsTests.partH,
            ]),
            socle: bundle, language: "en")
        let titles = Self.titles(try disk.entries())
        #expect(titles["ʾavram"] == "ʾAvram, the high father")
        #expect(titles["ḥanokh"] == "Ḥanokh")
        #expect(Self.text(try disk.definition(of: "ʾavram")) == "High father.")
        #expect(Self.text(try disk.definition(of: "ḥanokh")) == "Dédié.")
    }

    /// Quand le disque porte la langue, il fait foi : une fiche qu'il ne
    /// traduit pas reste française, même si le paquet — plus ancien — la
    /// traduisait.
    @Test("un disque qui porte la langue fait foi, fiche par fiche")
    func diskLanguageWins() throws {
        let bundle = BundleShemotRepository(
            bundle: try ShemotPartsTests.bundle(Self.frenchAndEnglish()), language: "en")
        let disk = DiskShemotRepository(
            dossier: ShemotPartsTests.folder([
                "shemot/index.json": ShemotPartsTests.index,
                "shemot/a.json": ShemotPartsTests.partA,
                "shemot/en/index.json": #"{"schema":1,"titles":{}}"#,
            ]),
            socle: bundle, language: "en")
        #expect(Self.titles(try disk.entries())["ʾavram"] == "ʾAvram")
        #expect(Self.text(try disk.definition(of: "ʾavram")) == "Père élevé.")
    }
}

// MARK: - Le téléchargement

@Suite("Le téléchargement des fiches traduites")
struct ShemotTranslationsDownloadTests {
    typealias Downloads = ShemotDownloadTests

    /// Un manifeste qui porte deux langues, et un dossier où elles descendent.
    static func publishTwoLanguages(
        _ site: Downloads.Site, extra: [(String, Data, [String: Data])] = []
    ) {
        let index = Data(ShemotPartsTests.index.utf8)
        let partA = Data(ShemotPartsTests.partA.utf8)
        let english = Data(ShemotTranslationsTests.englishIndex.utf8)
        let englishA = Data(ShemotTranslationsTests.englishPartA.utf8)
        let spanish = Data(#"{"schema":1,"titles":{"ʾavram":"ʾAvram (es)"}}"#.utf8)
        var published = Downloads.manifest(
            whole: Data(ShemotPartsTests.whole.utf8), index: index, parts: ["a": partA])
        // swiftlint:disable:next force_try force_cast
        var root = try! JSONSerialization.jsonObject(with: published.manifest) as! [String: Any]
        var shemot = root["shemot"] as? [String: Any] ?? [:]
        var languages: [String: Any] = [:]
        for (language, languageIndex, parts) in [
            ("en", english, ["a": englishA]), ("es", spanish, [String: Data]()),
        ] + extra {
            let indexPath = "shemot/\(language)/index.\(CorpusUpdater.empreinte(languageIndex)).json"
            published.files[indexPath] = languageIndex
            var partEntries: [String: Any] = [:]
            for (key, data) in parts {
                let path = "shemot/\(language)/\(key).\(CorpusUpdater.empreinte(data)).json"
                published.files[path] = data
                partEntries[key] = Downloads.entry(path, data)
            }
            languages[language] = ["index": Downloads.entry(indexPath, languageIndex), "parts": partEntries]
        }
        shemot["languages"] = languages
        root["shemot"] = shemot
        // swiftlint:disable:next force_try
        published.manifest = try! JSONSerialization.data(withJSONObject: root)
        Downloads.publish(site, published)
    }

    static func updater(_ site: Downloads.Site, _ folder: URL, language: String?) -> CorpusUpdater {
        updater(site, folder, languages: language.map { [$0] } ?? [])
    }

    static func updater(_ site: Downloads.Site, _ folder: URL, languages: [String]) -> CorpusUpdater {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeCorpusSite.self]
        return CorpusUpdater(
            origine: site.origin, dossier: folder,
            session: URLSession(configuration: configuration),
            estampilleEmbarquee: Downloads.embarquee, languages: languages)
    }

    @Test("seule la langue de l'interface descend")
    func onlyTheInterfaceLanguageIsDownloaded() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publishTwoLanguages(site)

        _ = try await Self.updater(site, folder, language: "en").synchroniser()

        let fm = FileManager.default
        #expect(fm.fileExists(atPath: folder.appendingPathComponent("shemot/en/index.json").path))
        #expect(fm.fileExists(atPath: folder.appendingPathComponent("shemot/en/a.json").path))
        #expect(!fm.fileExists(atPath: folder.appendingPathComponent("shemot/es").path))
        #expect(!site.requested.contains { $0.contains("/shemot/es/") })
        // Et ce qui est posé se lit dans la langue.
        let repository = DiskShemotRepository(dossier: folder, socle: NoTranslations(), language: "en")
        #expect(try repository.definition(of: "ʾavram").count == 1)
        #expect(try repository.entries().first { $0.lemma == "ʾavram" }?.title == "ʾAvram, the high father")
    }

    @Test("en français, aucune langue ne descend")
    func frenchDownloadsNoLanguage() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Self.publishTwoLanguages(site)

        _ = try await Self.updater(site, folder, language: nil).synchroniser()

        #expect(!site.requested.contains { $0.contains("/shemot/en/") || $0.contains("/shemot/es/") })
        #expect(FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("shemot/index.json").path))
    }

    /// Le site d'aujourd'hui : un manifeste sans `languages`. Il doit se
    /// décoder, et le français descendre comme avant.
    @Test("un manifeste sans langues se lit comme avant")
    func manifestWithoutLanguagesStillReads() async throws {
        let site = Downloads.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        Downloads.publish(site, Downloads.manifest(
            whole: Data(ShemotPartsTests.whole.utf8),
            index: Data(ShemotPartsTests.index.utf8),
            parts: ["a": Data(ShemotPartsTests.partA.utf8)]))

        let replaced = try await Self.updater(site, folder, language: "en").synchroniser()

        #expect(replaced == 2)
        #expect(!FileManager.default.fileExists(
            atPath: folder.appendingPathComponent("shemot/en/index.json").path))
    }
}

private struct NoTranslations: ShemotRepository {
    func entries() throws -> [ShemEntry] { [] }
    func definition(of lemma: String) throws -> [Block] {
        throw ShemDefinitionFailure.unavailable(lemma: lemma)
    }
}
