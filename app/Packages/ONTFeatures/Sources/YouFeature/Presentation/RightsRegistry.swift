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
                // Une **valeur**, et non la vue : sur le Mac, la pile est
                // `ONTPileAnimee`, où un `NavigationLink` nu n'a aucune pile
                // à qui parler. Voir `RouteDeVous`.
                ONTLienDePile(RouteDeVous.registreDesDroits) {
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
/// # Le motif du design system, et pas une carte à soi
///
/// Le premier jet tassait les quatre informations d'un sujet dans **une seule**
/// rangée : une pile verticale, sa propre police (`subheadline`), son propre
/// espacement. Rien de faux, mais rien de l'app — l'auteur l'a vu au premier
/// coup d'œil, le 10 décembre 2026 : « aligne l'UI de la page avec le reste des
/// views, vérifie le design système ».
///
/// L'app a un motif pour ça, dans la section des chiffres de l'onglet Compte
/// (`YouTab`, « Slots rédigés / Versets ») et dans les « Repères » d'une fiche
/// (`TermSheet`) :
///
/// - **une information, une rangée**, chacune `.ontCarteDeLigne()` — la liste
///   trace alors ses séparateurs, comme partout ailleurs ;
/// - la valeur en `ONTUI.ligneDeListe`, qui laisse la liste donner sa police ;
/// - ce qui regroupe les rangées en **en-tête de section**, en
///   `ONTUI.enteteDeListe` — ici, le sujet lui-même, comme « Compte » groupe
///   ses réglages.
///
/// # La rangée qui justifie l'écran
///
/// « Désigne un compte : non » est la seule information qui révèle un sujet mal
/// orthographié dans `ONT_DROITS` — `@gloiiire` au lieu de `@gloiiire_` passe
/// tous les autres contrôles. Elle prend la couleur du danger ; « non vérifié »
/// celle de l'avertissement, parce que ce n'est pas une accusation : la table
/// n'a pas répondu.
struct RightsRegistryScreen: View {
    @Environment(AccountModel.self) private var account
    private var spacing = ONTSpacing()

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
                    HStack(spacing: spacing.m) {
                        ProgressView()
                        Text("Lecture du registre…")
                            .foregroundStyle(.secondary)
                            .font(ONTUI.ligneDeListe)
                    }
                    .ontCarteDeLigne()
                }
                .ontLigneDeCarte()

            case .loaded(let entries) where entries.isEmpty:
                Section {
                    Text("Aucun droit n'est déclaré.")
                        .foregroundStyle(.secondary)
                        .font(ONTUI.ligneDeListe)
                        .ontCarteDeLigne()
                } footer: {
                    Text("Les droits s'accordent dans la variable ONT_DROITS du serveur.")
                        .font(ONTUI.piedDeListe)
                }
                .ontLigneDeCarte()

            case .loaded(let entries):
                ForEach(entries) { entry in
                    RegistryEntrySection(entry: entry)
                }

            case .failed(let error):
                Section {
                    Text(message(for: error))
                        .font(ONTUI.ligneDeListe)
                        .ontCarteDeLigne()
                    // Un refus ne se réessaie pas : il n'y a rien à attendre du
                    // serveur. Une panne, si.
                    if error != .forbidden {
                        Button("Réessayer") { Task { await reload() } }
                            .ontCarteDeLigne()
                    }
                }
                .ontLigneDeCarte()
            }
        }
        .ontListeDeCartes()
        .ontScreen()
        .navigationTitle("Registre des droits")
        // **Compact, comme tous les sous-écrans de Compte.** Le grand titre est
        // celui des racines d'onglet (« Compte ») ; un écran poussé depuis l'une
        // d'elles prend le titre en ligne — « Verset du jour », « Parutions »,
        // « Mes surlignages ». Le premier jet l'avait en grand : l'auteur l'a vu
        // en posant les deux captures côte à côte, le 10 décembre 2026.
        .ontTitreCompact()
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

/// Un sujet du registre : son nom en en-tête, une rangée par information.
private struct RegistryEntrySection: View {
    let entry: RegistryEntry
    @Environment(\.ontTheme) private var theme

    var body: some View {
        Section {
            LabeledContent("Nature") {
                Text(kindLabel).font(ONTUI.ligneDeListe)
            }
            .ontCarteDeLigne()

            LabeledContent("Droits") {
                // Les clés brutes, et c'est voulu : ce sont celles qu'on écrit
                // dans `ONT_DROITS`. Les traduire ferait comparer une
                // configuration avec un libellé.
                Text(entry.rights.isEmpty ? "—" : entry.rights.joined(separator: " · "))
                    .multilineTextAlignment(.trailing)
                    .font(ONTUI.ligneDeListe)
            }
            .ontCarteDeLigne()

            LabeledContent("Désigne un compte") {
                designation.font(ONTUI.ligneDeListe)
            }
            .ontCarteDeLigne()

            if let currentName = entry.currentName {
                LabeledContent("Nom actuel") {
                    Text(currentName).font(ONTUI.ligneDeListe)
                }
                .ontCarteDeLigne()
            }
        } header: {
            // Le sujet tel qu'on l'écrit dans la configuration — `@gloiiire_`,
            // ou l'identifiant en chasse fixe, qui se lit caractère par
            // caractère et se copie.
            Text(entry.asWritten)
                .font(ONTUI.enteteDeListe)
                .monospaced(entry.kind == .identifier)
                .textSelection(.enabled)
        }
        .ontLigneDeCarte()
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
