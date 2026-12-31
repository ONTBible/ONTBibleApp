import Foundation

/// Un nœud du texte ONT.
///
/// Le CLAUDE.md §2.1 pose trois niveaux, et tout l'enjeu de la liseuse est de
/// ne jamais les aplatir :
///
/// - **niveau 1** — le corps de la traduction : `.text`, et `.term` pour les
///   intraduisibles qui restent en hébreu translittéré ;
/// - **niveau 2** — `.gloss`, la voix du projet, qui explicite ce que le
///   lecteur hébreu comprenait sans qu'on le lui dise ;
/// - **niveau 3** — `.translit`, la paire translittération + hébreu, et
///   `.hebrew` pour une séquence hébraïque isolée.
///
/// Les garder distincts, c'est ce qui rend les trois interrupteurs de lecture
/// gratuits : masquer un niveau, c'est ne pas émettre ses nœuds.
/// Ce qu'une translittération de niveau 3 ouvre.
///
/// **Deux destinations, et elles ne se confondent pas** : une entrée de
/// glossaire vit dans `glossary.json` et s'ouvre par `ont://term/…`, une fiche
/// de Shem dans `shemot.json` et par `ont://shem/…`.
///
/// Un type plutôt qu'un lemme et une sorte : il n'y a rien à tenir ensemble, le
/// lemme ne s'écrit pas sans dire où il mène.
public enum CibleDuNiveauTrois: Hashable, Sendable {
    case term(lemma: String)
    case shem(lemma: String)
}

/// Ce qu'une référence vise à l'intérieur de son chapitre.
///
/// **Un type somme, et pas deux valeurs nulles.** « verset absent, dernier
/// présent » serait une plage sans début : personne ne l'écrit, et c'est
/// justement pour ça que ça finirait par arriver. Ici l'état illégal n'existe
/// pas, et le `switch` de la liseuse devient exhaustif.
///
/// Défini ici et non repris du schéma engendré : le domaine ne connaît rien du
/// monde extérieur, et un champ renommé dans le vault ne doit pas se propager
/// jusqu'à lui.
/// Où une référence mène, quand le corpus porte le passage.
///
/// **Résolue par le pipeline, jamais par la liseuse.** Les unités ONT ne
/// coïncident pas avec les chapitres reçus : seule la table des plages de tout
/// le corpus sait que « Genèse 7:11 » tombe dans `bereshit-7`. Cette table
/// n'existe qu'au pipeline. La reconstruire ici, c'est l'écrire trois fois —
/// iOS, Android, le site — à partir d'une chaîne d'affichage qui n'a jamais
/// été un format de données.
///
/// Nul est le cas ordinaire et il est honnête : 208 des 915 références du
/// corpus visent des livres que personne n'a traduits.
public struct CibleDeLaReference: Hashable, Sendable {
    /// Le livre qui porte l'unité — `bereshit`.
    public let livre: String
    /// L'unité à ouvrir — `bereshit-7`.
    public let unite: String
    /// Le verset à désigner en arrivant, **dans la numérotation de l'unité**.
    public let verset: Int?

    public init(livre: String, unite: String, verset: Int?) {
        self.livre = livre
        self.unite = unite
        self.verset = verset
    }
}

public enum PorteeDeLaReference: Hashable, Sendable {
    /// `Genèse 3` — l'unité entière, pas un verset.
    case chapitre
    /// `Genèse 3:24` — un verset.
    case verset(Int)
    /// `Genèse 1:11-12` — une plage. La navigation vise son ouverture.
    case plage(premier: Int, dernier: Int)

    /// Les versets visés, s'il y en a — `nil` pour un chapitre entier.
    public var verses: ClosedRange<Int>? {
        switch self {
        case .chapitre: nil
        case .verset(let n): n...n
        case .plage(let premier, let dernier): premier...max(premier, dernier)
        }
    }
}

