import ONTDesignSystem
import ONTKit
import Testing

/// Sans les gloses, on ne va à la ligne qu'entre deux phrases (#1101).
@MainActor
struct SentenceLineBreakTests {
    private func rendered(_ nodes: [Inline], gloss: Bool = false, levelThree: Bool = false) -> String {
        var preferences = ReadingPreferences.default
        preferences.showGloss = gloss
        preferences.showLevel3 = levelThree
        return String(ONTTextRenderer.compose(nodes, theme: ONTTheme(preferences: preferences)).characters)
    }

    /// Bə-řéʾshīth 1:27, resserré.
    private let threeLines: [Inline] = [
        .text("comme son représentant fonctionnel "),
        .translit("bə-tsalmō", hebrew: "בְּצַלְמוֹ", cible: nil),
        .text(" —"), .lineBreak,
        .text("comme représentant il l'orchestra —"), .lineBreak,
        .text("mâle et femelle "), .gloss([.text("du singulier au pluriel")]),
        .text(" il les orchestra."),
    ]

    @Test("une phrase coupée se lit d'un trait")
    func interruptedSentenceJoins() {
        #expect(
            rendered(threeLines)
                == "comme son représentant fonctionnel — comme représentant il l'orchestra — mâle et femelle il les orchestra.")
    }

    @Test("avec les gloses, les lignes du vault restent")
    func glossesKeepTheLines() {
        #expect(rendered(threeLines, gloss: true, levelThree: true).filter { $0 == "\n" }.count == 2)
    }

    @Test("une parole s'ouvre à la ligne, et une phrase finie aussi", arguments: [
        ("ʾĔlohīm formula :", "« Faisons ʾĀdām"),
        ("Qu'advienne la Lumière. »", "Et la Lumière advint"),
        ("Où es-tu ?", "Et il répondit"),
    ])
    func sentenceBoundariesStay(before: String, after: String) {
        let nodes: [Inline] = [.text(before), .lineBreak, .text(after), .gloss([.text("note")])]
        #expect(rendered(nodes) == before + "\n" + after)
    }

    @Test("un paragraphe reste un paragraphe, et l'hébreu tient sa ligne")
    func paragraphsAndHebrewStay() {
        let gloss = Inline.gloss([.text("note")])
        #expect(rendered([.text("L'un."), .lineBreak, .lineBreak, .text("L'autre"), gloss]) == "L'un.\n\nL'autre")
        #expect(rendered([.hebrew("אוֹר"), .lineBreak, .text("la lumière"), gloss], levelThree: true).contains("\n"))
    }

    /// 3:17 et 4:23 : une ligne vide coupe la phrase, ou l'écarte de sa parole.
    @Test("une ligne vide au milieu d'une phrase ne laisse pas de trou")
    func blankLineInsideASentence() {
        let gloss = Inline.gloss([.text("note")])
        #expect(
            rendered([.text("tu n'en mangeras pas —"), .lineBreak, .lineBreak, .text("frappé soit le sol"), gloss])
                == "tu n'en mangeras pas — frappé soit le sol")
        #expect(
            rendered([.text("Lèmèkh dit :"), .lineBreak, .lineBreak, .text("« Entendez »"), gloss])
                == "Lèmèkh dit :\n« Entendez »")
    }

    /// Un texte écrit en lignes, sans appareil critique, les garde.
    @Test("un texte sans annotation garde ses retours")
    func plainTextKeepsItsLines() {
        #expect(rendered([.text("un vers,"), .lineBreak, .text("puis l'autre")]) == "un vers,\npuis l'autre")
    }
}
