import Foundation

/// L'état d'une unité dans le flux de validation (CLAUDE.md §12).
public enum Status: String, CaseIterable, Sendable {
    /// Fait référence.
    case locked
    /// Rédigée, en attente de la relecture de l'auteur.
    case brouillon
    /// Encore dans `in-writing/`. **Ne voyage pas dans la distribution** — elle
    /// n'arrive que par le corpus d'atelier, servi contre un droit.
    ///
    /// La valeur reste `"atelier"` : c'est celle que le pipeline émet, et que
    /// lisent les apps installées, le site et Pinkha. Le code a changé de nom
    /// (#929), pas le corpus.
    case workshop = "atelier"
}

/// **Ce qu'un statut implique, demandé plutôt que déduit.**
///
/// ## Le défaut que ceci répare
///
/// Avant, trois endroits comparaient directement :
///
/// ```swift
/// if stub.status == .brouillon { … }     // BibleTab
/// if chapter.status == .brouillon { … }  // ChapterView
/// brouillon: unite.status == .brouillon  // ReferencePicker
/// ```
///
/// À l'arrivée de `.atelier`, les trois rendent `false` — et une unité non
/// relue s'affiche **sans aucun avertissement**. Le compilateur reste muet,
/// parce que comparer deux statuts est légitime en soi.
///
/// ## Pourquoi on ne peut pas interdire la comparaison
///
/// Un `enum` Swift sans valeur associée est **implicitement** `Equatable` : ce
/// n'est pas déclaré, donc pas retirable. `==` ne peut pas être rendu
/// impossible. Il peut en revanche être rendu **inutile**.
///
/// ## Ce que chaque question garantit
///
/// Chacune est un `switch` exhaustif. Un statut neuf **ne compile pas** tant
/// qu'on n'a pas dit ce qu'il implique — et la réponse est écrite une fois, là
/// où le compilateur la garde, au lieu d'être reposée à chaque écran.
///
/// Un contrôle de dépôt interdit la comparaison brute hors de ce fichier. Il ne
/// porte pas la sûreté — le `switch` la porte ; il tient la convention, et il ne
/// devient légitime que parce que l'alternative existe.
extension Status {
    /// Le texte fait-il référence ?
    ///
    /// Le seul `true` est `locked`. C'est la définition du §12, et le bon sens
    /// du doute : un statut neuf ne fait pas référence tant que personne ne l'a
    /// dit.
    public var faitReference: Bool {
        switch self {
        case .locked: true
        case .brouillon, .workshop: false
        }
    }

    /// Le lecteur doit-il être averti que ce texte n'est pas arrêté ?
    ///
    /// La question que les trois comparaisons posaient mal. Elle vaut pour le
    /// brouillon **et** pour l'atelier, et la poser ainsi rend impossible d'en
    /// oublier un.
    public var porteUnAvertissement: Bool {
        !faitReference
    }

    /// Ce que l'avertissement dit, ou `nil` quand il n'y en a pas.
    ///
    /// Deux libellés distincts, et la distinction compte pour l'auteur : un
    /// brouillon est rédigé et attend sa relecture ; une unité d'atelier est
    /// **en cours d'écriture**, et peut changer sous ses yeux. Les confondre
    /// lui ferait prendre un chantier pour un texte fini.
    public var avertissement: String? {
        switch self {
        case .locked: nil
        case .brouillon: String(localized: "Brouillon — en attente de validation")
        case .workshop: String(localized: "Atelier — en cours d'écriture")
        }
    }

    /// Ce texte peut-il être servi au public ?
    ///
    /// Posée pour que la réponse existe en Swift aussi, et non seulement dans
    /// `scripts/corpus.sh`. Une liseuse qui recevrait de l'atelier dans le
    /// corpus public saurait le dire, au lieu de l'afficher comme le reste.
    public var publiable: Bool {
        switch self {
        case .locked, .brouillon: true
        case .workshop: false
        }
    }
}

