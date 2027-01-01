import ONTDesignSystem
import ONTKit
import ReadingFeature
import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// **L'allure et la langue de l'app**, entre « Notifications » et « Lecture »
/// (#1099, note de Gloire du 30 décembre 2026).
///
/// La langue ne se choisit pas ici : iOS la tient, app par app, dans l'écran
/// de l'app de Réglages. La rangée dit la langue courante et ouvre cet écran.
/// Sur le Mac, rien n'ouvre directement ce réglage-là : pas de rangée, plutôt
/// qu'une rangée qui mène ailleurs.
struct InterfaceSection: View {
    @Environment(ReadingModel.self) private var reading
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var reading = reading
        Section(header: Text("Interface").font(ONTUI.enteteDeListe)) {
            ThemeRow(selection: $reading.preferences.theme, systemImage: "circle.lefthalf.filled")
                .ontCarteDeLigne()
            #if os(iOS)
                Button {
                    guard let settings = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(settings)
                } label: {
                    LabeledContent {
                        HStack(spacing: 8) {
                            Text(verbatim: InterfaceLanguage.currentName())
                            Image(systemName: "arrow.up.forward")
                                .font(ONTUI.footnote.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    } label: {
                        Label("Langue", systemImage: "globe")
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.ontLigne)
                .accessibilityHint("Ouvre les réglages de l'app dans Réglages")
                .ontCarteDeLigne()
            #endif
        }
    }
}

/// La langue dans laquelle l'app s'affiche, écrite dans cette langue —
/// « Français », « 日本語 » —, comme dans Réglages.
public enum InterfaceLanguage {
    public static func currentName(localizations: [String] = Bundle.main.preferredLocalizations) -> String {
        let code = localizations.first ?? "fr"  // ne se traduit pas : code de langue
        let locale = Locale(identifier: code)
        let name = locale.localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased(with: locale) + name.dropFirst()
    }
}
