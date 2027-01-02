import ONTDesignSystem
import ONTKit
import SwiftUI

/// Ce que l'app offre à l'écran « Super user » : l'espace ouvert, et de quoi en
/// changer. Absent là où l'app ne sait pas en changer.
public struct ReaderSpaceSwitch {
    let current: ReaderSpace
    let open: @MainActor (ReaderSpace) -> Void

    public init(current: ReaderSpace, open: @escaping @MainActor (ReaderSpace) -> Void) {
        self.current = current
        self.open = open
    }
}

extension EnvironmentValues {
    @Entry public var ontReaderSpaceSwitch: ReaderSpaceSwitch?
}

#if DEBUG
    /// **Tout ce que les testeurs et le public n'ont pas** (#1353). En français
    /// seul : l'écran ne sort pas des versions installées depuis le Mac.
    struct SuperUserScreen: View {
        @Environment(\.ontReaderSpaceSwitch) private var spaceSwitch

        var body: some View {
            Form {
                if let spaceSwitch {
                    Section {
                        ForEach(ReaderSpace.allCases, id: \.self) { space in
                            row(space, in: spaceSwitch)
                        }
                    } header: {
                        Text(verbatim: "Données ouvertes").font(ONTUI.enteteDeListe)
                    } footer: {
                        Text(verbatim: "La démonstration et l'app vide sont jetables : sans compte, sans synchronisation, "
                            + "et effacées quand vous en sortez. Chaque lancement rouvre vos données.")
                            .font(ONTUI.piedDeListe)
                    }
                    .ontRow()
                }

                Section {
                    ONTLienDePile(RouteDeVous.catalogue) { Label("Design system", systemImage: "paintpalette") }
                    // L'éditeur n'existe qu'une fois connecté ; cette entrée le
                    // montre sans compte, sur le profil local.
                    ONTLienDePile(RouteDeVous.profil) { Label("Profil", systemImage: "person.crop.circle") }
                } header: {
                    Text(verbatim: "Outils").font(ONTUI.enteteDeListe)
                }
                .ontRow()

                Section {
                    LabeledContent {
                        Text(verbatim: Self.installedVersion)
                    } label: {
                        Text(verbatim: "Version installée")
                    }
                }
                .ontRow()
            }
            .ontFormulaire()
            .ontScreen()
            .navigationTitle(RouteDeVous.superUser.titre)
        }

        private func row(_ space: ReaderSpace, in spaceSwitch: ReaderSpaceSwitch) -> some View {
            let isOpen = space == spaceSwitch.current
            return Button {
                if !isOpen { spaceSwitch.open(space) }
            } label: {
                HStack {
                    Label(space.label, systemImage: space.systemImage)
                    Spacer()
                    if isOpen { Image(systemName: "checkmark").accessibilityHidden(true) }
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            .accessibilityIdentifier("reader-space-\(space.rawValue)")
        }

        private static var installedVersion: String {
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "?"
            let build = info?["CFBundleVersion"] as? String ?? "?"
            return "\(version) (\(build))"
        }
    }

    extension ReaderSpace {
        fileprivate var label: String {
            switch self {
            case .mine: "Mes données"  // ne se traduit pas : écran de développement, sous DEBUG
            case .demo: "Démonstration"  // ne se traduit pas : écran de développement, sous DEBUG
            case .empty: "App vide"  // ne se traduit pas : écran de développement, sous DEBUG
            }
        }

        fileprivate var systemImage: String {
            switch self {
            case .mine: "person"
            case .demo: "video"
            case .empty: "sparkles"
            }
        }
    }
#endif
