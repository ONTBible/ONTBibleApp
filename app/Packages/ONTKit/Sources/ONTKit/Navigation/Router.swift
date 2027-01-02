import Foundation
import Observation

/// L'état de navigation.
///
/// Dans `ONTKit` et non dans une feature, parce qu'il est *partagé* : la
/// recherche pousse vers la lecture, le lexique se soulève par-dessus
/// n'importe quel onglet, et un lien `ont://` doit pouvoir amener le lecteur
/// n'importe où. Aucune feature ne peut en être propriétaire.
///
/// N'importe pas SwiftUI : `Observation` suffit, et le domaine reste libre de
/// toute dépendance à l'interface.
@MainActor
@Observable
public final class Router {
    /// Un emplacement de la barre d'onglets.
    ///
    /// Les quatre premiers sont les onglets de toujours. `book` n'existe que
    /// dans la **barre latérale de l'iPad** : un livre y est une destination à
    /// part entière, comme une playlist dans Music, et non une ligne dans la
    /// table des matières. Il garde donc sa propre pile de navigation.
    ///
    /// `RawRepresentable` écrit à la main plutôt qu'engendré : un cas à valeur
    /// associée ne peut pas avoir de brut automatique, et on tient à ce que le
    /// dernier onglet reste une seule chaîne dans les réglages.
    public enum TabID: RawRepresentable, Hashable, Sendable {
        case qahal, bible, lexicon, chuqqot, you
        case search
        case recents
        /// **Où l'on en était** — un onglet du Mac seulement.
        ///
        /// Sur un téléphone, « Reprendre » est une carte en tête de la Bible :
        /// l'écran est petit, et un onglet de plus mangerait la barre. Sur un
        /// bureau, la barre latérale est verticale et n'a pas cette contrainte —
        /// le geste le plus fréquent mérite d'y être le premier.
        ///
        /// Le cas existe dans `ONTKit` et non côté Mac : `rawValue` doit savoir
        /// le relire, sinon un état enregistré par la liseuse du Mac reviendrait
        /// `nil` et l'app rouvrirait ailleurs.
        case reprendre
        case book(String)

        public init?(rawValue: String) {
            switch rawValue {
            case "reprendre": self = .reprendre
            case "qahal": self = .qahal
            case "bible": self = .bible
            case "lexicon": self = .lexicon
            case "chuqqot": self = .chuqqot
            case "you": self = .you
            case "search": self = .search
            case "recents": self = .recents
            default:
                guard rawValue.hasPrefix("book:") else { return nil }
                self = .book(String(rawValue.dropFirst(5)))
            }
        }

        public var rawValue: String {
            switch self {
            case .reprendre: "reprendre"
            case .qahal: "qahal"
            case .bible: "bible"
            case .lexicon: "lexicon"
            case .chuqqot: "chuqqot"
            case .you: "you"
            case .search: "search"
            case .recents: "recents"
            case .book(let id): "book:\(id)"
            }
        }

        /// Le livre visé, quand cet onglet en est un.
        public var bookId: String? {
            if case .book(let id) = self { return id }
            return nil
        }
    }

    /// Un verset **et l'unité qui le porte**.
    ///
    /// Voir `pendingVerse` : sans l'unité, une vue de lecture ne peut pas savoir
    /// si le verset qu'on lui demande est pour elle, et l'efface au passage.
    public struct VerseVise: Hashable, Sendable {
        public let chapitre: String
        public let n: Int
        /// La place qu'on retrouve, et non un verset qu'on désigne : dans une
        /// introduction, `n` compte alors les paragraphes.
        public let isReadingPlace: Bool
        /// Voir `ReadingPosition.depth`.
        public let depth: Double?

        public init(chapitre: String, n: Int, isReadingPlace: Bool = false, depth: Double? = nil) {
            self.chapitre = chapitre
            self.n = n
            self.isReadingPlace = isReadingPlace
            self.depth = depth
        }

        /// Rend `nil` quand il n'y a pas de verset à viser — ce qui évite au
        /// point d'appel un `if let` par écriture.
        init?(_ chapitre: String, _ n: Int?) {
            guard let n else { return nil }
            self.init(chapitre: chapitre, n: n)
        }
    }

    /// Le chemin de navigation dans l'onglet Bible.
    public enum Destination: Hashable, Sendable {
        case book(String)
        case chapter(book: String, chapter: String)
        /// Le choix du verset avant d'ouvrir — l'étape que le sommaire offre.
        case verses(book: String, chapter: String)
    }

