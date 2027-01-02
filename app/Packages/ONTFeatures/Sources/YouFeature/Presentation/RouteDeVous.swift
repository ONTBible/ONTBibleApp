import SwiftUI

/// Ce que l'onglet « Vous » peut pousser.
///
/// ## Pourquoi un type, alors que `NavigationLink { … }` suffisait
///
/// Il ne suffisait pas sur le Mac, et c'est une mesure, pas une préférence.
///
/// Un `NavigationLink` qui porte sa destination **en vue** pousse sans passer
/// par aucun état que l'app détienne : SwiftUI range la vue dans la pile et
/// l'affiche. Sur iOS la pile glisse quand même, parce qu'UIKit anime ses
/// poussées de lui-même. Sur le Mac, rien n'anime, et **il n'y a aucune prise
/// pour le demander** — ni `withAnimation`, qui n'enveloppe aucun changement
/// d'état, ni `transaction(_:)`, éprouvé et négatif.
///
/// Un lien qui porte une **valeur** range cette valeur dans un tableau que
/// l'app possède. Pousser devient alors un changement d'état ordinaire — et
/// tout ce que SwiftUI sait faire d'un changement d'état redevient
/// disponible, l'animation comprise.
///
///   Ce que l'app ne tient pas, elle ne peut pas l'animer.
///
/// ## Ce que ça change ailleurs
///
/// Rien sur iOS : `NavigationLink(value:)` y pousse exactement comme avant, et
/// c'est de toute façon la forme qu'Apple recommande depuis `NavigationStack`.
/// Les destinations sont résolues en un seul endroit — `YouTab` —, ce qui rend
/// visible d'un coup d'œil tout ce que cet onglet peut ouvrir.
///
/// ## Pourquoi `profil` n'apparaît qu'une fois
///
/// Deux portes y mènent — l'en-tête du compte et l'entrée de développement —
/// et elles ouvrent le même écran. Une seule route, donc : deux cas pour une
/// destination feraient deux chemins à tenir à jour, et un jour l'un des deux
/// serait oublié.
enum RouteDeVous: Hashable {
    case versetDuJour
    case parutions
    case reglagesDeLecture
    case optionsDePartage
    case surlignages
    case comptesLies
    case profil
    /// Le registre des droits — n'apparaît qu'aux comptes qui portent
    /// `administration`. Voir `AdministrationSection`.
    case registreDesDroits
    /// Les nouveautés de la version en cours, pour les relire.
    case whatsNew
    /// Les licences du code tiers embarqué, sous « Crédits ».
    case licences
    /// Les éditions des textes d'origine, sous « Crédits ».
    case sourceTexts
    /// La Bible imprimée à venir, à tourner en 3D.
    case printedBible
    /// Le catalogue du design system — `#if DEBUG` au site d'appel, mais le
    /// cas existe toujours : un `enum` dont les cas dépendent de la
    /// configuration donne deux types différents à compiler, et chaque `switch`
    /// doit alors porter le même `#if`.
    case catalogue
    /// Sous `#if DEBUG` au site d'appel, comme `catalogue`.
    case superUser

    /// Le titre de l'écran.
    ///
    /// Il vit ici et non dans la destination parce que, sur le Mac, la pile
    /// est à nous : `navigationTitle` n'y a personne à qui parler. Les
    /// destinations le posent quand même — il sert sur iOS, et il ne coûte
    /// rien là où il est inerte.
    ///
    /// Les libellés sont **ceux des lignes qui y mènent**. Un écran qui ne
    /// s'appelle pas comme la porte qu'on vient de pousser se lit comme un
    /// égarement.
    var titre: String {
        switch self {
        case .versetDuJour: String(localized: "Verset du jour")
        case .parutions: String(localized: "Parutions")
        case .reglagesDeLecture: String(localized: "Réglages de lecture")
        case .optionsDePartage: String(localized: "Options de partage")
        case .surlignages: String(localized: "Surlignages")
        case .comptesLies: String(localized: "Comptes liés")
        case .profil: String(localized: "Profil")
        case .registreDesDroits: String(localized: "Registre des droits")
        case .whatsNew: String(localized: "Nouveautés")
        case .licences: String(localized: "Licences open source")
        case .sourceTexts: String(localized: "Textes d'origine")
        case .printedBible: String(localized: "La Bible imprimée")
        case .catalogue: "Design system"  // ne se traduit pas : écran de développement, sous DEBUG
        case .superUser: "Super user"  // ne se traduit pas : écran de développement, sous DEBUG
        }
    }
}
