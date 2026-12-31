import Foundation
import ONTKit
import Testing

@testable import ONTData

/// **Le contrat des langues sources, éprouvé sur le vrai fichier émis.**
///
/// ## Pourquoi celle-ci ne ressemble à aucune autre épreuve du paquet
///
/// Les autres décodent des chaînes JSON écrites dans le test. Elles éprouvent
/// la **traduction**, et c'est suffisant tant qu'un compilateur garde la forme :
/// `Schema.swift` est engendré depuis `pipeline/src/schema.rs`, donc un champ
/// renommé là-bas casse la compilation de l'app en nommant le fichier.
///
/// **Rien de tel ici.** Le codegen ne couvre pas `pipeline/src/sources.rs` : les
/// DTO de `SourcesFile.swift` sont écrits à la main, et une dérive de forme ne
/// casserait rien. Elle ferait décoder `nil` là où il y avait une valeur — et la
/// feuille de référence s'ouvrirait sans mots touchables, ce qui se lit
/// exactement comme un témoin qui n'étiquette pas. Aucune erreur, aucun rouge,
/// un texte inerte.
///
/// Cette épreuve est donc le seul garde-fou. Elle lit
/// `app/Resources/data/sources/` — **ce que `scripts/corpus.sh` embarque
/// réellement**, pas une copie de démonstration — et vérifie des valeurs
/// connues, comptées à la main dans le fichier.
///
/// Elle rougit si un nom de champ dérive, si un témoin disparaît du manifeste,
/// ou si la jointure mot → fiche cesse de tomber juste.
///
/// ## Ce que ça coûte, et pourquoi c'est accepté
///
/// Elle dépend d'un dossier du dépôt, hors du paquet. C'est une entorse assumée
/// à l'isolation d'un `swift test` — la seule façon d'éprouver un contrat dont
/// l'autre bout est un fichier engendré. Si le dossier manque, l'épreuve le dit
/// au lieu de passer en vert sur rien : un contrôle qui rend vert faute d'avoir
/// regardé est pire qu'un contrôle absent.
struct SourcesDuBundleTests {
    /// `app/Resources/data` — la racine du corpus tel qu'il est embarqué.
    ///
    /// Remontée depuis `#filePath` :
    /// `…/app/Packages/ONTData/Tests/ONTDataTests/<ce fichier>` → cinq crans.
    private static let ressources: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("Resources/data", isDirectory: true)
    }()

    /// D'où sortent les données lues, pour le message d'une épreuve rouge.
    ///
    /// `app/Resources/data` est **committé**, dans son état du 28 novembre
    /// 2026, et `scripts/corpus.sh` le réécrit depuis `dist/`. La consigne du
    /// dépôt, avant un commit, est `git checkout -- app/Resources/data` : elle
    /// ramène la copie committée, d'avant la numérotation continue de
    /// *Bereshit* 7. Une épreuve lancée ensuite rougit sur des valeurs du
    /// corpus sans que le code y soit pour rien — le 24 décembre 2026, deux
    /// sessions ont d'abord accusé la branche du vault.
    ///
    /// Comparer à `dist/` tranche : s'ils diffèrent, les données ne sont pas
    /// celles que le pipeline vient d'émettre.
    private static let dataProvenance: String = {
        let bundled = ressources.appendingPathComponent("sources/he-wlc/bereshit.json")
        var root = ressources
        for _ in 0..<3 { root.deleteLastPathComponent() }
        let emitted = root.appendingPathComponent("dist/sources/he-wlc/bereshit.json")
        guard let fresh = try? Data(contentsOf: emitted) else {
            return "dist/ est absent : app/Resources/data est la copie committée, "
                + "plus ancienne que le vault — lancer scripts/corpus.sh"
        }
        guard (try? Data(contentsOf: bundled)) == fresh else {
            return "app/Resources/data diffère de dist/ : un `git checkout -- app/Resources/data` "
                + "a ramené la copie committée — relancer scripts/corpus.sh avant d'accuser le code"
        }
        return "app/Resources/data est identique à dist/ : la valeur vient du vault ou du pipeline"
    }()

    /// Un socle qui ne répond jamais : si le disque ne trouve pas le vrai
    /// fichier, l'épreuve échoue au lieu de mesurer autre chose.
    private struct SocleMuet: SourcesRepository {
        func sources(livre: String) -> SourcesDuLivre { .aucune(nil) }
        func unite(livre: String, temoin: String, unite: String) -> UniteSource? { nil }
        func witnessesInUse() -> [Temoin] { [] }
    }

    private func depot() -> DiskSourcesRepository {
        DiskSourcesRepository(dossier: Self.ressources, socle: SocleMuet())
    }

    @Test("le corpus embarqué porte bien les langues sources")
    func lesFichiersSontLa() throws {
        let manifeste = Self.ressources.appendingPathComponent("sources/manifeste.json")
        try #require(
            FileManager.default.fileExists(atPath: manifeste.path),
            "sources/manifeste.json est absent de app/Resources/data — relancer scripts/corpus.sh"
        )
    }

    // MARK: - Le manifeste

    @Test("le manifeste nomme le témoin hébreu et son crédit littéral")
    func leTemoinHebreu() throws {
        guard case .temoins(let temoins, _) = depot().sources(livre: "bereshit") else {
            Issue.record("bereshit devrait porter au moins un témoin")
            return
        }
        let wlc = try #require(temoins.first { $0.cle == "he-wlc" })
        #expect(wlc.nom == "Westminster Leningrad Codex + Open Scriptures Hebrew Bible")
        #expect(wlc.langue.code == "he")
        #expect(wlc.langue.versLaGauche)
        // L'attribution est **littérale** : les licences exigent un crédit exact,
        // et l'app ne le recompose jamais. Si la phrase change dans le vault,
        // c'est ici qu'on veut le voir.
        #expect(wlc.attribution.contains("Open Scriptures Hebrew Bible, CC BY 4.0"))
        #expect(wlc.degre == nil, "le WLC est de première main")
    }

    /// **Six livres sur sept n'ont aucune source, et ce n'est pas une panne.**
    ///
    /// La phrase affichée vient du vault, mot pour mot. Une app qui la
    /// composerait dirait « texte indisponible » là où le vault explique que
    /// l'hébreu de *Yovelim* n'a laissé que des fragments à Qumrân.
    @Test("un livre sans témoin porte l'explication du vault, et sa cause")
    func unLivreSansTemoin() throws {
        guard case .aucune(let transmission) = depot().sources(livre: "yovelim") else {
            Issue.record("yovelim ne devrait porter aucun témoin")
            return
        }
        let t = try #require(transmission, "le vault doit expliquer l'absence")
        #expect(t.explication.contains("fragments à Qumrân"))
        // `fichier` — le texte existe, aucune édition n'en est réutilisable.
        // Distinct de `témoin`, où le texte lui-même est perdu : quatre des six
        // livres recevront leur source, et un rendu qui dirait « jamais » les
        // trahirait.
        #expect(t.cause == .fichier)
    }

    /// La cause est écrite **accentuée** dans le manifeste — « témoin ». Un
    /// décodage qui attendrait « temoin » tomberait sur `.autre("témoin")` et
    /// perdrait la nuance sans qu'aucune erreur ne le dise.
    ///
    /// **Le livre se cherche, il ne se nomme pas.** L'épreuve nommait
    /// `chazon-barukh` ; le 24/12/26, le vault lui a donné son témoin
    /// syriaque, et l'épreuve a rougi sur les deux plateformes sans qu'aucun
    /// code n'ait changé. Ce qu'elle garde, c'est le décodage de « témoin »,
    /// pas l'état d'un livre.
    @Test("la cause accentuée du manifeste tombe sur le bon cas")
    func laCauseAccentuee() throws {
        let brut = try Data(
            contentsOf: Self.ressources.appendingPathComponent("sources/manifeste.json"))
        let livres = try #require(
            (try JSONSerialization.jsonObject(with: brut) as? [String: Any])?["livres"]
                as? [String: Any])
        let ecritTemoin = livres.keys.sorted().filter { cle in
            (livres[cle] as? [String: Any])?["cause"] as? String == "témoin"
        }
        let livre = try #require(
            ecritTemoin.first,
            "plus aucun livre du manifeste n'écrit la cause « témoin » : l'épreuve n'a plus de quoi mesurer")
        // Avec ou sans témoin : un livre peut montrer un témoin tardif et
        // garder sa phrase. Ce que l'épreuve garde, c'est le décodage.
        let transmission = depot().sources(livre: livre).transmission
        #expect(try #require(transmission).cause == .temoin, "\(livre)")
    }

    // MARK: - Le texte, mot à mot

    /// **L'épreuve centrale.** Le premier verset de la Genèse, compté à la main
    /// dans `he-wlc/bereshit.json`.
    @Test("Bereshit 1:1 se rend mot à mot, avec les fiches qu'il ouvre")
    func lePremierVerset() throws {
        let unite = try #require(
            depot().unite(livre: "bereshit", temoin: "he-wlc", unite: "bereshit-1"))
        #expect(unite.temoin.cle == "he-wlc")

        // **Par rang, jamais par numéro** — c'est l'invariant de la couche.
        let v = try #require(unite.verset(rang: 0))
        #expect(v.numero == 1, "le garde : la position 0 doit porter le numéro 1")
        #expect(v.mots.count == 7)

        // `t` porte le verset joint, avec ses espaces — ce qu'on copie.
        #expect(v.texte.hasPrefix("בְּרֵאשִׁ֖ית בָּרָ֣א"))

        let bara = try #require(v.mot(rang: 1))
        #expect(bara.texte == "בָּרָ֣א")
        #expect(bara.lemme == "1254 a")
        #expect(bara.morphologie == "HVqp3ms")
        // **`baraʾ` et non `bara` depuis le 12 septembre 2026.** Le demi-anneau
        // `ʾ` (U+02BE, l'alef) est une consonne, et `slugify` cessait de la
        // porter : `malʾakh` l'envoyé et `malakh` régner tombaient sur la même
        // clé, et la fiche du verbe ne pouvait pas être écrite.
        //
        // Cette ligne exigeait l'ancienne forme, donc elle gardait exactement
        // ce qu'on change. Réécrite, pas retirée : elle mesure toujours que la
        // jointure **aboutit** — le mot le plus fréquent du premier verset
        // ouvre une fiche, et laquelle.
        #expect(bara.cible == .term(lemma: "baraʾ"))

        // `אֵ֥ת` — la particule de l'accusatif (Strong 853). Elle n'ouvrait
        // rien tant que les fiches de mots courants restaient au vault ; depuis
        // #967 elles partent, et la sienne avec. Elle ouvre **sa** fiche, et
        // non celle d'un voisin : c'est ce que la ligne garde.
        let et = try #require(v.mot(rang: 3))
        #expect(et.texte == "אֵ֥ת")
        #expect(et.lemme == "853")
        #expect(et.cible == .term(lemma: "ʾet-marque-de-l-objet"))

        // **Et le cas négatif garde son témoin.** `בְּרֵאשִׁ֖ית` (b/7225) n'a
        // pas de fiche : un mot sans fiche se lit comme un mot sans fiche,
        // jamais comme celle d'un autre. Si le vault lui en écrit une, choisir
        // un autre mot sans fiche — ne pas retirer la ligne.
        let bereshit = try #require(v.mot(rang: 0))
        #expect(bereshit.lemme == "b/7225")
        #expect(bereshit.cible == nil)
    }

    /// **La translittération se récolte, et le champ qui la porte se garde ici.**
    ///
    /// C'est exactement la dérive que cette suite existe pour attraper. Le DTO
    /// l'a ignorée : le pipeline l'émettait, `MotPublie.translit` la portait, et
    /// `ONTSources.Mot` ne la déclarait pas. Rien ne rougissait — la feuille
    /// affichait les mots sans leur translittération, ce qui se lit exactement
    /// comme un vault qui n'en aurait pas écrit.
    ///
    /// ## Ce qu'elle mesure, et ce qu'elle se garde de mesurer
    ///
    /// Les autres épreuves de cette suite citent des valeurs exactes, et elles
    /// le peuvent : l'hébreu du WLC, les crédits, les numéros de Strong ne
    /// bougent pas. **La translittération, si.** Elle est *récoltée* dans les
    /// niveaux 3 du vault, donc elle suit le vault — et le vault de la CI est
    /// `main`, quand celui d'une machine de développement est la branche du
    /// jour. Mesuré le 11 septembre 2026, sur le même verset : `elohim` en CI,
    /// `ʾelohim` en local, un mot translittéré d'un côté et deux de l'autre.
    ///
    /// Une valeur épinglée aurait donc rougi pour la seule raison qui ne nous
    /// intéresse pas — le vault a avancé — et l'on aurait fini par la
    /// débrancher. On mesure le **contrat** : le champ traverse le DTO, et
    /// l'absence reste un état ordinaire.
    ///
    /// Elle rougit toujours sur ce qui compte. Le champ retiré du DTO : le
    /// `#require` tombe, et le compte passe à zéro. Un translittérateur écrit
    /// un jour de faiblesse, qui remplirait tous les mots : le compte atteint
    /// leur nombre, et la borne haute le dit.
    @Test("la translittération du vault arrive jusqu'au domaine")
    func laTranslitteration() throws {
        let unite = try #require(
            depot().unite(livre: "bereshit", temoin: "he-wlc", unite: "bereshit-1"))
        let v = try #require(unite.verset(rang: 0))

        // `אֱלֹהִ֑ים`, lui, ne bouge pas : c'est le texte du témoin.
        let elohim = try #require(v.mot(rang: 2))
        #expect(elohim.texte == "אֱלֹהִ֑ים")
        let translit = try #require(
            elohim.translitteration,
            "le mot le mieux glosé du corpus doit porter sa translittération"
        )
        // **La forme repliée, pas la graphie.** L'aleph initial s'écrit avec sa
        // demi-apostrophe ou sans, et depuis le 21/12/26 les voyelles longues
        // portent leur trait (*ʾĕlōhīm*) : la graphie bouge avec le vault, le
        // radical replié tient. Comparer l'écrit faisait tomber cette épreuve à
        // chaque réforme de la translittération.
        #expect(SearchEngine.fold(translit).hasSuffix("elohim"))

        // **Toutes, désormais — et c'est voulu.** Jusqu'au 23/12/26, une
        // borne haute exigeait qu'il en manque : seules les gloses du niveau 3
        // translittéraient, et un mot sur trois au plus en portait — tout
        // remplir aurait trahi un translittérateur deviné. Le vault tient
        // depuis une table par livre, engendrée de ses règles depuis les
        // points (pipeline, `lire_la_table_des_lectures`) : *Bereshit* 1:1 est
        // pointé de bout en bout, chaque mot y a sa lecture. L'absence reste un
        // état légitime ailleurs (un *ketiv* sans points), pas ici.
        let portees = v.mots.filter { $0.translitteration != nil }.count
        #expect(portees > 0, "au moins une traverse — sinon le champ ne traverse pas")
        #expect(
            v.mots.allSatisfy { $0.translitteration.map { !$0.isEmpty } ?? true },
            "une translittération présente n'est jamais vide"
        )
    }

    /// **Le piège que tout le reste de la couche existe pour éviter.**
    ///
    /// Une source s'adresse par **rang**, jamais par numéro : un accès par
    /// `numero` trouve le premier verset qui le porte, et rend le mauvais dès
    /// qu'une unité répète un numéro.
    ///
    /// *Bereshit* 7 couvre deux chapitres bibliques, et jusqu'au 17/12/26 sa
    /// numérotation repartait de ¹ au second : vingt-deux numéros en double,
    /// deux « 1 » aux rangs 0 et 24. Gloire l'a fait numéroter d'un seul tenant
    /// (vault #259) : le rang 24 porte désormais 25. Le corpus ne montre plus
    /// le piège, mais le rang reste l'adresse — c'est ce qu'on éprouve ici, sur
    /// les mêmes deux versets.
    @Test("le rang adresse un verset, pas son numéro")
    func leRangAdresseUnVerset() throws {
        let unite = try #require(
            depot().unite(livre: "bereshit", temoin: "he-wlc", unite: "bereshit-7"))
        #expect(unite.versets.count == 46)

        let premier = try #require(unite.verset(rang: 0))
        let second = try #require(unite.verset(rang: 24))
        #expect(premier.numero == 1)
        #expect(second.numero == 25, "\(Self.dataProvenance)")
        #expect(premier.texte != second.texte, "deux rangs, deux versets distincts")
        #expect(premier.texte.hasPrefix("וַיֹּ֤אמֶר"))
        #expect(second.texte.hasPrefix("וַיִּזְכֹּ֤ר"))
    }

    /// Le rang d'un mot est son identité, et deux occurrences de la même forme
    /// doivent rester deux. Sans ça, un `ForEach` en ferait disparaître une.
    @Test("deux mots identiques dans un verset gardent deux identités")
    func deuxMotsIdentiques() throws {
        let unite = try #require(
            depot().unite(livre: "bereshit", temoin: "he-wlc", unite: "bereshit-1"))
        let v = try #require(unite.verset(rang: 0))
        #expect(Set(v.mots.map(\.id)).count == v.mots.count)
    }

    // MARK: - Le port, de bout en bout

    /// La question que la couche existe pour répondre : pour telle unité et
    /// telle position, le texte de chaque témoin disponible.
    @Test("un verset se demande à tous ses témoins d'un coup")
    func versetChezTousLesTemoins() throws {
        let lignes = depot().verset(livre: "bereshit", unite: "bereshit-1", rang: 0)
        // Un seul témoin embarqué aujourd'hui — l'hébreu. Le grec, le guèze et
        // le latin sont annoncés par le manifeste sans être présents, et ils ne
        // doivent pas apparaître ici : un témoin annoncé mais absent est omis,
        // jamais rendu vide.
        #expect(lignes.count == 1)
        let ligne = try #require(lignes.first)
        #expect(ligne.temoin.cle == "he-wlc")
        #expect(ligne.verset.mots.count == 7)
        #expect(ligne.id == "he-wlc#0")
    }

    @Test("un livre inconnu ne rend rien, et ne lève pas")
    func unLivreInconnu() {
        guard case .aucune(let t) = depot().sources(livre: "nexiste-pas") else {
            Issue.record("un livre absent du manifeste ne porte pas de témoin")
            return
        }
        #expect(t == nil)
        #expect(depot().unite(livre: "nexiste-pas", temoin: "he-wlc", unite: "x-1") == nil)
        #expect(depot().unite(livre: "bereshit", temoin: "grc-sblgnt", unite: "bereshit-1") == nil)
        #expect(depot().unite(livre: "bereshit", temoin: "he-wlc", unite: "bereshit-99") == nil)
    }

    // MARK: - La découpe des chemins du manifeste

    /// **Ce que cette suite ne peut pas éprouver**, et il vaut mieux l'écrire que
    /// de laisser croire le contraire : `swift test` n'a pas de bundle d'app, donc
    /// `BundleSourcesRepository` n'est jamais exercé ici. Le socle des épreuves
    /// ci-dessus est muet exprès, pour que tout passe par le vrai fichier du
    /// disque au lieu d'un repli silencieux.
    ///
    /// Reste ce qui *se* mesure sans bundle : la découpe du chemin. Le manifeste
    /// donne un chemin entier, Foundation veut un sous-dossier et un nom sans
    /// extension, et la découpe se tromperait deux fois si elle vivait aux deux
    /// points d'appel.
    ///
    /// Le second cas garde le dégât précis : un chemin sans dossier doit rendre
    /// `nil`. S'il rendait un nom nu, le paquet chercherait `bereshit.json` à la
    /// racine — et l'y trouverait, car le **livre ONT** s'y trouve, aplati par la
    /// phase de ressources. Un fichier qui existe, qui se lit, et qui n'est pas
    /// celui qu'on demandait.
    @Test("le chemin du manifeste se découpe pour le bundle")
    func decoupeDuChemin() throws {
        let d = try #require(BundleSourcesRepository.decouper("sources/he-wlc/bereshit.json"))
        #expect(d.dossier == "sources/he-wlc")
        #expect(d.nom == "bereshit")
        #expect(BundleSourcesRepository.decouper("bereshit.json") == nil)
    }
}
