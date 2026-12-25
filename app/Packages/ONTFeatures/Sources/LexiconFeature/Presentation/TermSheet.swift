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
        List {
            Section {
                LexiconSheetHeader(
                    hebrew: entry.hebrew,
                    title: entry.title,
                    titleColor: ONTColors.brandInk(theme.mode)
                ) {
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

            Section(header: Text("Ce qu'il signifie").font(ONTUI.enteteDeListe)) {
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