    /// L'app rouvre là où on l'a laissée — sur la lecture au premier lancement.
    public var tab: TabID {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "tab") }
    }

    public var biblePath: [Destination] = []

    /// Aller à un onglet — et **revenir à sa racine si l'on y est déjà**.
    ///
    /// C'est ce que fait `TabView` sur iOS sans qu'on lui demande : toucher
    /// l'onglet courant dépile sa `NavigationStack`. Sur macOS la barre
    /// latérale est une vue à nous, et le système ne rend pas ce service —
    /// cliquer la ligne déjà choisie ne faisait rien.
    ///
    /// Le geste est donc écrit ici plutôt qu'en deux endroits : la barre
    /// latérale et le menu « Aller » l'appellent tous les deux, et un lecteur
    /// qui apprend le geste à la souris le retrouve au clavier.
    ///
    /// Seule la Bible porte une pile aujourd'hui. Le jour où le Lexique en
    /// aura une, elle se dépile ici, et les deux appelants suivront sans rien
    /// changer.
    public func aller(a cible: TabID) {
        guard tab == cible else {
            tab = cible
            return
        }
        if cible == .bible { biblePath.removeAll() }
    }

    /// **Le livre qu'une référence visait, et que le corpus ne porte pas.**
    ///
    /// Toutes les références sont touchables — l'auteur l'a arbitré ainsi, et
    /// l'apparence ne se scinde pas. Celles qui ne mènent nulle part doivent
    /// donc répondre : 208 des 915 références du corpus visent des livres que
    /// personne n'a traduits, et un toucher sans réponse se lit comme une
    /// panne de l'app, pas comme un état de la traduction.
    ///
    /// Le passage plutôt qu'un booléen : « Ésaïe n'est pas encore traduit »
    /// dit ce qui manque, « indisponible » ne dit rien ; et le code, le
    /// chapitre et les versets permettent de l'ouvrir dans une Bible externe.
    public var unavailablePassage: UnavailablePassage?

    /// Le lemme dont la fiche est soulevée par-dessus la lecture.
    public var openedLemma: LemmaSelection?
    /// Le **Shem** qu'on vient de toucher.
    ///
    /// Distinct de `openedLemma`, comme les deux fiches le sont : une seule
    /// propriété obligerait l'écran à deviner dans quel fichier chercher, et il
    /// se tromperait pour tous les noms dont un intraduisible porte le lemme.
    public var openedShem: LemmaSelection?

    /// Le verset à atteindre à l'ouverture d'une unité — posé par la
    /// recherche, consommé par la vue de lecture.
    ///
    /// ## Il porte son unité, et ce n'est pas un ornement
    ///
    /// Un numéro de verset seul est **local à son unité** : « 25 » ne désigne
    /// rien sans dire de quoi. Or la vue de lecture le consomme en le remettant
    /// à `nil`, et plusieurs vues peuvent réagir à la fois.
    ///
    /// Mesuré : demander `bereshit-2?v=25` alors que `bereshit-1` est à
    /// l'écran, et **l'ancienne vue mange le verset** avant que la nouvelle ne
    /// se monte. Elle ne trouve pas 25 chez elle, ne défile pas — et l'efface
    /// quand même. La nouvelle arrive et ne trouve plus rien : on atterrit sur
    /// la bonne unité, en haut.
    ///
    /// C'est la troisième fois de la journée qu'un identifiant local sert là où
    /// il en faut un global — après les modes homonymes de deux corpus et les
    /// résultats de recherche. Le remède est le même : porter avec soi ce qui
    /// rend unique.
    public var pendingVerse: VerseVise?

    /// Les versets à **sélectionner** à l'ouverture — posés par un lien reçu.
    ///
    /// Distinct de `pendingVerse`, et pas par goût de la nuance : un résultat
    /// de recherche amène à un verset sans rien désigner, alors qu'un lien
    /// partagé dit précisément « ce passage-là ». Arriver sur un lien et
    /// devoir deviner lesquels des versets à l'écran étaient les bons, c'est
    /// perdre ce que l'expéditeur avait pris la peine de choisir.
    public var pendingSelection: Set<Int> = []

    /// L'unité à laquelle `pendingSelection` et `pendingShare` sont adressés.
    ///
    /// Plusieurs vues de lecture vivent à la fois — celle qu'on quitte, une
    /// voisine montée par un glissement —, et chacune se restaure en
    /// paraissant. Sans destinataire, la première venue prenait la sélection,
    /// quelle que soit l'unité qu'elle montrait, et la bonne page arrivait sans
    /// rien de désigné. C'est le défaut que `pendingVerse` a corrigé pour
    /// lui-même, porté ici à la sélection et au partage. Android tenait déjà la
    /// règle : il attend que l'unité affichée soit celle du lien. PRO-275.
    ///
    /// Se lit par `takeSelection(for:)`, la seule porte.
    public var pendingSelectionChapter: String?

    /// Le verset qu'on vient de toucher **en lecture continue**.
    ///
    /// En prose continue il n'y a plus de ligne par verset, donc plus rien à
    /// toucher : le texte est une seule coulée. On donne alors à chaque verset
    /// une plage de lien `ont://verse/<n>`, et c'est le moteur de texte qui
    /// nous dit lequel a été atteint. Les intraduisibles gardent leur propre
    /// lien — le plus intérieur gagne, donc toucher un terme ouvre sa fiche et
    /// toucher ailleurs désigne le verset.
    public var tappedVerse: VerseSelection?

    /// Vrai quand l'ouverture doit enchaîner sur la feuille de partage — posé
    /// par la pastille du widget, consommé par la vue de lecture.
    ///
    /// Toucher « Partager » sur l'écran d'accueil puis devoir retoucher
    /// « Partager » dans l'app, c'est demander deux fois la même chose.
    public var pendingShare = false

    public init() {
        // ── Un onglet imposé au lancement, pour l'outillage ─────────────────
        //
        // `-ongletInitial vous` ouvre l'app sur cet onglet-là, quel que soit
        // l'endroit où le lecteur l'avait laissée. Il n'écrit rien : le
        // `didSet` ne se déclenche pas dans un initialiseur, donc la place
        // réelle du lecteur est intacte au lancement suivant.
        //
        // ## Pourquoi il a fallu l'ajouter
        //
        // La skill du projet montrait un écran précis par `ont://…`. Sur
        // iOS 27, `simctl openurl` fait paraître une confirmation système
        // — « Open in "La Bible ONT"? » — et `simctl` **ne sait pas toucher
        // l'écran**. Le seul chemin programmatique vers un écran s'est donc
        // refermé, app éteinte comprise.
        //
        // > ==Un outil peut cesser de marcher sans que rien de ce qu'il
        // > pilote n'ait changé.== L'app allait bien ; c'est la porte qui
        // > s'était fermée.
        //
        // **Les arguments plutôt qu'un réglage**, parce qu'ils ne survivent
        // pas au lancement : un `UserDefaults` posé pour une vérification
        // resterait, et le lecteur rouvrirait un jour sur un onglet qu'il n'a
        // pas choisi — sans aucun moyen de savoir pourquoi.
        let arguments = ProcessInfo.processInfo.arguments
        let impose = arguments.firstIndex(of: "-ongletInitial")
            .map { $0 + 1 }
            .flatMap { arguments.indices.contains($0) ? arguments[$0] : nil }
            .flatMap(TabID.init(rawValue:))

        let stored = impose?.rawValue ?? UserDefaults.standard.string(forKey: "tab") ?? ""
        tab = TabID(rawValue: stored) ?? .bible
    }

    // MARK: - Liens

    /// Le schéma d'URL interne.
    ///
    ///     ont://read/<livre>/<unité>      ouvre une unité
    ///     ont://read/<livre>              ouvre la table d'un livre
    ///     ont://term/<lemme>              soulève une fiche de lexique
    ///     ont://verse/<n>                 désigne un verset en lecture continue
    ///     ont://share/<livre>/<unité>?v=…  ouvre le passage et le partage
    public static let scheme = "ont"

    /// Le domaine des liens publics, s'il en existe un.
    ///
    /// Un lien `ont://` ne vaut que sur un appareil où l'app est installée :
    /// collé dans un message, il n'est pas cliquable, et pour qui n'a pas
    /// l'app il ne mène nulle part. Partager un passage demande donc une
    /// adresse `https://` — d'où un nom de domaine, qui sert à trois choses :
    /// ouvrir l'app quand elle est là (lien universel), montrer le passage
    /// dans un navigateur sinon, et donner un aperçu dans les messageries.
    ///
    /// Tant que la clé `ONTWebBaseURL` est absente ou vide du `Info.plist`,
    /// l'app ne propose pas de partage de lien : mieux vaut pas de bouton
    /// qu'un bouton qui produit une adresse morte.
    public static var webBase: URL? {
        if let impose = webBaseImpose { return impose }
        guard
            let raw = Bundle.main.object(forInfoDictionaryKey: "ONTWebBaseURL") as? String,
            !raw.isEmpty, !raw.contains("à-remplir"),
            let url = URL(string: raw)
        else { return nil }
        return url
    }

    /// Le domaine, imposé — pour les épreuves, et rien d'autre.
    ///
    /// Le lien public est devenu un **contrat entre trois dépôts** : le site le
    /// produit, les deux liseuses le lisent. Or rien ne le gardait ici, parce
    /// que `webBase` se lisait dans `Bundle.main` — absent d'un paquet de test,
    /// donc `openWeb` rendait `false` avant même d'analyser quoi que ce soit.
    ///
    /// C'est le même défaut de testabilité que le magasin qui réclamait un
    /// `Context` là où il lui fallait un fichier : une dépendance plus large
    /// que le besoin rend l'objet inéprouvable, et ce qui n'est pas éprouvé
    /// dérive.
    nonisolated(unsafe) public static var webBaseImpose: URL?

    /// Traite un lien. Rend `false` si l'URL ne nous concerne pas.
    ///
    /// Deux formes acceptées : le schéma interne `ont://`, et le lien public
    /// `https://ontbible.com/fr/lire/<livre>/<unité>?v=1-3`, que iOS remet à
    /// l'app quand elle est installée — c'est le lien universel.
    @discardableResult
    public func open(_ url: URL) -> Bool {
        if url.scheme == "https" || url.scheme == "http" {
            return openWeb(url)
        }
        guard url.scheme == Self.scheme else { return false }
        let parts = url.pathComponents.filter { $0 != "/" }

        switch url.host {
        case "term":
            guard let lemma = parts.first else { return false }
            openedLemma = LemmaSelection(lemma)
            return true

        case "shem":
            guard let lemma = parts.first else { return false }
            openedShem = LemmaSelection(lemma)
            return true

        case "renvoi":
            // **Un renvoi empile ; tout le reste remplace.** C'est la seule
            // différence avec `read`, et elle est entière.
            //
            // Le widget, la carte du jour, un lien reçu : ce sont des
            // *entrées* dans le corpus. Le lecteur n'était nulle part, il
            // arrive — remplacer la pile est exact, et le bouton de retour le
            // ramène à la table des matières, qui est bien d'où il vient.
            //
            // Un renvoi est une *sortie* depuis une lecture en cours. Le
            // lecteur était dans une glose de Bereshit 7, à la moitié de
            // l'unité ; il va voir Bereshit 1, et il veut revenir **là**.
            // Remplacer la pile le renvoyait à l'index du livre : il perdait
            // son chapitre et sa hauteur de défilement, et devait les
            // retrouver à la main. Relevé par l'auteur le 11 septembre 2026.
            //
            // Empiler les rend tous les deux : `NavigationStack` garde la vue
            // parente vivante, donc sa position de défilement avec elle, et le
            // bouton de retour est celui du système — rien à écrire pour lui.
            guard let book = parts.first, parts.count >= 2 else { return false }
            tab = .bible
            // **Touché dans une fiche, le renvoi la referme.** Les fiches
            // « Terme » et « Shem » sont des feuilles par-dessus l'app : le
            // chapitre s'ouvrait dessous, et le toucher semblait ne rien faire.
            // Le cas est devenu fréquent quand les renvois des fiches ont reçu
            // leur cible (#657, 16/12/26).
            openedLemma = nil
            openedShem = nil
            let vise = Destination.chapter(book: book, chapter: parts[1])
            // **On empile toujours, même vers l'unité que la pile croit
            // porter déjà.**
            //
            // Le premier jet s'en gardait : un renvoi peut viser l'unité qu'on
            // lit — « voir plus haut au verset 4 » —, et empiler donnerait deux
            // fois le même écran. Le raisonnement était bon et sa prémisse
            // fausse : **le sommet de la pile n'est pas ce que le lecteur
            // voit.** `ChapterSwipe` le dit de lui-même — « il ne touche pas au
            // chemin de navigation » : feuilleter de la 5 à la 7 laisse la pile
            // sur la 5 pendant qu'on lit la 7.
            //
            // Un renvoi vers *Bereshit 5*, touché depuis la 7 atteinte au
            // doigt, tombait alors dans la garde, ne poussait rien — et comme
            // ce renvoi vise un chapitre entier, il n'y avait pas même un
            // verset à désigner. **Il ne se passait rien du tout.** Relevé par
            // l'auteur, capture à l'appui : « ici ça navigue pas au bere 5, ça
            // ne fait rien ».
            //
            // Un écran en double se voit et se défait d'un retour ; un silence
            // se lit comme une panne. Entre les deux, on prend le double.
            //
            // La garde reviendra le jour où le routeur saura quelle unité est
            // **affichée** — ce qu'il ignore aujourd'hui, et ce qu'aucune de ses
            // propriétés ne dit.
            //
            // Une pile vide arrive quand le renvoi est touché hors de la
            // lecture — dans une fiche du Lexique, par exemple. Le livre doit
            // alors exister sous l'unité, sinon le retour sort de l'onglet.
            if biblePath.isEmpty {
                biblePath = [.book(book)]
            }
            biblePath.append(vise)
            pendingSelection = Self.verses(in: url)
            pendingSelectionChapter = parts[1]
            pendingVerse = VerseVise(parts[1], pendingSelection.min())
            return true

        case "indisponible":
            // Le nom voyage en paramètre : il porte des espaces et des
            // accents, qu'un segment de chemin rendrait illisibles.
            unavailablePassage = UnavailablePassage(url)
            return true

        case "verse":
            guard let n = parts.first.flatMap(Int.init) else { return false }
            // La première balise du chemin : le toucher est arrivé jusqu'ici.
            ONTBalises.instant("lien-recu")
            tappedVerse = VerseSelection(n)
            return true

        case "share":
            guard let book = parts.first, parts.count >= 2 else { return false }
            tab = .bible
            biblePath = [.book(book), .chapter(book: book, chapter: parts[1])]
            pendingSelection = Self.verses(in: url)
            pendingSelectionChapter = parts[1]
            pendingVerse = VerseVise(parts[1], pendingSelection.min())
            pendingShare = true
            return true

        case "read":
            guard let book = parts.first else { return false }
            tab = .bible
            biblePath = parts.count >= 2
                ? [.book(book), .chapter(book: book, chapter: parts[1])]
                : [.book(book)]
            // Le widget passe `?v=12` : le passage arrive désigné, donc la
            // carte d'actions est déjà ouverte et « Partager » est à un doigt.
            pendingSelection = Self.verses(in: url)
            // Un lien vers un livre seul ne vise aucune unité : sa sélection
            // n'est adressée à personne, et personne ne la prend.
            pendingSelectionChapter = parts.count >= 2 ? parts[1] : nil
            pendingVerse = parts.count >= 2
                ? VerseVise(parts[1], pendingSelection.min()) : nil
            return true

        // **Un onglet, nommé par son identifiant.**
        //
        // `ont://onglet/lexicon`, `ont://onglet/qahal`. Les hosts qui
        // précèdent désignent tous un *contenu* — un terme, un verset, une
        // unité ; celui-ci désigne un **endroit**, et c'est ce qui manquait.
        //
        // Posé pour les raccourcis de l'icône (29 septembre 2026), et
        // réutilisable tel quel par un widget ou une intention Siri : ==un
        // seul chemin de navigation, celui qui est déjà éprouvé==, plutôt
        // qu'un second qui aurait ses propres oublis.
        //
        // `TabID` sait se relire de son `rawValue` — c'est le même codage que
        // celui qui survit à un redémarrage dans `UserDefaults`, donc rien de
        // neuf à tenir d'accord.
        case "onglet":
            guard let brut = parts.first, let vise = TabID(rawValue: brut) else {
                return false
            }
            tab = vise
            return true

        default:
            return false
        }
    }

    /// Ouvre une unité **en désignant** un verset — ce que fait le widget, et
    /// ce que doit faire toute carte qui montre un verset précis.
    ///
    /// ## Pourquoi c'est une méthode à part
    ///
    /// `open(book:chapter:verse:)` *vise* sans *désigner* : c'est le bon geste
    /// pour un résultat de recherche, qui amène à un verset sans prétendre que
    /// c'est **celui-là** qu'on voulait — la recherche a rendu vingt lignes,
    /// elle n'en élit aucune.
    ///
    /// Une carte de verset du jour, elle, montre un verset et un seul. Y toucher
    /// dit « ce verset-ci ». Le lecteur doit le retrouver **désigné** en
    /// arrivant, comme lorsqu'il ouvre le widget — sans quoi il atterrit dans un
    /// chapitre et doit rechercher des yeux ce qu'il venait de lire.
    ///
    /// C'est exactement l'écart que l'auteur a relevé : le widget composait
    /// `?v=<n>`, qui désigne, et la carte du Qahal appelait `open(…verse:)`, qui
    /// ne fait que viser. Deux gestes identiques à l'écran, deux comportements.
    public func designer(book: String, chapter: String, verse: Int) {
        open(book: book, chapter: chapter, verse: verse)
        pendingSelection = [verse]
        pendingSelectionChapter = chapter
    }

    /// Ce qu'une vue de lecture reçoit d'un lien : les versets à désigner, et
    /// s'il faut enchaîner sur la feuille de partage.
    public struct ReceivedSelection: Equatable, Sendable {
        public let verses: Set<Int>
        public let share: Bool
    }

    /// Rend la sélection en attente à l'unité qui l'attend, et à elle seule.
    ///
    /// Une seule porte, pour que la règle ne vive pas dans chaque vue : une
    /// vue qui montre une autre unité repart les mains vides, et la sélection
    /// **reste** pour la bonne. Prise une fois, elle est effacée.
    public func takeSelection(for chapter: String) -> ReceivedSelection? {
        guard pendingSelectionChapter == chapter else { return nil }
        let received = ReceivedSelection(verses: pendingSelection, share: pendingShare)
        pendingSelection = []
        pendingShare = false
        pendingSelectionChapter = nil
        return received.verses.isEmpty && !received.share ? nil : received
    }

    /// Ouvre une unité à un verset donné — ce que fait un résultat de recherche.
    ///
    /// **Vise sans désigner.** Pour montrer le verset sélectionné à l'arrivée,
    /// c'est `designer(book:chapter:verse:)` qu'il faut.
    public func open(book: String, chapter: String, verse: Int? = nil) {
        tab = .bible
        biblePath = [.book(book), .chapter(book: book, chapter: chapter)]
        pendingVerse = VerseVise(chapter, verse)
    }

    // MARK: - Récents prépare la lecture

    /// Ce que la Bible doit montrer en revenant, quand Récents l'a préparé.
    public enum AwaitedReading: Equatable, Sendable {
        case chapter(String)
        /// Le sommaire : un groupe vide n'a rien à reprendre.
        case contents
    }

    /// **La lecture attend sa page** après un changement de groupe. En
    /// revenant à la Bible, la pile réaffiche un instant l'ancienne page, et
    /// son arrivée s'écrivait dans l'onglet actif du nouveau groupe — sa carte
    /// prenait le passage de l'autre (épreuve GroupReadingSyncTests,
    /// 16/12/26). `nil` : rien n'est attendu.
    public private(set) var awaitedReading: AwaitedReading?

    /// **Prépare la lecture sans y aller** : la Bible montrera ce passage
    /// quand on y reviendra, et l'on reste où l'on est. Ce que fait Récents
    /// quand on change de groupe : la lecture reprend l'onglet actif du
    /// nouveau groupe, comme chez Safari (Gloire, 16/12/26).
    public func prepareReading(book: String, chapter: String, verse: Int?, depth: Double? = nil) {
        biblePath = [.book(book), .chapter(book: book, chapter: chapter)]
        pendingVerse = verse.map { VerseVise(chapitre: chapter, n: $0, isReadingPlace: true, depth: depth) }
        awaitedReading = .chapter(chapter)
    }

    /// La même chose pour un groupe vide : la Bible reviendra au sommaire.
    public func prepareContents() {
        biblePath = []
        awaitedReading = .contents
    }

    /// **Cette position peut-elle s'écrire dans l'onglet actif ?** Oui, sauf
    /// pendant une attente : alors seule la page attendue est admise — ou,
    /// depuis le sommaire, le chapitre que le lecteur y a ouvert. L'admettre
    /// lève l'attente, et feuilleter se recopie de nouveau.
    public func admits(positionIn chapterId: String) -> Bool {
        switch awaitedReading {
        case nil:
            return true
        case .chapter(let awaited) where awaited == chapterId:
            break
        default:
            guard chapterId == shownChapter else { return false }
        }
        awaitedReading = nil
        return true
    }

    /// Le chapitre au bout du chemin de la Bible, s'il y en a un.
    private var shownChapter: String? {
        guard case .chapter(_, let chapter) = biblePath.last else { return nil }
        return chapter
    }

    /// Le chapitre que le lecteur a sous les yeux. `nil` ailleurs que dans la
    /// Bible : une page peut y attendre sans être montrée.
    public var chapterOnScreen: String? {
        switch tab {
        case .bible, .book, .reprendre: shownChapter
        default: nil
        }
    }

    /// L'arrivée suivante en lecture ouvre un **nouvel** onglet dans Récents,
    /// au lieu de faire suivre l'actif. Posé par la recherche seulement ;
    /// consommé par qui tient les onglets.
    public var opensInNewTab = false

    /// La ḥuqqah à ouvrir, et le bloc où reprendre. Posée par une carte de
    /// Récents, consommée par la page qui s'ouvre.
    public struct ChuqqahDestination: Equatable, Sendable {
        /// `nil` : la liste, pour en choisir une.
        public let id: String?
        public let block: Int?
    }
    public private(set) var chuqqahDestination: ChuqqahDestination?

    public func openChuqqah(_ id: String, block: Int?) {
        chuqqahDestination = ChuqqahDestination(id: id, block: block)
        tab = .chuqqot
    }

    public func openChuqqotList() {
        chuqqahDestination = ChuqqahDestination(id: nil, block: nil)
        tab = .chuqqot
    }

    public func chuqqahOpened() { chuqqahDestination = nil }

    /// L'arrivée suivante met le verset visé en lumière.
    public var spotlightRequested = false

    /// L'arrivée suivante se fait sous une carte qui grandit.
    @ObservationIgnored public var coveredArrival: CoveredArrival?

    /// La page qui arrive le prend pour elle : une seule y répond.
    public func takeCoveredArrival() -> CoveredArrival? {
        defer { coveredArrival = nil }
        return coveredArrival
    }

    /// **Ouvrir un verset qu'on a visé** — résultat de recherche, « Reprendre »,
    /// grille des versets, carte de Récents : le verset est mis en lumière à l'arrivée (Gloire,
    /// 11 décembre 2026). Sans verset — « tout le chapitre » —, rien à allumer.
    public func openWithSpotlight(book: String, chapter: String, verse: Int?) {
        spotlightRequested = verse != nil
        open(book: book, chapter: chapter, verse: verse)
    }

    /// **Retrouver la place où l'on lisait** — « Reprendre », carte de
    /// Récents. Le verset s'y allume ; une introduction n'en a pas, elle se
    /// rouvre à son paragraphe (#1274).
    public func resume(book: String, chapter: String, place: Int?, depth: Double? = nil) {
        openWithSpotlight(book: book, chapter: chapter, verse: place)
        pendingVerse = place.map { VerseVise(chapitre: chapter, n: $0, isReadingPlace: true, depth: depth) }
    }

    /// **Ouvrir un résultat de recherche** : toujours un nouvel onglet dans
    /// Récents, et le verset trouvé mis en lumière.
    public func openFromSearch(book: String, chapter: String, verse: Int?) {
        opensInNewTab = true
        openWithSpotlight(book: book, chapter: chapter, verse: verse)
    }

    /// Traite un lien public `https://ontbible.com/fr/lire/<livre>/<unité>?v=1-3`.
    private func openWeb(_ url: URL) -> Bool {
        guard
            let base = Self.webBase,
            let host = url.host,
            Self.hotesDuSite(base).contains(host)
        else { return false }

        // Le segment de langue coûte trois caractères aujourd'hui et épargne
        // une migration le jour d'une édition anglaise. On ne vérifie pas
        // *laquelle* : une seule existe, et un lien d'une autre langue doit
        // quand même ouvrir le passage.
        let parts = url.pathComponents.filter { $0 != "/" }
        guard let lecture = Self.lectureVisee(parts) else { return false }

        tab = .bible
        if let unite = lecture.unite {
            biblePath = [
                .book(lecture.livre),
                .chapter(book: lecture.livre, chapter: unite),
            ]
            // Le renvoi entier : on rouvre là où le lien pointait, et on
            // désigne ce qu'il désignait.
            pendingSelection = Self.verses(in: url)
            pendingSelectionChapter = unite
            pendingVerse = VerseVise(unite, pendingSelection.min())
        } else {
            biblePath = [.book(lecture.livre)]
        }
        return true
    }

    /// Les hôtes dont l'app lit les liens : le site, et la webapp sous `app.`.
    ///
    /// Le 23 décembre 2026, Gloire a décidé que la webapp partirait sur
    /// `app.ontbible.com`, et `ontbible.com` deviendrait la vitrine. L'app
    /// reconnaît les deux **avant** la bascule : une livraison Apple met des
    /// jours à atteindre les lecteurs, et un lien de l'hôte neuf reçu par une
    /// app qui ne le connaît pas ouvrirait l'accueil sans rien dire. Les deux
    /// sens sont couverts, pour que le jour où `ONTWebBaseURL` vaudra
    /// `app.ontbible.com`, les liens de `ontbible.com` restent lus.
    static func hotesDuSite(_ base: URL) -> Set<String> {
        guard let host = base.host else { return [] }
        let racine = host.hasPrefix("app.") ? String(host.dropFirst(4)) : host
        return [racine, "app." + racine]
    }

    /// Le livre et l'unité qu'une adresse du site désigne, s'il y en a.
    ///
    /// # Deux formes, et pourquoi il en faut deux
    ///
    /// ```text
    /// /fr/lire/<livre>/<unité>              308 → canonique
    /// /fr/liseuse/bible/<livre>/<unité>     200   le canonique
    /// ```
    ///
    /// La seconde est l'**adresse réelle** de la page depuis le déménagement du
    /// 29 septembre 2026. C'est elle que porte un lien copié d'une barre
    /// d'adresse, un résultat de moteur, un aperçu de messagerie.
    ///
    /// Mesuré par la session du site le 9 décembre 2026 : chaque verset partagé
    /// depuis le site produisait un lien qui, chez un lecteur ayant l'app,
    /// **ouvrait l'app sur rien**. `open()` rendait `false`, et son
    /// `@discardableResult` ne rattrapait rien.
    ///
    /// > Le commentaire de ce code disait « c'est le domaine qui déclenche
    /// > l'ouverture de l'app sur les deux plateformes ». Il le **croyait**.
    ///
    /// La session Android a relevé le même défaut de son côté, et les trois
    /// parseurs se corrigent ensemble : *« iOS et Android doivent lire le même
    /// lien de la même façon, sinon un passage partagé depuis un téléphone
    /// n'ouvre pas le même endroit sur l'autre »*.
    ///
    /// # Deux gardes, et elles ne sont pas décoratives
    ///
    /// **Une égalité de segment, jamais un préfixe.** `parts[1] == "lire"`
    /// refuse `/fr/lirelesnotes/…` gratuitement ; un `hasPrefix` le laisserait
    /// passer. C'est ce que `LiensQuiNeSontPasALAppTests` garde déjà.
    ///
    /// **Et jamais `/fr/liseuse/` tout court.** C'est exactement le préfixe qui
    /// a avalé `/fr/liseuse/compte` dans le fichier d'association, et qui a fait
    /// s'ouvrir l'app au milieu d'une connexion web. L'arbre de lecture est
    /// `/fr/liseuse/bible/`, et il laisse dehors `compte`, `lexique`,
    /// `rechercher`, `qahal`, `chuqqot`.
    ///
    /// > ==Une autorisation donnée à un préfixe est donnée à tout ce qui finira
    /// > dessous.==
    /// Les arbres du site dont `bible/` est un passage. Une liste fermée : un
    /// arbre qu'on n'a pas nommé ici n'ouvre rien.
    static let arbresDeLecture: Set<String> = ["liseuse", "reader", "webapp"]

    static func lectureVisee(_ parts: [String]) -> (livre: String, unite: String?)? {
        // `/<langue>/lire/<livre>[/<unité>]`
        if parts.count >= 3, parts[1] == "lire" {
            return (parts[2], parts.count >= 4 ? parts[3] : nil)
        }

        // `/<langue>/<arbre>/bible/<livre>[/<unité>]` — les arbres de lecture.
        //
        // Deux égalités, et non une : l'arbre seul ne dit pas qu'on lit, il dit
        // qu'on est dans l'app web. C'est `bible` qui désigne le corpus.
        //
        // **Trois noms d'arbre, tous nommés — jamais un préfixe.**
        //
        //     liseuse   le canonique jusqu'au 10 décembre 2026, gardé pour
        //               toujours : un lien partagé hier doit encore s'ouvrir
        //     reader    le canonique depuis la PR #204 du site — ses adresses
        //               passent en anglais, et sa bannière d'app transmet
        //               l'adresse canonique en `app-argument`
        //     webapp    l'autre habillage du même lecteur ; il n'était pas lu,
        //               donc un passage ouvert depuis lui (Handoff, lien collé)
        //               arrivait sur l'écran d'accueil sans rien dire
        //
        // La langue n'est pas vérifiée — voir `openWeb` : `/en/` et `/zh/`
        // ouvrent le même passage que `/fr/`.
        if parts.count >= 4, Self.arbresDeLecture.contains(parts[1]), parts[2] == "bible" {
            return (parts[3], parts.count >= 5 ? parts[4] : nil)
        }

        // `/<langue>/bible/<livre>[/<unité>]` — la webapp sur `app.ontbible.com`,
        // sans arbre : l'hôte dit déjà qu'on est dans l'app web (décision du
        // 23 décembre 2026). `bible` reste une égalité, jamais un préfixe.
        if parts.count >= 3, parts[1] == "bible" {
            return (parts[2], parts.count >= 4 ? parts[3] : nil)
        }

        return nil
    }

    /// Les versets du paramètre `v` — `?v=12-15,20` donne {12,13,14,15,20}.
    public static func verses(in url: URL) -> Set<Int> {
        guard
            let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "v" })?.value
        else { return [] }
        return VerseRange.parse(value)
    }

    /// Le premier numéro du renvoi — celui vers lequel la page défile.
    public static func firstVerse(in url: URL) -> Int? {
        verses(in: url).min()
    }

    /// Le lien interne d'une unité — ne vaut que sur cet appareil.
    public static func link(book: String, chapter: String) -> URL? {
        URL(string: "\(scheme)://read/\(book)/\(chapter)")
    }

    /// Le renvoi vers un passage : il s'empile sur la lecture en cours, et
    /// referme la fiche d'où il part.
    public static func crossReference(book: String, chapter: String, verse: Int?) -> URL? {
        let query = verse.map { "?v=\($0)" } ?? ""
        return URL(string: "\(scheme)://renvoi/\(book)/\(chapter)\(query)")
    }

    /// Le lien public d'un passage, à coller dans une conversation.
    ///
    /// `nil` tant qu'aucun domaine n'est configuré — l'app n'affiche alors pas
    /// le bouton correspondant.
    public static func webLink(book: String, chapter: String, verses: String? = nil) -> URL? {
        guard let base = webBase else { return nil }
        var components = URLComponents(
            url: base.appendingPathComponent("fr/lire/\(book)/\(chapter)"),
            resolvingAgainstBaseURL: false
        )
        if let verses, !verses.isEmpty {
            // **Le renvoi et le paramètre ne s'écrivent pas pareil.**
            //
            // `VerseRange.label` joint par « , » — espace comprise, parce que
            // c'est la typographie française d'un renvoi et que c'est ainsi
            // qu'on le lit. Passée telle quelle, cette espace devient `%20` :
            // `?v=1-3,%207` là où le site écrit `?v=1-3,7`.
            //
            // Les deux se lisent pareil — mesuré, le site rend le même aperçu
            // pour l'une et pour l'autre. Mais ce sont **deux chaînes** pour un
            // seul passage, donc deux entrées de cache et deux aperçus. C'est
            // exactement ce que le site a voulu éviter en rendant la sélection
            // idempotente : deux lecteurs qui désignent le même passage doivent
            // produire le même lien.
            //
            // On retire l'espace ici et non dans `label` : le renvoi affiché la
            // veut, et la lui ôter dégraderait tous les écrans pour arranger
            // une URL.
            let canonique = verses.replacingOccurrences(of: " ", with: "")
            components?.queryItems = [URLQueryItem(name: "v", value: canonique)]
        }
        return components?.url
    }
}

