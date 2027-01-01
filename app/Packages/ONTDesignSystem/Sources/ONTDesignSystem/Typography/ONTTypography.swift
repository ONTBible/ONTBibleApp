import ONTKit
import SwiftUI

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

// ## Ces jetons sont portés à la main dans un autre dépôt
//
// `ontbible.com` tient un extracteur — `scripts/jetons-de-l-app` — qui lit
// les familles de `ONTFonts` et les treize styles de `ONTTypography` —
// famille, coupe, taille au corps 100, rôle de couleur — pour en dériver
// les siens.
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

/// Les fontes.
public enum ONTFonts {
    /// La fonte de l'hébreu biblique.
    ///
    /// Ezra SIL porte le niqqud (voyelles) et les te'amim (cantillation), et
    /// surtout les **positionne** correctement. Une fonte système ne le fait
    /// pas : les points se décrochent des consonnes, et un texte biblique
    /// devient illisible pour qui sait le lire.
    ///
    /// Sous licence OFL, donc redistribuable — contrairement à SBL Hebrew
    /// (EULA propriétaire) et à Taamey Frank CLM (GPL dont l'exception ne
    /// couvre que les documents), qui restent réservées à la composition
    /// Affinity.
    public static let hebrew = "EzraSIL"

    /// **Le slavon** — Monomakh, OFL (#1215). Elle dessine `ꙁ`, `ꙑ`, le titlo
    /// et les lettres suscrites d'un même trait ; Literata n'a pas le
    /// cyrillique, et le système emprunte ces signes à une autre fonte.
    public static let slavonic = "Monomakh-Regular"

    /// Les titres — Jost, OFL. La géométrique du combination mark.
    ///
    /// C'est la règle du site, que l'app ne suivait qu'à moitié : Jost pour
    /// « titres, navigation, capitales », Literata pour le reste. Le corps
    /// suivait déjà, les titres non — ils étaient en Frank Ruhl Libre, arrivée
    /// au commit initial sans raison consignée.
    ///
    /// ## La taille n'a pas eu à bouger, et ce n'était pas évident
    ///
    /// La webapp note que Jost a une « hauteur d'x basse » — vrai **face à
    /// Literata**, dont l'œil est très ouvert. Face à Frank Ruhl, mesuré dans
    /// les tables `OS/2` des deux fichiers :
    ///
    ///     Frank Ruhl Libre   hauteur d'x 0,470 em   capitale 0,660 em
    ///     Jost               hauteur d'x 0,460 em   capitale 0,700 em
    ///
    /// Deux pour cent d'écart sur l'œil, et une capitale **plus grande** de
    /// six. Un titre composé au même corps se lit donc aussi gros, un titre en
    /// capitales un peu plus. Corriger la taille « pour compenser » aurait
    /// grossi ce qu'il fallait laisser.
    public static let display = "Jost-SemiBold"
    /// **La Jost complétée**, pour un nom hébreu écrit en Jost : Jost 3.710
    /// plus ə Ə, ʾ ʿ et ḥ Ḥ ṣ, construits avec ses propres formes par
    /// `scripts/complete-jost.py`. Choisie par Gloire le 23/12/26 pour les noms
    /// des cartes de Récents, où la Jost d'origine empruntait ces signes à une
    /// autre fonte.
    public static let displayTransliterated = "JostONT-SemiBold"

    /// **Les noms hébreux** — titres de livres, de sections, d'unités, et les
    /// intertitres d'une unité. Literata, la fonte du titre en tête de
    /// chapitre : décision de Gloire du 16 décembre 2026, qui a écarté EB
    /// Garamond le même jour après l'avoir vue. Jost ne dessine ni ʾ, ni ʿ, ni
    /// Ḥ, ni ḇ, et iOS les empruntait à une autre fonte — d'où un *ʾAḥarit*
    /// dont l'alef flottait. Literata dessine ʾ, ʿ, Ḥ et ḥ ; **pas ḇ**
    /// (U+1E07), qui reste emprunté (*Taḇnit*, *neḇiʾim*). Jost reste la voix
    /// de la marque et de l'interface.
    ///
    /// Hauteur d'x 0,507 (SemiBold 0,510), comme SF Pro (0,508) ; Jost 0,460.
    public static let names = "LiterataONT-Regular"
    public static let namesStrong = "LiterataONT-SemiBold"
    /// SF Pro → Literata, à même hauteur d'x : 0,508 / 0,507.
    public static let namesScale: CGFloat = 1.0
    /// Jost SemiBold → Literata SemiBold, à même hauteur d'x : 0,460 / 0,510.
    public static let namesStrongScale: CGFloat = 0.90

