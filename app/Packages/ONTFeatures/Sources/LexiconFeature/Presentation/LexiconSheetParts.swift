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
///
/// A passage opens like a reference touched in the sheet's own text, and reads
/// like a search result: same row, `ONTPassageRow`.
struct LexiconOccurrencesSection: View {
    @Environment(LexiconModel.self) private var model
    @Environment(\.openURL) private var openURL

    let occurrences: [Occurrence]
    @Binding var bodyOnly: Bool

    private static let shownAtMost = 60

    var body: some View {
        let shown = (bodyOnly ? occurrences.filter { $0.level == .body } : occurrences).onePerVerse()

        Section {
            if shown.isEmpty {
                Text("Aucune occurrence dans le corpus rédigé à ce jour.")
                    .foregroundStyle(.secondary)
                    .font(ONTUI.ligneDeListe)
            } else {
                ForEach(Array(shown.prefix(Self.shownAtMost).enumerated()), id: \.offset) {
                    _, occurrence in
                    Button { open(occurrence) } label: {
                        ONTPassageRow(
                            book: model.book(occurrence.bookId), bookId: occurrence.bookId,
                            chapterId: occurrence.chapterId, verse: occurrence.verse,
                            isGloss: occurrence.level == .gloss,
                            excerpt: occurrence.snippet, match: occurrence.form
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.ontLigne)
                    .accessibilityHint(Text("Ouvre le passage"))
                    .accessibilityIdentifier("sheet-passage")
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

    private func open(_ occurrence: Occurrence) {
        guard
            let url = Router.crossReference(
                book: occurrence.bookId, chapter: occurrence.chapterId, verse: occurrence.verse)
        else { return }
        openURL(url)
    }
}

extension View {
    /// **Un renvoi referme la fiche d'où il part.** Le routeur referme les
    /// siennes ; celles que le Lexique présente lui-même restaient ouvertes
    /// par-dessus le passage, et le toucher semblait ne rien faire.
    func closesOnCrossReference(_ close: @escaping @MainActor () -> Void) -> some View {
        modifier(ClosesOnCrossReference(close: close))
    }
}

private struct ClosesOnCrossReference: ViewModifier {
    @Environment(\.openURL) private var openAbove
    let close: @MainActor () -> Void

    func body(content: Content) -> some View {
        content.environment(
            \.openURL,
            OpenURLAction { url in
                if url.scheme == Router.scheme, url.host == "renvoi" { close() }
                openAbove(url)
                return .handled
            }
        )
    }
}
