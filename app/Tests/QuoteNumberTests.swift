import ONTDesignSystem
import ONTKit
import Testing

/// Le numéro d'une citation touche sa première ligne visible.
///
/// Gloire, le 10 décembre 2026, devant une citation numérotée : « je veux que
/// le numéro de verset soit à côté, pas loin comme il l'est ». La citation
/// s'ouvre sur une ligne d'hébreu ; niveau 3 éteint, l'hébreu part et ses deux
/// retours restaient, laissant « 63 » seul au-dessus d'une ligne vide.
struct QuoteNumberTests {
    /// Une citation numérotée qui s'ouvre sur sa ligne d'hébreu.
    private let verset = Verse(
        n: 63,
        nodes: [
            .hebrew("בְּרֵאשִׁית"), .lineBreak, .lineBreak,
            .text("« Au commencement »"), .lineBreak, .lineBreak,
            .text("— Genèse 1:1"),
        ])

    private func rendered(levelThree: Bool) -> String {
        var reglages = ReadingPreferences.default
        reglages.showLevel3 = levelThree
        return String(
            ONTTextRenderer.compose(verse: verset, theme: ONTTheme(preferences: reglages))
                .characters)
    }

    @Test("hébreu masqué, le numéro touche la phrase française")
    func hebrewHidden() {
        #expect(rendered(levelThree: false).hasPrefix("63\u{00A0}« Au commencement »"))
    }

    @Test("hébreu affiché, le numéro touche l'hébreu, et les sauts restent entre les lignes")
    func hebrewShown() {
        let text = rendered(levelThree: true)
        // L'hébreu arrive entre deux isolants de direction, U+2068 (FSI) et
        // U+2069 (PDI) : ils l'enferment pour qu'un mot écrit de droite à
        // gauche ne déplace pas ses voisins — ici, le numéro.
        #expect(text.hasPrefix("63\u{00A0}\u{2068}בְּרֵאשִׁית\u{2069}"))
        #expect(text.contains("\n\n« Au commencement »\n\n— Genèse 1:1"))
    }

    @Test("un text ne finit pas par une ligne vide")
    func noTrailingBlankLine() {
        var reglages = ReadingPreferences.default
        reglages.showLevel3 = false
        let text = String(
            ONTTextRenderer.compose(
                [.text("fin"), .lineBreak, .hebrew("א"), .lineBreak],
                theme: ONTTheme(preferences: reglages)
            ).characters)
        #expect(text == "fin")
    }
}
