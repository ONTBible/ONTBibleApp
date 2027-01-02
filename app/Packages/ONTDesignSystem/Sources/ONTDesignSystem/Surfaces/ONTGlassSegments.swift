#if os(iOS)
    import SwiftUI
    import UIKit

    /// **Le sélecteur d'Apple Music** (vidéo de Gloire, 1/01/27) : une capsule
    /// de verre, et le choix retenu qui devient une bulle claire pendant qu'il
    /// glisse ou qu'on le traîne du doigt.
    ///
    /// Cette bulle n'existe que dans le vrai contrôle d'UIKit : la refaire
    /// donnerait une imitation. On lui pose seulement nos couleurs et notre
    /// fonte. `ONTSegments` reste le choix des listes, où la place manque.
    public struct ONTGlassSegments<Value: Hashable>: View {
        @Environment(\.ontTheme) private var theme
        /// 36 pt dans la vidéo, et davantage quand le texte grandit.
        @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 36
        @Binding private var selection: Value
        private let segments: [(Value, String)]

        public init(selection: Binding<Value>, segments: [(Value, String)]) {
            _selection = selection
            self.segments = segments
        }

        public var body: some View {
            SegmentedControl(
                selection: Binding {
                    segments.firstIndex { $0.0 == selection } ?? 0
                } set: {
                    selection = segments[$0].0
                },
                titles: segments.map(\.1),
                ink: UIColor(theme.ink),
                chosen: UIColor(theme.mode.isDark ? Color.black.opacity(0.55) : theme.surface)
            )
            .frame(height: height)
            .modifier(GlassCapsule())
        }
    }

    private struct GlassCapsule: ViewModifier {
        func body(content: Content) -> some View {
            if #available(iOS 26.0, *) {
                content.glassEffect(.regular.interactive(), in: .capsule)
            } else {
                content.background(.regularMaterial, in: .capsule)
            }
        }
    }

    private struct SegmentedControl: UIViewRepresentable {
        @Binding var selection: Int
        let titles: [String]
        let ink: UIColor
        let chosen: UIColor

        func makeCoordinator() -> Coordinator { Coordinator() }

        func makeUIView(context: Context) -> UISegmentedControl {
            let control = UISegmentedControl(items: titles)
            control.addTarget(
                context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
            control.setContentHuggingPriority(.defaultLow, for: .horizontal)
            control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return control
        }

        /// **N'écrit que ce qui a changé** : l'écran se rafraîchit aussi pendant
        /// que le doigt choisit, et récrire le choix ou l'habit à ce moment
        /// annulait le geste.
        func updateUIView(_ control: UISegmentedControl, context: Context) {
            let coordinator = context.coordinator
            coordinator.select = { selection = $0 }
            if coordinator.shown != selection {
                coordinator.shown = selection
                control.selectedSegmentIndex = selection
            }
            let look = Look(
                titles: titles, ink: ink, chosen: chosen, textSize: control.traitCollection.preferredContentSizeCategory)
            guard coordinator.look != look else { return }
            coordinator.look = look
            for (index, title) in titles.enumerated() { control.setTitle(title, forSegmentAt: index) }
            control.backgroundColor = .clear
            control.selectedSegmentTintColor = chosen
            let font = Self.font(for: control.traitCollection)
            for state in [UIControl.State.normal, .selected] {
                control.setTitleTextAttributes([.font: font, .foregroundColor: ink], for: state)
            }
        }

        struct Look: Equatable {
            let titles: [String]
            let ink: UIColor
            let chosen: UIColor
            let textSize: UIContentSizeCategory
        }

        /// Plafonnée : au-delà, « Corpus » et « Ḥuqqot » ne tiennent plus côte à
        /// côte sur un iPhone.
        private static func font(for traits: UITraitCollection) -> UIFont {
            let base = UIFont(name: ONTFonts.displayTransliterated, size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
            return UIFontMetrics(forTextStyle: .subheadline)
                .scaledFont(for: base, maximumPointSize: 34, compatibleWith: traits)
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
            CGSize(
                width: proposal.width ?? uiView.intrinsicContentSize.width,
                height: proposal.height ?? uiView.intrinsicContentSize.height)
        }

        @MainActor
        final class Coordinator: NSObject {
            var select: (Int) -> Void = { _ in }
            var shown: Int?
            var look: Look?

            @objc func changed(_ control: UISegmentedControl) {
                shown = control.selectedSegmentIndex
                select(control.selectedSegmentIndex)
            }
        }
    }
#endif
