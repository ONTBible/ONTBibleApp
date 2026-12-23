import Observation
import SwiftUI

/// L'échelle de l'interface — ce que `dynamicTypeSize` ne fait pas sur le Mac.
///
/// ## Ce qui a été mesuré
///
/// L'auteur a signalé trois fois que ⌘= ne changeait rien. J'ai cherché deux
/// fois au mauvais endroit : d'abord un défaut de câblage du menu, puis la
/// barre latérale d'AppKit. Les deux étaient de vrais défauts, aucun n'était
/// *le* défaut.
///
/// Le troisième relevé est sans appel — même texte, deux tailles de type
/// dynamique, rendu par `ImageRenderer` :
///
///     .body   à .xSmall → 16,0 pt     à .xxxLarge → 16,0 pt
///     Jost 14 à .xSmall → 14,0 pt     à .xxxLarge → 14,0 pt
///
/// **`dynamicTypeSize` est inerte sur macOS.** Ce n'est pas un oubli d'Apple :
/// Dynamic Type est un réglage d'iOS, le Mac n'en a pas d'équivalent système, et
/// une app qui veut régler la taille de son interface doit la régler elle-même.
///
/// L'épreuve qui l'a établi vit dans `MacTests/EchelleDeLInterfaceTests` et
/// reste en place : le jour où macOS l'honorerait, elle nous le dirait.
///
/// ## Pourquoi une référence observable et non un `@Environment`
///
/// Une valeur d'environnement obligerait chaque vue à la déclarer pour s'en
/// servir, et une fonte se compose en chaîne — `.font(ONTUI.caption.monospacedDigit())`.
/// Un objet observé lu depuis un `static` se glisse dans la chaîne sans rien
/// changer à l'appel, et `Observation` enregistre quand même la dépendance :
/// la lecture a lieu pendant l'évaluation du `body`, ce qui suffit.
@Observable
@MainActor
public final class ONTEchelleUI {
    /// L'exemplaire que toute l'app lit.
    public static let partage = ONTEchelleUI()

    /// Le facteur appliqué aux fontes d'interface. 1 est la taille du système.
    ///
    /// Il reste à 1 sur iOS et Android : là, c'est le réglage du système qui
    /// commande, et le doubler serait le contredire.
    public var facteur: CGFloat = 1

    private init() {}
}

/// Les fontes de l'interface — ce qui n'est pas le texte biblique.
///
/// Le corps de la traduction a sa propre échelle, réglée au curseur et par
/// ⌘⇧= : ce sont deux choses distinctes, et les confondre serait un contresens.
/// On monte le corps très haut pour lire, sans vouloir qu'une barre latérale
/// enfle et mange la place de ce texte.
///
/// Sur iOS, ces membres rendent la fonte **sémantique** telle quelle, pour que
/// Dynamic Type continue de commander — c'est la seule chose qui compte pour un
/// lecteur qui monte le curseur système afin de voir. Sur macOS, où ce curseur
/// n'existe pas, ils rendent une taille en points multipliée par le facteur.
///
/// Le `#if` porte donc sur ce qui touche au **système** — l'existence de
/// Dynamic Type —, jamais sur ce qui touche au sens.
@MainActor
public enum ONTUI {
    private static var f: CGFloat { ONTEchelleUI.partage.facteur }

    /// Un rôle de l'échelle d'interface, et tout ce qu'il déclare.
    ///
    /// ## Pourquoi ce type existe
    ///
    /// Les onze membres ci-dessous rendent un `Font`, et un `Font` ne se
    /// relit pas : rien dans sa valeur ne dit de quel style sémantique il
    /// vient. Un outil extérieur — l'extracteur de jetons du site, un banc
    /// d'épreuve — ne pouvait donc pas savoir que `ONTUI.body` **est**
    /// `.body`, et il n'avait sous la main que les nombres de ce fichier.
    ///
    /// Or ces nombres sont les tailles **du Mac**, et seulement du Mac : sur
    /// iOS, `police(_:_:_:)` les jette et rend la fonte sémantique telle
    /// quelle. Le site a failli les lire comme de l'iOS le 10 décembre 2026 —
    /// il aurait posé un corps de texte à 13 px et cloné le Mac, sans qu'une
    /// seule valeur paraisse fausse.
    ///
    ///   ==Un nombre exact qui répond à la question d'une autre plateforme ne
    ///   se repère pas : il paraît simplement petit.==
    ///
    /// D'où ce rôle, qui **nomme** ce que le `Font` ne dit pas.
    ///
    /// ## Un seul `switch`, et c'est le point
    ///
    /// Quatre propriétés auraient pu porter quatre `switch`. Elles se
    /// seraient décalées, et le décalage ne se verrait pas : chacun compile,
    /// chacun est exhaustif, et personne ne relit onze cas côte à côte. Un
    /// seul `switch` rend `declaration`, et les quatre propriétés la lisent.
    public enum Role: String, CaseIterable, Sendable {
        case largeTitle, title, title2, title3, headline
        case subheadline, body, callout, footnote, caption, caption2

