import Foundation
import Testing

@testable import ONTKit

/// Le routeur — les liens `ont://` et la navigation partagée.
@MainActor
struct RouterTests {
    @Test("un lien de lecture ouvre le livre et l'unité")
    func readLink() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit/bereshit-18")!))

        #expect(router.tab == .bible)
        #expect(
            router.biblePath == [
                .book("bereshit"),
                .chapter(book: "bereshit", chapter: "bereshit-18"),
            ]
        )
    }

    @Test("un lien de livre seul s'arrête à sa table")
    func bookLink() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit")!))
        #expect(router.biblePath == [.book("bereshit")])
    }

    @Test("un lien de terme soulève une fiche sans changer d'onglet")
    func termLink() {
        let router = Router()
        router.tab = .qahal
        #expect(router.open(URL(string: "ont://term/chesed")!))

        #expect(router.openedLemma?.id == "chesed")
        #expect(router.tab == .qahal, "la fiche se soulève, elle ne navigue pas")
    }

    @Test("un lien étranger est laissé au système")
    func foreignLink() {
        let router = Router()
        #expect(!router.open(URL(string: "https://example.com")!))
        #expect(!router.open(URL(string: "ont://inconnu/x")!))
    }

    @Test("ouvrir un résultat de recherche vise le verset")
    func openAtVerse() {
        let router = Router()
        router.open(book: "bereshit", chapter: "bereshit-18", verse: 19)

        #expect(router.tab == .bible)
        #expect(router.pendingVerse?.n == 19)
    }
}

// MARK: - Le renvoi empile

@MainActor
@Suite("Un renvoi empile au lieu de remplacer")
struct RenvoiQuiEmpile {
    /// Le cas que l'auteur a demandé : suivre un renvoi depuis une lecture en
    /// cours, et que le retour rende le chapitre d'où l'on vient.
    @Test func un_renvoi_empile_sur_la_lecture_en_cours() {
        let router = Router()
        router.open(URL(string: "ont://read/bereshit/bereshit-7")!)
        #expect(router.biblePath.count == 2)

        router.open(URL(string: "ont://renvoi/bereshit/bereshit-1?v=2")!)
        #expect(
            router.biblePath == [
                .book("bereshit"),
                .chapter(book: "bereshit", chapter: "bereshit-7"),
                .chapter(book: "bereshit", chapter: "bereshit-1"),
            ],
            "la pile devrait porter trois échelons — \(router.biblePath)"
        )
        #expect(router.pendingSelection == [2])
    }

    /// `read` continue de remplacer : c'est ce que le widget attend.
    @Test func read_remplace_toujours() {
        let router = Router()
        router.open(URL(string: "ont://read/bereshit/bereshit-7")!)
        router.open(URL(string: "ont://read/bereshit/bereshit-1")!)
        #expect(router.biblePath.count == 2, "read a empilé — \(router.biblePath)")
    }

    /// **Un renvoi vers l'unité qu'on lit déjà empile quand même.**
    ///
    /// Ce test exigeait l'inverse. Il encodait une garde dont la prémisse est
    /// fausse : le sommet de la pile n'est pas ce que le lecteur voit, puisque
    /// le glissement de page ne touche pas au chemin. La garde avalait donc des
    /// renvois parfaitement légitimes, et sans verset à désigner il ne restait
    /// rien — un silence que le lecteur lit comme une panne.
    @Test func un_renvoi_vers_l_unite_du_dessus_empile_quand_meme() {
        let router = Router()
        router.open(URL(string: "ont://read/bereshit/bereshit-7")!)
        router.open(URL(string: "ont://renvoi/bereshit/bereshit-7?v=4")!)
        #expect(router.biblePath.count == 3, "n'a pas empilé — \(router.biblePath)")
        #expect(router.pendingSelection == [4])
    }

    /// Le cas qui a motivé le retrait : un renvoi **sans verset** vers l'unité
    /// que la pile porte déjà. Il n'y a rien à désigner — s'il n'empile pas, il
    /// ne fait rien.
    @Test func un_renvoi_sans_verset_navigue_quand_meme() {
        let router = Router()
        router.open(URL(string: "ont://read/bereshit/bereshit-5")!)
        let avant = router.biblePath
        router.open(URL(string: "ont://renvoi/bereshit/bereshit-5")!)
        #expect(router.biblePath != avant, "rien ne s'est passé — \(router.biblePath)")
    }

    /// Touché hors de la lecture, le renvoi pose le livre sous l'unité.
    @Test func un_renvoi_depuis_une_pile_vide_pose_le_livre() {
        let router = Router()
        router.open(URL(string: "ont://renvoi/bereshit/bereshit-1?v=2")!)
        #expect(
            router.biblePath == [
                .book("bereshit"),
                .chapter(book: "bereshit", chapter: "bereshit-1"),
            ],
            "\(router.biblePath)"
        )
    }
}

