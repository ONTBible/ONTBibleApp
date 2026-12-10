import ONTDesignSystem
import ONTKit
import SwiftUI

// MARK: - L'entrée, dans l'onglet Compte

/// La section « Administration » de l'onglet Compte — visible seulement pour un
/// compte qui porte le droit `administration`.
///
/// # Ce n'est pas une garde
///
/// Le registre est refusé en 403 par le serveur à qui n'a pas le droit, quoi
/// que l'app affiche. Cette section ne fait que **ne pas proposer** ce qui
/// serait refusé. D'où ses deux choix :
///
/// - **rien du tout** pour un compte sans le droit — ni titre, ni marge, ni
///   ligne grisée. Une entrée désactivée dirait à chaque lecteur qu'un écran
///   existe et lui est fermé ;
/// - **masquée sur panne** de `/droits`, plutôt qu'une erreur : un lecteur
///   ordinaire n'a rien à apprendre d'une panne d'un écran qui ne le concerne
///   pas.
///
/// Demandée par l'auteur le 10 décembre 2026 : « pour ceux qui ont le
/// entitlement admin je veux qu'un élément d'interface supplémentaire
/// apparaisse dans account […] juste en haut de la section compte ». Le site
/// porte la même entrée vers `/admin`.
struct AdministrationSection: View {
    @Environment(AccountModel.self) private var account

    var body: some View {
        if account.canAdminister {
            Section {
                NavigationLink {
                    RightsRegistryScreen()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Registre des droits")
                            Text("Qui porte quel droit")
                                .font(ONTUI.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "person.badge.key")
                    }
                    .ontCarteDeLigne()
                }
            } header: {
                Text("Administration").font(ONTUI.enteteDeListe)
            }
            .ontLigneDeCarte()
        }
    }
}

// MARK: - L'écran du registre

/// Le registre des droits, en lecture seule — *qui* porte *quoi*.
///
/// # Une carte par sujet, et pas un tableau
///
/// Le site montre un tableau à quatre colonnes ; un iPhone n'en tient pas
/// quatre sans les rendre illisibles, et le texte grandit avec le curseur de
/// taille. Chaque sujet devient donc une carte qui porte les mêmes quatre
/// informations, dans le même ordre : sujet, nature, droits, désignation.
///
/// # La ligne qui justifie l'écran
///
/// « Désigne un compte : non » est la seule information qui révèle un sujet mal
/// orthographié dans `ONT_DROITS` — `@gloiiire` au lieu de `@gloiiire_` passe
/// tous les autres contrôles. Elle prend donc la couleur du danger ; « non
/// vérifié » prend celle de l'avertissement, parce que ce n'est pas une
/// accusation : la table n'a pas répondu.
struct RightsRegistryScreen: View {
    @Environment(AccountModel.self) private var account

    private enum Load: Equatable {
        case loading
        case loaded([RegistryEntry])
        case failed(RightsError)
    }

    @State private var load: Load = .loading

    var body: some View {
        List {
            switch load {
            case .loading:
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .ontCarteDeLigne()
                }
                .ontLigneDeCarte()

            case .loaded(let entries) where entries.isEmpty:
                Section {
                    Text("Aucun droit n'est déclaré.")
                        .foregroundStyle(.secondary)
                        .ontCarteDeLigne()
                } footer: {
                    Text("Les droits s'accordent dans la variable ONT_DROITS du serveur.")
                }
                .ontLigneDeCarte()

            case .loaded(let entries):
                ForEach(entries) { entry in
                    Section {
                        RegistryEntryCard(entry: entry)
                            .ontCarteDeLigne()
                    }
                    .ontLigneDeCarte()
                }

            case .failed(let error):
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(message(for: error))
                        if error != .forbidden {
                            Button("Réessayer") { Task { await reload() } }
                        }
                    }
                    .ontCarteDeLigne()
                }
                .ontLigneDeCarte()
            }
        }
        .ontListeDeCartes()
        .ontScreen()
        .navigationTitle("Registre des droits")
        .ontRetourAuBalayage()
        .task { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        do {
            load = .loaded(try await account.registry())
        } catch let error as RightsError {
            load = .failed(error)
        } catch {
            load = .failed(.server(0))
        }
    }

    /// Dire **pourquoi** on ne montre rien — un refus et une panne n'appellent
    /// pas le même geste.
    private func message(for error: RightsError) -> LocalizedStringKey {
        switch error {
        case .forbidden:
            "Ce compte n'a pas le droit de lire le registre."
        case .notSignedIn:
            "La session a expiré. Reconnectez-vous pour lire le registre."
        case .offline:
            "Le serveur n'a pas répondu."
        case .server:
            "Le serveur n'a pas pu rendre le registre."
        }
    }
}

/// Un sujet du registre, et ce qu'on sait de lui.
private struct RegistryEntryCard: View {
    let entry: RegistryEntry
    @Environment(\.ontTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.subject)
                .font(entry.kind == .identifier ? ONTUI.footnote.monospaced() : ONTUI.headline)
                .textSelection(.enabled)

            LabeledContent("Nature") {
                Text(kindLabel)
            }
            LabeledContent("Droits") {
                Text(entry.rights.isEmpty ? "—" : entry.rights.joined(separator: " · "))
            }
            LabeledContent("Désigne un compte") {
                designation
            }
            if let currentName = entry.currentName {
                LabeledContent("Nom actuel") {
                    Text(currentName)
                }
            }
        }
        .font(ONTUI.subheadline)
    }

    private var kindLabel: LocalizedStringKey {
        switch entry.kind {
        case .name: "Nom d'usage"
        case .identifier: "Identifiant"
        // Une nature que cette version ne connaît pas : on montre ce que le
        // serveur a écrit plutôt que d'en deviner une.
        case nil: "\(entry.rawKind)"
        }
    }

    @ViewBuilder private var designation: some View {
        switch entry.designates {
        case true?:
            Text("oui").foregroundStyle(theme.succes)
        case false?:
            Text("non").foregroundStyle(theme.danger).bold()
        case nil:
            Text("non vérifié").foregroundStyle(theme.avertissement)
        }
    }
}