public enum Inline: Hashable, Sendable {
    case text(String)
    /// Un intraduisible. `lemma` est la clé qui ouvre sa fiche de lexique.
    case term(String, lemma: String)
    /// Un **Shem** — un nom propre, balisé `[[Ainsi]]` dans le vault.
    ///
    /// **Ce n'est pas un intraduisible**, et la distinction porte toute cette
    /// couche : `chesed` reste en hébreu parce que « bonté » rate quelque
    /// chose ; `Avraham` est simplement **non traduit**. Un nom propre n'a pas
    /// de traduction qui échouerait — il a un **sens** que le porteur reçoit,
    /// et c'est ce que sa fiche dit : Avraham est « père d'une multitude »,
    /// Peleg le partage.
    ///
    /// L'accentuation les portait avant, en bordeaux : elle disait « ceci est
    /// une personne » et s'arrêtait là.
    ///
    /// Sa fiche vit dans `shemot.json`, **pas dans le glossaire** : y verser
    /// trois cents noms ferait promettre une fiche de concept là où il y a un
    /// porteur, et remplirait le Lexique de ce qui n'y a rien à faire.
    case shem(String, lemma: String)

    /// Un renvoi d'une **chuqqah** vers une autre.
    ///
    /// ## Pourquoi ce n'est pas un Shem
    ///
    /// Un Shem désigne un **porteur** — quelqu'un. Un renvoi désigne un
    /// **énoncé** — une chuqqah. Les confondre ferait croire au lecteur qu'il
    /// touche un nom propre, et l'amènerait sur un texte qui n'en est pas un.
    ///
    /// ## Une marque à part, décidée en amont
    ///
    /// Le pipeline lit `((cible|libellé))`, et non `[[…]]`, parce que ce
    /// dernier devient un Shem **sans regarder la cible** — délibérément : le
    /// vault porte des renvois vers des porteurs pas encore écrits, et ce sont
    /// des marques de travail à faire, pas des erreurs. Distinguer sur la cible
    /// obligerait à résoudre avant de typer, et un renvoi vers une chuqqah pas
    /// encore écrite sortirait en Shem.
    ///
    /// `cible` est le slug de la chuqqah visée. Elle peut ne pas exister : le
    /// corpus s'écrit, et un renvoi mort dit **« ce n'est pas encore écrit »**,
    /// jamais « introuvable ».
    case renvoi(String, cible: String)

