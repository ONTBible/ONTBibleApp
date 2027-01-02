import Foundation

/// Une couleur de surlignage.
///
/// Le domaine ne connaît que le **nom** de la teinte, jamais sa valeur : la
/// couleur réelle est une décision de présentation, elle vit dans le design
/// system. C'est ce qui permet de retoucher la palette sans migrer les
/// données déjà enregistrées, et de la décliner par thème.
public enum HighlightColor: String, Codable, CaseIterable, Sendable {
    case gold, olive, sky, rose, violet

    public var label: String {
        switch self {
        // Le libellé affiché suit la langue du lecteur ; la `rawValue`, elle,
        // est persistée et ne change jamais.
        case .gold: String(localized: "Or")
        case .olive: String(localized: "Olive")
        case .sky: String(localized: "Ciel")
        case .rose: String(localized: "Rose")
        case .violet: String(localized: "Violet")
        }
    }
}

/// Un surlignage, posé sur un verset.
///
/// La granularité est le **verset**, pas la plage de caractères : c'est
/// l'unité que le lecteur retient et cite, et la seule qui résiste à une
/// révision du texte. Un décalage de caractères deviendrait faux dès qu'une
/// glose change ; un numéro de verset, non.
public struct Highlight: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var bookId: String
    public var chapterId: String
    public var verse: Int
    public var color: HighlightColor
    public var note: String?
    public var updatedAt: Date
    /// Une **pierre tombale**, et non une absence.
    ///
    /// Supprimer physiquement un surlignage ne se synchronise pas : l'appareil
    /// qui efface n'a plus rien à envoyer, et celui qui reçoit ne voit qu'un
    /// objet manquant — indistinguable d'un objet qu'il n'a pas encore. Il le
    /// renvoie donc, et le surlignage ressuscite au prochain échange.
    ///
    /// On garde donc la ligne, marquée. C'est ce que le serveur attend déjà :
    /// son `Highlight` porte `deleted` depuis le premier jour, et l'app le
    /// mettait à `false` en dur.
    ///
    /// `@decode` tolérant par défaut : un fichier écrit avant ce champ se relit
    /// sans erreur, et ses surlignages sont vivants.
    public var deleted: Bool

    public init(
        id: UUID = UUID(),
        bookId: String,
        chapterId: String,
        verse: Int,
        color: HighlightColor,
        note: String? = nil,
        updatedAt: Date = Date(),
        deleted: Bool = false
    ) {
        self.id = id
        self.bookId = bookId
        self.chapterId = chapterId
        self.verse = verse
        self.color = color
        self.note = note
        self.updatedAt = updatedAt
        self.deleted = deleted
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        bookId = try c.decode(String.self, forKey: .bookId)
        chapterId = try c.decode(String.self, forKey: .chapterId)
        verse = try c.decode(Int.self, forKey: .verse)
        color = try c.decode(HighlightColor.self, forKey: .color)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        deleted = try c.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }

    /// La clé d'un verset — `bereshit-18#19`.
    public var key: String { Highlight.key(chapterId: chapterId, verse: verse) }

    public static func key(chapterId: String, verse: Int) -> String {
        "\(chapterId)#\(verse)"
    }
}

/// Où le lecteur en était.
public struct ReadingPosition: Codable, Hashable, Sendable {
    public var bookId: String
    public var chapterId: String
    public var chapterTitle: String
    public var verse: Int
    /// Où le milieu de l'écran tombe dans ce verset : 0 à son début, 1 à sa
    /// fin. `nil` : on ne sait que le verset.
    public var depth: Double?
    public var date: Date

    public init(
        bookId: String,
        chapterId: String,
        chapterTitle: String,
        verse: Int,
        depth: Double? = nil,
        date: Date = Date()
    ) {
        self.bookId = bookId
        self.chapterId = chapterId
        self.chapterTitle = chapterTitle
        self.verse = verse
        self.depth = depth
        self.date = date
    }
}

/// Le mode de coloration de la page.
public enum ReadingTheme: String, CaseIterable, Codable, Sendable {
    case parchment
    case light
    case dark
    /// La nuit aubergine du site — voir `ONTColors` pour la palette.
    ///
    /// Le site n'avait pas de nom pour sa peau, il l'avait seulement. Lui en
    /// donner un la fait passer d'un habillage à un **thème**, c'est-à-dire à
    /// quelque chose qu'on peut porter ailleurs — ici, dans la liseuse. Le nom
    /// est repris tel quel dans le dépôt de la webapp, pour qu'il n'y ait pas
    /// deux mots pour une seule chose.
    case mystique

