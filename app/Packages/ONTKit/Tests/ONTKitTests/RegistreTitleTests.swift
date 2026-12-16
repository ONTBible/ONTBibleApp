import Testing

@testable import ONTKit

/// « Le français reçu » allumé met le nom français **en titre** — décision de
/// Gloire du 10 décembre 2026, exception assumée à la §2.6 de la charte. Les
/// sections suivent la même règle.
struct RegistreTitleTests {
    @Test("allumé, le français est en titre et l'hébreu dessous")
    func frenchOnPutsTheBridgeInTitle() {
        #expect(Registre.title(ont: "Bereshit", french: "Genèse", receivedFrench: true, bothRegisters: false) == "Genèse")
        #expect(
            Registre.subtitle(ont: "Bereshit", french: "Genèse", gloss: nil, receivedFrench: true, bothRegisters: false)
                == "Bereshit")
        #expect(Registre.frenchIsTitle(french: "Genèse", receivedFrench: true, bothRegisters: false))
    }

    @Test("éteint, rien ne change : l'hébreu en titre, la glose dessous")
    func frenchOffChangesNothing() {
        #expect(
            Registre.title(ont: "Machazeh", french: "Apocalypse", receivedFrench: false, bothRegisters: false)
                == "Machazeh")
        #expect(
            Registre.subtitle(
                ont: "Machazeh", french: "Apocalypse", gloss: "le machazeh", receivedFrench: false, bothRegisters: false)
                == "le machazeh")
        #expect(!Registre.frenchIsTitle(french: "Apocalypse", receivedFrench: false, bothRegisters: false))
    }

    @Test("sans nom français, l'hébreu reste en titre même allumé")
    func withoutBridgeTheOntNameStays() {
        #expect(
            Registre.title(ont: "Chazon Ezra", french: " ", receivedFrench: true, bothRegisters: false) == "Chazon Ezra")
        #expect(!Registre.frenchIsTitle(french: nil, receivedFrench: true, bothRegisters: false))
    }

    /// La vitrine montre les deux registres sous un titre hébreu : un titre
    /// français ferait mentir ses captures.
    @Test("la vitrine garde l'hébreu en titre")
    func showcaseKeepsTheOntName() {
        #expect(Registre.title(ont: "Bereshit", french: "Genèse", receivedFrench: true, bothRegisters: true) == "Bereshit")
        #expect(!Registre.frenchIsTitle(french: "Genèse", receivedFrench: true, bothRegisters: true))
    }

    /// Le pont d'une section porte son article en minuscule, pour se lire sous
    /// l'hébreu. En titre il prend la majuscule — l'initiale, et elle seule.
    @Test("une section en titre prend sa majuscule initiale, et seulement elle")
    func sectionBridgeTakesACapitalInitial() {
        #expect(
            Registre.title(ont: "Kenesset", french: "l'Ancienne Alliance", receivedFrench: true, bothRegisters: false)
                == "L'Ancienne Alliance")
        #expect(
            Registre.title(
                ont: "Nistarot", french: "les Réalités voilées", receivedFrench: true, bothRegisters: false)
                == "Les Réalités voilées")
        #expect(
            Registre.subtitle(
                ont: "Kenesset", french: "l'Ancienne Alliance", gloss: "le Rassemblement", receivedFrench: true,
                bothRegisters: false) == "Kenesset")
        #expect(
            Registre.subtitle(
                ont: "Kenesset", french: "l'Ancienne Alliance", gloss: "le Rassemblement", receivedFrench: false,
                bothRegisters: false) == "le Rassemblement")
    }

    /// « Torah reste Torah » : un pont qui redit le nom hébreu ne se répète
    /// pas dessous — ni dans la vitrine.
    @Test("un pont qui redit le nom hébreu ne se lit pas deux fois")
    func aBridgeThatRepeatsTheNameIsNotRepeated() {
        #expect(Registre.title(ont: "Torah", french: "Torah", receivedFrench: true, bothRegisters: false) == "Torah")
        #expect(
            Registre.subtitle(ont: "Torah", french: "Torah", gloss: "la Fondation", receivedFrench: true, bothRegisters: false)
                == nil)
        #expect(
            Registre.subtitle(ont: "Torah", french: "Torah", gloss: "la Fondation", receivedFrench: false, bothRegisters: false)
                == "la Fondation")
        #expect(
            Registre.subtitle(ont: "Torah", french: "Torah", gloss: "la Fondation", receivedFrench: true, bothRegisters: true)
                == "la Fondation")
    }

    /// « la Torah, comme les Évangiles » (Gloire, 16/12/26). L'article ne
    /// fait pas un autre nom : « Torah » ne se répète pas sous « La Torah ».
    @Test("un pont qui ne diffère du nom que par l'article ne se lit pas deux fois")
    func aBridgeWithAnArticleIsNotRepeated() {
        #expect(Registre.title(ont: "Torah", french: "la Torah", receivedFrench: true, bothRegisters: false) == "La Torah")
        #expect(
            Registre.subtitle(ont: "Torah", french: "la Torah", gloss: "la Fondation", receivedFrench: true, bothRegisters: false)
                == nil)
        #expect(
            Registre.subtitle(ont: "Torah", french: "la Torah", gloss: "la Fondation", receivedFrench: false, bothRegisters: false)
                == "la Fondation")
        #expect(
            Registre.subtitle(ont: "Besorot", french: "les Évangiles", gloss: nil, receivedFrench: true, bothRegisters: false)
                == "Besorot")
    }
}