    /// Une référence vers un autre passage — `*Genèse* 4:25`, `Bereshit 9:8`.
    ///
    /// **Le nom du livre dit la numérotation**, décision de l'auteur du
    /// 10 septembre 2026 : `Genèse 9:25` est la numérotation reçue,
    /// `Bereshit 9:8` le verset ⁸ de l'unité ONT. Ce sont le même verset.
    ///
    /// `systeme` porte ce choix, résolu par le pipeline — la liseuse n'a pas à
    /// le redéduire d'une forme de chaîne.
    ///
    /// `portee` est un type somme et non deux valeurs nulles : « Genèse 3 » et
    /// « Genèse 3:1 » ne se distinguaient sinon que par une convention tacite,
    /// et une plage sans début restait représentable.
    ///
    /// **La cible peut ne pas exister** : la grande majorité des renvois du
    /// corpus vise des livres pas encore traduits. Le pipeline ne résout pas —
    /// il détecte. C'est à la liseuse de dire « pas encore écrit », jamais
    /// « introuvable ».
    case reference(
        String,
        livre: String,
        systeme: String,
        chapitre: Int,
        portee: PorteeDeLaReference,
        cible: CibleDeLaReference?,
        /// Le code USFM du livre (`PSA`), quand le pipeline en connaît un :
        /// de quoi ouvrir le verset dans une Bible externe — voir
        /// `ExternalBible`. Absent pour un livre hors du canon à 66 livres,
        /// pour un livre que l'ONT fusionne (Samuel, Rois…), et pour la
        /// numérotation ONT.
        usfm: String? = nil
    )
    /// `(*chasdo* / חַסְדּוֹ)` — les deux parts sont séparées parce qu'elles ne se
    /// composent pas de la même façon : latine italique d'un côté, fonte
    /// hébraïque et direction RTL de l'autre.
    ///
    /// `cible` est la fiche que la translittération ouvre, **quand elle en
    /// ouvre une**. Le lecteur est sur le mot hébreu, c'est le moment où il
    /// veut sa fiche ; l'appareil s'arrêtait au corps du texte, à l'endroit
    /// précis où on le lui demande.
    ///
    /// **Nul est le cas ordinaire**, et il est honnête : le pipeline ne résout
    /// que l'exact — un lemme, une forme déclarée au §2.5, un Shem publié — et
    /// laisse inerte tout ce qui demanderait de deviner. Une règle
    /// morphologique qui se trompe ne rend pas le mot inerte : elle le rend
    /// touchable **vers la mauvaise fiche**, ce que le lecteur ne peut pas
    /// voir.
    ///
    /// `trailing` est ce que la parenthèse porte après l'hébreu, séparateur
    /// compris — un renvoi, la moitié grecque, une seconde forme (#1129). Il
    /// s'éteint avec elle.
    case translit(String, hebrew: String, cible: CibleDuNiveauTrois?, trailing: [Inline] = [])
    /// Une séquence en écriture hébraïque rencontrée hors d'un `.translit`.
    case hebrew(String)
    case gloss([Inline])
    /// Une **accentuation** — ni corps ordinaire, ni intraduisible.
    ///
    /// La troisième catégorie, née d'un défaut : des mots mis en gras pour
    /// insister se retrouvaient déclarés intraduisibles, donc affichés en or
    /// et touchables, ouvrant une fiche de lexique vide. L'intention était
    /// juste, il lui manquait sa marque.
    ///
    /// Elle porte sa propre couleur et **ne se touche pas** : elle n'a pas de
    /// fiche, et un mot qui répond au doigt sans rien avoir à dire est pire
    /// qu'un mot qui ne répond pas.
    case accentuation([Inline])
    case emphasis([Inline])
    case link([Inline], href: String)
    /// Une coupure de ligne signifiante — le bloc de référence d'une feuille
    /// d'introduction empile ses champs ainsi.
    case lineBreak
}

// Le décodage vivait ici, et il n'y est plus.
//
// `Inline` portait son propre `init(from decoder:)` : le domaine savait donc
// lire le JSON du pipeline, et un champ renommé dans le vault se propageait
// jusqu'au cœur de l'app. C'est la dépendance à l'envers — le domaine ne doit
// rien connaître du monde extérieur.
//
// Elle vit maintenant dans `ONTData` : `ONTSchema.Inline` est engendré depuis
// `schema.rs` à chaque build, et `SchemaMapping.swift` le traduit vers ce
// type-ci. Le `switch` de cette traduction est exhaustif, donc **un type de
// nœud ajouté au pipeline casse la compilation de l'app**.

public extension [Inline] {
    /// Le texte nu, pour un titre, un résumé ou une recherche.
    ///
    /// Par défaut ne rend que le corps de la traduction — c'est la voix du
    /// texte, sans l'appareil.
    /// **Ce qui est omis laisse ses espaces derrière lui**, et il faut les
    /// reprendre. « Quand ⟦hébreu⟧ commença » devient « Quand  commença » avec
    /// deux espaces : le nœud disparaît, pas les espaces qui l'entouraient. En
    /// lecture ça ne se voit pas — le nœud est rendu ; ici, si.
    ///
    /// **Le repli se fait en écrivant, pas après.** Il a d'abord été une
    /// seconde passe sur le texte assemblé : deux chaînes entières allouées là
    /// où une suffit, et le calcul des ancres de position rappelle cette
    /// fonction sur tout un bloc à chaque évaluation. Mesuré à 0,28 ms pour
    /// trente versets — 3 % d'une image à 120 Hz, pour une réponse qu'on
    /// pouvait obtenir en un seul parcours.
    func plainText(gloss: Bool = false, level3: Bool = false) -> String {
        var repliage = Repliage()
        ecrire(dans: &repliage, gloss: gloss, level3: level3)
        return repliage.sortie
    }