    public var label: String {
        switch self {
        case .parchment: String(localized: "Parchemin")
        case .light: String(localized: "Clair")
        case .dark: String(localized: "Sombre")
        case .mystique: String(localized: "Mystique")
        }
    }

    /// Vrai quand la page est sombre et l'encre claire.
    ///
    /// Existe pour qu'on cesse d'écrire `theme == .dark`. Cette comparaison
    /// était juste tant qu'il n'y avait qu'un seul thème sombre ; à l'arrivée
    /// du deuxième, chaque occurrence devenait un bogue silencieux — l'or
    /// assombri sur une nuit, un jeu de couleurs système clair sous un fond
    /// noir. Le compilateur ne dit rien d'une égalité qui reste valide.
    public var isDark: Bool {
        switch self {
        case .parchment, .light: false
        case .dark, .mystique: true
        }
    }
}

/// La fonte du corps.
///
/// Un choix laissé au lecteur, pas arbitré une fois pour toutes : ce qui est
/// confortable dépend de la vue, de l'âge, de l'habitude, et personne ne lit
/// une Bible de la même manière. L'app en propose sept ; elle en impose une
/// par défaut, ce qui n'est pas la même chose.
///
/// Toutes sont sous licence OFL et embarquées, sauf `.georgia`, qu'Apple
/// livre avec le système. Le nom de famille correspondant vit dans
/// `ONTDesignSystem` — le domaine nomme un choix, pas un fichier de fonte.
public enum ReadingFont: String, CaseIterable, Codable, Sendable {
    case literata
    case ebGaramond
    case spectral
    case sourceSerif
    case newsreader
    case jost
    case georgia

    public var label: String {
        switch self {
        case .literata: "Literata"  // ne se traduit pas : nom de police
        case .ebGaramond: "EB Garamond"  // ne se traduit pas : nom de police
        case .spectral: "Spectral"  // ne se traduit pas : nom de police
        case .sourceSerif: "Source Serif"  // ne se traduit pas : nom de police
        case .newsreader: "Newsreader"  // ne se traduit pas : nom de police
        case .jost: "Jost"  // ne se traduit pas : nom de police
        case .georgia: "Georgia"  // ne se traduit pas : nom de police
        }
    }

    /// Ce que la fonte apporte, en une ligne — de quoi choisir sans être
    /// typographe.
    public var note: String {
        switch self {
        case .literata: String(localized: "Dessinée pour la lecture longue à l'écran")
        case .ebGaramond: String(localized: "La lettre du livre imprimé classique")
        case .spectral: String(localized: "Ouverte et franche, tient les petites tailles")
        case .sourceSerif: String(localized: "Neutre, elle s'efface derrière le texte")
        case .newsreader: String(localized: "Étroite, plus de texte par écran")
        case .jost: String(localized: "Géométrique — la fonte de l'édition imprimée")
        case .georgia: String(localized: "La fonte du système, robuste et familière")
        }
    }
}

/// La fonte de l'écriture hébraïque carrée.
///
/// **Deux réglages, pas un** (Gloire, 23/12/26) : l'hébreu du corpus porte les
/// teʿamim, celui de l'interface — lexique, fiches, titres — n'a que le
/// niqqud, et toutes les fontes ne tiennent pas les deux.
///
/// Mesuré le 23/12/26 avec HarfBuzz sur les 3 777 mots distincts de Bereshit
/// (témoin WLC) :
/// - le niqqud seul est bien placé par toutes les fontes listées ici ;
/// - quand une voyelle et un taʿam tombent sous la même lettre, seules Ezra SIL
///   et Cardo les posent côte à côte. Noto Sans Hebrew et Arimo les empilent
///   (265 et 607 cas), d'où `forCorpus` ;
/// - David Libre, Libertinus, Alef, Bellefair n'ont aucun des 31 teʿamim ;
/// - Open Sans, proposée aussi, perd le ḥolam et le dagesh : écartée.
public enum HebrewFont: String, CaseIterable, Codable, Sendable {
    case ezraSIL
    case cardo
    case frankRuhlLibre
    case davidLibre
    case libertinusSerif
    case bellefair
    case notoSansHebrew
    case arimo
    case alef