/// **Un renvoi vers un passage que l'ONT ne porte pas** — un livre pas encore
/// traduit, le plus souvent. De quoi le dire au lecteur, ou l'ouvrir ailleurs.
public struct UnavailablePassage: Equatable, Sendable {
    /// Le nom du livre tel que le renvoi l'écrit — « Psaumes ».
    public let book: String
    /// Le code USFM, quand le renvoi en a un — voir `Inline.reference`.
    public let usfm: String?
    /// Le chapitre, dans la numérotation reçue.
    public let chapter: Int?
    public let verses: ClosedRange<Int>?

    public init(book: String, usfm: String? = nil, chapter: Int? = nil, verses: ClosedRange<Int>? = nil) {
        self.book = book
        self.usfm = usfm
        self.chapter = chapter
        self.verses = verses
    }

    /// Lu dans l'adresse `indisponible?livre=…&usfm=…&chapitre=…&premier=…&dernier=…`
    /// que pose `ONTTextRenderer.referenceURL`.
    init(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let first = value("premier").flatMap(Int.init)
        let last = value("dernier").flatMap(Int.init) ?? first
        self.init(
            book: value("livre") ?? "",
            usfm: value("usfm"),
            chapter: value("chapitre").flatMap(Int.init),
            verses: first.flatMap { f in last.map { f...max(f, $0) } })
    }

    /// L'adresse du passage dans cette Bible externe, s'il en a une.
    public func url(in bible: ExternalBible) -> URL? {
        guard let usfm, let chapter else { return nil }
        return bible.url(usfm: usfm, chapter: chapter, verses: verses)
    }
}
