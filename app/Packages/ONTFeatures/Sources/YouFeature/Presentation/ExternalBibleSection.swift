import ONTDesignSystem
import ONTKit
import ReadingFeature
import SwiftUI

/// **La Bible externe** — demande de Gloire, 10 décembre 2026 : choisir
/// YouVersion ou Bible Strong, l'installer si elle manque, et ouvrir dans
/// cette app un verset que l'ONT ne porte pas encore. Éteint, rien ne change :
/// un renvoi vers un livre pas encore traduit le dit, comme avant.
struct ExternalBibleSection: View {
    @Environment(ReadingModel.self) private var reading
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    /// Les apps installées, relues à chaque retour au premier plan : on
    /// revient de l'App Store après l'avoir téléchargée.
    @State private var installed: Set<ExternalBible> = Set(ExternalBible.allCases)

    var body: some View {
        @Bindable var reading = reading
        let chosen = reading.preferences.externalBible
        Section {
            Picker(selection: $reading.preferences.externalBible) {
                Text("Aucune").tag(ExternalBible?.none)
                ForEach(ExternalBible.allCases) { bible in
                    Text(verbatim: bible.name).tag(Optional(bible))
                }
            } label: {
                Label("Application", systemImage: "books.vertical")
            }
            .ontCarteDeLigne()
            if let chosen, !installed.contains(chosen) {
                Button {
                    openURL(chosen.appStoreURL)
                } label: {
                    Label("Télécharger \(chosen.name)", systemImage: "arrow.down.app")
                }
                .ontCarteDeLigne()
            }
            Toggle(isOn: $reading.preferences.opensMissingVersesExternally) {
                Label("Ouvrir les versets absents", systemImage: "arrow.up.forward.app")
            }
            .disabled(chosen == nil)
            .ontCarteDeLigne()
        } header: {
            Text("Bible externe")
                .font(ONTUI.enteteDeListe)
        } footer: {
            Text(
                """
                    Un renvoi vers un livre que l'ONT n'a pas encore traduit \
                    s'ouvre dans cette application, en Louis Segond. Sans \
                    l'application, YouVersion s'ouvre sur son site ; Bible \
                    Strong doit être installée.
                    """
            )
                .font(ONTUI.piedDeListe)
        }
        .task { refreshInstalled() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshInstalled() }
        }
    }

    /// Ce que l'appareil a installé. Sur le Mac, on ne propose rien à
    /// télécharger : ce sont des apps d'iPad, qu'un Mac Intel ne peut pas avoir.
    private func refreshInstalled() {
        #if os(iOS)
            installed = Set(ExternalBible.allCases.filter { ExternalBibleApps.isInstalled($0) })
        #endif
    }
}
