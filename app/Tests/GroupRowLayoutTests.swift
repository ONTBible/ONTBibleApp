import CoreGraphics
import Testing

@testable import ReadingFeature

/// La barre des groupes de Récents, au repos (#1095, #1096).
///
/// Les largeurs sont celles de la capture de Gloire du 30/12/26 : « Recents »,
/// « Verification », « L », dans une capsule de 200 points.
struct GroupRowLayoutTests {
    private func layout(_ widths: [CGFloat], selected: Int, maxWidth: CGFloat = 200) -> GroupRowLayout {
        GroupRowLayout(
            nameWidths: widths, selected: selected, margin: 16, idealGap: 32, pillOverhang: 12,
            maxWidth: maxWidth, minWidth: 96)
    }

    /// Le bord gauche et le bord droit d'un nom, dans la capsule.
    private func span(_ layout: GroupRowLayout, _ index: Int) -> ClosedRange<CGFloat> {
        let center = layout.centers[index] + layout.restingOffset(in: layout.capsuleWidth)
        let half = layout.nameWidths[index] / 2
        return (center - half)...(center + half)
    }

    @Test("la pastille reste dans la capsule, quel que soit le groupe choisi", arguments: [
        [72.0], [72, 110], [72, 110, 12], [12, 12, 12, 12], [72, 110, 90, 60, 12],
        // « Lectures du matin et du soir » et les deux autres noms longs qui
        // recouvraient le `+` et le `✓` au simulateur, le 30/12/26.
        [262], [72, 262], [262, 72], [72, 262, 271, 255], [400, 400, 400],
    ])
    func pillStaysInside(widths: [CGFloat]) {
        for selected in widths.indices {
            let row = layout(widths, selected: selected)
            let name = span(row, selected)
            #expect(name.lowerBound - row.pillOverhang >= 0)
            #expect(name.upperBound + row.pillOverhang <= row.capsuleWidth)
        }
    }

    @Test("un nom long laisse voir ses deux voisins, au-delà du fondu")
    func neighboursShowBesideALongName() {
        let row = layout([72, 110, 60], selected: 1)
        #expect(span(row, 0).upperBound > GroupRowLayout.restingFade)
        #expect(span(row, 2).lowerBound < row.capsuleWidth - GroupRowLayout.restingFade)
    }

    @Test("un nom plus large que la capsule se coupe, et ses voisins se voient")
    func anOverlongNameIsCut() {
        let row = layout([72, 262, 60], selected: 1)
        #expect(row.nameWidths[1] == row.longestName)
        #expect(row.nameWidths[1] < 262)
        #expect(span(row, 0).upperBound > GroupRowLayout.restingFade)
        #expect(span(row, 2).lowerBound < row.capsuleWidth - GroupRowLayout.restingFade)
    }

    @Test("rien ne se coupe avant que la barre ait mesuré sa largeur")
    func nothingIsCutBeforeTheBarIsMeasured() {
        #expect(layout([262], selected: 0, maxWidth: 0).nameWidths == [262])
    }

    @Test("le premier groupe laisse voir le deuxième, et le début du troisième")
    func firstGroupHintsAtTheOthers() {
        let row = layout([30, 40, 60], selected: 0)
        #expect(span(row, 1).upperBound < row.capsuleWidth)
        #expect(span(row, 2).lowerBound < row.capsuleWidth - GroupRowLayout.restingFade)
    }

    @Test("des noms courts gardent l'intervalle de Safari")
    func shortNamesKeepTheIdealGap() {
        #expect(layout([30, 40], selected: 0).gap == 32)
    }
}
