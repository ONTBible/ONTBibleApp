import Foundation
import Testing
@testable import YouFeature

/// La rangée « Langue » du Compte nomme la langue de l'interface (#1099).
@Suite struct InterfaceLanguageTests {
    @Test("Chaque langue s'écrit dans sa langue, avec une capitale", arguments: [
        ("fr", "Français"), ("en", "English"), ("es", "Español"), ("de", "Deutsch"),
        ("ja", "日本語"), ("he", "עברית"),
    ])
    func namesItself(code: String, name: String) {
        #expect(InterfaceLanguage.currentName(localizations: [code]) == name)
    }

    @Test("Le chinois simplifié dit laquelle des deux écritures")
    func simplifiedChinese() {
        #expect(InterfaceLanguage.currentName(localizations: ["zh-Hans"]).contains("简体"))
    }

    @Test("Réglages montre toujours la rangée « Langue » où mène celle du Compte")
    func settingsAlwaysShowTheLanguage() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "UIPrefersShowingLanguageSettings") as? Bool == true)
    }
}
