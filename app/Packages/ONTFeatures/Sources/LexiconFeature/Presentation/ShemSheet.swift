import ONTDesignSystem
import ONTKit
import SwiftUI

/// La fiche d'un **Shem** — un porteur de nom.
///
/// **La forme de la fiche d'un intraduisible, sans ce qu'un nom n'a pas.**
/// Elle a l'hébreu en tête, ses repères et ses passages depuis le 23 décembre
/// 2026 (Gloire : « les fiches des shemot n'ont pas eu leur refonte »). Elle n'a
/// ni traduction arrêtée ni règle de balisage : un nom propre ne se traduit pas.
/// Un repère que le corpus publié ne mesure pas encore est omis, pas mis à zéro.
///
/// Ce qu'elle porte, elle, est sa **structure** : quatre à six mouvements — la
/// racine, le porteur, ce qu'il fait ailleurs dans le corpus, ce que son nom
/// porte après lui, et les renvois. D'où les titres de section, que les fiches
/// d'intraduisibles n'ont pas.
public struct ShemSheet: View {
    @Environment(LexiconModel.self) private var model
    @Environment(\.ontBookNaming) private var naming
    @Environment(\.ontTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    /// Posé par la présentation quand ce n'est pas une feuille — voir
    /// `ONTFermeture`. `dismiss` ne ferme ni un panneau latéral ni un
    /// aperçu en surimpression.
    @Environment(\.ontFermer) private var fermer

    let lemma: String
    private let shemot: any ShemotRepository
    @State private var bodyOnly = true
    /// Le corps de la fiche, lu **à l'ouverture** et hors du fil principal.
    ///
    /// La liste des noms ne porte plus les corps : ils vivent dans une part par
    /// lettre, que le dépôt lit à la demande — jusqu'à 2,4 Mo de JSON pour la
    /// plus grosse. La décoder dans `body` figerait l'ouverture de la feuille.
    @State private var definition: DefinitionState = .loading

    private enum DefinitionState: Equatable {
        case loading
        case loaded([Block])
        /// Le corps n'a pu être lu d'aucune source — une divergence entre
        /// l'index et ses parts, pas une fiche à écrire.
        case unreadable
    }

    public init(lemma: String, shemot: any ShemotRepository) {
        self.lemma = lemma
        self.shemot = shemot
    }

    private var entree: ShemEntry? {
        try? shemot.entries().first { $0.lemma == lemma }
    }

    private func reference(_ occurrence: Occurrence) -> String {
        let book = model.book(occurrence.bookId)?.ontName(naming) ?? occurrence.bookId
        let place = ReferenceStyle.withinBook(
            occurrence.bookId, chapterId: occurrence.chapterId, verse: occurrence.verse,
            introduction: String(localized: "Introduction"))
        return "\(book) \(place)"
    }

    /// La lecture de la part, hors du fil principal.
    private static func loadDefinition(
        of lemma: String, from shemot: any ShemotRepository
    ) async -> DefinitionState {
        await Task.detached(priority: .userInitiated) {
            guard let blocks = try? shemot.definition(of: lemma) else {
                return DefinitionState.unreadable
            }
            return DefinitionState.loaded(blocks)
        }.value
    }

    public var body: some View {
        NavigationStack {
            ONTPrintableList {
                if let entree {
                    Section {
                        LexiconSheetHeader(
                            hebrew: entree.hebrew,
                            title: entree.title,
                            // La terre brûlée, la même qu'en lecture : le
                            // lecteur doit reconnaître la couleur qu'il vient
                            // de toucher.
                            titleColor: ONTColors.name(entree.natures, theme.mode),
                            greekForms: entree.greek.map(\.form),
                            slavonicForms: entree.slavonic
                        ) {
                            // La langue où le texte écrit le nom (#1063), à
                            // la place de « Nom propre ».
                            FicheLanguageLine(text: FicheLanguageLabel.name(entree.languages))
                            if let natures = FicheLanguageLabel.natures(entree.natures) {
                                FicheLanguageLine(text: natures)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .ontRow()

                    Section(header: Text("Ce que son nom porte").font(ONTUI.enteteDeListe)) {
                        switch definition {
                        case .loading:
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .listRowSeparator(.hidden)
                        case .unreadable:
                            // Pas « pas encore écrite » : la fiche l'est
                            // peut-être, c'est sa lecture qui a échoué. Le
                            // dire autrement mentirait sur l'état du vault.
                            Text("Fiche introuvable")
                                .foregroundStyle(.secondary)
                                .font(ONTUI.ligneDeListe)
                        case .loaded(let blocks) where blocks.isEmpty:
                            // Même garde que pour un intraduisible : un écran
                            // qui montre un en-tête et rien dessous a l'air
                            // complet.
                            Text(
                                """
                                    Ce nom est balisé dans le texte, mais sa fiche \
                                    n'est pas encore écrite.
                                    """
                            )
                            .foregroundStyle(.secondary)
                                .font(ONTUI.ligneDeListe)
                        case .loaded(let blocks):
                            ForEach(Array(blocks.enumerated()), id: \.offset) {
                                _, block in
                                // Pas de trait entre deux paragraphes : voir
                                // `TermSheet`.
                                BlocDeFiche(block: block)
                                    .listRowSeparator(.hidden)
                            }
                        }
                    }
                    .ontRow()

                    let passages = shemot.occurrences(of: lemma)

                    LexiconLandmarksSection(
                        // Le pipeline livre les passages dans l'ordre du
                        // texte, introduction du livre en tête. Le premier
                        // emploi est le premier **verset** où le nom paraît
                        // dans le corps : une introduction le commente, elle
                        // ne l'emploie pas.
                        firstUse: passages.first { $0.level == .body && $0.verse != nil }
                            .map(reference),
                        bodyCount: entree.bodyCount,
                        glossCount: entree.glossCount,
                        forms: entree.forms
                    )

                    LexiconOccurrencesSection(occurrences: passages, bodyOnly: $bodyOnly)
                } else {
                    Section {
                        // Un lemme qu'aucune fiche ne porte : le corpus et
                        // `shemot.json` ont divergé. On le **dit**, plutôt que
                        // d'ouvrir une feuille vide dont personne ne saurait
                        // qu'elle a échoué.
                        ContentUnavailableView(
                            "Fiche introuvable",
                            systemImage: "questionmark.circle",
                            description: Text(
                                """
                                    Le nom « \(lemma) » est balisé dans le texte, \
                                    mais aucune fiche ne lui correspond.
                                    """
                            )
                        )
                    }
                    .ontRow()
                }
            }
            // **Le style de liste de `TermSheet`, pas celui d'une prose.**
            // `.ontListeDeProse()` forçait `.plain` : des rectangles à angles
            // droits, collés aux bords, à côté des cartes arrondies de la fiche
            // d'un terme (Gloire, 16/12/26 : « la fiche est visuellement
            // cassée »). Les deux fiches s'ouvrent du même lexique ; elles
            // portent la même forme.
            // Posé sur la `List`, qui est toujours rendue — jamais sur une
            // vue qui peut ne rien rendre, où il ne partirait pas.
            // `id: lemma` : une feuille réemployée pour un autre nom relit.
            .task(id: lemma) {
                definition = .loading
                definition = await Self.loadDefinition(of: lemma, from: shemot)
            }
            // Une fiche n'est pas le corpus : gloses et niveau 3 y restent
            // visibles. Voir `ONTTheme.horsCorpus`.
            .environment(\.ontTheme, theme.horsCorpus)
            .ontScreen()
            .ontTitreCompact()
            .toolbar {
                // Voir `TermSheet` : quand la présentation porte sa propre
                // croix, un second « Fermer » part se poser dans la barre de
                // titre de la fenêtre, loin de ce qu'il ferme.
                if fermer == nil {
                    ToolbarItem(placement: ONTPlacement.principale) {
                        Button("Fermer") { dismiss() }
                    }
                }
            }
        }
    }
}