// MARK: - Le passage que l'ONT ne porte pas

@MainActor
@Suite("Un renvoi vers un livre pas encore traduit")
struct UnavailablePassageTests {
    @Test("l'adresse porte le livre, le code, le chapitre et les versets")
    func thePassageIsReadFromTheAddress() throws {
        let router = Router()
        let url = try #require(
            URL(string: "ont://indisponible?livre=Psaumes&usfm=PSA&chapitre=16&premier=7&dernier=9"))
        _ = router.open(url)
        let passage = try #require(router.unavailablePassage)
        #expect(passage == UnavailablePassage(book: "Psaumes", usfm: "PSA", chapter: 16, verses: 7...9))
        #expect(passage.url(in: .youVersion)?.absoluteString == "https://www.bible.com/bible/93/PSA.16.7-9")
        #expect(passage.url(in: .bibleStrong)?.absoluteString == "https://bible-strong.app/bible/lsg/psa/16/7-9")
    }

    @Test("sans code, le livre seul : rien à ouvrir ailleurs, on le dit comme avant")
    func withoutACodeOnlyTheBook() throws {
        let router = Router()
        _ = router.open(try #require(URL(string: "ont://indisponible?livre=1%20Rois")))
        let passage = try #require(router.unavailablePassage)
        #expect(passage.book == "1 Rois")
        #expect(passage.url(in: .youVersion) == nil)
    }
}

// MARK: - La lecture attend sa page

/// **Après un changement de groupe, la lecture attend sa page** (16/12/26).
/// En revenant à la Bible, la pile réaffiche un instant l'ancienne page, et
/// son arrivée écrasait l'onglet actif du nouveau groupe.
@MainActor
@Suite("Récents prépare la lecture : seule la page attendue est recopiée")
struct AwaitedReadingTests {
    @Test("l'ancienne page est refusée ; la page attendue est admise, et lève l'attente")
    func onlyTheAwaitedChapterIsAdmitted() {
        let router = Router()
        router.tab = .recents
        router.prepareReading(book: "bereshit", chapter: "bereshit-4", verse: 2)
        #expect(router.tab == .recents, "préparer la lecture ne doit pas quitter Récents")
        #expect(!router.admits(positionIn: "bereshit-2"))
        #expect(router.admits(positionIn: "bereshit-4"))
        // L'attente levée, feuilleter se recopie de nouveau.
        #expect(router.admits(positionIn: "bereshit-5"))
    }

    @Test("le sommaire refuse l'ancienne page, puis admet le chapitre qu'on y ouvre")
    func theContentsWaitForTheReaderToOpenAChapter() {
        let router = Router()
        router.prepareContents()
        #expect(router.biblePath.isEmpty)
        #expect(!router.admits(positionIn: "bereshit-2"))
        router.biblePath = [.book("shemot"), .chapter(book: "shemot", chapter: "shemot-3")]
        #expect(router.admits(positionIn: "shemot-3"))
        #expect(router.admits(positionIn: "shemot-4"))
    }

    @Test("sans attente, toute position est admise")
    func withoutWaitingEverythingIsAdmitted() {
        let router = Router()
        router.open(book: "bereshit", chapter: "bereshit-1")
        #expect(router.admits(positionIn: "bereshit-1"))
        #expect(router.admits(positionIn: "bereshit-9"))
    }
}

// MARK: - Un renvoi touché dans une fiche

/// **Un renvoi touché dans une fiche referme la fiche** (16/12/26). Les fiches
/// « Terme » et « Shem » sont des feuilles par-dessus l'app : le chapitre
/// s'ouvrait dessous, et le toucher semblait ne rien faire. Depuis que les
/// renvois des fiches ont une cible (#657), le cas est fréquent.
@MainActor
@Suite("Un renvoi touché dans une fiche")
struct RenvoiDepuisUneFicheTests {
    @Test("les feuilles de fiche se referment, et la Bible s'ouvre sur le chapitre")
    func aRenvoiClosesTheSheets() throws {
        let router = Router()
        router.tab = .lexicon
        router.openedLemma = LemmaSelection("chesed")
        router.openedShem = LemmaSelection("adam")
        _ = router.open(try #require(URL(string: "ont://renvoi/bereshit/bereshit-1?v=1")))
        #expect(router.openedLemma == nil)
        #expect(router.openedShem == nil)
        #expect(router.tab == .bible)
        #expect(router.biblePath.last == .chapter(book: "bereshit", chapter: "bereshit-1"))
    }
}