    /// Ce que le texte du corpus peut prendre : les fontes qui posent voyelle
    /// et taʿam côte à côte.
    public static let forCorpus: [HebrewFont] = [.ezraSIL, .cardo]

    /// Ce que l'interface peut prendre : toutes celles qui placent le niqqud.
    public static let forInterface: [HebrewFont] = allCases

    public var label: String {
        switch self {
        case .ezraSIL: "Ezra SIL"  // ne se traduit pas : nom de police
        case .cardo: "Cardo"  // ne se traduit pas : nom de police
        case .frankRuhlLibre: "Frank Ruhl Libre"  // ne se traduit pas : nom de police
        case .davidLibre: "David Libre"  // ne se traduit pas : nom de police
        case .libertinusSerif: "Libertinus Serif"  // ne se traduit pas : nom de police
        case .bellefair: "Bellefair"  // ne se traduit pas : nom de police
        case .notoSansHebrew: "Noto Sans Hebrew"  // ne se traduit pas : nom de police
        case .arimo: "Arimo"  // ne se traduit pas : nom de police
        case .alef: "Alef"  // ne se traduit pas : nom de police
        }
    }

    public var note: String {
        switch self {
        case .ezraSIL: String(localized: "Dessinée pour le texte biblique, teʿamim compris")
        case .cardo: String(localized: "Dessinée pour les philologues, teʿamim compris")
        case .frankRuhlLibre: String(localized: "La lettre classique de l'imprimerie hébraïque")
        case .davidLibre: String(localized: "Une lettre de livre, sobre")
        case .libertinusSerif: String(localized: "Une lettre de livre, fine")
        case .bellefair: String(localized: "Élancée, une lettre de titre")
        case .notoSansHebrew: String(localized: "Sans empattement, nette et légère")
        case .arimo: String(localized: "Sans empattement, franche")
        case .alef: String(localized: "Sans empattement, ronde")
        }
    }
}

/// Ce que le lecteur a réglé.
///
/// Les deux premiers champs ne sont pas des préférences d'affichage : ce sont
/// les **niveaux du texte** (CLAUDE.md §2.1), et pouvoir les éteindre est la
/// raison d'être de la liseuse. Corps seul, on lit d'une traite ; gloses
/// allumées, on lit l'appareil ; hébreu allumé, on travaille.
/// **Les cinq sensations de la lecture**, et le droit de les éteindre.
///
/// Quatre disent ce qui **est arrivé** — on entre en sélection, on étend, on
/// sort, la feuille du verset d'origine se lève. La cinquième dit autre chose
/// et c'est la seule dans ce cas : *« je t'ai senti »*, dès que le doigt se
/// pose, avant que l'app sache quoi que ce soit.
///
/// **Chacune se coupe séparément**, et c'est délibéré : elles n'ont pas le même
/// prix pour tout le monde. Celle du contact se déclenche à chaque toucher du
/// texte, défilement compris — douce, elle passe pour la texture de la page ;
/// pour un lecteur qui la trouve bavarde, elle doit pouvoir partir sans
/// emporter les quatre autres, qui, elles, ne parlent que quand il se passe
/// quelque chose.
public enum RetourHaptique: String, CaseIterable, Codable, Sendable {
    /// Le doigt se pose sur le texte.
    case contact
    /// On entre en sélection — le premier verset désigné.
    case entree
    /// On ajoute ou on retire un verset à une sélection ouverte.
    case changement
    /// On sort de la sélection — plus aucun verset désigné.
    case sortie
    /// La feuille du verset d'origine se lève, après un appui long.
    case feuille

    public var titre: String {
        switch self {
        case .contact: String(localized: "Le doigt se pose")
        case .entree: String(localized: "On entre en sélection")
        case .changement: String(localized: "On ajoute ou on retire")
        case .sortie: String(localized: "On sort de la sélection")
        case .feuille: String(localized: "Le verset d'origine se lève")
        }
    }

    public var explication: String {
        switch self {
        case .contact:
            String(localized: "Répond dès le contact, avant même que l'appui long ait compté. Se déclenche aussi quand vous faites défiler.")
        case .entree: String(localized: "Un choc net : un mode s'ouvre.")
        case .changement: String(localized: "Le retour que le système réserve aux poignées de sélection.")
        case .sortie: String(localized: "Plus discret que l'entrée : sortir rend la page.")
        case .feuille: String(localized: "Une autre matière, pour la distinguer d'un verset de plus.")
        }
    }
}

