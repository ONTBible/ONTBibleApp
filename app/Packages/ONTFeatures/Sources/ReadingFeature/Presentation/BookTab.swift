import ONTDesignSystem
import ONTKit
import SwiftUI

/// Un livre posé **dans la barre latérale** de l'iPad.
///
/// Ce n'est pas un raccourci vers l'onglet Bible : c'est un endroit à part,
/// avec sa propre pile. On peut donc laisser *Bereshit* ouvert au chapitre 12
/// et aller lire ailleurs sans rien perdre — ce qu'une simple poussée dans le
/// chemin de la Bible ne permet pas, puisqu'il n'y en a qu'un.
///
/// La table des matières complète reste dans l'onglet Bible, slots vides
/// compris. Ici, seuls les livres rédigés sont proposés : une barre latérale
/// est une liste d'endroits où aller, et soixante-sept d'entre eux ne mènent
/// nulle part.
public struct BookTab: View {
    private let bookId: String

    public init(bookId: String) {
        self.bookId = bookId
    }

    @Environment(Router.self) private var router

    @State private var path: [Router.Destination] = []

    @Environment(\.accessibilityReduceMotion) private var reduireLeMouvement

    public var body: some View {
        #if os(macOS)
            // Même raison que dans `BibleTab` : cette pile vit dans le détail
            // d'une `NavigationSplitView`, qui ne transmet aucune demande
            // d'animation. Voir `ONTPileAnimee`.
            //
            // `titreRacine` est vide et non le nom du livre : `BookView`
            // l'annonce lui-même par `ontTitreDEcran`, et il est le seul à
            // savoir de quel livre il s'agit. Une chaîne écrite ici serait un
            // second nom à tenir à jour.
            return ONTPileAnimee(
                chemin: $path, titreRacine: "", titre: { _ in "" }
            ) {
                BookView(bookId: bookId)
            } destination: { destination in
                ecran(destination)
            }
            .environment(
                \.ontPousser,
                ONTPoussee { valeur in
                    guard let cible = valeur as? Router.Destination else { return }
                    ONTMouvement.avec(reduireLeMouvement, ONTMouvement.navigation) {
                        path.append(cible)
                    }
                })
            // Pleine largeur pendant la lecture, pour la même raison que dans
            // `BibleTab` : le pli du glissement est le bord de la page, et il
            // ne part de l'extrémité de l'écran que si la page y arrive.
            .ontColumn(bornee: !enLecture)
        #else
            return NavigationStack(path: $path) {
                BookView(bookId: bookId)
                    .navigationDestination(for: Router.Destination.self) { destination in
                        ecran(destination)
                    }
            }
            .ontColumn(bornee: !enLecture)
        #endif
    }

    /// L'écran qu'une destination désigne — le même des deux côtés.
    @ViewBuilder
    private func ecran(_ destination: Router.Destination) -> some View {
        switch destination {
        case .book(let id):
            BookView(bookId: id)
        case .chapter(let book, let chapter):
            ChapterLoader(bookId: book, chapterId: chapter)
        case .verses(let book, let chapter):
            ChoixDuVerset(book: book, chapter: chapter) { verse in
                router.openWithSpotlight(book: book, chapter: chapter, verse: verse)
            }
        }
    }

    private var enLecture: Bool {
        if case .chapter = path.last { return true }
        return false
    }
}