        /// La fonte sémantique, le nom qu'Apple lui donne, la taille du Mac
        /// et la graisse — ensemble, parce qu'ils vont ensemble.
        ///
        /// `styleIOS` n'est pas toujours le nom du cas : SwiftUI écrit
        /// `.title` et `.caption` là où le vocabulaire Dynamic Type dit
        /// **`title1`** et **`caption1`**. Un rendu web qui reprend la table
        /// d'Apple a besoin du second, pas du premier.
        private var declaration: (
            semantique: Font, styleIOS: String, pointsSurMac: CGFloat, graisse: Font.Weight?
        ) {
            switch self {
            case .largeTitle: (.largeTitle, "largeTitle", 26, nil)
            case .title: (.title, "title1", 22, nil)
            case .title2: (.title2, "title2", 17, nil)
            case .title3: (.title3, "title3", 15, nil)
            case .headline: (.headline, "headline", 13, .semibold)
            case .subheadline: (.subheadline, "subheadline", 11, nil)
            case .body: (.body, "body", 13, nil)
            case .callout: (.callout, "callout", 12, nil)
            case .footnote: (.footnote, "footnote", 10, nil)
            case .caption: (.caption, "caption1", 10, nil)
            case .caption2: (.caption2, "caption2", 10, nil)
            }
        }

        /// La fonte sémantique d'iOS que ce rôle rend — ce qui commande la
        /// taille réelle, puisque c'est Dynamic Type qui la décide.
        public var semantique: Font { declaration.semantique }

        /// Le nom du style dans le vocabulaire d'Apple, pour qu'un outil
        /// extérieur puisse le dire sans lire ce fichier.
        public var styleIOS: String { declaration.styleIOS }

        /// La taille posée à la main **sur macOS seulement**, où Dynamic Type
        /// n'existe pas. Multipliée par le facteur de l'interface à l'emploi.
        ///
        /// ⚠️ **Ce n'est pas une taille iOS.** Sur iPhone et iPad, ce nombre
        /// n'atteint jamais le rendu.
        public var pointsSurMac: CGFloat { declaration.pointsSurMac }

        /// La graisse, quand ce rôle en déclare une.
        ///
        /// `headline` est le seul, et ce n'est pas un détail d'ornement :
        /// `headline` et `body` rendent la **même taille** au réglage par
        /// défaut d'iOS. Sans la graisse, un titre de section et un corps de
        /// texte se confondent.
        public var graisse: Font.Weight? { declaration.graisse }

        /// The Dynamic Type style and its size at iOS's default setting —
        /// what a **custom** font needs to stand at the same size as the
        /// system font of this role, and to follow it when the reader
        /// enlarges the text. Apple's table, « Large » setting.
        var textStyle: (style: Font.TextStyle, defaultPoints: CGFloat) {
            switch self {
            case .largeTitle: (.largeTitle, 34)
            case .title: (.title, 28)
            case .title2: (.title2, 22)
            case .title3: (.title3, 20)
            case .headline: (.headline, 17)
            case .subheadline: (.subheadline, 15)
            case .body: (.body, 17)
            case .callout: (.callout, 16)
            case .footnote: (.footnote, 13)
            case .caption: (.caption, 12)
            case .caption2: (.caption2, 11)
            }
        }
    }

    /// La fonte d'un rôle, sur la plateforme où l'on tourne.
    public static func fonte(_ role: Role) -> Font {
        police(role.semantique, role.pointsSurMac, role.graisse)
    }

    /// **Literata Italic at the size of a role** — a Hebrew word inside a
    /// text set in that role (a heading of a sheet), standing as tall as its
    /// neighbours and following Dynamic Type like them.
    public static func hebrew(matching role: Role) -> Font {
        #if os(macOS)
            return .custom(ONTFonts.hebreu, size: role.pointsSurMac * f)
        #else
            let (style, points) = role.textStyle
            return .custom(ONTFonts.hebreu, size: points, relativeTo: style)
        #endif
    }