public struct ReadingPreferences: Codable, Hashable, Sendable {
    /// Niveau 2 — les gloses.
    public var showGloss: Bool
    /// Niveau 3 — translittération et hébreu.
    public var showLevel3: Bool
    /// Ce qu'un passage partagé emporte.
    ///
    /// **Rangé avec les réglages de lecture, et pas ailleurs.** Ce n'en est pas
    /// un — il ne change rien à ce qu'on lit —, mais il partage tout le reste
    /// avec eux : il vit sur l'appareil, survit à une déconnexion, et se relit
    /// au même endroit. Lui donner son propre fichier ferait un second
    /// mécanisme identique pour cinq booléens.
    public var partage: ReglagesDePartage
    /// Le corps du texte, en points, avant mise à l'échelle Dynamic Type.
    public var textSize: Double
    /// L'interligne, en multiple de la taille du corps.
    public var lineSpacing: Double
    public var theme: ReadingTheme
    /// La fonte du corps. `Codable` avec une valeur par défaut : un réglage
    /// enregistré avant l'arrivée de ce champ doit se relire sans erreur.
    public var bodyFont: ReadingFont
    /// L'hébreu du corpus (verset, teʿamim) — toujours l'une de `forCorpus`.
    public var corpusHebrewFont: HebrewFont
    /// L'hébreu de l'interface : lexique, fiches, titres, introductions.
    public var interfaceHebrewFont: HebrewFont
    /// Les versets à la suite, en prose continue, plutôt qu'un par bloc.
    ///
    /// Deux façons de lire, pas deux goûts : le bloc par verset sert l'étude —
    /// on vise, on annote, on compare. La prose continue sert la lecture
    /// suivie, où la découpe en versets est un artefact du XIIIᵉ siècle qui
    /// hache une phrase en trois.
    public var continuous: Bool
    /// Nommer les livres et les sections dans le français reçu.
    ///
    /// **Vrai par défaut**, et c'est délibéré : un lecteur qui arrive doit
    /// pouvoir se repérer avec les mots qu'il connaît — « Apocalypse »,
    /// « la Loi », « Chapitre 7 ».
    ///
    /// À faux, il lit ce que le nom ONT veut dire : « le **machazeh** de
    /// Yohanan », « la Fondation », « **Parashah** 7 ». Les intraduisibles y
    /// restent en hébreu, là où le français les rend.
    ///
    /// **L'écart entre les deux est le projet lui-même** : la *torah*,
    /// l'instruction qui vise, est devenue *nomos*, le code qui contraint,
    /// puis « la Loi ». Le réglage laisse le lecteur passer d'un monde à
    /// l'autre au lieu de le lui raconter.
    ///
    /// `Codable` avec une valeur par défaut : un réglage enregistré avant
    /// l'arrivée de ce champ doit se relire sans erreur.
    public var french: Bool
    /// La langue du pont, quand `french` est allumé — un code de langue
    /// (`fr`, `en`, `zh-Hans`…), ou `nil` pour suivre l'interface.
    ///
    /// Le pont n'est pas la traduction ONT : c'est le nom que le lecteur
    /// connaît déjà, dans *sa* tradition — « la Loi », *the Law*, 律法. Il
    /// peut vouloir une interface en anglais et des ponts en français :
    /// demande de Gloire, 10 décembre 2026, francophone qui teste en anglais.
    /// La glose, elle, ne se traduit jamais.
    public var bridgeLanguage: String?
    /// Couper les mots en fin de ligne.
    ///
    /// **Éteinte par défaut**, et c'est une décision de l'auteur. La césure
    /// resserre la justification et supprime les lézardes blanches d'une prose
    /// étroite — mais elle hache les mots, et un lecteur qui grossit le texte
    /// pour le voir se retrouve avec plus de coupures, pas moins.
    ///
    /// Quand elle est allumée, la langue est déclarée avec elle : sans ça, un
    /// téléphone réglé en anglais coupe la prose française avec les motifs
    /// anglais — « pro-blème » au lieu de « pro-blè-me ».
    public var hyphenation: Bool
    /// **Les sensations allumées.** Toutes, au départ.
    ///
    /// Un ensemble et non cinq booléens : la question « lesquelles sont
    /// allumées » se pose telle quelle, et ajouter une sixième sensation
    /// demain n'oblige pas à toucher au format enregistré.
    ///
    /// `Codable` avec une valeur par défaut : un réglage écrit avant ce champ
    /// se relit avec les cinq allumées, ce qui est l'état que son propriétaire
    /// connaissait.
    public var haptiques: Set<RetourHaptique>
    /// Le rappel quotidien.
    ///
    /// Ici plutôt que dans un second magasin, parce qu'il n'y a qu'un port de
    /// préférences et qu'en ouvrir un deuxième pour trois entiers coûterait
    /// plus que la petite impureté de ranger un rappel avec des réglages
    /// d'affichage.
    public var daily: DailyVerseSchedule
    /// La Bible d'une autre app, où ouvrir un verset que l'ONT ne porte pas.
    /// `nil` : aucune. Voir `ExternalBible`.
    public var externalBible: ExternalBible?
    /// **Éteint par défaut** : sans lui, un renvoi vers un livre pas encore
    /// traduit le dit, comme avant. Allumé, avec une app choisie, il ouvre le
    /// verset dans cette app (Gloire, 10 décembre 2026).
    public var opensMissingVersesExternally: Bool
    /// Le nom complet des livres plutôt que leur nom court.
    ///
    /// **Éteint par défaut**, décision de Gloire du 16 décembre 2026 :
    /// *Titos* plutôt que *El Titos*, *Yohanan Alef* plutôt que *Igeret
    /// Yohanan Alef*. Voir `BookNaming`.
    public var fullBookNames: Bool
    /// *Qorintiyim Alef* ou *1 Qorintiyim* — l'hébreu par défaut, l'écriture
    /// du vault (Gloire, même jour). Vaut pour les noms courts comme complets.
    public var bookNumbering: BookNumbering

