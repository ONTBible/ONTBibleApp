import ONTDesignSystem
import ONTKit
import SwiftUI

/// La recherche dans le corpus.
///
/// Trois choses qu'une liseuse ordinaire ne peut pas faire, et qui viennent
/// directement de la structure du texte ONT :
///
/// - **chercher par niveau** — dans le corps, dans les gloses, ou partout ;
/// - **chercher en hébreu sans les voyelles** — taper חסד trouve חֶסֶד, parce
///   que l'index porte la forme dénudée de son niqqud ;
/// - **chercher par intraduisible** — « chesed » remonte aussi les passages
///   où le terme ne paraît qu'en hébreu.
public struct SearchView: View {
    @Environment(SearchModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    /// Comment la présentation veut être refermée, quand ce n'est pas
    /// SwiftUI qui l'a présentée — la carte du Mac, par exemple.
    @Environment(\.ontFermer) private var fermer

    var spacing = ONTSpacing()

    /// Vrai dans l'onglet de recherche d'iOS 26 : pas de « Fermer » — un onglet
    /// ne se referme pas —, et le champ laissé à la place que le système lui
    /// donne, dans la barre d'onglets.
    private let isTab: Bool

    public init(isTab: Bool = false) {
        self.isTab = isTab
    }

    @Environment(\.ontTheme) private var theme

    public var body: some View {
        @Bindable var model = model

        NavigationStack {
            List {
                #if os(macOS)
                    // **Le champ vit dans la carte, pas dans la fenêtre.**
                    //
                    // `.searchable` est un vœu adressé à la barre d'outils la
                    // plus proche — et dans la surimpression du Mac, c'est
                    // celle de la *fenêtre* : le champ est allé s'asseoir en
                    // haut à droite de l'écran, hors de la carte qui contenait
                    // tout le reste. Mesuré sur capture. Ici, un champ posé où
                    // l'œil est déjà.
                    Section {
                        ONTChampDeRecherche($model.query, invite: String(localized: "Un mot, un intraduisible, ou de l'hébreu"))
                            .listRowInsets(.init(top: 6, leading: 16, bottom: 2, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                #endif
                Section {
                    // La portée de recherche est un choix qu'on révise en
                    // lisant les résultats : elle reste à l'écran.
                    ONTSegments(
                        selection: $model.scope,
                        segments: SearchScope.allCases.map { ($0, $0.label) }
                    )
                    .ontSegmentsDeListe()
                }

                // Sous les filtres, et non par-dessus la liste : voir
                // `ONTEtatVideDeRecherche`.
                if model.query.count < 2 {
                    Section { Hints() }
                } else if model.hits.isEmpty {
                    Section { ONTEtatVideDeRecherche(texte: model.query) }
                }

                if !model.hits.isEmpty {
                    Section(header: Text("\(model.hits.count) passages").font(ONTUI.enteteDeListe)) {
                        ForEach(Array(model.hits.enumerated()), id: \.element.id) { rang, hit in
                            Button { open(hit) } label: {
                                ONTPassageRow(
                                    book: model.book(hit.record.bookId), bookId: hit.record.bookId,
                                    chapterId: hit.record.chapterId, verse: model.verse(of: hit),
                                    isGloss: hit.level == .gloss, excerpt: hit.snippet, match: model.query
                                )
                                    // Toute la rangée répond : viser un mot du
                                    // résultat pour l'ouvrir serait un jeu
                                    // d'adresse.
                                    .contentShape(.rect)
                                    .ontCarteDeLigne()
                            }
                            .buttonStyle(.ontLigne)
                            .ontLigneDeCarte()
                            .ontApparition(rang)
                        }
                    }
                }
            }
            .ontListeDeProse()
            .ontScreen()
            .navigationTitle("Rechercher")
            .ontTitreCompact()
            .rechercheDeLaPlateforme(texte: $model.query, isTab: isTab)
            .toolbar {
                // Seulement quand la présentation n'a pas sa propre croix — la
                // carte du Mac en pose une, et un `NavigationStack` dans une
                // surimpression projette sa barre d'outils dans la barre de
                // titre de la fenêtre. Le « Fermer » irait s'y asseoir, loin de
                // ce qu'il ferme. Voir `ONTFermeture`.
                if fermer == nil, !isTab {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fermer") { dismiss() }
                    }
                }
            }
        }
    }

    private func open(_ hit: SearchHit) {
        router.openFromSearch(
            book: hit.record.bookId,
            chapter: hit.record.chapterId,
            verse: model.verse(of: hit)
        )
        dismiss()
    }
}

extension View {
    /// `.searchable` là où il atteint la bonne barre — c'est-à-dire pas sur le
    /// Mac, où la carte porte déjà son champ.
    @ViewBuilder
    fileprivate func rechercheDeLaPlateforme(texte: Binding<String>, isTab: Bool) -> some View {
        #if os(macOS)
            self
        #else
            // **En onglet sur iOS 26, le champ n'est pas ici** : il est posé sur
            // la `TabView` (voir `RootView`), seul endroit d'où iOS le loge dans
            // la barre d'onglets et change le rond de recherche en champ. Posé
            // ici, il restait en haut de l'écran — « ce n'est pas l'effet »,
            // relevé par Gloire au premier essai.
            if isTab, #available(iOS 26.0, *) {
                self
            } else {
                searchable(
                    text: texte,
                    placement: ONTPlacement.recherche,
                    prompt: "Un mot, un intraduisible, ou de l'hébreu"
                )
            }
        #endif
    }
}

private struct Hints: View {
    @Environment(\.ontTheme) private var theme
    var spacing = ONTSpacing()

    var body: some View {
        VStack(alignment: .leading, spacing: spacing.l) {
            hint("chesed", String(localized: "un intraduisible — trouve aussi les passages en hébreu seul"))
            hint("חסד", String(localized: "de l'hébreu sans voyelles — trouve le texte vocalisé"))
            hint("alliance", String(localized: "un mot français du corps de la traduction"))
            hint("temple cosmique", String(localized: "une expression, plutôt dans les gloses"))  // ne se traduit pas : exemple de recherche dans le corpus français
        }
        .padding(.vertical, spacing.l)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func hint(_ example: String, _ explanation: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(example).font(ONTUI.body.weight(.medium)).foregroundStyle(ONTColors.brandInk(theme.mode))
            Text(explanation).font(ONTUI.caption).foregroundStyle(.secondary)
        }
    }
}
