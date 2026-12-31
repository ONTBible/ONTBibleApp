import Foundation
import ONTKit

/// Les titres qui reviennent d'une fiche du Lexique à l'autre, dits dans la
/// langue de l'app (#1255).
///
/// Le texte d'une fiche n'existe qu'en français. Mais « Prononciation » ou
/// « D'où nous le savons » titrent presque toutes les fiches : ce sont des
/// repères d'interface, que le vault écrit parce qu'il écrit la fiche entière.
/// Un titre propre à une fiche, lui, reste tel qu'il est écrit.
public enum EntryHeading {
    /// Relevés sur les 8 991 fiches du 31 décembre 2026 : ceux qui paraissent
    /// au moins une douzaine de fois.
    static let recurring: Set<String> = Set([
        LocalizedStringResource("D'où nous le savons"),
        LocalizedStringResource("Prononciation"),
        LocalizedStringResource("Formes"),
        LocalizedStringResource("Ce que le mot dit"),
        LocalizedStringResource("Voir aussi"),
        LocalizedStringResource("Le même nom"),
        LocalizedStringResource("En grec"),
        LocalizedStringResource("Ce que le corpus en fait"),
        LocalizedStringResource("Ce que le texte en fait"),
        LocalizedStringResource("Le singulier"),
        LocalizedStringResource("Le pluriel"),
        LocalizedStringResource("Ce que le pluriel dit"),
        LocalizedStringResource("Où elle se trouve"),
        LocalizedStringResource("Où il se trouve"),
        LocalizedStringResource("Où cela se trouve"),
        LocalizedStringResource("Où c'est"),
        LocalizedStringResource("Le livre qui porte son nom"),
        LocalizedStringResource("La ville"),
    ].map(\.key))

    /// « Le **Shém** » : le mot reste un intraduisible, seul l'article change.
    static let shemPattern = LocalizedStringResource("Le %@").key

    /// Le même titre, dans la langue de `bundle` s'il est de ceux qui reviennent.
    public static func localized(_ nodes: [Inline], bundle: Bundle = .main) -> [Inline] {
        if nodes.count == 1, case .text(let french) = nodes[0], recurring.contains(normalized(french)) {
            return [.text(translation(of: normalized(french), in: bundle))]
        }
        // ne se traduit pas : ce que le vault écrit, pour le reconnaître
        if nodes.count == 2, nodes[0] == .text("Le "), nodes[1] == .term("Shém", lemma: "shem") {
            return around(nodes[1], pattern: translation(of: shemPattern, in: bundle))
        }
        return nodes
    }

    private static func translation(of key: String, in bundle: Bundle) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    /// Le vault écrit l'apostrophe droite ; une courbe ne doit pas faire
    /// retomber le titre en français.
    private static func normalized(_ heading: String) -> String {
        heading.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "’", with: "'")
    }

    private static func around(_ term: Inline, pattern: String) -> [Inline] {
        guard let slot = pattern.range(of: "%@") else { return [term] }
        let before = String(pattern[..<slot.lowerBound])
        let after = String(pattern[slot.upperBound...])
        return [.text(before), term, .text(after)].filter { $0 != .text("") }
    }
}
