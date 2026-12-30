import Foundation
import Testing

@testable import ONTKit

/// **Ouvrir ailleurs un verset que l'ONT ne porte pas** (Gloire, 10/12/26).
/// Les adresses sont celles que les deux apps lisent : relevées dans le code
/// de Bible Strong (`systemLinks-test.ts`) et sur bible.com, Louis Segond 1910
/// (identifiant 93).
@Suite("Les Bibles externes — l'adresse d'un verset")
struct ExternalBibleTests {
    @Test("YouVersion : bible.com, Louis Segond, le code USFM en majuscules")
    func youVersionAddresses() {
        #expect(
            ExternalBible.youVersion.url(usfm: "PSA", chapter: 16, verses: 7...7)?.absoluteString
                == "https://www.bible.com/bible/93/PSA.16.7")
        #expect(
            ExternalBible.youVersion.url(usfm: "JHN", chapter: 3, verses: 16...18)?.absoluteString
                == "https://www.bible.com/bible/93/JHN.3.16-18")
        #expect(
            ExternalBible.youVersion.url(usfm: "GEN", chapter: 1, verses: nil)?.absoluteString
                == "https://www.bible.com/bible/93/GEN.1")
    }

    @Test("Bible Strong : bible-strong.app, Louis Segond, le code en minuscules")
    func bibleStrongAddresses() {
        #expect(
            ExternalBible.bibleStrong.url(usfm: "PSA", chapter: 16, verses: 7...7)?.absoluteString
                == "https://bible-strong.app/bible/lsg/psa/16/7")
        #expect(
            ExternalBible.bibleStrong.url(usfm: "JHN", chapter: 3, verses: 16...18)?.absoluteString
                == "https://bible-strong.app/bible/lsg/jhn/3/16-18")
        #expect(
            ExternalBible.bibleStrong.url(usfm: "1CO", chapter: 13, verses: nil)?.absoluteString
                == "https://bible-strong.app/bible/lsg/1co/13")
    }

    @Test("un code qui n'en est pas un ne forme aucune adresse")
    func aMalformedCodeGivesNoAddress() {
        #expect(ExternalBible.youVersion.url(usfm: "", chapter: 1, verses: nil) == nil)
        #expect(ExternalBible.bibleStrong.url(usfm: "PSAUMES", chapter: 1, verses: nil) == nil)
        #expect(ExternalBible.youVersion.url(usfm: "PSA", chapter: 0, verses: nil) == nil)
    }

    @Test("chaque app a sa fiche App Store et le schéma qui dit qu'elle est installée")
    func storeAndProbe() {
        #expect(ExternalBible.youVersion.appStoreURL.absoluteString == "https://apps.apple.com/app/id282935706")
        #expect(ExternalBible.bibleStrong.appStoreURL.absoluteString == "https://apps.apple.com/app/id1454738221")
        #expect(ExternalBible.youVersion.installationProbe.absoluteString == "youversion://")
        #expect(ExternalBible.bibleStrong.installationProbe.absoluteString == "com.smontlouis.biblestrong://")
    }

    @Test("absente, YouVersion a son site ; Bible Strong n'a pas de page de verset (#1145)")
    func onlyYouVersionShowsVersesWithoutItsApp() {
        #expect(ExternalBible.youVersion.canShowVerses(installed: false))
        #expect(!ExternalBible.bibleStrong.canShowVerses(installed: false))
        #expect(ExternalBible.allCases.allSatisfy { $0.canShowVerses(installed: true) })
    }

    @Test("les réglages d'avant se relisent : aucune Bible externe, interrupteur éteint")
    func oldPreferencesDecode() throws {
        let old = try JSONDecoder().decode(ReadingPreferences.self, from: Data(#"{"french":true}"#.utf8))
        #expect(old.externalBible == nil)
        #expect(old.opensMissingVersesExternally == false)
    }

    @Test("remettre l'affichage au départ garde la Bible externe")
    func resettingDisplayKeepsTheExternalBible() {
        var preferences = ReadingPreferences.default
        preferences.externalBible = .bibleStrong
        preferences.opensMissingVersesExternally = true
        preferences.textSize = 30
        let reset = preferences.resettingDisplay()
        #expect(reset.externalBible == .bibleStrong)
        #expect(reset.opensMissingVersesExternally)
        #expect(reset.textSize == ReadingPreferences.default.textSize)
    }
}