    /// **L'hébreu translittéré, partout — le jeton.** Literata Italic : dans le
    /// texte du corpus (intraduisibles, Shemot, translittérations), dans
    /// l'interface (noms de livres, de sections, d'unités, termes du lexique),
    /// peu importe où. Décision de Gloire du 16 décembre 2026 : « vraiment
    /// PARTOUT, j'insiste ». L'écriture hébraïque carrée garde `hebrew`
    /// (Ezra SIL) : Literata ne dessine pas cette écriture.
    ///
    /// Une seule coupe, la normale : les mots hébreux du texte sont en graisse
    /// normale, et la couleur porte la distinction.
    public static let hebreu = "LiterataONT-Italic"

    /// La hauteur d'x de chaque fonte de lecture, mesurée dans sa table
    /// `OS/2` — pour poser l'hébreu à la même taille apparente que le texte
    /// qui l'entoure, quelle que soit la fonte choisie.
    public static func xHeight(_ face: ReadingFont) -> CGFloat {
        switch face {
        case .literata: 0.507
        case .ebGaramond: 0.400
        case .spectral: 0.450
        case .sourceSerif: 0.475
        case .newsreader: 0.426
        case .jost: 0.460
        case .georgia: 0.481
        }
    }

    /// L'échelle de l'hébreu à côté d'une fonte : sa hauteur d'x sur celle de
    /// Literata Italic (0,507).
    public static func hebreuScale(nextTo face: ReadingFont) -> CGFloat {
        xHeight(face) / 0.507
    }

    /// La fonte des barres et des listes — Jost en graisse normale.
    ///
    /// **Pourquoi une coupe de plus, et pas `display`.** `display` est le
    /// SemiBold : juste pour un titre, un cran trop lourd pour une ligne de
    /// navigation. La barre latérale de l'iPad, que le système compose, pose
    /// ses lignes en graisse normale ; celle du Mac, que l'app peint, les
    /// posait en SemiBold. Les deux captures côte à côte ne montraient pas la
    /// même barre, et c'était la première raison.
    ///
    /// La coupe est déjà embarquée et déjà inscrite — `Jost-Regular.ttf` dans
    /// `UIAppFonts` pour iOS, et prise par `ATSApplicationFontsPath` sur le
    /// Mac. Rien à ajouter au bundle.
    public static let navigation = "Jost-Regular"

    /// Le nom de famille d'une fonte de corps.
    ///
    /// Le nom de **famille**, pas de coupe : c'est lui qui permet à `.italic()`
    /// et au semi-gras de trouver la bonne fonte au lieu d'une pente simulée
    /// ou d'un gras épaissi à la main.
    ///
    /// Six familles sont embarquées, chacune en trois coupes figées sur l'axe
    /// de taille optique à 14 pt — la taille de lecture visée, car une fonte à
    /// `opsz` ne dessine pas pareil à 8 et à 60. Georgia n'est pas embarquée :
    /// Apple la livre.
    public static func family(_ font: ReadingFont) -> String {
        switch font {
        case .literata: "Literata"  // ne se traduit pas : nom de police
        case .ebGaramond: "EB Garamond"  // ne se traduit pas : nom de police
        case .spectral: "Spectral"  // ne se traduit pas : nom de police
        case .sourceSerif: "Source Serif 4"  // ne se traduit pas : nom de police
        case .newsreader: "Newsreader"  // ne se traduit pas : nom de police
        case .jost: "Jost"  // ne se traduit pas : nom de police
        case .georgia: "Georgia"  // ne se traduit pas : nom de police
        }
    }

    /// Les coupes attendues d'une famille embarquée.
    ///
    /// Georgia n'en a pas : le système la fournit, on ne contrôle pas ses
    /// fichiers.
    static func faces(_ font: ReadingFont) -> [String] {
        guard font != .georgia else { return [] }
        let court = family(font).replacingOccurrences(of: " ", with: "")
        return ["Regular", "Italic", "SemiBold"].map { "\(court)-\($0)" }  // ne se traduit pas : nom de police
    }

    /// La fonte du corps par défaut — Literata, OFL.
    ///
    /// Dessinée par TypeTogether pour Google Play Books : lecture prolongée
    /// sur écran, grande hauteur d'x qui tient quand Dynamic Type descend la
    /// taille, chiffres alignés. Georgia, qui occupait cette place, faisait
    /// danser les numéros de verset avec ses chiffres elzéviriens — et
    /// appartient à Microsoft, donc disparaîtrait hors d'iOS.
    public static let body = family(.literata)

