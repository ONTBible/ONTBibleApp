import SwiftUI

// ## Ces jetons sont portés à la main dans un autre dépôt
//
// `ontbible.com` tient un extracteur — `scripts/jetons-de-l-app` — qui lit
// les sept pas de `ONTSpacing`, les onze rayons de `ONTRadius` et les
// largeurs de `ONTLayout`, pour en dériver les siens.
//
// **Il se lance à la main, jamais en CI**, et il n'ouvre aucun de ces
// fichiers par son nom : il importe le module et interroge les symboles.
// D'où deux ruptures qui ne se ressemblent pas.
//
// **Renommer ou supprimer un symbole** fait échouer sa compilation —
// bruyamment, mais seulement au prochain lancement, qui est manuel. Rien ne
// rougit entre-temps, ni chez nous ni chez eux.
//
// **Changer une valeur** ne casse rien du tout. Le portage réussit avec
// l'ancien nombre, et la divergence n'apparaît qu'au portage suivant, sous
// la forme d'un écart de style que l'on attribue alors à une décision de
// design plutôt qu'à une retouche. C'est la rupture silencieuse des deux,
// et la raison d'être de ce bloc.
//
// Prévenir la session du site en touchant à ces jetons, pour qu'elle reporte
// plutôt qu'elle ne découvre.

/// L'échelle d'espacement.
///
/// Des `@ScaledMetric` relatifs à `.body`, donc **ils grandissent avec Dynamic
/// Type** — le réglage système de taille de police. Pour une liseuse, et pour
/// un lectorat qui n'a pas vingt ans, une grille en points fixes est un défaut
/// d'accessibilité, pas un détail de style.
///
/// N'employer ces jetons que là où on aurait écrit un nombre au jugé. Pour le
/// reste, `.padding()` sans argument : SwiftUI tient déjà compte de la classe
/// de taille et du conteneur.
public struct ONTSpacing: DynamicProperty {
    // **Deux mises à l'échelle, une par plateforme.**
    //
    // `@ScaledMetric` suit le curseur du système — et ne fait rien sur macOS,
    // qui n'a pas de Dynamic Type (mesuré, voir `ONTEchelleUI`). `ONTUI.points`
    // rend donc la valeur telle quelle sur iOS, où elle est déjà mise à
    // l'échelle, et la multiplie par le facteur sur le Mac, où rien ne l'a
    // touchée. Un texte qui grandit dans des marges figées se serre contre
    // elles ; les deux doivent bouger ensemble.
    @ScaledMetric(relativeTo: .body) private var xsBrut: CGFloat = 4
    @ScaledMetric(relativeTo: .body) private var sBrut: CGFloat = 8
    @ScaledMetric(relativeTo: .body) private var mBrut: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var lBrut: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var pageBrut: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var xlBrut: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var xxlBrut: CGFloat = 32

    /// 4 pt — l'écart le plus serré : icône et libellé, intérieur d'une pastille.
    @MainActor public var xs: CGFloat { ONTUI.points(xsBrut) }
    /// 8 pt — un groupe lié : un titre au-dessus de son sous-titre.
    @MainActor public var s: CGFloat { ONTUI.points(sBrut) }
    /// 12 pt — marges d'une ligne, intérieur d'une carte.
    @MainActor public var m: CGFloat { ONTUI.points(mBrut) }
    /// 16 pt — la marge par défaut d'une vue.
    @MainActor public var l: CGFloat { ONTUI.points(lBrut) }
    /// 22 pt — les marges latérales d'une page de lecture.
    ///
    /// **Elles cessent de grandir aux tailles d'accessibilité.** À la plus
    /// grande, elles prenaient à elles deux un tiers de l'écran d'un iPhone :
    /// la colonne n'avait plus la place d'un mot, et le coupait (#1154).
    @MainActor public var page: CGFloat { ONTUI.points(min(pageBrut, Self.widestPageMargin)) }
    /// 24 pt — séparation entre sections.
    @MainActor public var xl: CGFloat { ONTUI.points(xlBrut) }
    /// 32 pt — respiration en tête d'écran.
    @MainActor public var xxl: CGFloat { ONTUI.points(xxlBrut) }

    /// La marge à la dernière taille ordinaire, avant celles d'accessibilité.
    private static let widestPageMargin: CGFloat = 30

    public init() {}
}

