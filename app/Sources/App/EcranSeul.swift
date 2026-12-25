#if DEBUG
    import ONTDesignSystem
    import ONTKit
    import ReadingFeature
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
            case "verset-source":
                SourceVerseDemo()
            case "verset-source-bloc":
                ChapterWitnessDemo()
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
        /// La fiche du verset d'origine sur Bereshit 1:1, sans appui long :
        /// `simctl` ne touche pas l'écran, et c'est cette fiche qui porte le
        /// plus de translittérations — titre, carte de mot, ligne sous chaque
        /// mot (23/12/26).
        private struct SourceVerseDemo: View {
            @State private var witness = "wlc"

            /// Le thème sombre, posé ici : cet écran remplace la racine, qui
            /// porte d'ordinaire le thème du lecteur.
            private var preferences: ReadingPreferences {
                var p = ReadingPreferences.default
                p.theme = .dark
                return p
            }

            var body: some View {
                let words: [(String, String)] = [
                    ("בְּרֵאשִׁית", "bə-réshīth"), ("בָּרָא", "bārāʾ"), ("אֱלֹהִים", "ʾĕlōhīm"),
                    ("אֵת", "ʾéth"), ("הַשָּׁמַיִם", "ha-shāmayim"), ("וְאֵת", "wə-ʾéth"),
                    ("הָאָרֶץ", "hā-ʾārets"),
                ]
                FeuilleDuVersetSource(
                    titreDeLUnite: "Bə-řéʾshīth 1",
                    temoins: [TemoinAffiche(id: "wlc", nom: "Westminster Leningrad Codex", langue: "he")],
                    versets: [
                        VersetAffiche(
                            id: 1, numero: 1, texte: words.map(\.0).joined(separator: " "),
                            mots: words.enumerated().map {
                                MotAffiche(id: $0.offset, forme: $0.element.0, translitteration: $0.element.1)
                            })
                    ],
                    temoinChoisi: $witness,
                    positionInitiale: 0
                )
                .ontTheme(from: preferences)
            }
        }

        /// Un témoin découpé en chapitres, sur des exemples inventés : la
        /// phrase du vault, le chapitre annoncé, puis un verset sans vis-à-vis.
        private struct ChapterWitnessDemo: View {
            @State private var witness = "grc-example"

            private var preferences: ReadingPreferences {
                var p = ReadingPreferences.default
                p.theme = .dark
                return p
            }

            var body: some View {
                let chapter = "λόγος παράδειγμα κείμενον ἐνταῦθα γέγραπται ἵνα φανῇ τὸ μῆκος"
                FeuilleDuVersetSource(
                    titreDeLUnite: "Example 1",
                    temoins: [TemoinAffiche(id: "grc-example", nom: "Example Apocalypse", langue: "grc")],
                    versets: [
                        VersetAffiche(id: 0, numero: 1, texte: chapter, mots: [], bloc: "12"),
                        VersetAffiche(id: 1, numero: 2, texte: "", mots: []),
                    ],
                    transmission: "Aucun manuscrit antique ne le porte : il ne nous vient que par des témoins médiévaux.",
                    temoinChoisi: $witness,
                    positionInitiale: ProcessInfo.processInfo.arguments.contains("-verset-vide") ? 1 : 0
                )
                .ontTheme(from: preferences)
            }
        }

        static func nom(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
            guard let i = arguments.firstIndex(of: argument),
                arguments.indices.contains(i + 1)
            else { return nil }
            return arguments[i + 1]
        }
    }
#endif
