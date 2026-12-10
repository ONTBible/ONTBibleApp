import Foundation
import ONTKit
import Observation

/// L'état de l'écran des droits, et ses gestes.
///
/// # Ce que l'écran affiche est ce que le serveur a rendu
///
/// Un interrupteur ne s'établit qu'à la réponse. Pendant la requête, il montre
/// la position **demandée**, grisé : sans cela il rebondirait à l'ancienne
/// position puis rebasculerait, un clignotement. Un échec le ramène où il
/// était, avec la raison. Décidé avec Gloire le 10 décembre 2026 (PRO-269),
/// avec la règle qui l'accompagne : tout se fait dans la même vue.
///
/// # Une requête à la fois par sujet
///
/// La route pose un **état**, pas un ajout. Deux bascules en vol sur le même
/// sujet partiraient chacune du même état, et la seconde effacerait la
/// première. Tant qu'une requête vole pour un sujet, ses autres interrupteurs
/// attendent.
@MainActor
@Observable
final class RightsEditor {
    enum Load: Equatable {
        case loading
        case loaded
        case failed(RightsError)
    }

    private(set) var load: Load = .loading
    private(set) var entries: [RegistryEntry] = []
    private(set) var journal: [RightsJournalEntry] = []
    /// Une panne du journal ne cache pas le registre : elle se dit en bas.
    private(set) var journalFailure: RightsError?
    /// Les bascules en vol, et la position que chacune demande.
    private(set) var requested: [String: Bool] = [:]
    /// Les sujets dont une requête vole.
    private(set) var busy: Set<RegistryEntry.ID> = []
    /// Le dernier refus, par ligne du registre.
    private(set) var failures: [RegistryEntry.ID: RightsError] = [:]
    private(set) var adding = false
    private(set) var addFailure: RightsError?

    // MARK: - Lire

    func reload(using account: AccountModel) async {
        do {
            entries = try await account.registry()
            load = .loaded
        } catch {
            load = .failed(error as? RightsError ?? .server(0))
        }
        await reloadJournal(using: account)
    }

    func reloadJournal(using account: AccountModel) async {
        do {
            journal = try await account.rightsJournal()
            journalFailure = nil
        } catch {
            journalFailure = error as? RightsError ?? .server(0)
        }
    }

    // MARK: - Basculer

    /// La position affichée : la demande en vol, sinon ce que le serveur a rendu.
    func isOn(_ right: String, for entry: RegistryEntry) -> Bool {
        requested[Self.key(entry.id, right)] ?? current(entry).grantedRights?.contains(right) ?? false
    }

    func isInFlight(_ right: String, for entry: RegistryEntry) -> Bool {
        requested[Self.key(entry.id, right)] != nil
    }

    func isBusy(_ entry: RegistryEntry) -> Bool { busy.contains(entry.id) }

    func set(_ right: String, to on: Bool, for entry: RegistryEntry, using account: AccountModel) async {
        // L'état courant, et non celui que la vue a capturé : une réponse a pu
        // arriver entre-temps.
        let line = current(entry)
        guard !busy.contains(line.id), let grants = line.grants(setting: right, to: on) else { return }
        let key = Self.key(line.id, right)
        busy.insert(line.id)
        requested[key] = on
        failures[line.id] = nil
        defer {
            busy.remove(line.id)
            requested[key] = nil
        }
        do {
            let change = try await account.setGrantedRights(grants, for: line.asWritten)
            if let index = entries.firstIndex(where: { $0.id == line.id }) {
                entries[index] = entries[index].applying(change)
            }
            await reloadJournal(using: account)
        } catch {
            failures[line.id] = error as? RightsError ?? .server(0)
        }
    }

    // MARK: - Ajouter

    /// Ajoute une personne avec ces droits. Rend vrai si le serveur a accepté.
    ///
    /// **Une personne déjà présente garde ses accords.** La route pose un état
    /// et non un ajout : « ajouter l'administration » à qui a déjà l'atelier le
    /// lui aurait retiré. On envoie donc l'union.
    func add(subject raw: String, rights: Set<String>, using account: AccountModel) async -> Bool {
        let subject = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !subject.isEmpty, !rights.isEmpty, !adding else { return false }
        adding = true
        addFailure = nil
        defer { adding = false }
        do {
            _ = try await account.setGrantedRights(
                entries.grants(adding: rights, to: subject), for: subject)
            // La ligne telle que le serveur l'écrit — sujet normalisé, socle,
            // désignation —, plutôt qu'une ligne reconstituée ici.
            if let fresh = try? await account.registry() { entries = fresh }
            await reloadJournal(using: account)
            return true
        } catch {
            addFailure = error as? RightsError ?? .server(0)
            return false
        }
    }

    // MARK: - Le journal, lisible

    /// L'auteur d'un changement, par le nom que le registre lui connaît ; à
    /// défaut, le début de son identifiant.
    func authorLabel(_ author: String) -> String {
        let named = entries.first {
            $0.kind == .identifier && $0.subject.lowercased() == author.lowercased()
        }
        if let name = named?.currentNameAsWritten { return name }
        return author.count > 8 ? String(author.prefix(8)) + "…" : author
    }

    private func current(_ entry: RegistryEntry) -> RegistryEntry {
        entries.first { $0.id == entry.id } ?? entry
    }

    private static func key(_ id: RegistryEntry.ID, _ right: String) -> String {
        "\(id)|\(right)"
    }
}
