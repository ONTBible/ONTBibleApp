import ONTKit
import SwiftUI

/// A table met in running prose: one block, one group of lines per row.
///
/// The first cell names the row; each other cell is an answer, with its column
/// header as a quiet label on its left. Chosen by Gloire on mock-ups on
/// 1 January 2027, over one card per row and over a true grid, whose columns
/// became too narrow on a phone.
///
/// The labels were already meant to be small and grey, but `.font()` on a
/// composed `Text` paints nothing: the style has to go through `fond:`.
struct ProseTable: View {
    @Environment(\.ontTheme) private var theme

    let headers: [[Inline]]
    let rows: [[[Inline]]]
    /// On a page, the table sits on its own surface. In an entry, the form
    /// section is already one.
    let onSurface: Bool

    private var size: CGFloat { theme.type.size }

    var body: some View {
        if onSurface {
            content
                .padding(16)
                .background(theme.surface, in: .rect(cornerRadius: ONTRadius.block, style: .continuous))
        } else {
            content
        }
    }

    /// Two columns need about sixteen times the text size in width; below that,
    /// with enlarged text, every label goes above its answer.
    private var content: some View {
        ViewThatFits(in: .horizontal) {
            rowStack(sideBySide: true)
                .frame(minWidth: size * 16, idealWidth: size * 16, maxWidth: .infinity, alignment: .leading)
            rowStack(sideBySide: false)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A list row offers too little height and cut each cell to one line (#1131).
        .fixedSize(horizontal: false, vertical: true)
    }

    private func rowStack(sideBySide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, cells in
                if index > 0 { Divider() }
                row(cells, sideBySide: sideBySide)
            }
        }
    }

    private func row(_ cells: [[Inline]], sideBySide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = cells.first {
                Text(ONTTextRenderer.compose(name, theme: theme, fond: nameStyle))
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(Array(cells.enumerated().dropFirst()), id: \.offset) { column, cell in
                if let header = label(for: column, in: cells) {
                    if sideBySide {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            labelText(header).frame(width: size * 6, alignment: .leading)
                            answer(cell)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            labelText(header)
                            answer(cell)
                        }
                    }
                } else {
                    answer(cell)
                }
            }
        }
    }

    /// With a single answer, the row reads by itself and needs no label.
    private func label(for column: Int, in cells: [[Inline]]) -> [Inline]? {
        guard cells.count > 2, headers.indices.contains(column), !headers[column].isEmpty else { return nil }
        return headers[column]
    }

    private func labelText(_ nodes: [Inline]) -> some View {
        Text(ONTTextRenderer.compose(nodes, theme: theme, fond: labelStyle))
    }

    private func answer(_ nodes: [Inline]) -> some View {
        Text(ONTTextRenderer.compose(nodes, theme: theme))
            .lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var nameStyle: ONTTextStyle {
        let font = Font.custom(ONTFonts.family(theme.type.face), fixedSize: size * 1.1).weight(.semibold)
        return ONTTextStyle(font: font, color: theme.ink)
    }

    private var labelStyle: ONTTextStyle {
        let font = Font.custom(ONTFonts.family(theme.type.face), fixedSize: size * 0.76)
        return ONTTextStyle(font: font, color: ONTColors.inkSoft(theme.mode), termFont: font.italic())
    }
}
