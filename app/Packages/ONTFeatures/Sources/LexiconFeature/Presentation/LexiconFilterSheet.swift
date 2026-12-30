import ONTDesignSystem
import ONTKit
import SwiftUI

/// **La feuille de filtre du Lexique.**
///
/// Des pastilles, et non une rangée par choix : trente rangées demandaient de
/// faire défiler avant de savoir ce qu'on pouvait choisir (Gloire, 30/12/26).
/// Chacune dit combien de fiches elle montrerait avec les autres choix, et le
/// bouton du bas, toujours à portée de pouce, combien il en reste.
struct LexiconFilterSheet: View {
    @Environment(\.ontTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale
    private let spacing = ONTSpacing()

    @Binding private var filter: LexiconFilter
    /// Ce que la feuille montre. Sur le Mac, la carte est redessinée depuis la
    /// racine de la fenêtre : une liaison seule y restait figée (#1148).
    @State private var draft: LexiconFilter
    private let search: String
    private let model: LexiconModel
    private let close: () -> Void

    init(
        filter: Binding<LexiconFilter>, search: String, model: LexiconModel,
        close: @escaping () -> Void
    ) {
        _filter = filter
        _draft = State(initialValue: filter.wrappedValue)
        self.search = search
        self.model = model
        self.close = close
    }

    var body: some View {
        let counts = model.counts(draft, search: search)
        let content = ScrollView {
            VStack(alignment: .leading, spacing: spacing.l) {
                group(String(localized: "Langue")) {
                    ForEach(LexiconModel.LanguageChoice.allCases.filter { $0 != .all }, id: \.self) { language in
                        chip(language.label, count: counts[language], chosen: draft.language == language) {
                            $0.toggle(language)
                        }
                    }
                }
                ForEach(LexiconModel.Scope.Family.allCases, id: \.self) { family in
                    group(family.label) {
                        ForEach(model.availableScopes.filter { $0.family == family }, id: \.self) { scope in
                            chip(scope.label, count: counts[scope], chosen: draft.scope == scope) {
                                $0.toggle(scope)
                            }
                        }
                    }
                }
                if !model.availableThemes.isEmpty, !draft.scope.showsOnlyNames {
                    group(String(localized: "Thème des mots")) {
                        ForEach(model.availableThemes, id: \.self) { wordTheme in
                            chip(
                                FicheLanguageLabel.theme(wordTheme), count: counts[wordTheme],
                                chosen: draft.theme == wordTheme
                            ) {
                                $0.toggle(wordTheme)
                            }
                        }
                    }
                }
            }
            .padding(spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) { showResults(counts.shown) }
        .background(ONTColors.background(theme.mode))
        .onChange(of: draft) { _, draft in filter = draft }

        #if os(iOS)
            NavigationStack {
                content
                    .navigationTitle("Filtre")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { reset }
                        ToolbarItem(placement: .confirmationAction) { Button("Fermer", action: close) }
                    }
            }
        #else
            content
                .overlay(alignment: .topTrailing) { reset.padding(spacing.m) }
        #endif
    }

    private var reset: some View {
        Button("Réinitialiser") { change { $0 = LexiconFilter() } }
            .disabled(!draft.isActive)
            .accessibilityIdentifier("reset-lexicon-filter")
    }

    private func group(_ title: String, @ViewBuilder chips: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: spacing.s) {
            Text(title)
                .font(ONTUI.enteteDeListe)
                .foregroundStyle(ONTColors.inkSoft(theme.mode))
                .accessibilityAddTraits(.isHeader)
            let layout =
                textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing.s))
                : AnyLayout(ONTFlowLayout(spacing: spacing.s, lineSpacing: spacing.s))
            layout { chips() }
        }
    }

    private func change(_ edit: (inout LexiconFilter) -> Void) {
        ONTHaptique.cran()
        var next = draft
        edit(&next)
        ONTMouvement.avec(reduceMotion, ONTMouvement.ressort) { draft = next }
    }

    private func chip(
        _ label: String, count: Int, chosen: Bool, choose: @escaping (inout LexiconFilter) -> Void
    ) -> some View {
        let ink = chosen ? ONTColors.onBrand(theme.mode) : ONTColors.ink(theme.mode)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { change(choose) } label: {
            // La coche, et pas la seule couleur : le choix se voit aussi quand
            // les teintes se distinguent mal.
            let tick = Image(systemName: "checkmark").fontWeight(.semibold)
            let name = Text(label).fontWeight(chosen ? .semibold : .regular)
                .shrinksRatherThanBreakingWords(in: label)
            let number = Text(count, format: .number.locale(locale))
                .monospacedDigit()
                .foregroundStyle(chosen ? ink : ONTColors.inkSoft(theme.mode))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            Group {
                // En très gros texte, un nom et son nombre côte à côte se
                // coupaient l'un l'autre : « Verbe / s », « 187 / 1 ».
                if textSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        HStack(spacing: spacing.s) {
                            if chosen { tick }
                            number
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: spacing.s) {
                        if chosen { tick }
                        name
                        number
                    }
                }
            }
            .font(ONTUI.body)
            .foregroundStyle(ink)
            .padding(.horizontal, spacing.m)
            .padding(.vertical, spacing.s)
            .frame(minHeight: 44)
            .background(shape.fill(chosen ? ONTColors.brandInk(theme.mode) : ONTColors.surface(theme.mode)))
            .overlay(shape.strokeBorder(chosen ? .clear : ONTColors.separator(theme.mode)))
            .contentShape(shape)
        }
        .buttonStyle(.ontPresse)
        // Un choix pris se rend toujours, même s'il ne donne rien.
        .disabled(count == 0 && !chosen)
        .opacity(count == 0 && !chosen ? 0.6 : 1)
        .accessibilityLabel(label)
        .accessibilityValue(Text("\(count) fiches"))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func showResults(_ count: Int) -> some View {
        Button(action: close) {
            Group {
                if count > 0 {
                    // La même locale que les pastilles : « 1.871 » s'écrivait
                    // sous « 1 871 ».
                    Text(String(localized: "Voir \(count) fiches", locale: locale))
                } else {
                    Text("Aucun mot avec ces filtres")
                }
            }
            .font(ONTUI.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(ONTColors.onBrand(theme.mode))
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, spacing.m)
            .background(
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(ONTColors.brandInk(theme.mode)))
            .contentShape(.rect)
        }
        .buttonStyle(.ontPresse)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.5 : 1)
        .padding(.horizontal, spacing.m)
        .padding(.vertical, spacing.s)
        .background(ONTColors.background(theme.mode))
        .accessibilityIdentifier("show-filtered-entries")
    }
}
