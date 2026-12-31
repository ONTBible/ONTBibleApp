import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// **Une liste qui se photographie en entier** (#1100, Gloire, 30/12/26 : « la
/// même intégration que dans Mail.app »).
///
/// Quand on prend une capture d'écran, iOS propose « Page entière » à côté de
/// « Écran », si l'app lui rend un PDF. Une `List` ne peut pas l'écrire
/// elle-même : ses lignes hors de l'écran n'existent pas encore. Le même
/// contenu est donc remis en page une seconde fois, d'un seul tenant.
///
/// Le Mac n'a pas ce service : la liste y est une liste.
public struct ONTPrintableList<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        List { content }
            .ontFullPageScreenshot {
                #if os(iOS)
                    ONTListAsPage { content }
                #endif
            }
    }
}

extension View {
    /// Ce qu'une capture d'écran propose sous « Page entière ».
    ///
    /// `page` est mise en page d'un seul tenant : pas de pile paresseuse, qui
    /// n'écrirait que ce qui se voit.
    public func ontFullPageScreenshot(@ViewBuilder _ page: () -> some View) -> some View {
        #if os(iOS)
            modifier(FullPageScreenshot(page: page()))
        #else
            self
        #endif
    }
}

#if os(iOS)
    /// Les sections d'une liste en une seule colonne : l'en-tête de chacune, puis
    /// ses lignes dans une carte.
    struct ONTListAsPage<Content: View>: View {
        @Environment(\.ontTheme) private var theme
        private var spacing = ONTSpacing()
        private let content: Content

        init(@ViewBuilder content: () -> Content) { self.content = content() }

        var body: some View {
            VStack(alignment: .leading, spacing: spacing.xl) {
                Group(sections: content) { sections in
                    ForEach(sections) { section in
                        VStack(alignment: .leading, spacing: spacing.s) {
                            section.header
                                .padding(.horizontal, spacing.m)
                            VStack(alignment: .leading, spacing: spacing.m) {
                                ForEach(section.content) { row in
                                    row.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(spacing.l)
                            .background(theme.surface, in: .rect(cornerRadius: ONTRadius.card, style: .continuous))
                        }
                    }
                }
            }
            .foregroundStyle(theme.ink)
            .padding(spacing.l)
            .background(theme.background.overlay(theme.screenVeil))
        }
    }

    private struct FullPageScreenshot<Page: View>: ViewModifier {
        /// Une mise en page à part n'hérite de rien : elle reprend le thème et
        /// les modèles de l'écran qu'elle double.
        @Environment(\.self) private var environment
        let page: Page

        func body(content: Content) -> some View {
            content.background {
                ScreenshotSource { width in
                    FullPagePDF.data(of: page.environment(\.self, environment), width: width)
                }
                .accessibilityHidden(true)
            }
        }
    }

    /// Écrit une vue SwiftUI dans un PDF, en gardant le texte en texte.
    @MainActor
    enum FullPagePDF {
        /// Un PDF ne dépasse pas 14 400 points de côté : une fiche plus longue
        /// continue sur la page suivante.
        static let tallestPage: CGFloat = 14_400

        static func data(of view: some View, width: CGFloat) -> Data? {
            let renderer = ImageRenderer(content: view.frame(width: width).fixedSize(horizontal: false, vertical: true))
            var output: Data?
            renderer.render { size, draw in
                let bytes = NSMutableData()
                guard size.height > 0, let consumer = CGDataConsumer(data: bytes),
                    let context = CGContext(consumer: consumer, mediaBox: nil, nil)
                else { return }
                var top = size.height
                while top > 0 {
                    let height = pageHeight(from: top, width: size.width, draw: draw)
                    var box = CGRect(x: 0, y: 0, width: size.width, height: height)
                    context.beginPage(mediaBox: &box)
                    // Le PDF compte depuis le bas : la première page montre le
                    // haut de la vue.
                    context.translateBy(x: 0, y: height - top)
                    draw(context)
                    context.endPage()
                    top -= height
                }
                context.closePDF()
                output = bytes as Data
            }
            return output
        }

        /// La hauteur d'une page qui commence à `top`, compté depuis le bas de
        /// la vue. Quand il en faut plusieurs, la coupure tombe au milieu du
        /// plus grand blanc proche de la limite, jamais dans une ligne : dans un
        /// blanc, toutes les rangées de pixels se répètent.
        private static func pageHeight(
            from top: CGFloat, width: CGFloat, draw: (CGContext) -> Void
        ) -> CGFloat {
            guard top > tallestPage else { return top }
            let searched = 240
            guard
                let bitmap = CGContext(
                    data: nil, width: Int(width), height: searched, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return tallestPage }
            bitmap.translateBy(x: 0, y: tallestPage - top)
            draw(bitmap)
            guard let pixels = bitmap.data else { return tallestPage }
            var gap = 0..<0
            var start = 0
            for row in 1...searched {
                let above = pixels + (row - 1) * bitmap.bytesPerRow
                if row < searched, memcmp(above, above + bitmap.bytesPerRow, Int(width) * 4) == 0 { continue }
                if row - start > gap.count { gap = start..<row }
                start = row
            }
            let fromTopOfSearch = CGFloat(gap.lowerBound + gap.upperBound) / 2
            return tallestPage - CGFloat(searched) + fromTopOfSearch
        }
    }

    /// Dit à la fenêtre ce que l'écran sait imprimer, tant qu'il est montré.
    private struct ScreenshotSource: UIViewRepresentable {
        let makePDF: (CGFloat) -> Data?

        func makeUIView(context: Context) -> SourceView {
            let view = SourceView()
            view.isUserInteractionEnabled = false
            view.makePDF = makePDF
            return view
        }

        func updateUIView(_ view: SourceView, context: Context) { view.makePDF = makePDF }

        final class SourceView: UIView {
            var makePDF: (CGFloat) -> Data? = { _ in nil }
            private weak var service: SceneScreenshots?

            override func didMoveToWindow() {
                super.didMoveToWindow()
                service?.remove(self)
                service = window?.windowScene.map(SceneScreenshots.of)
                service?.add(self)
            }
        }
    }

    /// **Un seul interlocuteur par fenêtre** : le système n'en accepte pas
    /// davantage. Une fiche ouverte par-dessus une autre passe devant, et rend
    /// la place en se fermant.
    @MainActor
    private final class SceneScreenshots: NSObject, UIScreenshotServiceDelegate {
        private static let perScene = NSMapTable<UIWindowScene, SceneScreenshots>.weakToStrongObjects()

        private struct Source { weak var view: ScreenshotSource.SourceView? }
        private var sources: [Source] = []

        static func of(_ scene: UIWindowScene) -> SceneScreenshots {
            if let known = perScene.object(forKey: scene) { return known }
            let created = SceneScreenshots()
            perScene.setObject(created, forKey: scene)
            // Le système ne le retient pas : la table le fait.
            scene.screenshotService?.delegate = created
            return created
        }

        func add(_ view: ScreenshotSource.SourceView) { sources.append(Source(view: view)) }
        func remove(_ view: ScreenshotSource.SourceView) {
            sources.removeAll { $0.view == nil || $0.view === view }
        }

        func screenshotService(
            _ screenshotService: UIScreenshotService,
            generatePDFRepresentationWithCompletion completionHandler: @escaping (Data?, Int, CGRect) -> Void
        ) {
            let shown = sources.last { $0.view?.window != nil }?.view
            completionHandler(shown.flatMap { $0.makePDF($0.bounds.width) }, 0, .zero)
        }
    }
#endif
