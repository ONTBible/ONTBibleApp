import ONTDesignSystem
import ONTKit
import SwiftUI

/// Les éditions dont viennent les textes hébreux, grecs, araméens, latins…
///
/// Plusieurs sont sous CC BY : la licence demande l'attribution là où le texte
/// est distribué. Elle se lit dans le manifeste des sources et n'est jamais
/// recopiée ici : un témoin ajouté au vault se crédite de lui-même.
struct SourceTextCredits: View {
    let witnesses: [Temoin]

    var body: some View {
        List {
            ForEach(witnesses) { witness in
                Section {
                    Text(verbatim: witness.attribution)
                        .font(ONTUI.footnote)
                        .textSelection(.enabled)
                        .ontCarteDeLigne()
                } header: {
                    Text(verbatim: witness.nom)
                        .font(ONTUI.enteteDeListe)
                }
            }
            .ontLigneDeCarte()
        }
        .ontListeDeCartes()
        .ontScreen()
        .navigationTitle(RouteDeVous.sourceTexts.titre)
    }
}
