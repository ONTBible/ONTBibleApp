import Testing

import ONTKit

/// Le moteur de recherche, sur des entrées bâties à la main.
///
/// On teste la logique, pas les données : l'index réel est vérifié côté
/// pipeline. Ce qui doit être garanti ici, c'est que le pliage et le
/// dénudage de l'hébreu se comportent comme leurs homologues TypeScript —
/// s'ils divergent, l'index et la requête ne se rencontrent jamais.
struct SearchTests {
    private func record(
        chapter: String = "bereshit-18",
        verse: Int = 1,
        body: String,
        gloss: String = "",
        hebrew: String = "",
        lemmas: [String] = []
    ) -> SearchRecord {
        SearchRecord(
            b: "bereshit",
            c: chapter,
            v: verse,
            k: .verse,
            t: SearchEngine.fold(body),
            g: SearchEngine.fold(gloss),
            h: SearchEngine.stripHebrew(hebrew),
            l: lemmas,
            x: body
        )
    }

    @Test("les diacritiques et la casse ne bloquent pas la recherche")
    func folding() {
        let records = [record(body: "Et il fut frappé de dysfonctionnement à cause de la rupture")]

        #expect(!SearchEngine.search("frappe", in: records, scope: .body).isEmpty)
        #expect(!SearchEngine.search("FRAPPÉ", in: records, scope: .body).isEmpty)
        #expect(!SearchEngine.search("dysfonctionnement", in: records, scope: .body).isEmpty)
    }

    /// Gloire, 16/12/26 : « super important ». ʾ et ʿ sont des caractères que le
    /// repli des accents laisse ; sans elles au clavier, « malakhi » ne
    /// trouvait pas *Malʾakhi*. La règle est celle du pipeline (`search::fold`).
    @Test("les demi-anneaux ne bloquent pas la recherche")
    func halfRings() {
        #expect(SearchEngine.fold("Malʾakhi") == "malakhi")
        #expect(SearchEngine.fold("ʿeden") == "eden")
        #expect(SearchEngine.fold("Yaʿaqov") == "yaaqov")
        #expect(SearchEngine.fold("Ḥanokh") == "hanokh")
        let records = [record(body: "le ʿeden de Malʾakhi")]
        #expect(!SearchEngine.search("eden", in: records, scope: .body).isEmpty)
        #expect(!SearchEngine.search("malakhi", in: records, scope: .body).isEmpty)
        #expect(!SearchEngine.search("Malʾakhi", in: records, scope: .body).isEmpty)
    }

    /// Le mot trouvé se surligne dans l'extrait d'origine, demi-anneaux et
    /// accents compris : la plage couvre « Malʾakhi » entier.
    @Test("la plage trouvée se reporte sur le texte d'origine")
    func rangeOfMatchInTheOriginal() throws {
        let text = "le livre de Malʾakhi, puis Ḥanokh"
        let malakhi = try #require(SearchEngine.rangeOfMatch("malakhi", in: text))
        #expect(text[malakhi] == "Malʾakhi")
        let hanokh = try #require(SearchEngine.rangeOfMatch("HANOKH", in: text))
        #expect(text[hanokh] == "Ḥanokh")
        let twoWords = try #require(SearchEngine.rangeOfMatch("de malakhi", in: text))
        #expect(text[twoWords] == "de Malʾakhi")
        #expect(SearchEngine.rangeOfMatch("absent", in: text) == nil)
    }

    /// L'apostrophe reste, unifiée : le français élide, et « l'homme » replié
    /// en « lhomme » ne serait plus un mot entier.
    @Test("l'apostrophe s'unifie sans disparaître")
    func apostrophesStay() {
        #expect(SearchEngine.fold("l’homme") == "l'homme")
    }

    @Test("l'hébreu se cherche sans les voyelles")
    func hebrewWithoutVowels() {
        // Le texte porte le niqqud ; le lecteur tape des consonnes nues.
        let records = [record(body: "ton chesed", hebrew: "חַסְדְּךָ")]

        let hits = SearchEngine.search("חסדך", in: records, scope: .all)
        #expect(hits.count == 1, "une saisie sans voyelles doit trouver le texte vocalisé")
    }

    @Test("l'hébreu vocalisé se cherche aussi tel quel")
    func hebrewWithVowels() {
        let records = [record(body: "ton chesed", hebrew: "חַסְדְּךָ")]
        #expect(!SearchEngine.search("חַסְדְּךָ", in: records, scope: .all).isEmpty)
    }

