import Foundation
import ONTKit
import Testing

/// Le pont suit la langue choisie, indépendamment de l'interface.
///
/// Demande de Gloire, 10 décembre 2026 : l'interface en anglais, les ponts en
/// français — ou l'inverse. Ces épreuves tournent dans l'app hôte, dont le
/// bundle porte la table `Ponts` ; elles interrogent `bridge(_:in:)`, la forme
/// pure, pour ne jamais toucher à l'état partagé pendant que d'autres
/// épreuves tournent en parallèle.
@Suite("La langue du pont")
struct BridgeLanguageTests {

    @Test("chaque langue rend son nom reçu")
    func eachLanguageGivesItsReceivedName() {
        #expect(Registre.bridge("la Loi", in: "en") == "the Law")
        #expect(Registre.bridge("la Loi", in: "de") == "das Gesetz")
        #expect(Registre.bridge("Romains", in: "zh-Hans") == "罗马书")
        #expect(Registre.bridge("Apocalypse", in: "he") == "חזון יוחנן")
    }

    @Test("le français rend le pont du corpus tel quel")
    func frenchIsTheCorpusBridge() {
        #expect(Registre.bridge("la Loi", in: "fr") == "la Loi")
    }

    /// Un pont que la table ne connaît pas — un livre ajouté par le vault
    /// avant sa traduction — reste en français plutôt que de disparaître.
    /// `check-translations.py` rougit pour qu'il n'y reste pas.
    @Test("un pont inconnu reste en français")
    func unknownBridgeStaysFrench() {
        #expect(Registre.bridge("Un livre de demain", in: "en") == "Un livre de demain")
    }

    @Test("une langue sans dossier retombe sur l'interface")
    func unknownLanguageFallsBackToMainBundle() {
        #expect(Registre.bundle(for: "xx") == Bundle.main)
        #expect(Registre.bundle(for: nil) == Bundle.main)
    }

    @Test("pas de pont, pas de nom")
    func noBridgeNoName() {
        #expect(Registre.bridge(nil, in: "en") == nil)
        #expect(Registre.bridge("  ", in: "en") == nil)
    }

    /// La liste du réglage et la table doivent parler des mêmes langues : une
    /// langue proposée sans traduction rendrait le français en silence.
    @Test("chaque langue proposée a sa table")
    func everyOfferedLanguageHasATable() {
        for language in Registre.bridgeLanguages where language.code != "fr" {
            #expect(
                Registre.bridge("la Loi", in: language.code) != "la Loi",
                "« \(language.name) » est proposée sans ponts traduits")
        }
    }
}

/// Les ponts de l'atelier passent avant la table publique, et ne la
/// remplacent pas : une section que seul l'atelier porte se traduit par son
/// paquet, un livre public garde sa table.
@Suite("Les ponts de l'atelier")
struct WorkshopBridgeTests {
    private let workshop = ["Une section de demain": ["en": "A Section of Tomorrow"]]

    @Test("un pont de l'atelier se traduit par son paquet")
    func workshopBridgeComesFromThePackage() {
        #expect(Registre.bridge("Une section de demain", in: "en", workshop: workshop)
            == "A Section of Tomorrow")
    }

    @Test("sans traduction dans le paquet, la table publique répond")
    func publicTableStillAnswers() {
        #expect(Registre.bridge("la Loi", in: "en", workshop: workshop) == "the Law")
    }

    @Test("en français, le pont reste celui du corpus")
    func frenchIgnoresTheWorkshopTable() {
        #expect(Registre.bridge("Une section de demain", in: "fr", workshop: workshop)
            == "Une section de demain")
    }

    @Test("un paquet sans ponts.json n'en a aucun")
    func missingFileMeansNoBridges() {
        let absent = URL(fileURLWithPath: "/nonexistent/ponts.json")
        #expect(Registre.workshopBridges(from: absent).isEmpty)
    }

    @Test("un ponts.json illisible n'efface rien")
    func unreadableFileMeansNoBridges() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("ponts-\(UUID().uuidString).json")
        try Data("pas du json".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(Registre.workshopBridges(from: file).isEmpty)
    }

    @Test("un ponts.json bien formé se lit")
    func wellFormedFileIsRead() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("ponts-\(UUID().uuidString).json")
        try JSONEncoder().encode(workshop).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(Registre.workshopBridges(from: file) == workshop)
    }
}
