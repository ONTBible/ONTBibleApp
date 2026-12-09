#if DEBUG
    import ONTDesignSystem
    import SwiftUI
    import YouFeature

    /// Ouvrir un écran précis au lancement, pour pouvoir le regarder.
    ///
    /// # Pourquoi
    ///
    /// `simctl` ne sait pas toucher l'écran du simulateur — c'est écrit dans la
    /// skill du projet. Atteindre « Vous → Développement → Comptes liés »
    /// demande trois gestes que rien ne peut faire à notre place, et un écran
    /// qu'on ne peut pas atteindre est un écran qu'on ne vérifie pas.
    ///
    ///     xcrun simctl launch <sim> com.labibleont.ONT -ecran comptes-lies
    ///
    /// # Ce que ça n'est pas
    ///
    /// Pas une navigation : la racine est **remplacée**, et rien d'autre de
    /// l'app n'est monté. C'est le dessin qu'on regarde, pas le parcours.
    ///
    /// Et c'est pourquoi tout ceci est sous `#if DEBUG` : un chemin qui
    /// remplace la racine n'a rien à faire dans ce qui part chez un lecteur.
    @MainActor
    enum EcranSeul {
        static let argument = "-ecran"

        @ViewBuilder
        static func demande(
            _ arguments: [String] = ProcessInfo.processInfo.arguments
        ) -> some View {
            switch nom(arguments) {
            case "comptes-lies":
                NavigationStack {
                    List {
                        ComptesLies(demonstration: [.apple])
                    }
                    .ontListeDeCartes()
                    // Pas de `navigationTitle` : la section porte déjà son
                    // en-tête, et le poser ici afficherait « Comptes liés »
                    // deux fois — ce que la capture a montré.
                    //
                    // Et `navigationBarTitleDisplayMode` **n'existe pas sur
                    // macOS** : il n'y a pas de barre de navigation à régler.
                    // Ce fichier est compilé par les deux cibles, et la CI l'a
                    // dit avant moi — `0 réussis / 0` côté Mac, parce que rien
                    // n'avait pu être bâti.
                    //
                    // Un `#if os(iOS)` plutôt qu'un modificateur qui s'ignore :
                    // ce qui n'existe pas sur une plateforme doit **ne pas être
                    // écrit** pour elle, et non y être écrit en espérant.
                    #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                    #endif
                }
            default:
                EmptyView()
            }
        }

        /// Le nom demandé, ou `nil`.
        ///
        /// Rend `nil` quand l'argument est en dernière position : lire
        /// `arguments[i + 1]` sans vérifier l'index ferait tomber l'app au
        /// lancement, et un drapeau de vitrine qui fait tomber l'app est pire
        /// que pas de drapeau.
        static func nom(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
            guard let i = arguments.firstIndex(of: argument),
                arguments.indices.contains(i + 1)
            else { return nil }
            return arguments[i + 1]
        }
    }
#endif
