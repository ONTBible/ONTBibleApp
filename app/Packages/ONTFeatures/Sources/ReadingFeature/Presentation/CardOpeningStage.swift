#if os(iOS)
    import ONTDesignSystem
    import SwiftUI
    import UIKit

    /// **L'ouverture d'une carte de Récents, comme un onglet de Safari** : la
    /// vignette grandit jusqu'à l'écran, sa miniature avec elle, pendant que
    /// la grille recule ; puis elle se fond dans la page (Gloire, 30/12/26,
    /// #1097).
    ///
    /// Tout se joue dans la fenêtre, au-dessus de la barre d'onglets : la
    /// surface d'avant vivait dans Récents, donc une page vide grandissait,
    /// puis tout l'écran changeait d'un coup. Et ces animations sont tenues
    /// par le serveur de rendu : la lecture se compose dessous dès le départ
    /// sans les faire saccader.
    @MainActor
    final class CardOpeningStage {
        /// Posée au fond de Récents : elle dit la fenêtre, et le cadre que la
        /// page remplira.
        fileprivate(set) weak var anchor: UIView?
        private(set) var isRunning = false

        /// Le temps que met la vignette à couvrir l'écran.
        static let growth: TimeInterval = 0.46
        /// **La miniature s'efface d'abord, la page ensuite** : elles n'ont ni
        /// la même taille ni les mêmes lignes, et les fondre ensemble faisait
        /// lire deux textes l'un sur l'autre (film du 30/12/26).
        static let faceFade: TimeInterval = 0.12
        static let dissolve: TimeInterval = 0.2

        /// - Parameters:
        ///   - face: la miniature ; `nil` pour la carte « + », qui emporte
        ///     son signe, de la couleur `accent`.
        ///   - origin: le cadre de la vignette, dans la fenêtre ; `nil` ou hors
        ///     de l'écran, la page naît au centre.
        ///   - land: ouvre la lecture — appelé écran couvert par son image.
        func open(
            face: UIImage?, from origin: CGRect?, background: Color, accent: Color, land: @escaping () -> Void
        ) {
            guard !isRunning, let anchor, let window = anchor.window,
                let grid = window.snapshotView(afterScreenUpdates: false)
            else { return land() }
            isRunning = true

            let target = anchor.convert(anchor.bounds, to: window)
            let visibleOrigin = origin.flatMap { $0.intersects(target) ? $0 : nil }

            let stage = UIView(frame: window.bounds)
            stage.isUserInteractionEnabled = false
            stage.accessibilityElementsHidden = true
            stage.backgroundColor = UIColor(background)
            let shade = UIView(frame: grid.bounds)
            shade.backgroundColor = .black
            shade.alpha = 0
            grid.addSubview(shade)
            stage.addSubview(grid)

            let page = OpeningPage(face: face, background: UIColor(background), accent: UIColor(accent))
            page.frame = visibleOrigin ?? target.insetBy(dx: target.width * 0.08, dy: target.height * 0.08)
            page.alpha = visibleOrigin == nil ? 0 : 1
            page.layer.cornerRadius = ONTRadius.card
            page.layoutIfNeeded()
            stage.addSubview(page)
            window.addSubview(stage)

            UIView.animate(springDuration: Self.growth, bounce: 0) {
                page.frame = target
                page.alpha = 1
                page.layer.cornerRadius = Self.screenCornerRadius(of: window)
                page.layoutIfNeeded()
                grid.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
                shade.alpha = 0.4
            }
            // Le mouvement part avant que la lecture n'occupe le fil principal.
            CATransaction.flush()
            let covered = ContinuousClock.now + .seconds(Self.growth)
            Task { @MainActor in
                land()
                // **À l'heure dite, et non à la fin du ressort** : UIKit ne le
                // déclare fini qu'une fois tout à fait immobile, et la
                // miniature restait 0,4 s figée en plein écran (film du
                // 30/12/26). Si la lecture se compose encore, on l'attend.
                try? await Task.sleep(until: covered)
                dissolve(page, over: grid, in: stage)
            }
        }

        private func dissolve(_ page: OpeningPage, over grid: UIView, in stage: UIView) {
            // Couverte, la grille part d'abord : la page se fond dans la
            // lecture, pas dans son ancienne image.
            grid.removeFromSuperview()
            stage.backgroundColor = .clear
            UIView.animate(withDuration: Self.faceFade, delay: 0, options: .curveEaseIn) {
                page.face.alpha = 0
            }
            UIView.animate(withDuration: Self.dissolve, delay: Self.faceFade * 0.75, options: .curveEaseOut) {
                page.alpha = 0
            } completion: { _ in
                stage.removeFromSuperview()
                self.isRunning = false
            }
        }

        /// Le coin de l'écran d'un iPhone sans bouton d'accueil ; droit
        /// ailleurs, où un coin rond laisserait voir la grille.
        private static func screenCornerRadius(of window: UIWindow) -> CGFloat {
            window.traitCollection.userInterfaceIdiom == .phone && window.safeAreaInsets.bottom > 0 ? 48 : 0
        }
    }

    /// La page qui grandit : la miniature en tête, à sa largeur, et le fond de
    /// lecture dessous. Celle d'un onglet neuf porte son « + » en son centre,
    /// à sa taille.
    private final class OpeningPage: UIView {
        let face: UIImageView
        private let isNewTab: Bool

        init(face image: UIImage?, background: UIColor, accent: UIColor) {
            isNewTab = image == nil
            let light = UIImage.SymbolConfiguration(textStyle: .title1).applying(
                UIImage.SymbolConfiguration(weight: .light))
            face = UIImageView(image: image ?? UIImage(systemName: "plus", withConfiguration: light))
            face.tintColor = accent
            super.init(frame: .zero)
            backgroundColor = background
            clipsToBounds = true
            layer.cornerCurve = .continuous
            addSubview(face)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let size = face.image?.size, size.width > 0 else { return }
            if isNewTab {
                face.bounds.size = size
                face.center = CGPoint(x: bounds.midX, y: bounds.midY)
            } else {
                face.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.width * size.height / size.width)
            }
        }
    }

    /// Ce qui donne sa fenêtre à la scène.
    struct CardOpeningAnchor: UIViewRepresentable {
        let stage: CardOpeningStage

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            stage.anchor = view
            return view
        }

        func updateUIView(_ view: UIView, context: Context) { stage.anchor = view }
    }
#endif
