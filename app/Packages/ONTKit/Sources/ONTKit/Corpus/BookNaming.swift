import Foundation

/// Comment s'écrit le numéro d'un livre numéroté.
///
/// Le vault écrit le numéro en hébreu, **en dernier mot** : *Qorintiyim Alef*,
/// *Yohanan Gimel*. Le lecteur peut préférer le chiffre devant, comme dans les
/// Bibles qu'il connaît : *1 Qorintiyim*.
public enum BookNumbering: String, Codable, Sendable, CaseIterable, Hashable {
    /// *Qorintiyim Alef* — l'écriture du vault.
    case hebrew
    /// *1 Qorintiyim*.
    case digits
}

/// Le nom ONT d'un livre, tel que le lecteur a choisi de le lire.
///
/// Demande de Gloire, 16 décembre 2026 : un nom **court** par défaut — le
/// destinataire ou l'auteur, sans le préfixe de genre : *El Titos* → *Titos*,
/// *Igeret Yohanan Alef* → *Yohanan Alef* —, et le nom complet pour qui
/// l'allume. Le nom court vient du vault (colonne `Court` de
/// `corpus-order.md`) ; un livre qui n'en déclare pas garde son titre.
///
/// Ne concerne que le **nom ONT**. Quand le pont est allumé, le français reste
/// en titre (`Registre.title`), et c'est ce nom-ci qui passe dessous.
public struct BookNaming: Hashable, Sendable {
    /// Le nom complet du vault plutôt que le nom court.
    public var full: Bool
    public var numbering: BookNumbering

    public init(full: Bool = false, numbering: BookNumbering = .hebrew) {
        self.full = full
        self.numbering = numbering
    }

    public static let standard = BookNaming()

    /// Le nom à afficher, depuis le titre du vault et son nom court.
    public func name(title: String, short: String?) -> String {
        let chosen = full ? title : (short.flatMap { $0.isEmpty ? nil : $0 } ?? title)
        return numbering == .digits ? Self.digitsFirst(chosen) : chosen
    }

    /// Les numéros que le vault écrit en dernier mot.
    ///
    /// Le corpus n'en emploie pas au-delà de *Gimel* ; *Dalet* est là pour le
    /// prochain livre en quatre. *He* n'y est pas : c'est aussi un mot, et une
    /// cinquième partie n'existe nulle part.
    static let hebrewOrdinals: [String: Int] = ["Alef": 1, "Bet": 2, "Gimel": 3, "Dalet": 4]  // ne se traduit pas : les mots que le vault écrit dans les titres

    /// *Qorintiyim Alef* → *1 Qorintiyim*. Un nom sans numéro final reste tel
    /// quel, et un nom fait du seul numéro aussi : il n'aurait rien à suivre.
    static func digitsFirst(_ name: String) -> String {
        guard let space = name.lastIndex(of: " ") else { return name }
        let last = String(name[name.index(after: space)...])
        let rest = name[..<space].trimmingCharacters(in: .whitespaces)
        // « alef » comme « Alef » : le vault écrit les deux dans ses titres.
        let capitalized = last.prefix(1).uppercased() + last.dropFirst()
        guard let number = hebrewOrdinals[capitalized], !rest.isEmpty else { return name }
        return "\(number) \(rest)"
    }
}

extension BookOutline {
    /// Le nom ONT du livre, selon le choix du lecteur.
    public func ontName(_ naming: BookNaming) -> String {
        naming.name(title: title, short: short)
    }
}

extension Book {
    /// Le nom ONT du livre, selon le choix du lecteur.
    public func ontName(_ naming: BookNaming) -> String {
        naming.name(title: title, short: short)
    }
}
