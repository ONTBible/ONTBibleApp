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
        let list = List { content }
        #if os(iOS)
            return list.modifier(FullPageScreenshot(page: ONTListAsPage { content }))
        #else
            return list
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
                    let height = min(top, tallestPage)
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