/// Une taille en points, mise à l'échelle du curseur système.
///
/// `ONTSpacing` couvre les écarts, dont les valeurs sont peu nombreuses et se
/// nomment. Restait ce que l'on ne peut pas mettre en jetons : le corps d'un
/// `.system(size:)`, le côté d'un symbole SF, le minimum d'une case de grille —
/// des nombres dictés par un dessin précis, différents à chaque endroit.
///
/// Écrits en dur, ils ne bougent pas d'un pouce quand le lecteur monte
/// « Taille du texte » dans les réglages. C'est le piège de SwiftUI :
/// `Font.custom(_:size:)` suit ce curseur d'office, `.system(size:)` **non**.
/// Une vue qui mélange les deux voit sa hiérarchie se défaire dès que le
/// curseur bouge — le texte grandit, les étiquettes et les icônes restent.
///
/// ```swift
/// private var echelle = ONTScaled()
/// ...
/// Image(systemName: "xmark")
///     .font(.system(size: echelle(12), weight: .bold))
///     .frame(width: echelle(28), height: echelle(28))
/// ```
///
/// Le corps **et** le cadre qui le contient, toujours ensemble : un symbole
/// qui grandit dans une pastille figée en déborde.
public struct ONTScaled: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var facteur: CGFloat = 1

    public init() {}

    /// Voir `ONTSpacing` : sur le Mac, `@ScaledMetric` ne bouge pas, et c'est
    /// le facteur d'interface qui commande.
    @MainActor public func callAsFunction(_ points: CGFloat) -> CGFloat {
        ONTUI.points(points * facteur)
    }
}

/// Les rayons de courbure.
public enum ONTRadius {
    /// Pastilles et étiquettes.
    public static let pill: CGFloat = 999
    /// Surlignage d'un verset — juste assez pour adoucir l'angle.
    public static let highlight: CGFloat = 6
    /// Blocs secondaires.
    public static let block: CGFloat = 18
    /// L'arrondi qu'iOS donne aux sections d'une liste groupée.
    ///
    /// Il ne se choisit pas : la liste recoupe tout ce qu'elle porte. Mesuré
    /// sur l'iPhone le 30/12/26 ; `HeroCornerTests` rougit si iOS en change.
    public static let groupedList: CGFloat = 26
    /// Un hero, le pavé d'appel en tête d'onglet.
    ///
    /// Celui des listes groupées, et pas un nombre à lui : dans l'onglet Bible,
    /// un hero moins arrondi était recoupé, et paraissait plus rond que celui
    /// du Lexique (#1163).
    public static let hero: CGFloat = groupedList
    /// Cartes de premier plan.
    public static let card: CGFloat = 22
    /// Une feuille modale — la carte du Mac, à hauteur de ce que l'iPad donne.
    ///
    /// Mesuré sur la feuille système d'iPadOS 27, qui arrondit à ~40 pt : à 22,
    /// la carte du Mac se lisait comme une boîte de dialogue, pas comme une
    /// feuille. 34 et non 40 : la carte du Mac est bordée d'air, pas d'un bord
    /// d'écran, et le plein 40 y paraissait gonflé.
    public static let feuille: CGFloat = 34

    // MARK: - Nommés après coup, le 22 septembre 2026
    //
    // Dix rayons étaient écrits en dur dans les écrans, dont l'un valait
    // exactement `block` sans le savoir. **Aucune valeur n'a changé en les
    // nommant** : chacune avait été réglée sur l'appareil, et les rapprocher
    // du jeton voisin aurait modifié le dessin sans qu'un test rougisse.
    //
    // ==Un rayon nommé n'est pas un rayon uniformisé== — c'est un rayon qu'on
    // retrouve, et dont on voit d'un coup d'œil s'il est déjà pris.

    /// La barre d'actions qui se pose sous le verset désigné.
    ///
    /// Au-dessus de `card` : elle flotte au-dessus du texte, bordée d'air de
    /// tous les côtés, et un angle plus ferme l'aurait collée à la page.
    /// Écrite deux fois dans le même corps — le fond et son filet.
    public static let barreDActions: CGFloat = 26

    /// Une pastille de couleur de surlignage — cinq carrés qu'on touche.
    ///
    /// À peine plus que `highlight`, le rayon du surlignage qu'elle pose :
    /// la pastille *annonce* la marque, elle ne l'imite pas.
    public static let pastilleDeCouleur: CGFloat = 9

