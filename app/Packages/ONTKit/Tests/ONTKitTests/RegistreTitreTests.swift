import Testing

@testable import ONTKit

/// « Le français reçu » allumé met le nom français **en titre** — décision de
/// Gloire du 10 décembre 2026, exception assumée à la §2.6 de la charte.
struct RegistreTitreTests {
    @Test("allumé, le français est en titre et l'hébreu dessous")
    func allumeFrancaisEnTitre() {
        #expect(Registre.titre(ont: "Bereshit", french: "Genèse", francaisRecu: true, lesDeux: false) == "Genèse")
        #expect(
            Registre.sousTitre(ont: "Bereshit", french: "Genèse", glose: nil, francaisRecu: true, lesDeux: false)
                == "Bereshit")
        #expect(Registre.francaisEnTitre(french: "Genèse", francaisRecu: true, lesDeux: false))
    }

    @Test("éteint, rien ne change : l'hébreu en titre, la glose dessous")
    func eteintRienNeChange() {
        #expect(Registre.titre(ont: "Machazeh", french: "Apocalypse", francaisRecu: false, lesDeux: false) == "Machazeh")
        #expect(
            Registre.sousTitre(
                ont: "Machazeh", french: "Apocalypse", glose: "le machazeh", francaisRecu: false, lesDeux: false)
                == "le machazeh")
        #expect(!Registre.francaisEnTitre(french: "Apocalypse", francaisRecu: false, lesDeux: false))
    }

    @Test("sans nom français, l'hébreu reste en titre même allumé")
    func sansFrancaisLHebreuReste() {
        #expect(Registre.titre(ont: "Chazon Ezra", french: " ", francaisRecu: true, lesDeux: false) == "Chazon Ezra")
        #expect(!Registre.francaisEnTitre(french: nil, francaisRecu: true, lesDeux: false))
    }

    /// La vitrine montre les deux registres sous un titre hébreu : un titre
    /// français ferait mentir ses captures.
    @Test("la vitrine garde l'hébreu en titre")
    func laVitrineGardeLHebreu() {
        #expect(Registre.titre(ont: "Bereshit", french: "Genèse", francaisRecu: true, lesDeux: true) == "Bereshit")
        #expect(!Registre.francaisEnTitre(french: "Genèse", francaisRecu: true, lesDeux: true))
    }
}
