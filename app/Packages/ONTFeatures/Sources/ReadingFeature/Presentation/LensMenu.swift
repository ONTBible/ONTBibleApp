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
    struct LensMenu: UIViewRepresentable {
        let presenter: Presenter
        let menu: @MainActor () -> UIMenu

        func makeUIView(context: Context) -> UIButton {
            let button = UIButton(type: .custom)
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

        func updateUIView(_ button: UIButton, context: Context) { presenter.menu = menu }

        @MainActor
        final class Presenter {
            fileprivate weak var button: UIButton?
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

            func present() {
                openingFeedback.impactOccurred()
                button?.performPrimaryAction()
            }
        }
    }
#endif