    @Test("la portée sépare le corps des gloses")
    func scopes() {
        let records = [
            record(body: "il porta le pardon", gloss: "nasa — porter, lever, soulever"),
        ]

        #expect(SearchEngine.search("soulever", in: records, scope: .body).isEmpty)
        #expect(!SearchEngine.search("soulever", in: records, scope: .gloss).isEmpty)
        #expect(!SearchEngine.search("soulever", in: records, scope: .all).isEmpty)

        #expect(!SearchEngine.search("pardon", in: records, scope: .body).isEmpty)
        #expect(SearchEngine.search("pardon", in: records, scope: .gloss).isEmpty)
    }

    @Test("un intraduisible retrouve les passages où il ne paraît qu'en hébreu")
    func lemmaFallback() {
        let records = [record(body: "un passage sans le mot", hebrew: "חֶסֶד", lemmas: ["chesed"])]

        let hits = SearchEngine.search(
            "chesed",
            in: records,
            scope: .all,
            lemmas: ["chesed"]
        )
        #expect(hits.count == 1)
    }

    @Test("un mot entier passe devant un fragment")
    func ranking() {
        let records = [
            record(chapter: "a", body: "la transalliance et autres composés"),
            record(chapter: "b", body: "une alliance est une structure d'engagement"),
        ]

        let hits = SearchEngine.search("alliance", in: records, scope: .body)
        #expect(hits.first?.record.c == "b", "le mot entier doit primer sur le fragment")
    }

    @Test("une requête trop courte ne rend rien")
    func tooShort() {
        let records = [record(body: "quoi que ce soit")]
        #expect(SearchEngine.search("a", in: records, scope: .all).isEmpty)
    }
}

/// L'identité d'un résultat de recherche.
///
/// Deux résultats distincts ne doivent jamais partager un identifiant : la
/// liste s'en sert comme clé, et une clé doublée fait réutiliser la mauvaise
/// vue. Sur Android elle fait carrément lever.
@Suite("L'identité d'un résultat")
struct IdentiteDUnResultatTests {

    private func intertitre(_ texte: String) -> SearchRecord {
        SearchRecord(
            b: "bereshit", c: "bereshit-15", v: 0, k: .heading,
            t: texte, g: "", h: "", l: [], x: texte
        )
    }

    /// **Le cas réel.** `bereshit-15` porte quatre intertitres, tous au verset
    /// zéro, dont deux contiennent « alliance ».
    @Test("deux intertitres du même verset ont des identifiants distincts")
    func intertitresDuMemeVerset() {
        let hits = SearchEngine.search(
            "alliance",
            in: [
                intertitre("l'alliance entre les morceaux"),
                intertitre("la prophetie de l'exil et le rite de l'alliance"),
            ],
            scope: .body
        )

        #expect(hits.count == 2)
        #expect(Set(hits.map(\.id)).count == 2, "identifiants doublés : \(hits.map(\.id))")
    }

    /// Et l'identifiant ne doit pas bouger entre deux recherches identiques —
    /// sinon il défait les animations qu'il sert à tenir.
    @Test("le même résultat garde le même identifiant")
    func identifiantStable() {
        let records = [intertitre("l'alliance entre les morceaux")]
        let premier = SearchEngine.search("alliance", in: records, scope: .body).map(\.id)
        let second = SearchEngine.search("alliance", in: records, scope: .body).map(\.id)
        #expect(premier == second)
    }
}

/// Le repli d'une requête : une apostrophe qui n'élide pas tombe.
@Suite("Le repli d'une requête")
struct RepliDeLaRequeteTests {
    @Test("une apostrophe tapée devant un mot hébreu tombe")
    func apostropheDevantUnMotHebreu() {
        #expect(SearchEngine.foldQuery("'Ĕlohīm") == SearchEngine.fold("ʾĔlōhīm"))
        #expect(SearchEngine.foldQuery("’Ĕlohīm ") == "elohim")
    }

    @Test("une apostrophe au milieu d'un nom tombe")
    func apostropheAuMilieu() {
        #expect(SearchEngine.foldQuery("mal'akhi") == SearchEngine.fold("Malʾakhi"))
    }

