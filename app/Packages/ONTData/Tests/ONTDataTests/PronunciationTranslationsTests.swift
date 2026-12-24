import Foundation
import ONTKit
import Testing

@testable import ONTData

/// La feuille de prononciation dans la langue de l'interface : la première
/// langue de la chaîne qui la porte, la française sinon — **entière**.
struct PronunciationTranslationsTests {
    static func sheetFile(_ title: String) -> String {
        #"{"schema":1,"title":"\#(title)","blocks":[{"t":"para","nodes":[{"t":"text","v":"\#(title)."}]}]}"#
    }

    static let french = ["prononciation.json": sheetFile("Comment se prononce ce qui est écrit")]

    static func repository(
        disk: [String: String] = [:], bundle: [String: String], languages: [String]
    ) throws -> DiskPrononciationRepository {
        DiskPrononciationRepository(
            dossier: ShemotPartsTests.folder(disk),
            bundle: try ShemotPartsTests.bundle(bundle), languages: languages)
    }

    @Test("la feuille s'ouvre dans la langue de l'interface")
    func theSheetReadsInTheInterfaceLanguage() throws {
        var files = Self.french
        files["prononciation/en.json"] = Self.sheetFile("How to say what is written")
        let repository = try Self.repository(bundle: files, languages: ["en"])
        #expect(repository.feuille()?.titre == "How to say what is written")
        #expect(repository.feuille()?.blocs == [.paragraph([.text("How to say what is written.")])])
    }

    @Test("une langue sans feuille garde la française")
    func aLanguageWithoutASheetKeepsFrench() throws {
        var files = Self.french
        files["prononciation/en.json"] = Self.sheetFile("How to say what is written")
        let repository = try Self.repository(bundle: files, languages: ["de"])
        #expect(repository.feuille()?.titre == "Comment se prononce ce qui est écrit")
    }

    @Test("en français, la feuille traduite n'est pas lue")
    func frenchInterfaceReadsFrench() throws {
        var files = Self.french
        files["prononciation/en.json"] = Self.sheetFile("How to say what is written")
        let repository = try Self.repository(bundle: files, languages: [])
        #expect(repository.feuille()?.titre == "Comment se prononce ce qui est écrit")
    }

    @Test("le britannique d'abord, l'anglais quand il n'a pas la sienne")
    func britishThenEnglish() throws {
        var files = Self.french
        files["prononciation/en.json"] = Self.sheetFile("How to say it, in color")
        let english = try Self.repository(bundle: files, languages: ["en-GB", "en"])
        #expect(english.feuille()?.titre == "How to say it, in color")

        files["prononciation/en-GB.json"] = Self.sheetFile("How to say it, in colour")
        let british = try Self.repository(bundle: files, languages: ["en-GB", "en"])
        #expect(british.feuille()?.titre == "How to say it, in colour")
    }

    @Test("le disque l'emporte sur le paquet, langue par langue")
    func theDiskWinsOverTheBundle() throws {
        var files = Self.french
        files["prononciation/en.json"] = Self.sheetFile("From the bundle")
        let repository = try Self.repository(
            disk: ["prononciation/en.json": Self.sheetFile("From the disk")],
            bundle: files, languages: ["en"])
        #expect(repository.feuille()?.titre == "From the disk")
    }

    @Test("un code de langue qui sortirait du dossier est écarté")
    func anUnsafeLanguageIsIgnored() throws {
        // Sur le disque, `prononciation/../en.json` désigne bien un fichier.
        let outside = [
            "en.json": Self.sheetFile("Outside the folder"),
            "prononciation/de.json": Self.sheetFile("Wie man es ausspricht"),
        ]
        let repository = try Self.repository(
            disk: outside, bundle: Self.french, languages: ["../en"])
        #expect(repository.feuille()?.titre == "Comment se prononce ce qui est écrit")
    }
}