    /// L'hébreu compose plus petit que le latin à taille égale : sans cette
    /// correction, les deux écritures ne s'accordent pas sur une même ligne.
    public static let hebrewScale: CGFloat = 1.08

    /// Le nom PostScript de chaque fonte hébraïque proposée.
    public static func hebrewFamily(_ font: HebrewFont) -> String {
        switch font {
        case .ezraSIL: hebrew
        case .cardo: "Cardo-Regular"
        case .frankRuhlLibre: "FrankRuhlLibre-Medium"
        case .davidLibre: "DavidLibre-Regular"
        case .libertinusSerif: "LibertinusSerif-Regular"
        case .bellefair: "Bellefair-Regular"
        case .notoSansHebrew: "NotoSansHebrew-Regular"
        case .arimo: "Arimo-Regular"
        case .alef: "Alef-Regular"
        }
    }

    /// L'échelle qui donne à chaque fonte **la même taille apparente**
    /// qu'Ezra SIL : changer de fonte ne doit pas rapetisser l'hébreu.
    ///
    /// La mesure est la hauteur du ב, en fraction du cadratin, lue dans la
    /// table `glyf` de chaque fichier (23/12/26). Ezra SIL a un œil très grand
    /// (0,705) : les autres montent d'autant.
    public static func hebrewScale(_ font: HebrewFont) -> CGFloat {
        let hauteurDuBet: CGFloat =
            switch font {
            case .ezraSIL: 0.705
            case .cardo: 0.617
            case .frankRuhlLibre: 0.597
            case .davidLibre: 0.528
            case .libertinusSerif: 0.565
            case .bellefair: 0.456
            case .notoSansHebrew: 0.584
            case .arimo: 0.599
            case .alef: 0.525
            }
        return hebrewScale * 0.705 / hauteurDuBet
    }

    /// L'hébreu carré de l'interface à une taille pensée pour Ezra SIL : les
    /// tailles écrites dans les vues restent justes quelle que soit la fonte.
    public static func hebrew(_ font: HebrewFont, size: CGFloat) -> Font {
        .custom(hebrewFamily(font), size: size * hebrewScale(font) / hebrewScale)
    }

    /// Vrai si une fonte hébraïque proposée répond à son nom.
    public static func isAvailable(_ font: HebrewFont) -> Bool {
        repond(hebrewFamily(font))
    }

    /// Une fonte répond-elle à son nom PostScript ?
    ///
    /// **Écrit une fois, pour toutes les plateformes.** Les deux gardes qui
    /// suivent posaient chacune un `#if canImport(UIKit)` et retombaient sur
    /// `true` ailleurs — c'est-à-dire sur le Mac, où rien n'était donc vérifié.
    /// Le catalogue y affichait « embarquée » en vert quoi qu'il arrive.
    ///
    /// Le défaut que ça a couvert : la cible du Mac ne déclarait aucune clé
    /// d'inscription de fontes. Literata ne se résolvait nulle part, et l'hébreu
    /// ne se résolvait que sur la machine de l'auteur, qui a Ezra SIL installée
    /// à titre personnel. La garde disait vert, et elle avait raison de dire
    /// vert : elle ne regardait pas.
    ///
    /// **Le repli est `false`, non `true`.** Une garde qui ne sait pas ne doit
    /// pas rassurer : elle doit se taire bruyamment. C'est ce qui aurait fait
    /// voir le défaut le jour où il est apparu, plutôt que trois semaines plus
    /// tard en comparant deux captures.
    private static func repond(_ nom: String) -> Bool {
        #if canImport(UIKit)
            return UIFont(name: nom, size: 12) != nil
        #elseif canImport(AppKit)
            return NSFont(name: nom, size: 12) != nil
        #else
            return false
        #endif
    }

    /// Vrai si la fonte hébraïque est bien embarquée.
    ///
    /// Sans elle, l'hébreu retomberait silencieusement sur une fonte système
    /// et le niqqud se décrocherait — un défaut qu'on préfère voir tôt.
    public static var hebrewAvailable: Bool {
        repond(hebrew)
    }

    /// Vrai si toutes les coupes d'une fonte de corps sont enregistrées.
    ///
    /// Un oubli dans `UIAppFonts` ne fait pas planter l'app : elle retombe sur
    /// la fonte système, et personne ne s'en aperçoit avant de comparer deux
    /// captures d'écran. Le contrôle porte sur les **coupes** et non sur la
    /// famille, parce qu'une famille amputée de son italique se résout quand
    /// même — en pente simulée, penchée à la main par le moteur de rendu.
    public static func isAvailable(_ font: ReadingFont) -> Bool {
        // Georgia vient du système et n'a pas de coupes embarquées à compter.
        if font == .georgia { return repond(family(font)) }
        return faces(font).allSatisfy(repond)
    }

