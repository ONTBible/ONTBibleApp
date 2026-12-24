import Foundation
import ONTKit
import Testing

@testable import ONTData

/// La variante britannique des fiches : `en-GB`, puis `en`, puis le français —
/// **fiche par fiche**.
///
/// `shemot/en-GB/` ne porte que les fiches dont l'orthographe britannique
/// diffère de l'anglais. Ici `ʾavram` a les trois, `ḥanokh` l'anglais et le
/// français, `hevel` le français seul. Les exemples sont des noms publics de
/// Bereshit.
struct ShemotRegionalVariantTests {
    static let englishIndex = #"""
        {"schema":1,"titles":{"ʾavram":"ʾAvram, the honored father","ḥanokh":"Ḥanokh, the dedicated"}}
        """#

    static let englishPartA = #"""
        {"schema":1,"definitions":{"ʾavram":[{"t":"para","nodes":[{"t":"text","v":"Honored father."}]}]}}
        """#

    static let englishPartH = #"""
        {"schema":1,"definitions":{"ḥanokh":[{"t":"para","nodes":[{"t":"text","v":"Dedicated."}]}]}}
        """#

    static let britishIndex = #"""
        {"schema":1,"titles":{"ʾavram":"ʾAvram, the honoured father"}}
        """#

    static let britishPartA = #"""
        {"schema":1,"definitions":{"ʾavram":[{"t":"para","nodes":[{"t":"text","v":"Honoured father."}]}]}}
        """#

    static func threeLayers(britishParts: Bool = true) -> [String: String] {
        var files = [
            "shemot/index.json": ShemotPartsTests.index,
            "shemot/a.json": ShemotPartsTests.partA,
            "shemot/h.json": ShemotPartsTests.partH,
            "shemot/en/index.json": Self.englishIndex,
            "shemot/en/a.json": Self.englishPartA,
            "shemot/en/h.json": Self.englishPartH,
            "shemot/en-GB/index.json": Self.britishIndex,
        ]
        if britishParts { files["shemot/en-GB/a.json"] = Self.britishPartA }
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

    /// Un dépôt dont le paquet porte `files`, sur un disque vide.
    private static func repository(
        _ files: [String: String], languages: [String]
    ) throws -> ChainedShemotRepository {
        ChainedShemotRepository(
            dossier: ShemotPartsTests.folder([:]),
            bundle: try ShemotPartsTests.bundle(files),
            languages: languages)
    }

    // MARK: - Quelle chaîne pour quel appareil

    @Test("l'anglais d'un appareil britannique lit en-GB puis en")
    func britishEnglishReadsTheVariantThenEnglish() {
        #expect(ShemotLanguage.chain(for: "en", region: "GB") == ["en-GB", "en"])
        #expect(ShemotLanguage.chain(for: "en-GB", region: "GB") == ["en-GB", "en"])
        #expect(ShemotLanguage.chain(for: "en", region: "gb") == ["en-GB", "en"])
    }

    @Test("ailleurs, une seule langue — et le français n'en a aucune")
    func otherRegionsReadOneLanguage() {
        #expect(ShemotLanguage.chain(for: "en", region: "US") == ["en"])
        #expect(ShemotLanguage.chain(for: "en", region: nil) == ["en"])
        // La région seule ne fait pas la variante : il faut l'anglais.
        #expect(ShemotLanguage.chain(for: "de", region: "GB") == ["de"])
        #expect(ShemotLanguage.chain(for: "fr", region: "GB") == [])
        #expect(ShemotLanguage.chain(for: nil, region: "GB") == [])
    }

    // MARK: - Le repli, fiche par fiche

    @Test("chaque fiche prend la langue la plus particulière qui la traduit")
    func eachFicheTakesItsMostParticularLanguage() throws {
        let repository = try Self.repository(Self.threeLayers(), languages: ["en-GB", "en"])
        let titles = Self.titles(try repository.entries())
        #expect(titles["ʾavram"] == "ʾAvram, the honoured father")
        #expect(titles["ḥanokh"] == "Ḥanokh, the dedicated")
        #expect(titles["hevel"] == "Hevel")
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Honoured father.")
        #expect(Self.text(try repository.definition(of: "ḥanokh")) == "Dedicated.")
        // Ce qui ne change pas avec la langue reste celui de l'index français.
        let avram = try #require(try repository.entries().first { $0.lemma == "ʾavram" })
        #expect(avram.hebrew == "אַבְרָם")
        #expect(repository.translatedTitles()?["ʾavram"] == "ʾAvram, the honoured father")
        #expect(repository.translatedTitles()?["ḥanokh"] == "Ḥanokh, the dedicated")
    }

    /// La règle de #911, un étage plus haut : sans sa part britannique, la
    /// fiche ne prend pas le titre britannique — elle descend à l'anglais,
    /// titre et corps ensemble.
    @Test("un index en-GB sans sa part laisse la fiche à l'anglais, titre compris")
    func variantIndexWithoutItsPartFallsToEnglish() throws {
        let repository = try Self.repository(
            Self.threeLayers(britishParts: false), languages: ["en-GB", "en"])
        #expect(Self.titles(try repository.entries())["ʾavram"] == "ʾAvram, the honored father")
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Honored father.")
    }

    @Test("hors du Royaume-Uni, le dossier en-GB n'est pas lu")
    func otherRegionsNeverReadTheVariant() throws {
        let english = try Self.repository(Self.threeLayers(), languages: ["en"])
        #expect(Self.titles(try english.entries())["ʾavram"] == "ʾAvram, the honored father")
        #expect(Self.text(try english.definition(of: "ʾavram")) == "Honored father.")
        let french = try Self.repository(Self.threeLayers(), languages: [])
        #expect(Self.titles(try french.entries())["ʾavram"] == "ʾAvram")
        #expect(Self.text(try french.definition(of: "ʾavram")) == "Père élevé.")
        #expect(french.translatedTitles() == nil)
    }

    // MARK: - Ce qui descend du site

    @Test("un appareil britannique télécharge en-GB et en, rien d'autre")
    func britishDeviceDownloadsBothFolders() async throws {
        let site = ShemotDownloadTests.Site()
        defer { site.forget() }
        let folder = ShemotPartsTests.folder([:])
        ShemotTranslationsDownloadTests.publishTwoLanguages(site, extra: [
            ("en-GB", Data(Self.britishIndex.utf8), ["a": Data(Self.britishPartA.utf8)]),
        ])

        _ = try await ShemotTranslationsDownloadTests.updater(
            site, folder, languages: ["en-GB", "en"]
        ).synchroniser()

        let fm = FileManager.default
        for path in ["shemot/en-GB/index.json", "shemot/en-GB/a.json", "shemot/en/index.json", "shemot/en/a.json"] {
            #expect(fm.fileExists(atPath: folder.appendingPathComponent(path).path))
        }
        #expect(!site.requested.contains { $0.contains("/shemot/es/") })
        // Et ce qui est posé se lit dans la variante.
        let repository = ChainedShemotRepository(
            dossier: folder,
            bundle: try ShemotPartsTests.bundle(["shemot/index.json": ShemotPartsTests.index]),
            languages: ["en-GB", "en"])
        #expect(Self.text(try repository.definition(of: "ʾavram")) == "Honoured father.")
    }
}