    private func ecrire(dans repliage: inout Repliage, gloss: Bool, level3: Bool) {
        for node in self {
            switch node {
            case .text(let value):
                repliage.ajouter(value)
            case .term(let value, _):
                repliage.ajouter(value)
            // Un Shem s'écrit comme il se lit : c'est un nom, pas un
            // marquage. Il reste dans un partage, dans une recherche et
            // dans un résumé — au contraire de l'hébreu, qu'on omet.
            case .shem(let value, _):
                repliage.ajouter(value)
            // Un renvoi aussi : la phrase le nomme, et le partage d'un verset
            // ne doit pas laisser un trou là où le lecteur a lu un mot.
            case .renvoi(let value, _):
                repliage.ajouter(value)
            // Une référence aussi — « comme en *Genèse* 4:25 » perd son sens
            // si le syntagme disparaît d'un extrait ou d'une recherche.
            case .reference(let value, _, _, _, _, _, _):
                repliage.ajouter(value)
            case .hebrew(let value):
                if level3 { repliage.ajouter(value) }
            case .translit(let translit, let hebrew, _, let trailing):
                guard level3 else { continue }
                repliage.ajouter("(\(translit) / \(hebrew)")
                trailing.ecrire(dans: &repliage, gloss: gloss, level3: level3)
                repliage.ajouter(")")
            case .gloss(let children):
                if gloss { children.ecrire(dans: &repliage, gloss: gloss, level3: level3) }
            case .emphasis(let children), .accentuation(let children), .link(let children, _):
                children.ecrire(dans: &repliage, gloss: gloss, level3: level3)
            case .lineBreak:
                repliage.ajouter("\n")
            }
        }
    }
}

/// Le repli des espaces, appliqué **au fil de l'écriture**.
///
/// Un espace n'est pas écrit quand il se présente : il est **retenu**, et c'est
/// ce qui le suit qui décide s'il sert d'espace ou s'il se perd. Un nœud ne sait
/// pas ce qui vient après lui — c'est pourquoi la décision ne peut pas se
/// prendre nœud par nœud, et pourquoi elle n'a pas non plus besoin d'une
/// seconde passe.
private struct Repliage {
    private(set) var sortie = ""
    private var espaceEnAttente = false

    /// Ce qui ne prend jamais d'espace devant, en français.
    ///
    /// Le point et la virgule, la parenthèse et le crochet fermants, les points
    /// de suspension. Le point-virgule, les deux-points, le point
    /// d'exclamation, l'interrogation et le chevron fermant en prennent un,
    /// eux — c'est la règle française, et le corpus l'applique déjà.
    ///
    /// La règle vaut quelle que soit l'origine de l'espace : une omission en
    /// laisse, mais un espace avant un point serait faux même écrit à la main.
    private static let sansEspaceDevant: Set<Character> = [".", ",", ")", "]", "…"]

    mutating func ajouter(_ morceau: String) {
        for caractere in morceau {
            switch caractere {
            case " ", "\t":
                espaceEnAttente = !sortie.isEmpty
            case "\n":
                espaceEnAttente = false
                while sortie.last == " " { sortie.removeLast() }
                sortie.append(caractere)
            default:
                if espaceEnAttente, sortie.last != "\n",
                    !Self.sansEspaceDevant.contains(caractere)
                {
                    sortie.append(" ")
                }
                espaceEnAttente = false
                sortie.append(caractere)
            }
        }
    }
}

public extension [Inline] {
    /// Tous les intraduisibles de l'arbre, dans l'ordre du texte.
    var lemmas: [String] {
        flatMap { node -> [String] in
            switch node {
            case .term(_, let lemma): [lemma]
            // **Un Shem n'entre pas ici.** `lemmas` sert à joindre le
            // glossaire ; y verser les noms propres ferait chercher une fiche
            // de concept pour un porteur, et la jointure échouerait en
            // silence. Leur fiche vit dans `shemot.json`.
            case .shem: []
            case .gloss(let children), .emphasis(let children), .accentuation(let children),
                .link(let children, _):
                children.lemmas
            default: []
            }
        }
    }
}
