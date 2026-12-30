import ONTDesignSystem
import ONTKit
import SwiftUI

/// La fiche d'un intraduisible — ce qui s'ouvre quand on en touche un.
///
/// C'est l'équivalent ONT de la fiche Strong, à ceci près que son contenu
/// n'est pas un dictionnaire tiers : c'est le glossaire du projet lui-même
/// (`CLAUDE.md` §2.5 et §3), dérivé à chaque build.
///
/// L'ordre suit ce qu'on cherche vraiment quand on s'arrête sur un mot : le
/// mot original, ce qu'il veut dire, **ce qu'il n'est pas** — la part la plus
/// utile, parce que tout le projet consiste à retirer les catégories
/// importées — puis où il paraît ailleurs.
public struct TermSheet: View {
    @Environment(LexiconModel.self) private var model
    @Environment(\.ontTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    /// Posé par la présentation quand ce n'est pas une feuille — voir
    /// `ONTFermeture`. `dismiss` ne ferme ni un panneau latéral ni un
    /// aperçu en surimpression.
    @Environment(\.ontFermer) private var fermer

    let lemma: String

    public init(lemma: String) { self.lemma = lemma }
    @State private var bodyOnly = true

    private var entry: GlossaryEntry? { model.entry(lemma) }

    public var body: some View {
        if model.isSourceWord(lemma) {
            SourceWordSheet(key: lemma)
        } else {
            glossarySheet
        }
    }

    private var glossarySheet: some View {
        NavigationStack {
            Group {
                if let entry {
                    content(entry)
                } else {
                    ContentUnavailableView(
                        "Terme non documenté",
                        systemImage: "character.book.closed",
                        description: Text(
                            """
                                « \(lemma) » est balisé dans le texte mais n'a pas encore \
                                d'entrée dans le glossaire.
                                """
                        )
                    )
                }
            }
            // Une fiche n'est pas le corpus : gloses et niveau 3 y restent
            // visibles. Voir `ONTTheme.horsCorpus`.
            .environment(\.ontTheme, theme.horsCorpus)
            .ontScreen()
            .ontTitreCompact()
            .toolbar {
                // **Seulement quand la présentation n'a pas sa propre croix.**
                //
                // Un `NavigationStack` posé dans une surimpression projette sa
                // barre d'outils dans la **barre de titre de la fenêtre** sur le
                // Mac : le « Fermer » de la fiche allait s'asseoir tout en haut à
                // droite, loin de la carte qu'il ferme, à côté de la loupe de
                // recherche. Vu à l'écran, et impossible à deviner d'ici.
                //
                // Quand `ontFermer` est posé, la présentation a déjà sa chrome —
                // on lui laisse la place.
                if fermer == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fermer") { dismiss() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ entry: GlossaryEntry) -> some View {
        ONTPrintableList {
            Section {
                LexiconSheetHeader(
                    hebrew: entry.hebrew,
                    title: entry.title,
                    titleColor: ONTColors.brandInk(theme.mode),
                    greekForms: entry.greek.map(\.form)
                ) {
                    // Sur toutes les fiches, la langue et la nature (#1063) :
                    // un mot courant comme *yom* dit « Mot hébreu ».
                    FicheLanguageLine(
                        text: FicheLanguageLabel.word(entry.nature, entry.displayedLanguage))

                    if let rendering = entry.rendering, rendering != entry.title {
                        Text(rendering)
                            .font(ONTUI.callout)
                            .foregroundStyle(.secondary)
                    }

                    // Une fiche de mot courant (`bayit`, `yom`) n'est ni
                    // balisée ni portée par une section : elle n'est pas
                    // « vocabulaire fixé », et l'étiquette mentirait (#967).
                    if !entry.tagged, entry.sourceSection != nil {
                        Label(
                            "Vocabulaire fixé — traduit dans le corps du texte",
                            systemImage: "text.quote"
                        )
                        .font(ONTUI.caption)
                        .foregroundStyle(.tertiary)
                    }
                }
            }
            // ## Section par section, et pas une fois pour toutes
            //
            // `listRowBackground` s'adresse aux **lignes**. Posé sur le `Group`
            // qui entoure la liste, il ne change rien ; posé sur la `List`
            // elle-même, rien non plus — vérifié à l'écran deux fois, avec la
            // couleur mesurée au pixel. Seules les sections et les lignes
            // l'entendent, et c'est ainsi que `BibleTab` s'y prend depuis
            // toujours.
            .ontRow()

            Section {
                if entry.sansDefinition {
                    // **Le silence était pire que l'aveu.** Sans cette section,
                    // l'écran passait de l'en-tête aux repères sans rien entre
                    // les deux : il avait l'air complet, et le lecteur pouvait
                    // croire que c'était tout ce qu'il y avait à dire du mot.
                    //
                    // La phrase dit ce qui manque **et** ce qui reste vrai : le
                    // terme est bien de l'ONT, il est bien balisé, seule sa
                    // fiche n'est pas écrite.
                    Text(
                        """
                            Ce terme est balisé dans le texte, mais sa définition \
                            n'est pas encore écrite.
                            """
                    )
                    .foregroundStyle(.secondary)
                        .font(ONTUI.ligneDeListe)
                } else if let definition = entry.definition {
                    // **Pas de trait entre deux paragraphes** : chaque bloc est
                    // une rangée de liste, et SwiftUI les sépare d'un trait qui
                    // coupait le texte sans raison. L'espace suffit (Gloire,
                    // 16/12/26).
                    ForEach(Array(definition.enumerated()), id: \.offset) { _, block in
                        BlocDeFiche(block: block)
                            .listRowSeparator(.hidden)
                    }
                }
            } header: {
                MeaningHeader(definition: entry.definition)
            }
            .ontRow()

            LexiconLandmarksSection(
                firstUse: entry.firstUse,
                bodyCount: entry.bodyCount,
                glossCount: entry.glossCount,
                forms: entry.forms
            )

            LexiconOccurrencesSection(
                occurrences: model.occurrences(entry.lemma, bodyOnly: false),
                bodyOnly: $bodyOnly
            )
        }
    }
}

/// « Ce qu'il signifie », sauf quand le corps ouvre par son propre titre :
/// les deux se suivaient, et le premier paraissait vide.
struct MeaningHeader: View {
    let definition: [Block]?

    static func isNeeded(for definition: [Block]?) -> Bool {
        if case .heading = definition?.first { return false }
        return true
    }

    var body: some View {
        if Self.isNeeded(for: definition) {
            Text("Ce qu'il signifie").font(ONTUI.enteteDeListe)
        }
    }
}

/// La fiche d'un mot du lexique grec (#1063) — la tenue de `TermSheet`, ses
/// pièces mêmes : l'en-tête, le corps, les repères.
///
/// Elle en diffère par ce que le mot porte : le grec en tête, « grec » et sa
/// nature sous le titre, le numéro G parmi les repères, et un corps lu dans
/// une part, qui peut manquer.
public struct SourceWordSheet: View {
    @Environment(LexiconModel.self) private var model
    @Environment(\.ontTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.ontFermer) private var fermer

    let key: String

    public init(key: String) { self.key = key }

    @State private var definition: Result<[Block], SourceLexiconFailure>?

    public var body: some View {
        NavigationStack {
            Group {
                if let entry = model.sourceWord(key) {
                    content(entry)
                } else if !model.sourceWordsLoaded {
                    // L'index se lit encore : ne pas dire que le mot manque.
                    ProgressView()
                } else {
                    ContentUnavailableView(
                        "Terme non documenté", systemImage: "character.book.closed")
                }
            }
            .environment(\.ontTheme, theme.horsCorpus)
            .ontScreen()
            .ontTitreCompact()
            .toolbar {
                if fermer == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fermer") { dismiss() }
                    }
                }
            }
            .task(id: model.sourceWordsLoaded ? key : nil) {
                if model.sourceWordsLoaded { load() }
            }
        }
    }

    private func load() {
        do {
            definition = .success(try model.sourceLexiconRepository.definition(of: key))
        } catch let failure as SourceLexiconFailure {
            definition = .failure(failure)
        } catch {
            definition = .failure(.partMissing(key: key))
        }
    }

    @ViewBuilder
    private func content(_ entry: SourceLexiconEntry) -> some View {
        ONTPrintableList {
            Section {
                LexiconSheetHeader(
                    hebrew: entry.form,
                    title: entry.title,
                    titleColor: ONTColors.brandInk(theme.mode),
                    script: entry.language
                ) {
                    FicheLanguageLine(text: FicheLanguageLabel.word(entry.nature, entry.language))
                }
                .accessibilityElement(children: .combine)
            }
            .ontRow()

            Section {
                switch definition {
                case .success(let blocks) where !blocks.isEmpty:
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        BlocDeFiche(block: block)
                            .listRowSeparator(.hidden)
                    }
                case .success:
                    Text("Cette fiche n'a pas encore de définition.")
                        .foregroundStyle(.secondary)
                        .font(ONTUI.ligneDeListe)
                case .failure:
                    // Jamais une fiche vide : la part n'est pas là, et on le dit.
                    Text(
                        "Cette fiche n'est pas encore sur l'appareil. Elle arrivera à la prochaine synchronisation."
                    )
                    .foregroundStyle(theme.ink)
                    .font(ONTUI.ligneDeListe)
                case nil:
                    ProgressView()
                }
            } header: {
                MeaningHeader(definition: try? definition?.get())
            }
            .ontRow()

            if entry.strong != nil || entry.forms.count > 1 {
                Section(header: Text("Repères").font(ONTUI.enteteDeListe)) {
                    if let strong = entry.strong {
                        // Le numéro G, là où une fiche hébraïque porte son Strong.
                        LabeledContent {
                            Text(verbatim: strong).monospacedDigit()
                        } label: {
                            Text(verbatim: "Strong")  // ne se traduit pas : nom propre
                        }
                    }
                    if entry.forms.count > 1 {
                        LabeledContent("Formes") {
                            Text(entry.forms.joined(separator: " · "))
                                .multilineTextAlignment(.trailing)
                                .font(ONTUI.hebreu(.ligne))
                        }
                    }
                }
                .ontRow()
            }
        }
    }
}