    // Les onze membres dérivent du rôle, et ne redisent plus aucun nombre.
    //
    // Mesuré le 10 décembre 2026 : `largeTitle`, `title` et `title2` ne sont
    // employés **nulle part** dans l'app — 147 emplois de `ONTUI`, zéro pour
    // ces trois-là. Ils restent parce que l'échelle est un tout et qu'un rôle
    // retiré est un rôle que la prochaine vue réinventera ; mais un portage
    // qui les habillerait rendrait des styles que l'app n'a jamais affichés.
    public static var largeTitle: Font { fonte(.largeTitle) }
    public static var title: Font { fonte(.title) }
    public static var title2: Font { fonte(.title2) }
    public static var title3: Font { fonte(.title3) }
    public static var headline: Font { fonte(.headline) }
    public static var subheadline: Font { fonte(.subheadline) }
    public static var body: Font { fonte(.body) }
    public static var callout: Font { fonte(.callout) }
    public static var footnote: Font { fonte(.footnote) }
    public static var caption: Font { fonte(.caption) }
    public static var caption2: Font { fonte(.caption2) }

    /// Une taille en points, mise à l'échelle de l'interface.
    ///
    /// Pour les nombres qu'aucun rôle ne nomme — le côté d'un symbole SF, le
    /// minimum d'une case de grille. Sur iOS, `ONTScaled` fait déjà ce travail
    /// avec le curseur du système ; ici on ne fait que suivre le facteur.
    // MARK: - Ce qu'une ligne de liste doit déclarer sur le Mac

    /// **Pourquoi ces trois-là rendent `nil` sur iOS.**
    ///
    /// Une `List` de macOS reprend la fonte du système à ses lignes : mesuré au
    /// pixel, aucun style n'y échappe — `sidebar`, `plain`, `inset`, `bordered`
    /// —, et rien posé au-dessus ne franchit la barrière, ni sur la `List` ni
    /// sur une `Section`. Un texte de ligne qui ne déclare pas sa fonte ne
    /// suivra donc jamais ⌘=.
    ///
    /// Sur iOS le problème n'existe pas : le style de liste donne déjà la bonne
    /// fonte, et Dynamic Type la fait suivre. **Y imposer la nôtre changerait
    /// l'apparence pour rien** — un en-tête n'y vaut pas `.body`, et on
    /// écraserait ce que la plateforme a choisi.
    ///
    /// D'où `Font?` et non `Font` : `.font(nil)` veut dire « hérite », donc
    /// exactement ce qui se passe aujourd'hui. Le remède n'a de contenu que là
    /// où le mal existe, et ça se lit dans le type.
    ///
    /// Les trois rôles ne prennent pas la même fonte, et c'est le point : un
    /// en-tête, un pied et un contenu de ligne n'ont pas la même voix.
    /// ## `nil` ne veut pas dire « hérite » — il veut dire « réinitialise »
    ///
    /// Sur iOS ce rôle vaut `nil`, pour laisser la liste donner sa propre
    /// police. C'est juste **sur une ligne entière**, et faux partout ailleurs :
    /// `.font(nil)` ==révoque== la police de l'environnement et rend celle du
    /// système, au lieu de laisser passer celle qu'un parent a choisie.
    ///
    /// Posé dans un `HStack` qui portait déjà `.font(ONTUI.caption)`, il a
    /// rendu le nom du fournisseur à la taille du corps à côté de son logo
    /// resté en `caption2` — « Apple » deux fois plus gros que la pomme.
    /// Relevé par l'auteur le 22 septembre 2026.
    ///
    /// **À ne poser que sur le contenu direct d'une ligne de liste.** Pour
    /// laisser un enfant hériter, ne rien poser du tout.
    public static var ligneDeListe: Font? {
        #if os(macOS)
            return body
        #else
            return nil
        #endif
    }

    /// **L'étiquette** — un nom qui situe plutôt qu'il ne se lit : l'en-tête
    /// d'un corpus, le livre d'un résultat de recherche ou d'une carte de
    /// Récents. Jost SemiBold, la voix des en-têtes. Écrit en dur cinq fois
    /// avant d'avoir un nom (audit du 11 décembre 2026).
    public static var etiquette: Font { .custom(ONTFonts.display, size: points(15)) }
    /// `etiquette` pour un nom hébreu translittéré : la même Jost, qui dessine
    /// en plus ə, ʾ ʿ et ḥ.
    public static var etiquetteTranslitteree: Font { .custom(ONTFonts.displayTransliterated, size: points(15)) }

    /// **Le rôle d'un texte hébreu dans l'interface** — sa taille, rien d'autre :
    /// la fonte est toujours `ONTFonts.hebreu`.
    public enum RoleDHebreu: Sendable {
        case ligne, etiquette, titre, legende, legendeFine, rappel
        /// Un grand titre d'écran ou de fiche, à la taille donnée en points.
        case ecran(CGFloat)
    }

