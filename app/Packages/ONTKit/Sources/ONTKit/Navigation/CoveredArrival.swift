import Foundation

/// **Une page qui s'ouvre sous ce qui la cache** — une carte de Récents qui
/// grandit (#1272). La page dit quand elle est posée sur son verset ; ce qui
/// la cache attend ce mot avant de la montrer, et dit quand elle se voit.
///
/// Sans lui, la carte se retirait à heure fixe, et le lecteur voyait la page
/// chercher encore son verset.
@MainActor
public final class CoveredArrival {
    private var isSettled = false
    /// La hauteur où se lit la place retrouvée, en points depuis le haut de la
    /// page ; `nil` quand la page est à son début.
    public private(set) var focus: Double?
    private var isRevealed = false

    public init() {}

    public func settled(focus: Double? = nil) {
        self.focus = focus
        isSettled = true
    }
    public func revealed() { isRevealed = true }

    /// Rend la main quand la page est posée, ou à l'échéance si elle ne le dit
    /// pas.
    public func untilSettled(by deadline: ContinuousClock.Instant) async {
        while !isSettled, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(8))
        }
    }

    public func untilRevealed() async {
        while !isRevealed, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
}
