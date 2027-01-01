#if os(iOS)
    import SwiftUI

    /// **Ce qui se presse répond comme une matière** : il cède sous le doigt,
    /// s'éclaire là où on le touche, et revient en dépassant un peu.
    ///
    /// Les réglages viennent de la barre des groupes, que Gloire a jugée bonne
    /// le 1/01/27 : même un toucher bref va jusqu'au bout de son mouvement,
    /// sans quoi on ne le voit pas.
    ///
    /// **Le mouvement part du contact, la lumière de la certitude.** Dans une
    /// liste, le système attend un dixième de seconde avant de dire
    /// `isPressed`, le temps de savoir si l'on défile : Gloire sentait cette
    /// attente. On cède donc tout de suite, quitte à relâcher si le doigt se
    /// met à glisser, et l'on n'éclaire que ce qui est vraiment pressé.
    struct ONTFluidPress<Label: View>: View {
        let label: Label
        let isPressed: Bool
        let pressedScale: CGFloat

        @Environment(\.accessibilityReduceMotion) private var reducesMotion
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.colorScheme) private var colorScheme
        @State private var isSunk = false
        @State private var isLit = false
        @State private var isFingerDown = false
        @State private var pressedAt = Date.distantPast
        @State private var touchPoint: CGPoint?
        @State private var size = CGSize.zero

        private let shortestPress: TimeInterval = 0.13

        var body: some View {
            label
                // Deux fois : derrière, pour un texte nu ; dessus, pour une
                // surface pleine, qui la cacherait.
                .background { glow }
                .overlay { glow.mask { label } }
                .scaleEffect(isSunk && !reducesMotion ? pressedScale : 1)
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .gesture(ONTTouchDown(in: .view, yieldsToScrolling: true, fingerMoved))
                .onChange(of: isPressed) { _, pressed in
                    if pressed {
                        sink()
                        isLit = true
                    } else if !isFingerDown {
                        rise()
                    }
                }
        }

        private var glow: some View {
            // À peine une lueur : plus forte, elle volait la vedette au texte
            // (Gloire, 1/01/27). Et sur un fond clair, l'encre salit au lieu
            // d'éclairer.
            ONTTouchGlow(
                isLit: isLit, radius: min(max(size.width, size.height, 44), 120),
                intensity: colorScheme == .dark ? 0.28 : 0.2)
                .position(glowCenter)
        }

        private var glowCenter: CGPoint {
            touchPoint ?? CGPoint(x: size.width / 2, y: size.height / 2)
        }

        private func fingerMoved(isDown: Bool, to location: CGPoint) {
            isFingerDown = isDown
            guard isEnabled else { return }
            if isDown {
                touchPoint = location
                pressedAt = .now
                sink()
                if reducesMotion { isLit = true }
            } else if let start = touchPoint,
                hypot(location.x - start.x, location.y - start.y) <= ONTTouchDown.Observer.slop {
                isLit = true
                rise()
            } else if !isPressed {
                letGo()
            }
        }

        private func sink() {
            guard !isSunk else { return }
            withAnimation(.easeOut(duration: 0.1)) { isSunk = true }
        }

        private func rise() {
            let press = pressedAt
            let remaining = shortestPress - Date.now.timeIntervalSince(press)
            Task { @MainActor in
                if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
                guard press == pressedAt else { return }
                isLit = false
                withAnimation(.spring(duration: 0.4, bounce: 0.5)) { isSunk = false }
            }
        }

        /// Il voulait défiler : on s'efface, sans rebond.
        private func letGo() {
            isLit = false
            withAnimation(.easeOut(duration: 0.15)) { isSunk = false }
        }
    }

    /// La lueur du doigt, à l'encre d'accent du thème.
    public struct ONTTouchGlow: View {
        let isLit: Bool
        let radius: CGFloat
        let intensity: Double

        @Environment(\.ontTheme) private var theme

        public init(isLit: Bool, radius: CGFloat, intensity: Double = 1) {
            self.isLit = isLit
            self.radius = radius
            self.intensity = intensity
        }

        public var body: some View {
            let accent = ONTColors.accent(theme.mode)
            RadialGradient(
                colors: [accent.opacity(0.6), accent.opacity(0.22), .clear], center: .center,
                startRadius: 0, endRadius: radius
            )
            .frame(width: radius * 2, height: radius * 2)
            .scaleEffect(isLit ? 1 : 0.6)
            .opacity(isLit ? intensity : 0)
            .animation(.easeOut(duration: isLit ? 0.08 : 0.5), value: isLit)
            // Elle naît sous le doigt : sans ce bloc, l'allumage animait aussi
            // sa place, et elle arrivait de l'endroit du toucher d'avant.
            .geometryGroup()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
#endif
