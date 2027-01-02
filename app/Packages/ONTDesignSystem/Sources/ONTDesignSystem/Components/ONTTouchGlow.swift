import SwiftUI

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
