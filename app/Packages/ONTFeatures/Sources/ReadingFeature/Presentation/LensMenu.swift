#if os(iOS)
    import SwiftUI
    import UIKit

    /// **Le menu de la pastille**, comme Safari (vidéo de Gloire, 1/01/27) : à
    /// l'appui long, elle grossit seule, puis le menu sort d'elle.
    ///
    /// Un bouton de UIKit, invisible : `contextMenu` soulève la vue qui le
    /// porte et assombrit la page, un bouton se contente d'ouvrir son menu. À
    /// poser hors du verre de la barre, sans quoi c'est elle tout entière que
    /// le système change en menu.
    ///
    /// Le geste de la barre décide du moment : laissé au bouton, l'appui long
    /// retenait le toucher, et la pastille ne grossissait plus.
    @MainActor enum LensTrace {
        static func note(_ text: String) {
            let url = URL.documentsDirectory.appending(path: "lens-trace.txt")
            let line = "\(Date().formatted(.iso8601.time(includingFractionalSeconds: true))) \(text)\n"
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }

    struct LensMenu: UIViewRepresentable {
        let presenter: Presenter
        let menu: @MainActor () -> UIMenu

        func makeUIView(context: Context) -> MenuButton {
            let button = MenuButton(type: .custom)
            let presenter = presenter
            button.showsMenuAsPrimaryAction = true
            // Le même ordre de haut en bas, où qu'il s'ouvre.
            button.preferredMenuElementOrder = .fixed
            // Composé à l'ouverture : il dit l'état du moment.
            button.menu = UIMenu(children: [
                UIDeferredMenuElement.uncached { done in
                    MainActor.assumeIsolated { done(presenter.menu().children) }
                }
            ])
            presenter.button = button
            return button
        }

        func updateUIView(_ button: MenuButton, context: Context) { presenter.menu = menu }

        /// Un bouton qui sait si son menu est à l'écran.
        final class MenuButton: UIButton {
            fileprivate private(set) var isMenuShown = false

            override func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration,
                animator: (any UIContextMenuInteractionAnimating)?
            ) {
                super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
                isMenuShown = true
                LensTrace.note("menu shown")
            }

            override func contextMenuInteraction(
                _ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration,
                animator: (any UIContextMenuInteractionAnimating)?
            ) {
                super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
                isMenuShown = false
                LensTrace.note("menu ends")
            }
        }

        @MainActor
        final class Presenter {
            fileprivate weak var button: MenuButton?
            fileprivate var menu: @MainActor () -> UIMenu = { UIMenu() }

            private let holdFeedback = UIImpactFeedbackGenerator(style: .light)
            private let openingFeedback = UIImpactFeedbackGenerator(style: .medium)

            /// Réveille le moteur dès le contact : sans cela, la première
            /// vibration arrive en retard sur le geste.
            func prepareFeedback() {
                holdFeedback.prepare()
                openingFeedback.prepare()
            }

            /// « Je t'ai compris, continue d'appuyer. »
            func confirmHold() { holdFeedback.impactOccurred() }

            /// **Le menu d'avant finit parfois de se fermer** : le système
            /// ignore alors l'ouverture sans rien dire, et l'appui long
            /// suivant semblait perdu (Gloire, 1/01/27). On recommence, le
            /// temps qu'il ait fini.
            func present() {
                openingFeedback.impactOccurred()
                Task { @MainActor in
                    for _ in 0..<6 {
                        guard let button, !button.isMenuShown else { return }
                        LensTrace.note("perform")
                        button.performPrimaryAction()
                        try? await Task.sleep(for: .milliseconds(90))
                    }
                }
            }
        }
    }
#endif
