import ONTDesignSystem
import ONTKit
import SwiftUI

// Les pièces communes aux deux fiches du lexique — un intraduisible, un Shem.
//
// Elles vivaient dans `TermSheet` seule, et la fiche d'un Shem n'en avait
// aucune : ni l'hébreu en tête, ni les repères, ni les passages (Gloire,
// 23 décembre 2026 : « toujours pas l'hébreu en haut pour les autres »). Les
// extraire plutôt que les recopier : deux copies d'un en-tête divergent au
// premier réglage, et c'est exactement ce qui était arrivé.

/// The top of a lexicon sheet: the Hebrew word, then its transliterated title.
struct LexiconSheetHeader<Details: View>: View {
    @Environment(\.ontTheme) private var theme

    let hebrew: String?
    let title: String
    let titleColor: Color
    /// L'écriture de `hebrew` — le grec d'une fiche du lexique grec s'y pose
    /// aussi, dans sa fonte.
    var script: SourceLanguage = .hebrew
    /// Les noms grecs d'un Shem, sous sa forme hébraïque : « les deux formes
    /// se montrent » (#1063).
    var greekForms: [String] = []
    var slavonicForms: [String] = []
    @ViewBuilder let details: Details

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let hebrew {
                Text(hebrew)
                    .font(OriginalScriptFont.font(script, size: 40, theme: theme))
                    .shrinksRatherThanBreakingWords(in: hebrew)
            }
            originalScript(greekForms, in: .greek)
            originalScript(slavonicForms, in: .slavonic)
            Text(UnbrokenTranscription.display(title))
                .font(ONTUI.hebreu(.ecran(26)))
                .foregroundStyle(titleColor)
            details
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func originalScript(_ spellings: [String], in language: SourceLanguage) -> some View {
        if !spellings.isEmpty {
            let line = spellings.joined(separator: " · ")
            Text(line)
                .font(OriginalScriptFont.font(language, size: hebrew == nil ? 40 : 24, theme: theme))
                .shrinksRatherThanBreakingWords(in: line)
        }
    }
}

extension View {
    /// Une ligne par mot au plus : couper un mot en demanderait une de plus, et
    /// le texte rétrécit donc à la place.
    func shrinksRatherThanBreakingWords(in text: String) -> some View {
        lineLimit(max(1, text.split(separator: " ").count))
            .minimumScaleFactor(0.4)
    }
}

/// Counts and forms. A count the corpus did not measure is left out, rather
/// than shown as zero.
struct LexiconLandmarksSection: View {
    let firstUse: String?
    let bodyCount: Int?
    let glossCount: Int?
    let forms: [String]

    private var isEmpty: Bool {
        firstUse == nil && bodyCount == nil && glossCount == nil && forms.count < 2
    }

    var body: some View {
        if !isEmpty {
            Section(header: Text("Repères").font(ONTUI.enteteDeListe)) {
                if let firstUse {
                    LabeledContent("Premier emploi", value: firstUse)
                }
                if let bodyCount {
                    LabeledContent("Dans le corps", value: "\(bodyCount)")
                }
                if let glossCount {
                    LabeledContent("Dans les gloses", value: "\(glossCount)")
                }
                if forms.count > 1 {
                    LabeledContent("Formes") {
                        // Des formes translittérées : Literata italique.
                        Text(forms.joined(separator: " · "))
                            .multilineTextAlignment(.trailing)
                            .font(ONTUI.hebreu(.ligne))
                    }
                }
            }
            .ontRow()
        }
    }
}

/// Where a word or a name appears, with the body/all switch.
struct LexiconOccurrencesSection: View {
    @Environment(\.ontTheme) private var theme

    let occurrences: [Occurrence]
    @Binding var bodyOnly: Bool

    private static let shownAtMost = 60

    var body: some View {
        let shown = bodyOnly ? occurrences.filter { $0.level == .body } : occurrences

        Section {
            if shown.isEmpty {
                Text("Aucune occurrence dans le corpus rédigé à ce jour.")
                    .foregroundStyle(.secondary)
                    .font(ONTUI.ligneDeListe)
            } else {
                ForEach(Array(shown.prefix(Self.shownAtMost).enumerated()), id: \.offset) {
                    _, occurrence in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Self.reference(occurrence))
                                .font(ONTUI.caption.monospaced())
                                .foregroundStyle(ONTColors.accent(theme.mode))
                            if occurrence.level == .gloss {
                                Text("glose")
                                    .font(ONTUI.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Text(occurrence.snippet)
                            .font(ONTUI.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                if shown.count > Self.shownAtMost {
                    Text("… et \(shown.count - Self.shownAtMost) autres")
                        .font(ONTUI.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        } header: {
            // « Où ce mot est dans le texte » et « où on l'explique » sont deux
            // questions différentes — la fiche doit pouvoir poser l'une sans
            // l'autre.
            ONTSegments(
                selection: $bodyOnly,
                segments: [(true, String(localized: "Dans le texte")), (false, String(localized: "Tout"))]
            )
            .ontSegmentsDeListe()
        }
        .ontRow()
    }

    static func reference(_ occurrence: Occurrence) -> String {
        let unit = occurrence.chapterId
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: " 0 intro", with: " — intro")
        guard let verse = occurrence.verse else { return unit }
        return ReferenceStyle.chapterVerse(unit, "\(verse)")
    }
}
