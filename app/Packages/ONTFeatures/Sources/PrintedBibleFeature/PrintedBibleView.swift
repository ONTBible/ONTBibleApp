import ONTDesignSystem
import SwiftUI
import simd

/// La Bible imprimée à venir, à tourner entre ses mains. Elle tourne lentement
/// d'elle-même ; un doigt la fait pivoter, deux la rapprochent, un double
/// toucher la repose. Sur le Mac, la souris et le pavé tactile font de même.
///
/// Le livre n'existe pas encore, et l'écran le dit.
public struct PrintedBibleView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var hands = BookHands()
    @State private var studio: BookStudio?
    @State private var failed = false
    @State private var isOnScreen = false

    private var spacing = ONTSpacing()

    public init() {}

    public var body: some View {
        VStack(spacing: spacing.m) {
            book
            Text("Ce livre n’existe pas encore. Voici comment il est imaginé.")
                .font(ONTUI.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            // Les mêmes côtés que le doigt, pour qui ne peut pas le glisser.
            HStack(spacing: spacing.m) {
                side(String(localized: "Face"), BookMotion.home)
                side(String(localized: "Dos"), BookMotion.spine)
                side(String(localized: "Tranche"), BookMotion.foreEdge)
            }
        }
        .padding(spacing.m)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .task {
            guard studio == nil else { return }
            do {
                studio = try await BookStudio()
            } catch is CancellationError {
                return
            } catch {
                failed = true
            }
        }
    }

    private var book: some View {
        ZStack {
            if failed {
                ContentUnavailableView("Le livre n’a pas pu être dessiné", systemImage: "book.closed")
            } else {
                BookRepresentable(hands: hands, studio: studio,
                                  isShown: isOnScreen && scenePhase != .background,
                                  reducesMotion: reduceMotion)
                    .opacity(studio == nil ? 0 : 1)
                    .accessibilityElement()
                    .accessibilityHidden(studio == nil)
                    .accessibilityLabel("Bible reliée en cuir bordeaux, tranches dorées")
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("printed-bible")
                    .accessibilityAdjustableAction { direction in
                        hands.move { $0.turnAroundItself(by: direction == .increment ? .pi / 4 : -.pi / 4) }
                    }
                if studio == nil { ProgressView().controlSize(.large) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: studio == nil)
    }

    private func side(_ name: String, _ orientation: simd_quatf) -> some View {
        Button(name) { hands.move { $0.go(to: orientation) } }
            .buttonStyle(.bordered)
            .font(ONTUI.callout)
            .disabled(studio == nil)
    }
}

/// Laisse SwiftUI bouger la Bible sans posséder la vue qui la dessine.
@MainActor
final class BookHands {
    weak var surface: BookSurface?
    func move(_ change: (inout BookMotion) -> Void) { surface?.reel.move(change) }
}

@MainActor
private struct BookRepresentable {
    let hands: BookHands
    let studio: BookStudio?
    let isShown: Bool
    let reducesMotion: Bool

    final class Coordinator { var presented: BookStudio? }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func makeSurface() -> BookSurface {
        let surface = BookSurface(frame: .zero)
        hands.surface = surface
        return surface
    }

    private func update(_ surface: BookSurface, _ coordinator: Coordinator) {
        let reel = surface.reel
        if reel.reducesMotion != reducesMotion { reel.reducesMotion = reducesMotion }
        if reel.isShown != isShown { reel.isShown = isShown }
        if let studio, coordinator.presented !== studio {
            coordinator.presented = studio
            reel.present(studio)
        }
    }
}

#if canImport(UIKit)
extension BookRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> BookSurface { makeSurface() }

    func updateUIView(_ surface: BookSurface, context: Context) { update(surface, context.coordinator) }

    static func dismantleUIView(_ surface: BookSurface, coordinator: Coordinator) {
        surface.reel.isShown = false
    }
}
#else
extension BookRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> BookSurface { makeSurface() }

    func updateNSView(_ surface: BookSurface, context: Context) { update(surface, context.coordinator) }

    static func dismantleNSView(_ surface: BookSurface, coordinator: Coordinator) {
        surface.reel.isShown = false
    }
}
#endif