    /// La rangée d'un livre dans le sommaire — sa forme tactile et son survol.
    public static let rangee: CGFloat = 10

    /// Le pavé d'un pied d'unité — le compte de versets, sous le texte.
    public static let pied: CGFloat = 12

    /// La cible d'un bouton d'outil, dans la barre de lecture.
    public static let outil: CGFloat = 14

    /// Le fond d'un message de refus, sous un champ.
    ///
    /// Le plus ferme de la gamme : il épouse une ligne de texte, pas un bloc.
    public static let refus: CGFloat = 8

    // MARK: - Nommés le 30 décembre 2026, à valeur égale (#1163)
    //
    // `scripts/check-corner-radii.py` refuse désormais un arrondi écrit en
    // chiffres ailleurs que dans ce fichier.

    /// Le filtre replié, et les choix de sa feuille.
    public static let filterPill: CGFloat = 22
    /// Le bouton pleine largeur au bas d'une feuille.
    public static let sheetButton: CGFloat = 25
    /// Une rangée de liste sur le Mac, dessinée en carte.
    public static let macRow: CGFloat = 12
    /// Un message bref, posé en bas de l'écran.
    public static let briefMessage: CGFloat = 26
    /// Un son, dans la feuille de prononciation.
    public static let soundCard: CGFloat = 20
    /// Le voile sous un terme survolé.
    public static let hoveredTerm: CGFloat = 4
}

/// La largeur de lecture.
public enum ONTLayout {
    /// Au-delà, une ligne devient trop longue pour que l'œil retrouve le
    /// début de la suivante. Vaut surtout sur iPad.
    public static let readingWidth: CGFloat = 700

    /// La largeur d'une **page** — listes, cartes, réglages.
    ///
    /// Plus large que la mesure du texte suivi, et c'est délibéré : une liste
    /// ne se lit pas comme une phrase. L'œil n'y court pas d'un bout à l'autre,
    /// il saute d'un intitulé à sa valeur. La serrer à la mesure de la prose la
    /// tassait sans rien gagner en lisibilité.
    public static let pageWidth: CGFloat = 850

    /// **La marge du grand titre de la barre de navigation**, fixe : le
    /// système ne la fait pas suivre la taille du texte. Un grand titre posé
    /// dans le contenu — celui d'un groupe de Récents — la reprend, pour tomber
    /// à l'aplomb de ceux des autres onglets à toutes les tailles (mesuré sur
    /// ONT TEST, 11/12/26 : 3 pt d'écart au curseur XXL avec `spacing.l`).
    public static let largeTitleMargin: CGFloat = 16

    /// La largeur d'une carte — celle qu'elle a sur iPhone.
    ///
    /// Un iPhone de 402 points moins ses deux marges de vingt : la carte du
    /// verset y fait 363 × 232, soit un rapport de 1,56. Étalée sur la colonne
    /// de l'iPad, elle passait à 803 × 235 — un rapport de 3,4, une bande. Le
    /// verset n'y tenait plus que sur deux lignes qui traversaient l'écran.
    ///
    /// La carte garde donc sa mesure d'un appareil à l'autre. C'est aussi ce
    /// qui la maintient jumelle de la pastille du widget, qui ne s'étire pas
    /// non plus.
    public static let cardWidth: CGFloat = 362
}

/// **Les mesures d'un bouton de la barre de navigation du système**, pour
/// qui doit en poser un à la main — les boutons flottants de Récents, que la
/// barre ne peut pas porter (elle y déroule le champ de recherche de la
/// `TabView`).
///
/// Relevées sur ONT TEST le 11 décembre 2026, contre le ☰ du Lexique : le rond
/// fait 44 pt à la taille de texte par défaut et 45,7 pt au curseur XXL
/// (132 → 137 px). Il grandit, mais bien moins que le texte : 36,8 pt fixes et
/// 7,2 pt à l'échelle de `.body` tombent sur les deux. Le trait suit `.body`.
public struct ONTBarButtonMetrics: DynamicProperty {
    @ScaledMetric(relativeTo: .body) private var growth: CGFloat = 7.2

    public init() {}

    /// Le diamètre du rond.
    public var size: CGFloat { 36.8 + growth }
    /// Ce que le rond a pris au-delà de 44 pt — le titre du système, lui, ne
    /// descend pas, et le rond grandit autour de son centre.
    public var growthBeyondBase: CGFloat { size - 44 }
}
