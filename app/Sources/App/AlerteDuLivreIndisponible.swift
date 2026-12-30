import ONTKit
import ReadingFeature
import SwiftUI

/// **L'alerte du renvoi vers un livre non traduit — une définition, deux racines.**
///
/// Elle vivait écrite dans `RootView`, et seulement là : `RacineMac` ne liait
/// pas `livreIndisponible`, donc sur le Mac un renvoi vers un livre absent
/// posait la valeur et **rien ne s'affichait**. Le clic se lisait comme une
/// panne — l'échec silencieux, dans sa forme la plus littérale.
///
/// C'est le motif du 26 août, à l'identique : une règle recopiée — ou ici,
/// écrite dans une seule des deux vues qui la doivent — est une règle qu'un
/// écran finit par ne pas appliquer. Le remède est le même : elle vit ici,
/// une fois, et les deux racines l'appellent.
///
/// Une alerte et non une feuille : il n'y a rien à consulter, rien à faire
/// défiler, rien à comparer au texte. Une feuille promettrait un contenu et
/// n'en aurait pas — c'est exactement l'écueil du texte qui annonce ce qui
/// manque au lieu de l'implémenter.
///
/// `presenting:` plutôt qu'un booléen doublé d'une chaîne : les deux valeurs
/// ne peuvent pas se désynchroniser, et le titre lit le livre qui est
/// réellement présenté.
///
/// **Ou bien le passage s'ouvre ailleurs** — dans la Bible externe que le
/// lecteur a choisie, s'il a allumé l'interrupteur (Gloire, 10 décembre 2026).
/// Éteint, rien ne change : l'alerte, comme avant.
extension View {
    func alerteDuLivreIndisponible(_ router: Router) -> some View {
        modifier(UnavailablePassageAlert(router: router))
    }
}

private struct UnavailablePassageAlert: ViewModifier {
    let router: Router
    @Environment(ReadingModel.self) private var reading

    /// La Bible où ouvrir ce passage ailleurs, et l'adresse — `nil` si le
    /// lecteur ne l'a pas voulu, si le renvoi n'a pas de code (un livre que
    /// l'ONT fusionne, un livre hors du canon), ou si rien ne peut y montrer
    /// le verset : Bible Strong sans son app (#1145).
    private func externalPlace(_ passage: UnavailablePassage) -> (bible: ExternalBible, url: URL)? {
        let preferences = reading.preferences
        guard preferences.opensMissingVersesExternally, let bible = preferences.externalBible,
              bible.canShowVerses(installed: ExternalBibleApps.isInstalled(bible)),
              let url = passage.url(in: bible)
        else { return nil }
        return (bible, url)
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: router.unavailablePassage) { _, passage in
                guard let passage, let place = externalPlace(passage) else { return }
                router.unavailablePassage = nil
                ExternalBibleApps.open(place.url, in: place.bible)
            }
            .alert(
                "Pas encore traduit",
                isPresented: Binding(
                    get: { router.unavailablePassage.map { externalPlace($0) == nil } ?? false },
                    set: { if !$0 { router.unavailablePassage = nil } }
                ),
                presenting: router.unavailablePassage
            ) { _ in
                Button("Fermer", role: .cancel) {}
            } message: { passage in
                Text(
                    passage.book.isEmpty
                        ? "Ce passage n'est pas encore disponible dans l'ONT."
                        : "\(bidiIsolated(passage.book)) n'est pas encore traduit. Le renvoi est là, le texte viendra."
                )
            }
    }
}