    /// Les deux réglages du nom des livres, réunis pour qui l'affiche.
    public var bookNaming: BookNaming {
        BookNaming(full: fullBookNames, numbering: bookNumbering)
    }

    public init(
        showGloss: Bool = true,
        showLevel3: Bool = true,
        partage: ReglagesDePartage = .default,
        textSize: Double = 19,
        lineSpacing: Double = 0.5,
        theme: ReadingTheme = .parchment,
        bodyFont: ReadingFont = .literata,
        corpusHebrewFont: HebrewFont = .ezraSIL,
        interfaceHebrewFont: HebrewFont = .ezraSIL,
        // À la suite par défaut : on ouvre une Bible pour la lire, et la
        // découpe en versets est un appareil de travail, pas le texte. Qui
        // vient étudier trouvera le mode blocs dans les réglages ; l'inverse
        // demandait de savoir qu'un texte haché en trois n'était pas une
        // fatalité.
        continuous: Bool = true,
        french: Bool = true,
        bridgeLanguage: String? = nil,
        hyphenation: Bool = false,
        // Toutes allumées : c'est l'app telle qu'elle a toujours été, et un
        // réglage ne s'introduit pas en éteignant quelque chose.
        haptiques: Set<RetourHaptique> = Set(RetourHaptique.allCases),
        daily: DailyVerseSchedule = .default,
        externalBible: ExternalBible? = nil,
        opensMissingVersesExternally: Bool = false,
        fullBookNames: Bool = false,
        bookNumbering: BookNumbering = .hebrew
    ) {
        self.showGloss = showGloss
        self.showLevel3 = showLevel3
        self.partage = partage
        self.french = french
        self.bridgeLanguage = bridgeLanguage
        self.hyphenation = hyphenation
        self.haptiques = haptiques
        self.textSize = textSize
        self.lineSpacing = lineSpacing
        self.theme = theme
        self.bodyFont = bodyFont
        self.corpusHebrewFont =
            HebrewFont.forCorpus.contains(corpusHebrewFont) ? corpusHebrewFont : .ezraSIL
        self.interfaceHebrewFont = interfaceHebrewFont
        self.continuous = continuous
        self.daily = daily
        self.externalBible = externalBible
        self.opensMissingVersesExternally = opensMissingVersesExternally
        self.fullBookNames = fullBookNames
        self.bookNumbering = bookNumbering
    }