/// Le sous-titre de référence — `*(Genèse / בְּרֵאשִׁית 18:1-33)*`.
///
/// Le nom français n'est qu'un pont de navigation pour le lecteur occidental
/// (§2.6) ; le renvoi biblique est la seule trace de la numérotation d'origine.
public struct Subtitle: Hashable, Sendable {
    public let french: String
    public let hebrew: String
    public let reference: String?

    public init(french: String, hebrew: String, reference: String?) {
        self.french = french
        self.hebrew = hebrew
        self.reference = reference
    }
}

/// Le pied d'une unité — version, verrouillage, décisions terminologiques.
public struct Footer: Hashable, Sendable {
    public let version: String?
    public let locked: Bool
    public let notes: [Block]

    public init(version: String?, locked: Bool, notes: [Block]) {
        self.version = version
        self.locked = locked
        self.notes = notes
    }
}

/// Une unité ONT : un chapitre fonctionnel, ou la feuille d'introduction d'un
/// livre (§2.7).
///
/// « Unité » et non « chapitre biblique » : un bloc se clôt quand une fonction
/// cosmique est accomplie, pas quand un numéro de Langton change (§2.3).
public struct Chapter: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case chapter
        case intro
    }

    public let id: String
    public let bookId: String
    public let kind: Kind
    public let n: Int
    public let title: String
    public let titleNodes: [Inline]
    public let subtitle: Subtitle?
    public let status: Status
    public let blocks: [Block]
    public let footer: Footer?
    public let verseCount: Int
    public let lemmas: [String]

    /// Initialiseur public — l'init mémberwise synthétisé reste interne, et
    /// les tests comme les aperçus ont besoin de fabriquer des unités.
    public init(
        id: String, bookId: String, kind: Kind, n: Int,
        title: String, titleNodes: [Inline] = [], subtitle: Subtitle? = nil,
        status: Status = .locked, blocks: [Block] = [], footer: Footer? = nil,
        verseCount: Int = 0, lemmas: [String] = []
    ) {
        self.id = id
        self.bookId = bookId
        self.kind = kind
        self.n = n
        self.title = title
        self.titleNodes = titleNodes
        self.subtitle = subtitle
        self.status = status
        self.blocks = blocks
        self.footer = footer
        self.verseCount = verseCount
        self.lemmas = lemmas
    }

    /// Tous les versets de l'unité, à plat.
    public var verses: [Verse] {
        blocks.flatMap { block -> [Verse] in
            guard case .verses(let verses) = block else { return [] }
            return verses
        }
    }

    /// Les versets de l'unité **et** ses citations numérotées, dans l'ordre du
    /// texte — voir `Block.quotedVerse`.
    ///
    /// Distinct de `verses`, à dessein : les positions du « verset d'origine »
    /// se comptent dans les seuls blocs de versets, et y glisser les citations
    /// décalerait chaque verset qui les suit.
    public var versesWithQuotes: [Verse] {
        blocks.flatMap { block -> [Verse] in
            if case .verses(let verses) = block { return verses }
            if let quoted = block.quotedVerse { return [quoted] }
            return []
        }
    }
}

/// Comment une unité se nomme devant le lecteur — le seul endroit où le mot
/// se décide.
///
/// Il s'est déjà écrit deux fois : le sommaire du livre disait « Chapitre 2 »
/// quand le sélecteur de renvoi disait encore « Bereshit 2 », et la pastille de
/// l'écran de lecture ne suivait ni l'un ni l'autre. Trois écrans, trois états,
/// parce que le calcul vivait dans une vue.
public enum LibelleDUnite {
    /// « Chapitre 7 » ou « Parashah 7 ».
    ///
    /// **« Chapitre » est la division de Stephen Langton**, XIIIᵉ siècle, que le
    /// §2.3 du vault écarte comme « administrative médiévale — souvent
    /// arbitraire » ; la **parashah** est la division native de l'hébreu,
    /// attestée à Qumrân, et elle *ouvre* — le scribe laisse le reste de la
    /// ligne blanc.
    public static func rang(_ n: Int, french: Bool) -> String {
        // « Chapitre » est le mot reçu — un pont, qui suit la langue du
        // lecteur ; « Parashah » est le nom ONT, qui ne se traduit qu'en
        // hébreu. Les deux passent par le catalogue, qui le sait.
        // « Chapitre 7 » est un pont : il suit la langue du pont, pas celle de
        // l'interface (`Registre.bridgeBundle`). « Parashah 7 » est le registre
        // ONT, et suit l'interface.
        french
            ? String(localized: "Chapitre \(n)", bundle: Registre.bridgeBundle)
            : String(localized: "Parashah \(n)")
    }

