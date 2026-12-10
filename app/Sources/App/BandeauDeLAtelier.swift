import ONTDesignSystem
import SwiftUI

/// Le bandeau de l'atelier, posé en haut de l'app.
///
/// # Pourquoi une vue à part
///
/// Le mouvement doit suivre `accessibilityReduceMotion`, et l'environnement se
/// lit dans une `View` — pas dans une `App`. Le sortir ici évite aussi
/// d'épaissir `ONTApp` d'une logique d'affichage.
///
/// # `safeAreaInset` et non `overlay`
///
/// Il **pousse** le contenu au lieu de le masquer. Un bandeau posé par-dessus
/// cacherait le haut de la liste des livres, et le lecteur devrait l'écarter
/// pour lire ce qu'il recouvre. Quand il s'en va, le contenu reprend sa place.
struct BandeauDeLAtelier: View {
    let modele: AtelierModel

    /// Le réglage système de réduction du mouvement.
    ///
    /// Il existe des deux côtés — iOS et macOS — et `accessibilityReduceMotion`
    /// le lit partout. Contrairement à `dynamicTypeSize`, inerte sur macOS,
    /// celui-ci fonctionne.
    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    var body: some View {
        Group {
            if let b = modele.bandeau {
                ONTBandeau(
                        b.titre,
                        detail: b.detail,
                        registre: b.contretemps ? .contretemps : .annonce,
                        ecarter: { modele.ecarter() }
                    )
                    .padding(.horizontal)
                    // Au-dessus **et** en dessous. Mesuré à la capture : sans
                    // la marge haute, le bandeau frôle l'heure de la barre
                    // d'état — il paraît collé au bord de l'écran, et le
                    // regard ne le sépare plus du système.
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                    // Il arrive **depuis le haut**, d'où il vient. Un fondu
                    // seul ne dirait pas d'où il sort, et un lecteur qui ne
                    // l'a pas vu arriver le prendrait pour un élément fixe de
                    // l'écran.
                    //
                    // En mouvement réduit, `nil` plus bas supprime la
                    // transition entière : l'état change d'un coup, et c'est la
                    // façon documentée par Apple de désactiver.
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(
                reduireLeMouvement ? nil : ONTMouvement.arrivee,
                value: modele.bandeau?.titre
            )
            // La synchronisation ne part **pas** d'ici : voir `RootView`. Ce
            // `Group` ne contient rien tant qu'il n'y a rien à annoncer, et un
            // `.task` posé sur lui ne s'attachait à rien. PRO-282.
    }
}