    /// Vrai si les sept fontes proposées au lecteur répondent toutes.
    public static var bodyAvailable: Bool {
        ReadingFont.allCases.allSatisfy(isAvailable)
    }
}

/// Les styles de texte, adossés aux **niveaux** du texte ONT (§2.1).
///
/// C'est ce que le projet a de particulier, et ce qu'aucune liseuse ordinaire
/// n'a besoin de nommer : chaque niveau a sa voix typographique, et le rendu
/// ne doit jamais choisir une taille au jugé.
public struct ONTTextStyle: Sendable {
    public var font: Font
    public var color: Color
    /// **The font a Hebrew word — an untranslatable or a Shem — takes when
    /// this style is the background of a block** (`compose(_:theme:fond:)`).
    ///
    /// Literata Italic at the size of the block. Without it, an untranslatable
    /// at the end of a heading took the heading's own font, upright, and lost
    /// the only thing besides its gold that says « Hebrew word » (Gloire,
    /// 23 December 2026). `nil` leaves the word in its own font, at body size.
    public var termFont: Font?

    public init(font: Font, color: Color, termFont: Font? = nil) {
        self.font = font
        self.color = color
        self.termFont = termFont
    }
}

/// La fabrique de styles pour un thème et une taille donnés.
public struct ONTTypography: Sendable {
    /// La taille du corps, déjà mise à l'échelle par Dynamic Type.
    public let size: CGFloat
    public let theme: ReadingTheme
    /// La fonte du corps, choisie par le lecteur.
    public let face: ReadingFont
    /// La fonte de l'hébreu carré dans ce contexte — celle du corpus, ou
    /// celle de l'interface hors du corpus (voir `ONTTheme.horsCorpus`).
    public let hebrewFace: HebrewFont

    public init(
        size: CGFloat, theme: ReadingTheme, face: ReadingFont = .literata,
        hebrewFace: HebrewFont = .ezraSIL
    ) {
        self.size = size
        self.theme = theme
        self.face = face
        self.hebrewFace = hebrewFace
    }

    /// Le nom de famille de la fonte choisie.
    private var body: String { ONTFonts.family(face) }

    /// L'hébreu à une taille donnée, à la taille apparente de la fonte choisie.
    private func hebreu(_ taille: CGFloat) -> Font {
        .custom(ONTFonts.hebreu, fixedSize: taille * ONTFonts.hebreuScale(nextTo: face))
    }

    private var ink: Color { ONTColors.ink(theme) }

    /// L'encre du niveau 2 — une teinte du thème, plus une opacité au jugé.
    private var soft: Color { ONTColors.inkSoft(theme) }

    /// Les gloses sont plus petites : c'est la voix du projet, elle ne doit
    /// pas concurrencer celle du texte.
    private var glossSize: CGFloat { size * 0.86 }

    // MARK: - Les six styles

    /// Titre d'unité.
    public var display: ONTTextStyle {
        .init(
            font: .custom(ONTFonts.namesStrong, fixedSize: size * 1.7 * ONTFonts.namesStrongScale),
            color: ONTColors.inkStrong(theme))
    }

    /// **Le nom du livre en tête d'unité**, au-dessus du numéro — dans la
    /// fonte du corps, comme la Bible que Gloire a montrée le 16 décembre 2026
    /// (« Hebrews », puis un grand « 11 »).
    public var unitBook: ONTTextStyle {
        .init(font: .custom(body, fixedSize: size * 1.45), color: ink)
    }

    /// Le même, quand le nom du livre est son nom ONT : l'hébreu.
    public var unitBookHebrew: ONTTextStyle {
        .init(font: hebreu(size * 1.45), color: ink)
    }

    /// **Le numéro de l'unité, en grand** : environ quatre fois le corps,
    /// rapport relevé sur la même image. La fonte du corps, en gras.
    public var unitNumber: ONTTextStyle {
        .init(font: .custom(body, fixedSize: size * 4.2).weight(.bold), color: ONTColors.inkStrong(theme))
    }

    /// Titre de section, à l'intérieur d'une unité.
    ///
    /// La couleur passe par le thème depuis qu'on a mesuré : le bordeaux posé
    /// en dur donnait 1,23:1 sur le fond sombre. Un titre invisible.
    public var heading: ONTTextStyle {
        .init(
            font: .custom(ONTFonts.namesStrong, fixedSize: headingSize),
            color: ONTColors.brandInk(theme),
            termFont: .custom(ONTFonts.hebreu, fixedSize: headingSize)
        )
    }

