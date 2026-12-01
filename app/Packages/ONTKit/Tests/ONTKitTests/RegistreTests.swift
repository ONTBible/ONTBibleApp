import Testing

@testable import ONTKit

/// Le choix entre le pont français et la glose.
///
/// La règle tenait en trois lignes et était recopiée dans les vues — c'est
/// précisément pour ça qu'un écran a fini par ne pas l'appliquer. Elle est
/// maintenant à un seul endroit, et éprouvée ici.
struct RegistreTests {
    @Test("le français reçu allumé rend le pont")
    func lePontQuandOnLeDemande() {
        #expect(
            Registre.second(
                french: "Actes des Apôtres", glose: "les gevurot de YHWH par ses neviim",
                francaisRecu: true) == "Actes des Apôtres")
    }

    @Test("le français reçu éteint rend la glose")
    func laGloseQuandOnLEteint() {
        #expect(
            Registre.second(
                french: "Actes des Apôtres", glose: "les gevurot de YHWH par ses neviim",
                francaisRecu: false) == "les gevurot de YHWH par ses neviim")
    }

    /// *Ketouvim* est « Écrits » des deux côtés : le corpus ne lui donne pas
    /// de glose, et la ligne doit retomber sur le pont plutôt que disparaître.
    @Test("sans glose, la ligne retombe sur le français")
    func sansGloseOnGardeLePont() {
        #expect(
            Registre.second(french: "Écrits", glose: nil, francaisRecu: false) == "Écrits")
    }

    @Test("sans rien à dire, la ligne disparaît")
    func rienNAfficheRien() {
        #expect(Registre.second(french: nil, glose: nil, francaisRecu: false) == nil)
        #expect(Registre.second(french: "", glose: nil, francaisRecu: true) == nil)
    }
}

/// Le troisième registre — les deux noms, pour la vitrine seule.
///
/// Décision de l'auteur du 28 novembre 2026. Il n'est pas accessible dans
/// l'interface : le réglage du lecteur garde ses deux positions, et
/// `scripts/captures.sh` allume celui-ci par un argument de lancement.
///
/// **`lesDeux` est passé explicitement partout ici**, et jamais lu depuis
/// `Registre.vitrine` : une épreuve qui dépendrait de l'environnement du
/// processus mesurerait comment on l'a lancée, pas ce que la règle décide.
struct RegistreDeLaVitrineTests {
    @Test("les deux noms, la glose devant et le pont entre parenthèses")
    func lesDeuxNoms() {
        #expect(
            Registre.second(
                french: "Écrits apocalyptiques", glose: "les Réalités voilées",
                francaisRecu: true, lesDeux: true
            ) == "les Réalités voilées (Écrits apocalyptiques)")
    }

    /// Le réglage du lecteur ne doit **rien** changer en vitrine : l'affiche
    /// montre les deux registres quel que soit l'état dans lequel la campagne
    /// trouve l'app.
    @Test("en vitrine, le réglage du lecteur n'a plus d'effet")
    func leReglageNeCompteePlus() {
        for recu in [true, false] {
            #expect(
                Registre.second(
                    french: "Prophètes", glose: "ceux qui portent le davar",
                    francaisRecu: recu, lesDeux: true
                ) == "ceux qui portent le davar (Prophètes)")
        }
    }

    /// ## La garde du redoublement, retournée contre son cas réel
    ///
    /// Relevée par la session macOS : `Ketouvim` paraît dans ses captures, et
    /// sa glose redirait son pont. ==Sans cette garde, la vitrine afficherait
    /// « Écrits (Écrits) »== — une parenthèse qui n'apprend rien, sur une
    /// affiche vue par quelqu'un qui découvre le projet.
    ///
    /// L'épreuve pose donc le cas exact, et non un cas fabriqué.
    @Test("une glose qui redit le pont ne se redouble pas")
    func pasDeRedoublement() {
        #expect(
            Registre.second(
                french: "Écrits", glose: "Écrits", francaisRecu: true, lesDeux: true
            ) == "Écrits")
    }

    /// La casse et les accents ne font pas deux mots.
    @Test("« écrits » redit « Écrits », majuscule et accent compris")
    func leRedoublementIgnoreLaCasseEtLesAccents() {
        #expect(
            Registre.second(
                french: "Écrits", glose: "ecrits", francaisRecu: false, lesDeux: true
            ) == "Écrits")
    }

    /// ## Un seul registre se rend seul
    ///
    /// Confirmé par l'auteur : `Kenesset` n'a pas de glose et reste « le
    /// Rassemblement », `Ketouvim` reste « Écrits ». ==Un mot qui n'a qu'un
    /// registre n'a pas de pont à faire==, et la règle de la vitrine suppose
    /// deux registres.
    @Test("sans glose, le pont se rend seul — pas de parenthèse vide")
    func unSeulRegistre() {
        #expect(
            Registre.second(
                french: "le Rassemblement", glose: nil, francaisRecu: true, lesDeux: true
            ) == "le Rassemblement")
        #expect(
            Registre.second(
                french: nil, glose: "la Fondation", francaisRecu: true, lesDeux: true
            ) == "la Fondation")
        #expect(
            Registre.second(french: nil, glose: nil, francaisRecu: true, lesDeux: true) == nil)
    }

    /// Une chaîne d'espaces n'est pas un nom.
    @Test("un registre blanc compte pour absent")
    func unRegistreBlanc() {
        #expect(
            Registre.second(
                french: "Écrits", glose: "   ", francaisRecu: false, lesDeux: true
            ) == "Écrits")
    }

    /// ## L'interface ne doit pas bouger
    ///
    /// C'est la moitié de la décision qu'on oublierait le plus facilement :
    /// hors vitrine, **rien** ne change pour le lecteur. Cette épreuve rougirait
    /// si `lesDeux` fuyait vers son écran.
    @Test("hors vitrine, le lecteur voit exactement ce qu'il voyait")
    func horsVitrineRienNeChange() {
        #expect(
            Registre.second(
                french: "Écrits apocalyptiques", glose: "les Réalités voilées",
                francaisRecu: true, lesDeux: false
            ) == "Écrits apocalyptiques")
        #expect(
            Registre.second(
                french: "Écrits apocalyptiques", glose: "les Réalités voilées",
                francaisRecu: false, lesDeux: false
            ) == "les Réalités voilées")
    }

    /// L'en-tête de la table d'un livre passe par la même règle, avec ses deux
    /// mots posés à la main — il n'a pas de donnée derrière.
    @Test("l'en-tête des unités compose comme le reste")
    func lEnTeteDesUnites() {
        #expect(
            Registre.second(
                french: "Chapitres", glose: "Parashiot", francaisRecu: true, lesDeux: true
            ) == "Parashiot (Chapitres)")
        #expect(
            Registre.second(
                french: "Chapitres", glose: "Parashiot", francaisRecu: true, lesDeux: false
            ) == "Chapitres")
    }
}
