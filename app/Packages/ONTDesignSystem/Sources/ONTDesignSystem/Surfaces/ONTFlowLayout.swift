import SwiftUI

/// Un flot : on pose côte à côte tant qu'il y a la place, puis on descend.
public struct ONTFlowLayout: Layout {
    private let spacing: CGFloat
    private let lineSpacing: CGFloat

    public init(spacing: CGFloat, lineSpacing: CGFloat) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let lines = split(subviews, width: width)
        let height = lines.reduce(CGFloat.zero) { total, line in
            total + line.height + (total > 0 ? lineSpacing : 0)
        }
        return CGSize(width: width == .infinity ? lines.map(\.width).max() ?? 0 : width,
                      height: height)
    }

    public func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let lines = split(subviews, width: bounds.width)
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX
            for i in line.indices {
                let size = measure(subviews[i], width: bounds.width)
                subviews[i].place(
                    at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    /// **Un mot n'est jamais plus large que la ligne.** À sa taille idéale
    /// tant qu'il tient ; au-delà, on lui propose la ligne entière et il se
    /// réduit (`minimumScaleFactor`). En AX3, un seul mot dépassait l'écran
    /// et la pastille sortait du cadre.
    private func measure(_ view: LayoutSubview, width: CGFloat) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        guard ideal.width > width, width.isFinite else { return ideal }
        return view.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func split(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var lines: [Line] = []
        var current = Line()
        for i in subviews.indices {
            let size = measure(subviews[i], width: width)
            let added = current.indices.isEmpty ? size.width : size.width + spacing
            // **Une ligne au moins un mot**, même trop large : sinon un mot plus
            // long que la colonne ferait boucler sans jamais être posé.
            if !current.indices.isEmpty, current.width + added > width {
                lines.append(current)
                current = Line()
            }
            current.indices.append(i)
            current.width += current.indices.count == 1 ? size.width : added
            current.height = max(current.height, size.height)
        }
        if !current.indices.isEmpty { lines.append(current) }
        return lines
    }
}