    // Décodage tolérant : les réglages du lecteur sont sur son appareil, et
    // une clé absente ne doit pas les effacer tous.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defauts = ReadingPreferences.default
        showGloss = try c.decodeIfPresent(Bool.self, forKey: .showGloss) ?? defauts.showGloss
        showLevel3 = try c.decodeIfPresent(Bool.self, forKey: .showLevel3) ?? defauts.showLevel3
        partage =
            try c.decodeIfPresent(ReglagesDePartage.self, forKey: .partage) ?? defauts.partage
        textSize = try c.decodeIfPresent(Double.self, forKey: .textSize) ?? defauts.textSize
        lineSpacing = try c.decodeIfPresent(Double.self, forKey: .lineSpacing)
            ?? defauts.lineSpacing
        theme = try c.decodeIfPresent(ReadingTheme.self, forKey: .theme) ?? defauts.theme
        bodyFont = try c.decodeIfPresent(ReadingFont.self, forKey: .bodyFont) ?? defauts.bodyFont
        // Une valeur inconnue (fonte retirée, réglage d'une version future)
        // retombe sur le défaut au lieu d'effacer tous les réglages.
        let hebreuDuCorpus = (try? c.decodeIfPresent(HebrewFont.self, forKey: .corpusHebrewFont))
            ?? nil
        corpusHebrewFont = hebreuDuCorpus.flatMap { HebrewFont.forCorpus.contains($0) ? $0 : nil }
            ?? defauts.corpusHebrewFont
        interfaceHebrewFont =
            ((try? c.decodeIfPresent(HebrewFont.self, forKey: .interfaceHebrewFont)) ?? nil)
            ?? defauts.interfaceHebrewFont
        continuous = try c.decodeIfPresent(Bool.self, forKey: .continuous) ?? defauts.continuous
        french = try c.decodeIfPresent(Bool.self, forKey: .french) ?? defauts.french
        bridgeLanguage = try c.decodeIfPresent(String.self, forKey: .bridgeLanguage)
        hyphenation = try c.decodeIfPresent(Bool.self, forKey: .hyphenation)
            ?? defauts.hyphenation
        haptiques = try c.decodeIfPresent(Set<RetourHaptique>.self, forKey: .haptiques)
            ?? defauts.haptiques
        daily = try c.decodeIfPresent(DailyVerseSchedule.self, forKey: .daily) ?? defauts.daily
        externalBible = try c.decodeIfPresent(ExternalBible.self, forKey: .externalBible)
        opensMissingVersesExternally =
            try c.decodeIfPresent(Bool.self, forKey: .opensMissingVersesExternally)
            ?? defauts.opensMissingVersesExternally
        fullBookNames = try c.decodeIfPresent(Bool.self, forKey: .fullBookNames)
            ?? defauts.fullBookNames
        bookNumbering = try c.decodeIfPresent(BookNumbering.self, forKey: .bookNumbering)
            ?? defauts.bookNumbering
    }

    public static let `default` = ReadingPreferences()

    /// Les réglages d'affichage remis au départ — le rappel quotidien intact.
    ///
    /// `daily` traverse, et c'est tout l'intérêt de ne pas écrire
    /// `preferences = .default` dans la vue. Le rappel n'est pas un réglage
    /// d'affichage : il vit sur son propre écran, il a demandé une autorisation
    /// système, et le remettre au départ reprogrammerait silencieusement des
    /// notifications que personne n'a demandé de toucher. Il n'est ici que
    /// parce qu'il n'y a qu'un seul port de préférences.
    ///
    /// Reconstruit par l'init mémberwise plutôt que champ par champ : un
    /// réglage d'affichage ajouté demain revient au départ sans qu'on y pense,
    /// alors qu'une liste à recopier s'oublie exactement une fois.
    ///
    /// La Bible externe traverse aussi : ce n'est pas un réglage d'affichage,
    /// et la remettre au départ éteindrait un choix fait sur un autre écran.
    public func resettingDisplay() -> ReadingPreferences {
        ReadingPreferences(
            daily: daily, externalBible: externalBible,
            opensMissingVersesExternally: opensMissingVersesExternally)
    }

    /// Vrai quand aucun réglage d'affichage ne s'écarte du départ.
    ///
    /// Sert à éteindre le bouton de remise à zéro : proposer d'annuler ce qu'on
    /// n'a pas changé fait douter d'avoir changé quelque chose.
    public var isDisplayDefault: Bool { self == resettingDisplay() }
}