    /// **L'hébreu translittéré dans l'interface** — Literata Italic, à la
    /// taille du rôle, suivant le Dynamic Type. Voir `ONTFonts.hebreu`.
    public static func hebreu(_ role: RoleDHebreu) -> Font {
        let f = ONTFonts.hebreu
        switch role {
        case .ligne: return .custom(f, size: points(17), relativeTo: .body)
        case .etiquette: return .custom(f, size: points(15 * ONTFonts.namesStrongScale), relativeTo: .subheadline)
        case .titre: return .custom(f, size: points(17), relativeTo: .headline)
        case .legende: return .custom(f, size: points(12), relativeTo: .caption)
        case .legendeFine: return .custom(f, size: points(11), relativeTo: .caption2)
        case .rappel: return .custom(f, size: points(16), relativeTo: .callout)
        case .ecran(let taille): return .custom(f, size: points(taille * ONTFonts.namesStrongScale), relativeTo: .title)
        }
    }

    /// Un nom qui est **ou bien** hébreu, **ou bien** français selon le
    /// registre : l'hébreu en italique, le français droit.
    public static func nom(_ role: RoleDHebreu, hebreu: Bool) -> Font {
        if hebreu { return Self.hebreu(role) }
        switch role {
        case .etiquette: return nomHebreuEtiquette
        case .titre: return nomHebreuTitre
        case .legende: return caption
        case .legendeFine: return caption2
        case .rappel: return callout
        case .ecran(let taille): return .custom(ONTFonts.namesStrong, size: points(taille * ONTFonts.namesStrongScale), relativeTo: .title)
        case .ligne: return nomHebreu
        }
    }

    /// **Un nom hébreu en ligne de liste** — le livre dans la Bible, la
    /// recherche, les surlignages. Literata, à la taille apparente du corps
    /// (voir `ONTFonts.names`). Suit le Dynamic Type comme le corps.
    public static var nomHebreu: Font {
        .custom(ONTFonts.names, size: points(17 * ONTFonts.namesScale), relativeTo: .body)
    }
    /// **Un nom hébreu en étiquette** — l'en-tête d'un corpus, le livre d'un
    /// résultat ou d'une carte de Récents. La taille apparente de `etiquette`.
    public static var nomHebreuEtiquette: Font {
        .custom(ONTFonts.namesStrong, size: points(15 * ONTFonts.namesStrongScale), relativeTo: .subheadline)
    }
    /// **Un nom hébreu en titre de rangée** — un mode du corpus (Besorot,
    /// Ketouvim). La taille apparente de `headline`.
    public static var nomHebreuTitre: Font {
        .custom(ONTFonts.namesStrong, size: points(17 * ONTFonts.namesScale), relativeTo: .headline)
    }
    /// **Le grand titre d'un écran, posé dans le contenu** — la même coupe et
    /// la même taille que le grand titre de la barre de navigation (Jost, 34,
    /// échelle `.largeTitle`), pour un titre qui doit défiler avec sa page :
    /// celui d'un groupe de Récents, qui glisse avec lui comme dans Safari.
    /// **Les noms de la barre des groupes de Récents** — 21,3 pt demi-gras, à
    /// taille fixe comme ceux de Safari (capitale de 50 px à l'échelle 3,
    /// mesurée) : la capsule a une hauteur fixe, un nom qui suivrait la taille
    /// du texte en déborderait.
    public static var barreDeGroupes: Font { .system(size: points(21.3), weight: .semibold) }
    public static var grandTitre: Font { .custom(ONTFonts.display, size: points(34), relativeTo: .largeTitle) }
    /// **La page en miniature** — le texte d'une vignette d'onglet, dans la
    /// fonte de lecture : une carte de Récents se reconnaît comme la page
    /// qu'elle rouvre, à la manière des vignettes de Safari.
    public static var vignette: Font { .custom(ONTFonts.body, size: points(12), relativeTo: .caption) }

    /// L'intitulé d'une `Section`.
    public static var enteteDeListe: Font? {
        #if os(macOS)
            return footnote
        #else
            return nil
        #endif
    }

    /// Le paragraphe explicatif sous une `Section`.
    public static var piedDeListe: Font? {
        #if os(macOS)
            return footnote
        #else
            return nil
        #endif
    }

    public static func points(_ valeur: CGFloat) -> CGFloat {
        #if os(macOS)
            return valeur * f
        #else
            return valeur
        #endif
    }

    private static func police(
        _ semantique: Font, _ points: CGFloat, _ graisse: Font.Weight? = nil
    ) -> Font {
        #if os(macOS)
            let base = Font.system(size: points * f)
            return graisse.map { base.weight($0) } ?? base
        #else
            return semantique
        #endif
    }
}
