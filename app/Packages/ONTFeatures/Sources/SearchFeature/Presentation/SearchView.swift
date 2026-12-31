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
                                HitRow(hit: hit, book: model.book(hit.record.bookId), verse: model.verse(of: hit),
                                       query: model.query)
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

private struct HitRow: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.ontBookNaming) private var naming

    let hit: SearchHit
    let book: BookOutline?
    /// Le verset du résultat, ou celui qu'ouvre un titre — voir `SearchModel.verse(of:)`.
    let verse: Int?
    let query: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // **Le livre comme dans la Bible** — ses deux noms, le pont
            // compris, à la même typo ; l'adresse dans le livre à droite, en
            // doré. Demandé par Gloire le 11 décembre 2026 : le nom ONT seul ne
            // disait pas de quel livre on parlait.
            // Le titre, l'adresse et la pastille se suivent sur une ligne, dans
            // la même couleur : ils se lisent d'un trait, « Genèse 4:25 ».
            if let book {
                ONTBookName(ont: book.ontName(naming), french: book.french, gloss: book.glose, style: .label) {
                    locatorAndPill
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(hit.record.bookId).font(ONTUI.body)
                    locatorAndPill
                }
            }
            Text(highlighted).font(ONTUI.callout).lineLimit(3)
        }
        .padding(.vertical, 3)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var locatorAndPill: some View {
        // Dans la typo et la graisse du titre : « Genèse 4:25 » se lit d'un
        // seul trait — demandé par Gloire le 11 décembre 2026.
        Text(locator)
            .font(ONTUI.nomHebreuEtiquette)
            .monospacedDigit()
            .foregroundStyle(ONTColors.accent(theme.mode))
        if hit.level == .gloss {
            StatusPill("glose", tint: .gray)
        }
    }

    /// L'adresse dans le livre — « 4:25 », ou l'unité seule.
    private var locator: String {
        let unit = hit.record.chapterId
            .replacingOccurrences(of: "\(hit.record.bookId)-", with: "")
        guard let verse else { return unit }
        return ReferenceStyle.chapterVerse(unit, "\(verse)")
    }

    /// Met la correspondance en évidence dans l'extrait.
    ///
    /// Par `SearchEngine.rangeOfMatch`, qui plie l'extrait caractère par
    /// caractère en gardant l'origine de chacun : la règle est celle de la
    /// recherche, demi-anneaux compris. `range(of:options:)` ignorait casse et
    /// accents mais pas ʾ ni ʿ — « malakhi » trouvait *Malʾakhi* sans le
    /// surligner (16/12/26).
    private var highlighted: AttributedString {
        var text = AttributedString(hit.snippet)
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard needle.count >= 2 else { return text }

        guard
            let found = SearchEngine.rangeOfMatch(needle, in: hit.snippet),
            let lower = AttributedString.Index(found.lowerBound, within: text),
            let upper = AttributedString.Index(found.upperBound, within: text)
        else { return text }

        // L'or **voilé** et non plein : à 45 % sur un fond clair il surligne,
        // mais sur la nuit il devient un aplat lumineux sous une encre claire,
        // c'est-à-dire un trou blanc. Sur fond sombre on marque par l'encre —
        // l'accent doré sur le texte lui-même — plutôt que par un fond.
        if theme.mode.isDark {
            text[lower..<upper].foregroundColor = ONTColors.accent(theme.mode)
        } else {
            text[lower..<upper].backgroundColor = ONTColors.gold.opacity(0.45)
        }
        text[lower..<upper].font = .callout.bold()
        return text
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