    @Test("la translittération réformée se trouve par ce qu'on tape")
    func translitterationReformee() {
        #expect(SearchEngine.fold("bə-řéʾshīth") == "bereshit")
        #expect(SearchEngine.fold("bə-řéʾshīth").contains(SearchEngine.foldQuery("bereshit")))
        #expect(SearchEngine.fold("Kəthūvīm") == "ketuvim")
        #expect(SearchEngine.fold("Řūaḥ").contains(SearchEngine.foldQuery("ruah")))
        #expect(SearchEngine.fold("ʾĔlōhīm").contains(SearchEngine.foldQuery("elo")))
    }

    @Test("une élision française garde son apostrophe")
    func elisionFrancaise() {
        #expect(SearchEngine.foldQuery("l'arbre") == "l'arbre")
        #expect(SearchEngine.foldQuery("qu'il dit") == "qu'il dit")
        #expect(SearchEngine.foldQuery("aujourd’hui") == "aujourd'hui")
    }

    @Test("le surlignage retrouve le mot hébreu depuis l'apostrophe tapée")
    func surlignage() throws {
        let texte = "Et ʾĔlōhīm dit."
        let plage = try #require(SearchEngine.rangeOfMatch("'Ĕlohim", in: texte))
        // Le demi-anneau se replie en rien : il n'a pas de place dans la
        // correspondance, et le surlignage commence au mot lui-même.
        #expect(texte[plage] == "Ĕlōhīm")
    }

    @Test("le tiret entre deux lettres tombe, et th vaut t, des deux côtés")
    func tiretEtTh() {
        #expect(SearchEngine.fold("peut-être") == SearchEngine.foldQuery("peut-etre"))
        #expect(SearchEngine.fold("Théologie") == "teologie")
        #expect(SearchEngine.fold("1-3") == "1-3")
        #expect(SearchEngine.fold("a - b") == "a - b")
    }

    @Test("un index plié à l'ancienne répond à la requête contractée")
    func indexAncien() {
        // L'index du pipeline garde tiret et « th » : l'entrée les contracte.
        let entree = SearchRecord(
            b: "bereshit", c: "bereshit-1", v: 1, k: .verse,
            t: "au be-reshith, la theologie", g: "", h: "", l: [], x: "Au bə-řéʾshīth"
        )
        #expect(entree.t.contains(SearchEngine.foldQuery("bereshit")))
        #expect(entree.t.contains(SearchEngine.foldQuery("théologie")))
        #expect(SearchEngine.contracted(entree.t) == entree.t)
    }

    /// L'index du pipeline garde ς ; l'entrée le contracte, et la requête
    /// aussi, tapée avec ς, σ ou en capitales (#1063).
    @Test("le sigma final vaut sigma, à la requête comme à l'index lu")
    func sigmaFinal() throws {
        let entree = SearchRecord(
            b: "yohanan", c: "yohanan-1", v: 1, k: .verse,
            t: "εν αρχη ην ο λογος", g: "", h: "", l: [], x: "Ἐν ἀρχῇ ἦν ὁ λόγος"
        )
        for requete in ["λόγος", "λογοσ", "ΛΟΓΟΣ"] {
            #expect(entree.t.contains(SearchEngine.foldQuery(requete)), "\(requete)")
        }
        let plage = try #require(SearchEngine.rangeOfMatch("λογοσ", in: entree.x))
        #expect(entree.x[plage] == "λόγος")
    }

    @Test("« ch » vaut « h » : ruach trouve ruaḥ")
    func chVautH() throws {
        #expect(SearchEngine.fold("ruaḥ") == SearchEngine.foldQuery("ruach"))
        #expect(SearchEngine.fold("Nōaḥ") == SearchEngine.foldQuery("Noach"))
        // Idempotente : un index déjà contracté ne bouge plus.
        #expect(SearchEngine.contracted("tch") == "t")
        let une = SearchEngine.contracted("matche-cch")
        #expect(SearchEngine.contracted(une) == une)
        // Le surlignage couvre le « ḥ » entier depuis « ch ».
        let texte = "le ruaḥ souffle"
        let plage = try #require(SearchEngine.rangeOfMatch("ruach", in: texte))
        #expect(texte[plage] == "ruaḥ")
    }

    @Test("le surlignage couvre le « th » et le tiret entiers")
    func surlignageDeLaGraphie() throws {
        let texte = "Au bə-řéʾshīth, il créa."
        let plage = try #require(SearchEngine.rangeOfMatch("bereshit", in: texte))
        #expect(texte[plage] == "bə-řéʾshīth")
    }
}
