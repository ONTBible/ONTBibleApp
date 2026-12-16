import Foundation
import Testing

@testable import ONTKit

/// **Le nom court par défaut, le complet pour qui l'allume** (Gloire,
/// 16/12/26), et le numéro en hébreu ou en chiffre. Exemples publics
/// seulement : les noms courts de l'atelier ne vivent pas dans ce dépôt.
@Suite("Le nom des livres — court ou complet, Alef ou 1")
struct BookNamingTests {
    @Test("Par défaut : le nom court du vault, le numéro en hébreu")
    func defaultIsShortAndHebrew() {
        let naming = BookNaming.standard
        #expect(naming.name(title: "El Titos", short: "Titos") == "Titos")
        #expect(naming.name(title: "Igeret Yohanan Alef", short: "Yohanan Alef") == "Yohanan Alef")
    }

    @Test("Un livre sans nom court garde son titre")
    func noShortNameKeepsTheTitle() {
        #expect(BookNaming.standard.name(title: "Bereshit", short: nil) == "Bereshit")
        #expect(BookNaming.standard.name(title: "Bereshit", short: "") == "Bereshit")
    }

    @Test("Noms complets : le titre du vault, même quand un nom court existe")
    func fullNamesUseTheTitle() {
        let naming = BookNaming(full: true)
        #expect(naming.name(title: "El Titos", short: "Titos") == "El Titos")
    }

    @Test("En chiffres : le numéro final passe devant, court comme complet")
    func digitsMoveTheNumberToTheFront() {
        let short = BookNaming(numbering: .digits)
        #expect(short.name(title: "El ha-Qorintiyim Bet", short: "Qorintiyim Bet") == "2 Qorintiyim")
        #expect(short.name(title: "Igeret Yohanan Gimel", short: "Yohanan Gimel") == "3 Yohanan")
        let full = BookNaming(full: true, numbering: .digits)
        #expect(full.name(title: "El ha-Qorintiyim Alef", short: "Qorintiyim Alef") == "1 El ha-Qorintiyim")
    }

    @Test("La minuscule compte : le vault écrit « alef » dans certains titres")
    func lowercaseOrdinalIsRecognized() {
        let naming = BookNaming(full: true, numbering: .digits)
        #expect(naming.name(title: "El Timotiyos alef", short: nil) == "1 El Timotiyos")
    }

    /// Sans cette garde, « Ruaḥ » seul ou un nom qui finirait par un mot
    /// voisin serait coupé : seul un numéro **en dernier mot**, précédé d'un
    /// nom, se déplace.
    @Test("Un nom sans numéro final ne bouge pas, ni un numéro seul")
    func onlyATrailingOrdinalMoves() {
        let naming = BookNaming(numbering: .digits)
        #expect(naming.name(title: "Marqus", short: nil) == "Marqus")
        #expect(naming.name(title: "Divrei Hayamim", short: nil) == "Divrei Hayamim")
        #expect(naming.name(title: "Alef", short: nil) == "Alef")
        #expect(naming.name(title: "Shir Hashirim", short: nil) == "Shir Hashirim")
    }

    /// Un réglage enregistré avant ce chantier n'a aucune de ces clés : il
    /// doit se relire avec le nom court et l'hébreu, l'état par défaut.
    @Test("Des préférences d'avant se relisent avec le nom court et l'hébreu")
    func olderPreferencesDecodeToTheDefault() throws {
        let older = try JSONEncoder().encode(["french": false])
        let preferences = try JSONDecoder().decode(ReadingPreferences.self, from: older)
        #expect(preferences.fullBookNames == false)
        #expect(preferences.bookNumbering == .hebrew)
        #expect(preferences.bookNaming == .standard)
    }

    @Test("Les deux réglages font l'aller-retour")
    func preferencesRoundTrip() throws {
        var preferences = ReadingPreferences.default
        preferences.fullBookNames = true
        preferences.bookNumbering = .digits
        let data = try JSONEncoder().encode(preferences)
        let decoded = try JSONDecoder().decode(ReadingPreferences.self, from: data)
        #expect(decoded.bookNaming == BookNaming(full: true, numbering: .digits))
    }
}
