import ONTDesignSystem
import SwiftUI

#if os(iOS)
/// **Le champ « Rechercher dans les onglets » de Safari** (#629).
///
/// Relevé image par image sur la vidéo de Gloire du 11 décembre 2026 (19 h 07) :
/// la loupe touchée, la grille se floute et la barre des groupes cède la place,
/// d'une image à l'autre, à ce champ et à un rond ✕ ; le champ monte alors posé
/// sur le clavier. ✕ fait le chemin inverse.
///
/// Il occupe la place de la barre des groupes dans le `safeAreaInset` du bas :
/// c'est ce qui le fait monter avec le clavier, sans rien calculer.
struct TabSearchBar: View {
    @Binding var query: String
    var isFocused: FocusState<Bool>.Binding
    let close: () -> Void

    @Environment(\.ontTheme) private var theme
    private var spacing = ONTSpacing()

    init(query: Binding<String>, isFocused: FocusState<Bool>.Binding, close: @escaping () -> Void) {
        _query = query
        self.isFocused = isFocused
        self.close = close
    }

    var body: some View {
        HStack(spacing: spacing.s) {
            HStack(spacing: spacing.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Rechercher dans les lectures", text: $query)
                    .focused(isFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.ontPresse)
                    .accessibilityLabel(Text("Effacer"))
                }
            }
            .font(.body)
            .padding(.horizontal, spacing.l)
            .frame(height: GroupSwitcherMetrics.buttonDiameter)
            .modifier(GlassShape(shape: Capsule(), isInteractive: true))

            // Le ✕ de Safari : un rond de verre, sa croix du blanc du texte —
            // pas de l'accent, ce n'est pas une action de l'app.
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(ONTUI.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: GroupSwitcherMetrics.buttonDiameter, height: GroupSwitcherMetrics.buttonDiameter)
                    .contentShape(Circle())
            }
            .buttonStyle(.ontPresse)
            .modifier(GlassShape(shape: Circle(), isInteractive: true))
            .accessibilityLabel(Text("Annuler"))
            .accessibilityIdentifier("tab-search-close")
        }
        .padding(.horizontal, spacing.l)
        .padding(.bottom, spacing.s)
    }
}
#endif
