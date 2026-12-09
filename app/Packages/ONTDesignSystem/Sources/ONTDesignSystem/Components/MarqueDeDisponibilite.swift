import ONTKit
import SwiftUI

/// La marque qui dit, à droite du champ, si un nom d'usage est libre.
///
/// # Pourquoi à droite, et pourquoi elle ne bouge pas
///
/// Demande de l'auteur, le 9 décembre 2026 : *« que le choix de l'username
/// soit aussi important que sur Instagram »*. La marque est ce qui rend ce
/// choix sensible — le lecteur voit le verdict se poser pendant qu'il tape.
///
/// Instagram la met **à droite du champ**, et ce n'est pas un goût : une marque
/// qui apparaît *sous* le champ pousse tout ce qui suit, et le lecteur perd sa
/// place à chaque frappe.
///
/// > **Un repère qui bouge n'est pas un repère.**
///
/// La vue occupe donc une largeur **constante**, verdict ou pas. Rien ne se
/// déplace quand l'état change : seul le contenu de cette case-là varie.
///
/// ## Et ce n'est pas une finition
///
/// Le projet tient la stabilité de mise en page pour une exigence
/// d'accessibilité : un élément qui saute pendant la frappe oblige à
/// relocaliser son point de lecture, et ce coût est bien plus lourd pour une
/// basse vision que pour quelqu'un qui balaie l'écran d'un regard.
///
/// C'est aussi pourquoi le verdict porte **deux signes à la fois** — un
/// symbole *et* une couleur. La couleur seule exclut le daltonisme ; le
/// symbole seul se perd dès que l'acuité baisse. Les deux ensemble se lisent.
public struct MarqueDeDisponibilite: View {
    // `\.ontTheme`, comme tout le reste de l'app : il porte le thème de
    // lecture **et** la taille de texte mise à l'échelle. Une vue qui prendrait
    // `ReadingTheme` seul perdrait la seconde, et ne suivrait plus le Dynamic
    // Type — ce dont l'auteur a besoin pour lire.
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var mouvementReduit

    private let etat: DisponibiliteDuNom

    public init(etat: DisponibiliteDuNom) {
        self.etat = etat
    }

    public var body: some View {
        // ## La largeur est réservée, pas occupée
        //
        // 22 points quoi qu'il arrive : la place du symbole existe avant qu'il
        // paraisse. Sans ça, le champ de texte s'élargirait et se rétrécirait à
        // chaque verdict, et le curseur sauterait sous les doigts.
        ZStack {
            switch etat {
            case .interrogation:
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Vérification du nom")

            case .libre, .leMien:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(theme.succes)
                    .accessibilityLabel(etat == .leMien ? "C'est votre nom" : "Nom disponible")

            case .pris:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(theme.danger)
                    .accessibilityLabel("Nom déjà pris")

            case .malForme:
                // **Un point d'exclamation, et non une croix.**
                //
                // La croix dit « cherchez ailleurs » ; le point d'exclamation
                // dit « corrigez ceci ». Ce sont deux gestes différents, et
                // confondre leurs symboles envoie le lecteur chercher un autre
                // nom quand il n'avait qu'une faute à reprendre.
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(theme.danger)
                    .accessibilityLabel("Nom mal formé")

            case .vide, .aAttendre, .silence:
                // Rien à montrer — mais la place reste prise.
                EmptyView()
            }
        }
        .font(.system(size: 17, weight: .semibold))
        .frame(width: 22, height: 22)
        // Le fondu porte sur le symbole seul, jamais sur la mise en page : la
        // case garde sa taille, donc rien ne pousse rien.
        .animation(mouvementReduit ? nil : .easeOut(duration: 0.18), value: etat)
        // **Une seule annonce pour le lecteur d'écran**, au lieu de trois
        // éléments qui se relaient. VoiceOver lirait sinon la disparition de
        // l'un et l'apparition de l'autre comme deux événements.
        .accessibilityElement(children: .combine)
    }
}

/// La couleur d'un registre, dans le thème courant.
///
/// Ni `.green` ni `.red` en dur : l'app porte cinq thèmes de lecture, dont le
/// parchemin, et une couleur système y jure. `ONTColors` les décline — et
/// c'est aussi ce qui garde le contraste en sombre, qui est le mode de
/// l'auteur.
public func couleurDuRegistre(
    _ registre: DisponibiliteDuNom.Registre,
    theme: ONTTheme
) -> Color {
    switch registre {
    // L'encre atténuée plutôt qu'un gris système : le parchemin a sa propre
    // encre, et un `.secondary` y jure. `ink` suit le thème, l'opacité garde
    // la hiérarchie — et le contraste reste lisible dans les cinq.
    case .neutre: theme.ink.opacity(0.62)
    case .accord: theme.succes
    case .refus: theme.danger
    }
}
