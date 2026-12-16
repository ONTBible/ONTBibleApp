import SwiftUI

#if os(iOS)
    import UIKit
#endif

// **Le clavier se range comme partout ailleurs sur iPhone.**
//
// Gloire, le 11 décembre 2026 : « je n'arrive pas à ranger facilement le
// clavier » — ni en touchant à côté, ni en le glissant vers le bas, et à
// plusieurs endroits de l'app. Réglé une fois, à la racine, plutôt qu'écran
// par écran : un écran oublié serait le prochain endroit où il coince.

extension View {
    /// À poser **une fois**, sur la vue racine de la fenêtre.
    public func ontKeyboardDismissal() -> some View {
        #if os(iOS)
            // Une valeur d'environnement : toutes les vues défilantes la
            // reçoivent, feuilles comprises — le clavier suit le doigt qui
            // glisse vers le bas, comme dans Messages.
            scrollDismissesKeyboard(.interactively)
                .background(WindowTapDismissesKeyboard())
        #else
            self
        #endif
    }
}

#if os(iOS)
    /// Pose sur la fenêtre un toucher qui range le clavier, sans rien prendre :
    /// le bouton touché répond quand même. Il couvre aussi les écrans sans
    /// liste, où il n'y a rien à glisser.
    private struct WindowTapDismissesKeyboard: UIViewRepresentable {
        func makeUIView(context: Context) -> InstallerView { InstallerView() }
        func updateUIView(_ uiView: InstallerView, context: Context) {}

        final class InstallerView: UIView, UIGestureRecognizerDelegate {
            private weak var installedOn: UIWindow?

            override func didMoveToWindow() {
                super.didMoveToWindow()
                guard let window, window !== installedOn else { return }
                let tap = UITapGestureRecognizer(target: self, action: #selector(dismiss))
                tap.cancelsTouchesInView = false
                tap.delegate = self
                window.addGestureRecognizer(tap)
                installedOn = window
            }

            @objc private func dismiss() {
                installedOn?.endEditing(true)
            }

            /// Ni dans un champ — viser le champ fermerait le clavier qu'on
            /// est en train d'ouvrir —, ni dans une alerte.
            ///
            /// **Une alerte garde son toucher.** Rangé pendant qu'on touche
            /// « Créer », le clavier faisait glisser l'alerte sous le doigt, et
            /// le bouton perdait le toucher : il fallait toucher deux fois
            /// (Gloire, 15/12/26). L'alerte range elle-même son clavier en se
            /// fermant.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch
            ) -> Bool {
                var responder: UIResponder? = touch.view
                while let current = responder {
                    if current is UITextField || current is UITextView || current is UIAlertController {
                        return false
                    }
                    responder = current.next
                }
                return true
            }

            /// Les autres gestes ne l'attendent pas, et il ne les attend pas.
            func gestureRecognizer(
                _ gestureRecognizer: UIGestureRecognizer,
                shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
            ) -> Bool {
                true
            }
        }
    }
#endif