    /// **Le rang seul, pour la pastille de la barre de lecture.**
    ///
    /// « Bereshit · 1 » plutôt que « Bereshit · Parashah 1 ». Le mot entier est
    /// juste et il coûte cher : il partage la place de tête avec le bouton de
    /// retour, et ce qu'il occupe ne peut plus servir à autre chose.
    ///
    /// Or il y a mieux à y mettre. L'auteur : « pas besoin de mettre parashah
    /// en entier, mets juste le numéro, comme ça tu peux afficher la plage de
    /// versets quand ils sont sélectionnés ». Ce que le lecteur a désigné lui
    /// est plus utile que le nom de la division — qu'il connaît déjà, puisqu'il
    /// l'a choisi dans ses réglages.
    ///
    /// Le mot entier reste partout ailleurs : sommaire, sélecteur de renvoi,
    /// titre de l'unité. Cette abréviation ne vaut que là où la place manque.
    public static func rangCourt(_ n: Int) -> String {
        "\(n)"
    }

    /// Le nom de l'unité, seul — « chapitre » ou « parashah ».
    ///
    /// En minuscules : c'est un nom commun, et il paraît le plus souvent au
    /// milieu d'une phrase. Les rares points d'appel qui ouvrent une ligne
    /// avec — un intertitre de sommaire — le capitalisent eux-mêmes.
    public static func nom(french: Bool) -> String {
        french ? String(localized: "chapitre") : String(localized: "parashah")
    }

    /// Le pluriel — « chapitres » ou **« parashiot »**.
    ///
    /// Le pluriel de *parashah* n'est pas régulier : il ne prend pas de `s`
    /// français mais la marque hébraïque `-ot`, et le vault le fixe ainsi au
    /// §2.5. Écrire « parashahs » serait franciser un intraduisible, ce qui est
    /// exactement ce que le réglage cherche à défaire.
    public static func noms(french: Bool) -> String {
        french ? String(localized: "chapitres") : String(localized: "parashiot")
    }

    /// « Tout le chapitre » / « Toute la parashah » — le nom **et son genre**.
    ///
    /// Le genre voyage avec le mot, sinon le point d'appel doit l'accorder
    /// lui-même — et il l'oubliera le jour où le second registre s'ajoutera.
    public static func toutLe(french: Bool) -> String {
        french ? String(localized: "Tout le chapitre") : String(localized: "Toute la parashah")
    }

    /// « Bereshit · Chapitre 7 » — le livre **et** le rang.
    ///
    /// Réservé aux écrans où rien d'autre ne dit dans quel livre on est :
    /// l'écran de lecture, dont la pastille est le seul repère. Ailleurs — le
    /// sommaire, le sélecteur — le nom du livre est déjà dans la barre, et le
    /// répéter noierait le seul chiffre utile.
    public static func situe(livre: String, rang n: Int, french: Bool) -> String {
        "\(livre) · \(rang(n, french: french))"
    }
}

/// La forme allégée d'une unité dans l'arborescence de navigation.
public struct ChapterStub: Hashable, Sendable, Identifiable {
    public let id: String
    public let n: Int
    public let title: String
    public let status: Status
    public let verseCount: Int
    public let reference: String?

    public init(id: String, n: Int, title: String, status: Status, verseCount: Int, reference: String?) {
        self.id = id
        self.n = n
        self.title = title
        self.status = status
        self.verseCount = verseCount
        self.reference = reference
    }

