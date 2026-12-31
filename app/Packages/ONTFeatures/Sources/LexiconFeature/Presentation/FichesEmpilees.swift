import ONTDesignSystem
import ONTKit
import SwiftUI

/// Une fiche qu'on ouvre depuis une autre fiche.
public enum FicheEmpilee: Identifiable, Hashable, Sendable {
    case term(String)
    case shem(String)

    public var id: String {
        switch self {
        case .term(let lemma): "term/\(lemma)"
        case .shem(let lemma): "shem/\(lemma)"
        }
    }

    /// `ont://term/<lemme>` ou `ont://shem/<lemme>` ; toute autre adresse rend
    /// `nil` et suit son chemin ordinaire.
    @MainActor init?(url: URL) {
        guard url.scheme == Router.scheme,
            let lemma = url.pathComponents.first(where: { $0 != "/" })
        else { return nil }
        switch url.host {
        case "term": self = .term(lemma)
        case "shem": self = .shem(lemma)
        default: return nil
        }
    }
}

extension View {
    /// **Toucher un mot dans une fiche ouvre l'autre fiche par-dessus.**
    ///
    /// Jusqu'ici, le lien remontait au routeur, qui remplaçait la fiche
    /// ouverte : on perdait celle qu'on lisait, sans chemin pour y revenir.
    /// Gloire, 23/12/26 : « quand je suis dans une fiche que tape sur un mot
    /// qui ouvre une autre fiche veut lautre fiche souvre par dessus ».
    ///
    /// La fiche capte donc elle-même les adresses de fiche et les empile ; un
    /// glissement vers le bas ramène à celle d'en dessous. Toute autre adresse
    /// — un renvoi vers un chapitre — remonte à l'`openURL` d'au-dessus, et le
    /// routeur referme alors toutes les fiches, comme avant.
    ///
    /// iOS seulement : sur le Mac, une fiche est un panneau à côté du texte,
    /// et des panneaux empilés n'y auraient pas de sens. Le routeur y garde la
    /// main.
    public func ontEmpilerLesFiches(shemot: any ShemotRepository) -> some View {
        #if os(iOS)
            modifier(EmpilerLesFiches(shemot: shemot))
        #else
            self
        #endif
    }
}

#if os(iOS)
    private struct EmpilerLesFiches: ViewModifier {
        @Environment(\.openURL) private var ouvrirAuDessus
        /// Repris tel quel sur la fiche du dessus : une feuille ne voit pas
        /// toujours le thème posé là où on la présente (voir `RootView`).
        @Environment(\.ontTheme) private var theme
        @State private var empilee: FicheEmpilee?
        let shemot: any ShemotRepository

        func body(content: Content) -> some View {
            content
                .environment(
                    \.openURL,
                    OpenURLAction { url in
                        if let fiche = FicheEmpilee(url: url) {
                            empilee = fiche
                        } else {
                            ouvrirAuDessus(url)
                        }
                        return .handled
                    }
                )
                .ontFeuille(objet: $empilee) { fiche in
                    FicheDuDessus(fiche: fiche, shemot: shemot)
                        .environment(\.ontTheme, theme)
                }
        }
    }

    /// `AnyView` par nécessité : une fiche peut en empiler une autre, qui peut
    /// en empiler une autre. Un type opaque défini en fonction de lui-même ne
    /// compile pas.
    private struct FicheDuDessus: View {
        let fiche: FicheEmpilee
        let shemot: any ShemotRepository

        var body: some View {
            let vue: AnyView =
                switch fiche {
                case .term(let lemma): AnyView(TermSheet(lemma: lemma))
                case .shem(let lemma): AnyView(ShemSheet(lemma: lemma, shemot: shemot))
                }
            return vue.ontEmpilerLesFiches(shemot: shemot)
        }
    }
#endif
