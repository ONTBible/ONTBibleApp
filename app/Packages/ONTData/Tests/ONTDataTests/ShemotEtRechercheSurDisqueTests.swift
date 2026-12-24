import Foundation
import ONTKit
import Testing

@testable import ONTData

/// Les fiches des noms propres et l'index de recherche, lus du corpus actif.
///
/// ## Le défaut que ces épreuves gardent
///
/// `shemot.json` et `search.json` n'étaient pas distribués. Les fiches
/// restaient donc celles de l'installation pendant que le texte se corrigeait
/// en minutes — et un Shem apparu depuis n'avait **aucune** fiche. Le cas était
/// réel : `gavriel`, `moshe`, `sinai` et `eliyahu` sont nommés dans le corpus.
///
/// Relevé par un audit externe le 8 septembre 2026 — A10.
struct ShemotEtRechercheSurDisqueTests {
    private func dossierAvec(_ fichier: String, _ contenu: String) -> URL {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("a10-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try? Data(contenu.utf8).write(to: d.appendingPathComponent(fichier))
        return d
    }

    /// Un socle qui répond toujours la même chose — ce que porterait le bundle.
    private struct SocleShemot: ShemotRepository {
        func entries() throws -> [ShemEntry] { [] }
        func definition(of lemma: String) throws -> [Block] {
            throw ShemDefinitionFailure.unavailable(lemma: lemma)
        }
    }

    private struct SocleRecherche: SearchIndex {
        func records() -> [SearchRecord] { [] }
    }

    @Test("les fiches du disque l'emportent sur celles du bundle")
    func shemotDuDisque() throws {
        let d = dossierAvec(
            "shemot.json",
            #"{"schema":1,"entries":[{"lemma":"gavriel","title":"Gavriel","definition":[]}]}"#)
        let depot = DiskShemotRepository(dossier: d, socle: SocleShemot())
        let fiches = try depot.entries()
        #expect(fiches.count == 1)
        #expect(fiches.first?.lemma == "gavriel")
    }

    /// La fiche d'un Shem a ses passages, dans **sa** table : `moreh` nomme un
    /// intraduisible et un porteur, et `byLemma` ne doit pas répondre pour le
    /// second (23 décembre 2026).
    @Test("les passages d'un Shem se lisent dans byShem, pas dans byLemma")
    func occurrencesDuShem() {
        let d = dossierAvec(
            "occurrences.json",
            #"{"schema":1,"byLemma":{"moreh":[{"bookId":"bereshit","chapterId":"bereshit-12","verse":6,"form":"moreh","level":"body","snippet":"l'enseignant"}]},"byShem":{"qayin":[{"bookId":"bereshit","chapterId":"bereshit-4","verse":1,"form":"Qayin","level":"body","snippet":"et enfanta Qayin"},{"bookId":"bereshit","chapterId":"bereshit-4","verse":17,"form":"Qayin","level":"gloss","snippet":"comme Qayin"}]}}"#)
        let depot = DiskShemotRepository(dossier: d, socle: SocleShemot())
        let qayin = depot.occurrences(of: "qayin")
        #expect(qayin.map(\.verse) == [1, 17])
        #expect(qayin.map(\.level) == [.body, .gloss])
        #expect(depot.occurrences(of: "moreh").isEmpty)
    }

    /// Un corpus publié avant `byShem` se lit encore : la fiche dit « aucune
    /// occurrence », elle ne tombe pas.
    @Test("un occurrences.json sans byShem se décode encore")
    func occurrencesAnciennes() {
        let d = dossierAvec("occurrences.json", #"{"schema":1,"byLemma":{}}"#)
        #expect(DiskShemotRepository(dossier: d, socle: SocleShemot()).occurrences(of: "qayin").isEmpty)
    }

    /// Les champs mesurés de la fiche, et leur absence dans un corpus ancien.
    @Test("formes et comptes d'un Shem, absents d'un corpus ancien")
    func comptesDuShem() throws {
        let neuf = dossierAvec(
            "shemot.json",
            #"{"schema":1,"entries":[{"lemma":"qayin","title":"Qayin","definition":[],"hebrew":"קַיִן","strong":"7014 b","forms":["Qayin"],"bodyCount":29,"glossCount":54}]}"#)
        let qayin = try #require(try DiskShemotRepository(dossier: neuf, socle: SocleShemot()).entries().first)
        #expect(qayin.hebrew == "קַיִן")
        #expect(qayin.forms == ["Qayin"])
        #expect(qayin.bodyCount == 29 && qayin.glossCount == 54)

        let ancien = dossierAvec(
            "shemot.json",
            #"{"schema":1,"entries":[{"lemma":"qayin","title":"Qayin","definition":[]}]}"#)
        let vieux = try #require(try DiskShemotRepository(dossier: ancien, socle: SocleShemot()).entries().first)
        #expect(vieux.bodyCount == nil && vieux.forms.isEmpty && vieux.hebrew == nil)
    }

    /// **Le piège des deux noms.**
    ///
    /// Le nœud du manifeste s'appelle `recherche`, écrit en français comme le
    /// reste du corpus ; le fichier posé sur le disque s'appelle `search.json`,
    /// nom que le pipeline lui donne depuis le début.
    ///
    /// Chercher `recherche.json` sur le disque ne trouverait rien, et **le
    /// bundle répondrait à sa place** — l'index resterait figé, exactement le
    /// défaut qu'on corrige, sans qu'aucune erreur ne le dise.
    @Test("l'index se lit dans search.json, pas dans recherche.json")
    func rechercheDuDisque() {
        let d = dossierAvec(
            "search.json",
            #"{"schema":1,"records":[{"b":"bereshit","c":"bereshit-1","v":1,"k":"verse","t":"au commencement","g":"","h":"","l":[],"x":"Au commencement"}]}"#)
        #expect(DiskSearchIndex(dossier: d, socle: SocleRecherche()).records().count == 1)

        // Le même contenu sous le nom du nœud : rien ne doit être trouvé.
        let faux = dossierAvec(
            "recherche.json",
            #"{"schema":1,"records":[{"b":"bereshit","c":"bereshit-1","v":1,"k":"verse","t":"au commencement","g":"","h":"","l":[],"x":"Au commencement"}]}"#)
        #expect(DiskSearchIndex(dossier: faux, socle: SocleRecherche()).records().isEmpty)
    }

    /// Sans fichier sur le disque, le bundle répond — c'est l'état d'une
    /// installation neuve, et de toute installation tant que le site n'a pas
    /// publié.
    @Test("sans fichier, le socle répond")
    func repliSurLeSocle() throws {
        let vide = FileManager.default.temporaryDirectory
            .appendingPathComponent("a10-vide-\(UUID().uuidString)", isDirectory: true)
        #expect(try DiskShemotRepository(dossier: vide, socle: SocleShemot()).entries().isEmpty)
        #expect(DiskSearchIndex(dossier: vide, socle: SocleRecherche()).records().isEmpty)
    }
}