    private var headingSize: CGFloat { size * 1.25 * ONTFonts.namesStrongScale }

    /// **Sous-titre de section** (`###`) : la même coupe à 0,85, à l'encre du
    /// texte et non en couleur de marque. Un seul style servait tous les
    /// niveaux, si bien qu'une sous-partie se lisait comme une partie (Gloire,
    /// 17/12/26 : « mes yeux ont besoin d'aide »). Même règle que les fiches :
    /// une partie en couleur, une sous-partie à l'encre.
    public var subheading: ONTTextStyle {
        .init(
            font: .custom(ONTFonts.namesStrong, fixedSize: headingSize * 0.85),
            color: ONTColors.ink(theme),
            termFont: .custom(ONTFonts.hebreu, fixedSize: headingSize * 0.85)
        )
    }

    /// Niveau 1 — le corps de la traduction.
    public var corpus: ONTTextStyle {
        .init(font: .custom(body, fixedSize: size), color: ink)
    }

    /// Un témoin slavon, à la taille du corps.
    public var slavonic: ONTTextStyle {
        .init(font: .custom(ONTFonts.slavonic, fixedSize: size), color: ink)
    }

    /// Niveau 1 — un intraduisible, touchable.
    public var term: ONTTextStyle {
        .init(font: hebreu(size), color: ONTColors.accent(theme))
    }

    /// Niveau 1 — un **Shem**, touchable.
    ///
    /// Même graisse que le corps, comme un intraduisible : c'est la couleur
    /// qui distingue, et le nom doit se lire dans le fil de la phrase. Un
    /// semi-gras en ferait une insistance, alors qu'un nom propre n'insiste
    /// pas — il désigne.
    public var shem: ONTTextStyle {
        .init(font: hebreu(size), color: ONTColors.shem(theme))
    }

    /// Niveau 1 — un **renvoi** vers une autre chuqqah, touchable.
    ///
    /// Même graisse que le corps, pour la même raison que le Shem : c'est la
    /// couleur qui distingue, et le mot doit se lire dans le fil de la phrase.
    public var renvoi: ONTTextStyle {
        .init(font: .custom(body, fixedSize: size), color: ONTColors.renvoi(theme))
    }

    /// Niveau 1 — une accentuation, qui ne se touche pas.
    ///
    /// Semi-gras **et** coloré : la couleur seule ne suffit pas — un lecteur
    /// daltonien ne verrait rien, et l'accessibilité n'est pas une option sur
    /// un texte qu'on lit des heures.
    public var accentuation: ONTTextStyle {
        .init(
            font: .custom(body, fixedSize: size).weight(.semibold),
            color: ONTColors.accentuation(theme)
        )
    }

    /// Niveau 2 — une glose.
    public var gloss: ONTTextStyle {
        .init(font: .custom(body, fixedSize: glossSize), color: soft)
    }

    /// Niveau 3 — la translittération, latine italique.
    public var translit: ONTTextStyle {
        .init(
            font: hebreu(glossSize),
            color: soft
        )
    }

    /// Niveau 3 — l'hébreu.
    public var hebrew: ONTTextStyle {
        .init(
            font: .custom(
                ONTFonts.hebrewFamily(hebrewFace), fixedSize: size * ONTFonts.hebrewScale(hebrewFace)),
            color: ink.opacity(0.85)
        )
    }

    /// L'hébreu à l'intérieur d'une glose ou d'une translittération.
    public var hebrewSmall: ONTTextStyle {
        .init(
            font: .custom(
                ONTFonts.hebrewFamily(hebrewFace),
                fixedSize: glossSize * ONTFonts.hebrewScale(hebrewFace)),
            color: ink.opacity(0.85)
        )
    }

    /// Le numéro de verset, en exposant.
    public var verseNumber: ONTTextStyle {
        .init(font: .custom(body, fixedSize: size * 0.62), color: ONTColors.accent(theme))
    }

    /// Le décalage vertical du numéro de verset.
    public var verseBaselineOffset: CGFloat { size * 0.34 }

    /// Une ponctuation d'appareil — parenthèses, crochets de glose.
    ///
    /// Non italique, délibérément : une italique incline aussi les crochets,
    /// et un « [ » penché se confond avec une barre oblique. L'appareil doit
    /// rester droit même quand ce qu'il encadre ne l'est pas.
    public var apparatus: ONTTextStyle {
        .init(font: .custom(body, fixedSize: glossSize), color: soft)
    }
}
