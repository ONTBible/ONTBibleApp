#if os(iOS)
    import ONTDesignSystem
    import ONTKit
    import SwiftUI
    import UIKit

    /// **L'ouverture d'une carte de Récents, comme un onglet de Safari** : la
    /// vignette grandit jusqu'à l'écran pendant que la grille recule, et la
    /// vraie page y prend la place de la miniature (Gloire, 30/12/26, #1097,
    /// puis 1/01/27, #1272).
    ///
    /// Tout se joue dans la fenêtre, au-dessus de la barre d'onglets, parce
    /// que l'onglet change dessous. Et ces animations sont tenues par le
    /// serveur de rendu : la lecture se compose dessous dès le départ sans les
    /// faire saccader.
    @MainActor
    final class CardOpeningStage {
        /// Posée au fond de Récents : elle dit la fenêtre, et le cadre que la
        /// page remplira.
        fileprivate(set) weak var anchor: UIView?
        private(set) var isRunning = false

        /// Le temps que met la vignette à couvrir l'écran.
        static let growth: TimeInterval = 0.46
        /// La vraie page paraît sur la miniature, en plein mouvement.
        static let pageFade: TimeInterval = 0.16
        /// La barre d'onglets a fini de changer d'onglet.
        private static let barSettled: TimeInterval = 0.38
        private static let refresh: TimeInterval = 0.08
        /// Le dernier fondu est entre deux images pareilles : il ne sert qu'à
        /// ce qui aurait bougé entre-temps.
        static let dissolve: TimeInterval = 0.1
        /// La barre de la lecture, sous laquelle la page commence.
        private static let barHeight: CGFloat = 44
        /// Au-delà, on montre la page telle qu'elle est.
        static let patience: Duration = .milliseconds(1100)

        /// - Parameters:
        ///   - face: la miniature ; `nil` pour la carte « + », qui emporte
        ///     son signe, de la couleur `accent`.
        ///   - origin: le cadre de la vignette, dans la fenêtre ; `nil` ou hors
        ///     de l'écran, la page naît au centre.
        ///   - land: ouvre la lecture, et lui confie son arrivée.
        func open(
            face: UIImage?, from origin: CGRect?, background: Color, accent: Color,
            land: @escaping (CoveredArrival) -> Void
        ) {
            let arrival = CoveredArrival()
            guard !isRunning, let anchor, let window = anchor.window, let root = window.rootViewController?.view,
                let grid = window.snapshotView(afterScreenUpdates: false)
            else {
                arrival.revealed()
                return land(arrival)
            }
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

            let page = OpeningPage(
                face: face, background: UIColor(background), accent: UIColor(accent), openSize: target.size,
                headroom: window.safeAreaInsets.top + Self.barHeight)
            page.frame = visibleOrigin ?? target.insetBy(dx: target.width * 0.08, dy: target.height * 0.08)
            page.alpha = visibleOrigin == nil ? 0 : 1
            page.layer.cornerRadius = ONTRadius.card
            page.layoutIfNeeded()
            stage.addSubview(page)
            window.addSubview(stage)

            UIView.animate(springDuration: Self.growth, bounce: 0) {
                page.isOpen = true
                page.frame = target
                page.alpha = 1
                page.layer.cornerRadius = Self.screenCornerRadius(of: window)
                page.layoutIfNeeded()
                grid.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
                shade.alpha = 0.4
            }
            // Le mouvement part avant que la lecture n'occupe le fil principal.
            CATransaction.flush()
            let start = ContinuousClock.now
            func photograph() -> UIView? {
                root.resizableSnapshotView(
                    from: window.convert(target, to: root), afterScreenUpdates: false, withCapInsets: .zero)
            }
            Task { @MainActor in
                land(arrival)
                await arrival.untilSettled(by: start + Self.patience)
                // Une image encore : la position visée n'est pas peinte.
                try? await Task.sleep(for: .milliseconds(20))
                if let picture = photograph() {
                    page.show(picture, firstLine: arrival.firstLine.map { $0 - target.minY }, in: Self.pageFade)
                }
                // **À l'heure dite, et non à la fin du ressort** : UIKit ne le
                // déclare fini qu'une fois tout à fait immobile, et la page
                // restait figée en plein écran (film du 30/12/26).
                try? await Task.sleep(until: max(start + .seconds(Self.barSettled), .now + .seconds(Self.pageFade)))
                // Photographiée en chemin, la barre restait figée entre deux
                // onglets (film du 1/01/27).
                if let picture = photograph() { page.show(picture, firstLine: nil, in: Self.refresh) }
                try? await Task.sleep(until: max(start + .seconds(Self.growth), .now + .seconds(Self.refresh)))
                reveal(page, over: grid, in: stage)
                arrival.revealed()
            }
        }

        private func reveal(_ page: OpeningPage, over grid: UIView, in stage: UIView) {
            // Couverte, la grille part d'abord : la page se fond dans la
            // lecture, pas dans son ancienne image.
            grid.removeFromSuperview()
            stage.backgroundColor = .clear
            UIView.animate(withDuration: Self.dissolve, delay: 0, options: .curveEaseOut) {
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

    /// La page qui grandit : la miniature en tête, à sa largeur, et la vraie
    /// page dessus dès qu'elle est posée.
    ///
    /// Les deux descendent ensemble : sur la carte, le texte est en haut ;
    /// ouverte, il commence sous la barre, à `headroom`. Celle d'un onglet
    /// neuf porte son « + » en son centre, à sa taille.
    private final class OpeningPage: UIView {
        var isOpen = false { didSet { setNeedsLayout() } }
        private let face: UIImageView
        /// À la taille de la page ouverte, réduite par sa `transform` : la
        /// photo s'y pose en plein mouvement, sans rien avoir à rattraper.
        private let real = UIView()
        private let isNewTab: Bool
        /// Ce que la miniature met au-dessus de son texte, en part de sa
        /// largeur : le nom du livre.
        private static let headerShare: CGFloat = 0.23
        private let openSize: CGSize
        private let headroom: CGFloat

        init(face image: UIImage?, background: UIColor, accent: UIColor, openSize: CGSize, headroom: CGFloat) {
            isNewTab = image == nil
            self.openSize = openSize
            self.headroom = headroom
            let light = UIImage.SymbolConfiguration(textStyle: .title1).applying(
                UIImage.SymbolConfiguration(weight: .light))
            face = UIImageView(image: image ?? UIImage(systemName: "plus", withConfiguration: light))
            face.tintColor = accent
            super.init(frame: .zero)
            backgroundColor = background
            clipsToBounds = true
            layer.cornerCurve = .continuous
            real.layer.anchorPoint = .zero
            real.bounds.size = openSize
            addSubview(face)
            addSubview(real)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        /// La vraie page paraît là où la miniature a son texte, puis les deux
        /// rejoignent ensemble la place du verset.
        func show(_ picture: UIView, firstLine: CGFloat?, in duration: TimeInterval) {
            let travel = firstLine.map { $0 - headroom } ?? 0
            picture.frame = real.bounds
            picture.transform = CGAffineTransform(translationX: 0, y: -travel)
            picture.alpha = 0
            real.addSubview(picture)
            UIView.animate(withDuration: duration, delay: 0, options: .curveEaseOut) {
                picture.alpha = 1
                picture.transform = .identity
                if firstLine != nil { self.face.transform = CGAffineTransform(translationX: 0, y: travel) }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let scale = bounds.width / max(openSize.width, 1)
            real.transform = CGAffineTransform(scaleX: scale, y: scale)
            real.center = CGPoint(x: 0, y: isOpen ? 0 : -headroom * scale)
            guard let size = face.image?.size, size.width > 0 else { return }
            if isNewTab {
                face.bounds.size = size
                face.center = CGPoint(x: bounds.midX, y: bounds.midY)
            } else {
                // Par `bounds` et `center`, que la `transform` de `show` ne
                // dérange pas.
                let height = bounds.width * size.height / size.width
                face.bounds.size = CGSize(width: bounds.width, height: height)
                // Ouverte, son texte est à `headroom` : son en-tête passe
                // au-dessus, sous la barre.
                let top = isOpen ? headroom - bounds.width * Self.headerShare : 0
                face.center = CGPoint(x: bounds.midX, y: top + height / 2)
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
