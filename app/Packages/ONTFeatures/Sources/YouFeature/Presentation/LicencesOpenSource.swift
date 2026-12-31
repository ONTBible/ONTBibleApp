import ONTDesignSystem
import SwiftUI

/// Les licences du code tiers que l'app embarque.
///
/// **Ce que l'app distribue, elle le crédite.** La licence MIT de Sentry
/// demande que sa notice accompagne toute copie du logiciel, et l'app en est
/// une. Les polices ont leur ligne dans « Crédits » ; le code a la sienne ici.
///
/// La liste se tient à la main, parce que l'app n'a qu'une dépendance tierce.
/// Une deuxième dépendance dans `project.yml` s'ajoute ici dans la même PR.
/// Android engendre la sienne depuis Gradle (AboutLibraries), puisqu'il en a
/// des dizaines.
struct LicencesOpenSource: View {
    struct Composant: Identifiable {
        let nom: String
        let licence: String
        let texte: String
        var id: String { nom }
    }

    static let composants: [Composant] = [
        Composant(
            nom: "Sentry Cocoa",  // ne se traduit pas : nom de bibliothèque
            licence: "MIT",  // ne se traduit pas : nom de licence
            // ne se traduit pas : texte juridique, qui fait foi en anglais
            texte: """
                The MIT License (MIT)

                Copyright (c) 2015 Sentry

                Permission is hereby granted, free of charge, to any person obtaining a copy
                of this software and associated documentation files (the "Software"), to deal
                in the Software without restriction, including without limitation the rights
                to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
                copies of the Software, and to permit persons to whom the Software is
                furnished to do so, subject to the following conditions:

                The above copyright notice and this permission notice shall be included in all
                copies or substantial portions of the Software.

                THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
                IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
                FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
                AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
                LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
                OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
                SOFTWARE.
                """
        ),
    ]

    var body: some View {
        List {
            ForEach(Self.composants) { composant in
                Section {
                    Text(verbatim: composant.texte)
                        .font(ONTUI.footnote)
                        .textSelection(.enabled)
                        .ontCarteDeLigne()
                } header: {
                    Text(verbatim: "\(composant.nom) — \(composant.licence)")
                        .font(ONTUI.enteteDeListe)
                }
            }
            .ontLigneDeCarte()
        }
        .ontListeDeCartes()
        .ontScreen()
        .navigationTitle(RouteDeVous.licences.titre)
    }
}
