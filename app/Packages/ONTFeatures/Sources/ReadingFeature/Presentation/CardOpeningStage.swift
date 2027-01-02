#if os(iOS)
    import ONTDesignSystem
    import ONTKit
    import SwiftUI
    import UIKit

    /// **L'ouverture d'une carte de Récents, comme un onglet de Safari** : la
    /// photo de la page grandit jusqu'à l'écran pendant que la grille recule,
    /// et la vraie page y prend sa place (Gloire, 30/12/26, #1097, puis
    /// 1/01/27, #1272 et #1274).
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
        /// La vraie page paraît sur sa photo, en plein mouvement.
        static let pageFade: TimeInterval = 0.16
        /// La barre d'onglets a fini de changer d'onglet.
        private static let barSettled: TimeInterval = 0.38
        private static let refresh: TimeInterval = 0.08
        /// Le dernier fondu est entre deux images pareilles : il ne sert qu'à
        /// ce qui aurait bougé entre-temps.
        static let dissolve: TimeInterval = 0.1
        /// Au-delà, on montre la page telle qu'elle est.
        static let patience: Duration = .milliseconds(1100)

        /// - Parameters:
        ///   - content: ce que la carte emporte en grandissant.
        ///   - origin: le cadre de la vignette, dans la fenêtre ; `nil` ou hors
        ///     de l'écran, la page naît au centre.
        ///   - land: ouvre la lecture, et lui confie son arrivée.
        func open(
            _ content: OpeningContent, from origin: CGRect?, background: Color,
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
                content, background: UIColor(background), openSize: target.size)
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
                    page.show(picture, in: Self.pageFade)
                }
                // **À l'heure dite, et non à la fin du ressort** : UIKit ne le
                // déclare fini qu'une fois tout à fait immobile, et la page
                // restait figée en plein écran (film du 30/12/26).
                try? await Task.sleep(until: max(start + .seconds(Self.barSettled), .now + .seconds(Self.pageFade)))
                // Photographiée en chemin, la barre restait figée entre deux
                // onglets (film du 1/01/27).
                if let picture = photograph() { page.show(picture, in: Self.refresh) }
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

    enum OpeningContent {
        /// La photo de la page ; `nil` tant qu'elle n'a pas été prise.
        case page(PagePicture?)
        /// La carte « + », qui emporte son signe.
        case newTab(accent: UIColor)
    }

    /// La page qui grandit. Réduite, elle commence à sa première ligne ;
    /// ouverte, elle montre aussi la place de la barre.
    private final class OpeningPage: UIView {
        var isOpen = false { didSet { setNeedsLayout() } }
        /// À la taille de la page ouverte, réduite par sa `transform` : la
        /// vraie page s'y pose en plein mouvement, sans rien à rattraper.
        private let sheet = UIView()
        private let plus: UIImageView?
        private let openSize: CGSize
        private let headroomShare: CGFloat

        init(_ content: OpeningContent, background: UIColor, openSize: CGSize) {
            self.openSize = openSize
            switch content {
            case .page(let picture):
                plus = nil
                headroomShare = picture?.headroomShare ?? 0
                if let image = picture?.image, image.size.width > 0 {
                    let photo = UIImageView(image: image)
                    photo.frame.size = CGSize(
                        width: openSize.width, height: openSize.width * image.size.height / image.size.width)
                    sheet.addSubview(photo)
                }
            case .newTab(let accent):
                let light = UIImage.SymbolConfiguration(textStyle: .title1).applying(
                    UIImage.SymbolConfiguration(weight: .light))
                let sign = UIImageView(image: UIImage(systemName: "plus", withConfiguration: light))
                sign.tintColor = accent
                plus = sign
                headroomShare = 0
            }
            super.init(frame: .zero)
            backgroundColor = background
            clipsToBounds = true
            layer.cornerCurve = .continuous
            sheet.layer.anchorPoint = .zero
            sheet.bounds.size = openSize
            if let plus { addSubview(plus) }
            addSubview(sheet)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(_ picture: UIView, in duration: TimeInterval) {
            picture.frame = sheet.bounds
            picture.alpha = 0
            sheet.addSubview(picture)
            UIView.animate(withDuration: duration, delay: 0, options: .curveEaseOut) { picture.alpha = 1 }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let scale = bounds.width / max(openSize.width, 1)
            sheet.transform = CGAffineTransform(scaleX: scale, y: scale)
            sheet.center = CGPoint(x: 0, y: isOpen ? 0 : -headroomShare * bounds.width)
            plus?.sizeToFit()
            plus?.center = CGPoint(x: bounds.midX, y: bounds.midY)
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