    /// Comment cette unité se nomme devant le lecteur, dans son registre.
    ///
    /// Le titre porté par le corpus est « Bereshit 7 » — le nom du livre suivi
    /// d'un rang. Le répéter à chaque ligne de la page de *Bereshit* n'apprend
    /// rien et noie le seul chiffre utile : le nom du livre est déjà dans la
    /// barre de navigation.
    ///
    /// La paire est instructive à elle seule. **« Chapitre » est la division de
    /// Stephen Langton**, XIIIᵉ siècle, que le §2.3 du vault écarte comme
    /// « administrative médiévale — souvent arbitraire » ; la **parashah** est
    /// la division native de l'hébreu, attestée à Qumrân, et elle *ouvre* — le
    /// scribe laisse le reste de la ligne blanc.
    ///
    /// **Ce calcul vit ici et non dans une vue**, parce que trois écrans le
    /// font : le sommaire du livre, le sélecteur de renvoi à l'étape des
    /// unités, et son titre de barre à l'étape des versets. Écrit trois fois,
    /// il aurait divergé au premier changement — et il avait déjà commencé :
    /// le sommaire disait « Chapitre 2 » quand le sélecteur disait encore
    /// « Bereshit 2 ».
    ///
    /// Une introduction garde son titre : elle n'a pas de rang à afficher.
    public func label(french: Bool) -> String {
        guard n > 0 else { return title }
        return LibelleDUnite.rang(n, french: french)
    }

}

/// Un livre — un des 70 slots de `corpus-order.md`.
public struct BookOutline: Hashable, Sendable, Identifiable {
    public let id: String
    /// Le numéro global 01–70, continu sur tout le corpus.
    public let slot: Int
    /// Le nom hébreu translittéré — le vrai titre du livre (§2.6).
    public let title: String
    /// Le nom français, repère pour le lecteur occidental.
    ///
    /// Le **pont de navigation** : les intraduisibles y sont rendus, et
    /// *Gevurot ha-Neviim* devient « Actes des Apôtres ».
    public let french: String
    /// Ce que le nom ONT veut dire, quand ça n'est pas déjà le pont.
    ///
    /// *Gevurot ha-Neviim* → « les gevurot de YHWH par ses neviim ». Les
    /// intraduisibles y **restent en hébreu**, là où le français les rend.
    ///
    /// Le champ existait dans le corpus et dans le site depuis toujours ; il
    /// manquait ici, donc les lignes de livres affichaient le français quel
    /// que soit le registre. C'est pourtant ce que le lecteur parcourt le
    /// plus — les corpus et les modes tiennent en huit lignes, les livres en
    /// soixante-dix.
    public let glose: String?
    /// Le nom court — « Divrei » plutôt que « Divrei Hayamim » —, pour
    /// la pastille de lecture quand le pont est éteint. `nil` : le titre ONT.
    public let short: String?
    public let hebrew: String?
    public let groupId: String?
    /// Vrai tant qu'aucun texte n'a été rédigé pour ce slot.
    public let empty: Bool
    public let intro: ChapterStub?
    public let chapters: [ChapterStub]

    public init(id: String, slot: Int, title: String, french: String, glose: String? = nil, short: String? = nil, hebrew: String?, groupId: String?, empty: Bool, intro: ChapterStub?, chapters: [ChapterStub]) {
        self.id = id
        self.slot = slot
        self.title = title
        self.french = french
        self.glose = glose
        self.short = short
        self.hebrew = hebrew
        self.groupId = groupId
        self.empty = empty
        self.intro = intro
        self.chapters = chapters
    }

    public var verseCount: Int { chapters.reduce(0) { $0 + $1.verseCount } }
}

/// Le contenu complet d'un livre.
public struct Book: Hashable, Sendable, Identifiable {
    public let id: String
    public let slot: Int
    public let title: String
    public let french: String
    /// Le nom court du vault — voir `BookOutline.short` et `BookNaming`.
    public let short: String?
    public let hebrew: String?
    public let corpusId: String
    public let modeId: String
    public let groupId: String?
    public let chapters: [Chapter]
    public let intro: Chapter?
    public let empty: Bool

