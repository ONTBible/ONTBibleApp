import XCTest

/// L'écran de profil, tel qu'il s'affiche.
@MainActor
final class ProfilTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication.ont()
        app.launch()
        Thread.sleep(forTimeInterval: 7)
    }

    /// Vide un champ, quel que soit ce qu'il portait.
    ///
    /// **On le désigne par son identifiant, jamais par son invite** : l'invite
    /// s'efface dès qu'il y a du texte, donc un relevé qui la cherche trouve le
    /// champ vide et le perd rempli. C'est ce qui a fait échouer ce test au
    /// second passage, alors qu'il avait passé au premier.
    private func vider(_ champ: XCUIElement) {
        champ.tap()
        guard let texte = champ.value as? String, !texte.isEmpty else { return }
        champ.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: texte.count))
    }

    func testLEcranDeProfilSeRemplitEtSeRelit() {
        app.buttons["Vous"].tap()
        Thread.sleep(forTimeInterval: 1.5)

        // L'en-tête réel n'existe qu'une fois connecté ; on passe donc par
        // l'aperçu de développement, en bas de l'écran. Il ouvre **le même**
        // éditeur — le profil est local, rien n'est simulé.
        let entree = app.staticTexts["Profil"]
        app.swipeUp()
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(entree.waitForExistence(timeout: 5), "l'entrée « Profil » est introuvable")
        entree.tap()
        Thread.sleep(forTimeInterval: 1.5)

        // **Vider avant d'écrire.** Le profil est persistant : sans ça le test
        // s'ajoute à ce que les essais précédents avaient laissé, et on relève
        // « GloireGloireGloire ». Un instrument qui accumule ne mesure pas deux
        // fois la même chose.
        // Le nom d'usage se replie **à la frappe** : on tape ce qu'un lecteur
        // taperait vraiment — avec son arobase d'habitude et une majuscule — et
        // on vérifie ce qui reste.
        vider(app.textFields["profil.nomDUsage"])
        app.typeText("@Gloiiire_")

        vider(app.textFields["profil.prenom"])
        app.typeText("Gloire")
        vider(app.textFields["profil.nom"])
        app.typeText("Bikouta")
        // Un `TextField(axis: .vertical)` reste un **champ de texte** pour
        // l'accessibilité, jamais une `TextView` : il grandit, il ne change pas
        // de nature.
        vider(app.textFields["profil.bio"])
        app.typeText("Traducteur de l'ONT")
        Thread.sleep(forTimeInterval: 1)

        // Le clavier masque la bio et la mention qui dit qui lit tout ça —
        // c'est-à-dire précisément ce que la capture doit montrer.
        app.swipeDown()
        Thread.sleep(forTimeInterval: 1)

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "profil-rempli"
        vue.lifetime = .keepAlways
        add(vue)

        // **On éprouve l'invariant, pas la fidélité du clavier.**
        //
        // Attendre « 19 / 280 » pour « Traducteur de l'ONT » a relevé « 27 » :
        // la saisie automatique d'iOS complète et corrige, et ce que le champ
        // porte n'est pas toujours ce qu'on a tapé. Le test mesurait donc le
        // clavier du simulateur au lieu du lien entre le champ et son
        // décompte — et il aurait rougi un jour pour un réglage de saisie.
        let ecrit = (app.textFields["profil.bio"].value as? String) ?? ""
        XCTAssertTrue(
            app.staticTexts["\(ecrit.count) / 280"].waitForExistence(timeout: 3),
            "le décompte ne suit pas ce que le champ porte (\(ecrit.count) signes) "
                + "— à l'écran : "
                + "\(Array(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(20)))")

        // Et le nom, lui, se relit tel qu'on l'a posé.
        XCTAssertEqual(
            app.textFields["profil.nomDUsage"].value as? String, "gloiiire_",
            "le nom d'usage ne s'est pas replié à la frappe")
        XCTAssertEqual(app.textFields["profil.prenom"].value as? String, "Gloire")
        XCTAssertEqual(app.textFields["profil.nom"].value as? String, "Bikouta")
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// La disponibilité du nom d'usage
// ─────────────────────────────────────────────────────────────────────────────

/// Le champ dit, pendant la frappe, si le nom est libre.
///
/// Demande de l'auteur, le 9 décembre 2026 : « que le choix de l'username soit
/// aussi important que sur Instagram ».
///
/// # Ce que ces épreuves peuvent mesurer, et ce qu'elles ne peuvent pas
///
/// L'app n'est pas connectée ici : `NomsService` rend `.silence` sans jeton, et
/// aucun verdict de disponibilité ne peut donc paraître. **C'est une limite
/// réelle, et la nommer vaut mieux que de simuler une session qui mentirait sur
/// ce qu'on vérifie.**
///
/// Ce qui se mesure quand même, et qui est l'essentiel du travail d'interface :
///
/// | | |
/// |---|---|
/// | le reproche de forme paraît | sans réseau, par le repli local |
/// | il dit **quoi** corriger | jamais un « invalide » muet |
/// | la mise en page ne bouge pas | la marque occupe sa place, verdict ou non |
///
/// La disponibilité elle-même est éprouvée dans `DisponibiliteDuNomTests`, sur
/// ONTKit, avec une fonction injectée — c'est là qu'elle se mesure sans réseau
/// et sans compte.
@MainActor
final class DisponibiliteDuNomUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication.ont()
        // L'onglet est imposé au lancement : `ont://` fait paraître une
        // confirmation système sur iOS 27, et elle bloque tout ce qui suit.
        app.launchArguments += ["-ongletInitial", "you"]
        app.launch()
        Thread.sleep(forTimeInterval: 7)
    }

    /// Ouvre l'éditeur de profil par l'aperçu de développement.
    ///
    /// L'en-tête réel n'existe qu'une fois connecté ; cette entrée ouvre **le
    /// même** éditeur — le profil est local, rien n'est simulé.
    private func ouvrirLeProfil() {
        let entree = app.staticTexts["Profil"]
        for _ in 0..<3 where !entree.exists { app.swipeUp() }
        XCTAssertTrue(entree.waitForExistence(timeout: 5), "l'entrée « Profil » est introuvable")
        entree.tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func vider(_ champ: XCUIElement) {
        champ.tap()
        guard let texte = champ.value as? String, !texte.isEmpty else { return }
        champ.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: texte.count))
    }

    /// **Un nom trop court dit qu'il est trop court.**
    ///
    /// Le repli local répond sans réseau — c'est ce qui garde la règle de forme
    /// pour un lecteur hors ligne, et c'est pourquoi il n'a pas été remplacé
    /// par l'état du serveur mais mis derrière lui.
    func testUnNomTropCourtDitPourquoi() {
        ouvrirLeProfil()

        let champ = app.textFields["profil.nomDUsage"]
        XCTAssertTrue(champ.waitForExistence(timeout: 5))
        vider(champ)
        champ.typeText("ab")
        Thread.sleep(forTimeInterval: 1)

        app.swipeDown()  // le clavier masque le pied de section
        Thread.sleep(forTimeInterval: 1)

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "nom-trop-court"
        vue.lifetime = .keepAlways
        add(vue)

        // **Le reproche nomme ce qui manque**, jamais la règle entière.
        //
        // On cherche le chiffre plutôt que la phrase exacte : la formulation
        // peut être retouchée sans que la règle change, et un relevé qui tient
        // à la lettre rougirait sur une virgule.
        let reproche = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@", "signes")
        ).firstMatch
        XCTAssertTrue(
            reproche.waitForExistence(timeout: 3),
            "aucun reproche ne paraît sous un nom de deux lettres"
        )
    }

    /// **La mise en page ne bouge pas quand l'état change.**
    ///
    /// > Un repère qui bouge n'est pas un repère.
    ///
    /// La marque occupe 22 points, verdict ou non. Si la largeur du champ
    /// changeait entre un nom valide et un nom refusé, le curseur sauterait
    /// sous les doigts du lecteur — et c'est le défaut que la vue existe pour
    /// éviter.
    func testLaMiseEnPageNeBougePasEntreDeuxEtats() {
        ouvrirLeProfil()

        let champ = app.textFields["profil.nomDUsage"]
        XCTAssertTrue(champ.waitForExistence(timeout: 5))

        vider(champ)
        champ.typeText("gloiiire_")
        Thread.sleep(forTimeInterval: 1.2)
        let avec = champ.frame

        vider(champ)
        champ.typeText("ab")
        Thread.sleep(forTimeInterval: 1.2)
        let sans = champ.frame

        XCTAssertEqual(
            avec.width, sans.width, accuracy: 0.5,
            "le champ change de largeur selon l'état — la marque ne réserve pas sa place"
        )
        XCTAssertEqual(
            avec.minX, sans.minX, accuracy: 0.5,
            "le champ se déplace horizontalement selon l'état"
        )

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "mise-en-page-stable"
        vue.lifetime = .keepAlways
        add(vue)
    }

    /// Le nom se replie à la frappe, et le reproche suit.
    ///
    /// Les deux mécanismes se croisent ici : `replier` écarte l'arobase et la
    /// majuscule pendant qu'on tape, et c'est **le nom replié** qui est jugé.
    /// Juger la saisie brute ferait reprocher une majuscule que le champ vient
    /// lui-même d'enlever.
    func testLeNomReplieEstCeluiQuEstJuge() {
        ouvrirLeProfil()

        let champ = app.textFields["profil.nomDUsage"]
        XCTAssertTrue(champ.waitForExistence(timeout: 5))
        vider(champ)
        champ.typeText("@Gloiiire_")
        Thread.sleep(forTimeInterval: 1.2)

        XCTAssertEqual(
            champ.value as? String, "gloiiire_",
            "le repli n'a pas enlevé l'arobase ou la majuscule"
        )

        app.swipeDown()
        Thread.sleep(forTimeInterval: 1)

        // Aucun reproche : le nom replié est valide, même si la saisie ne
        // l'était pas.
        let reproche = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@", "signes")
        ).firstMatch
        XCTAssertFalse(
            reproche.exists,
            "un reproche paraît sous un nom que le repli a rendu valide"
        )

        let vue = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        vue.name = "nom-replie-valide"
        vue.lifetime = .keepAlways
        add(vue)
    }
}