    public init(id: String, slot: Int, title: String, french: String, short: String? = nil, hebrew: String?, corpusId: String, modeId: String, groupId: String?, chapters: [Chapter], intro: Chapter?, empty: Bool) {
        self.id = id
        self.slot = slot
        self.title = title
        self.french = french
        self.short = short
        self.hebrew = hebrew
        self.corpusId = corpusId
        self.modeId = modeId
        self.groupId = groupId
        self.chapters = chapters
        self.intro = intro
        self.empty = empty
    }
}

/// Un mode fonctionnel — Torah, Nevi'im, Ketouvim, Nistarot (§1).
///
/// Ce ne sont pas des divisions canoniques mais des modes distincts
/// d'engagement avec le réel : institution, lecture dans l'histoire,
/// habitation intérieure, traversée architecturale.
/// Un conteneur de livres — les *Eduyot*, les *Trei Asar*, les deux *Igerot*.
///
/// **Nommé en français, et pas `Group`** : SwiftUI porte déjà un `Group`, et
/// une vue qui écrirait `Group { … }` à côté de celui-ci deviendrait ambiguë
/// pour le compilateur. Le site l'appelle `Conteneur` ; les deux liseuses
/// parlent donc la même langue.
///
/// Il existait dans les données sous forme d'un identifiant porté par chaque
/// livre, et **aucune interface ne l'affichait**. Les vingt-et-une *Igerot* se
/// lisaient comme une liste plate, alors que leur ordre porte un argument.
public struct Conteneur: Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let french: String
    public let glose: String?
    /// La ligne de sens qui **précède** ce conteneur, quand la coupure est une
    /// rupture et non un rangement. Le *Ḥurban* est le seul à en porter une :
    /// une césure marquée partout ne marquerait plus rien.
    public let rupture: String?

    public init(id: String, title: String, french: String, glose: String?, rupture: String?) {
        self.id = id
        self.title = title
        self.french = french
        self.glose = glose
        self.rupture = rupture
    }
}

public struct Mode: Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    /// Le pont de navigation — le mot que le lecteur cherche. Les
    /// intraduisibles y sont **rendus** : *Torah* devient « la Loi ».
    public let french: String?
    /// Ce que le nom ONT veut dire, quand ça n'est pas déjà le pont. Les
    /// intraduisibles y **restent en hébreu** : « la Fondation ».
    public let glose: String?
    public let order: Int
    /// Dans l'ordre où leurs livres paraissent. Vide pour la plupart.
    public let groups: [Conteneur]
    public let books: [BookOutline]

    public init(
        id: String,
        title: String,
        french: String? = nil,
        glose: String? = nil,
        order: Int,
        groups: [Conteneur] = [],
        books: [BookOutline]
    ) {
        self.id = id
        self.title = title
        self.french = french
        self.glose = glose
        self.order = order
        self.groups = groups
        self.books = books
    }
}

/// Un corpus — la *Kenesset* ou la *Berit Hadashah*.
public struct Corpus: Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    /// Le pont de navigation — le mot que le lecteur cherche. Les
    /// intraduisibles y sont **rendus** : *Torah* devient « la Loi ».
    public let french: String?
    /// Ce que le nom ONT veut dire, quand ça n'est pas déjà le pont. Les
    /// intraduisibles y **restent en hébreu** : « la Fondation ».
    public let glose: String?
    public let order: Int
    public let modes: [Mode]

    public init(
        id: String,
        title: String,
        french: String? = nil,
        glose: String? = nil,
        order: Int,
        modes: [Mode]
    ) {
        self.id = id
        self.title = title
        self.french = french
        self.glose = glose
        self.order = order
        self.modes = modes
    }
}

// `CorpusFile` vivait ici. C'est une **enveloppe de fichier** — un numéro de
// schéma et une liste — pas un concept de l'ONT. Elle n'a donc rien à faire
// dans le domaine : `ONTSchema.CorpusFile`, engendré, la remplace.
