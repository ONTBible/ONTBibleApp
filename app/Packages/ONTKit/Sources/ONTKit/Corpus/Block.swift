import Foundation

/// Un verset ONT.
///
/// `n` est la numérotation **interne** à l'unité (CLAUDE.md §2.2) : elle
/// repart de 1 à chaque unité fonctionnelle et ne correspond pas au numéro
/// biblique. Le renvoi biblique vit dans le sous-titre du chapitre.
public struct Verse: Hashable, Sendable, Identifiable {
    public let n: Int
    public let nodes: [Inline]

    /// L'init mémberwise synthétisé est interne au module. `ONTData` fabrique
    /// des versets en traduisant le DTO engendré, et les tests en fabriquent
    /// pour les aperçus.
    public init(n: Int, nodes: [Inline]) {
        self.n = n
        self.nodes = nodes
    }

    public var id: Int { n }
}

/// Un bloc de mise en page.
public enum Block: Hashable, Sendable {
    case heading(level: Int, nodes: [Inline])
    case verses([Verse])
    case paragraph([Inline])
    case list(ordered: Bool, items: [[Inline]])
    case quote([Inline])
    case table(headers: [[Inline]], rows: [[[Inline]]])
    case rule
}

// Le décodage est parti dans `ONTData` — voir `Inline.swift` pour le pourquoi,
// et `SchemaMapping.swift` pour la traduction.

extension Block: Identifiable {
    public var id: Int { hashValue }
}

extension Array where Element == Block {
    /// Les blocs de versets consécutifs, réunis en un seul.
    ///
    /// ## Pourquoi le mode « versets à la suite » ne faisait rien
    ///
    /// La prose continue se fabrique dans la vue en composant **un bloc** en
    /// un seul `Text`. Elle ne peut donc lier que ce que le bloc contient
    /// déjà — et le corpus, lui, découpe surtout au verset : 504 blocs d'un
    /// seul verset contre 109 qui en groupent deux à six. Là où le corpus
    /// groupait, le mode marchait ; partout ailleurs — Bereshit 11 en
    /// entier — il rendait exactement la même chose que le mode blocs.
    ///
    /// Rien ne le signalait : le réglage s'enregistrait, la branche s'exécutait,
    /// le rendu ne changeait pas d'un pixel.
    ///
    /// Réunir ici plutôt que dans la vue, parce que c'est une question de
    /// **texte** et non d'affichage : le découpage du corpus sert le mode
    /// d'étude, où chaque verset se tient seul. La lecture suivie demande
    /// l'autre découpage, et rien n'oblige à ce que le premier soit le seul
    /// que le domaine sache produire.
    ///
    /// Les titres coupent, et c'est voulu : « Les toledot de Shem » ouvre une
    /// section, la prose ne doit pas l'enjamber. Tout ce qui n'est pas un
    /// verset traverse sans changement.
    ///
    /// On accumule les versets dans un tampon plutôt que de reconstruire le
    /// dernier bloc à chaque tour. `.verses(precedents + suite)` recopiait tout
    /// ce qui précède à chaque verset ajouté : quadratique, et refait à chaque
    /// évaluation du corps de la liseuse — c'est-à-dire à chaque appui.
    /// **Le texte porte-t-il ses paragraphes ?** Convenu avec le Vault
    /// (16/12/26, #658) : un bloc du vault est un paragraphe, et les versets
    /// d'un même paragraphe vont dans le même bloc. Une unité l'est quand au
    /// moins la moitié de ses blocs de versets en portent plusieurs.
    ///
    /// **La moitié, et non « un seul »** : mesuré sur le corpus, quatre unités
    /// n'ont qu'un bloc groupé au milieu de versets isolés. Les rendre
    /// paragraphe par paragraphe les aurait mises à un verset par ligne, pire
    /// que la fusion. Vingt et une sur quarante-deux passent tout de suite,
    /// toutes écrites groupées exprès.
    public var isParagraphed: Bool {
        let tailles = compactMap { bloc -> Int? in
            if case .verses(let versets) = bloc { versets.count } else { nil }
        }
        guard !tailles.isEmpty else { return false }
        return tailles.filter { $0 > 1 }.count * 2 >= tailles.count
    }

    /// **Les blocs de la lecture suivie** : les paragraphes du texte quand il
    /// en porte, sinon la fusion — une unité que le vault n'a pas encore
    /// découpée ne se dégrade pas pendant qu'il avance.
    public func continuousReadingBlocks() -> [Block] {
        isParagraphed ? self : fusingConsecutiveVerses()
    }

    public func fusingConsecutiveVerses() -> [Block] {
        var resultat: [Block] = []
        resultat.reserveCapacity(count)
        var tampon: [Verse] = []

        func vider() {
            guard !tampon.isEmpty else { return }
            resultat.append(.verses(tampon))
            tampon.removeAll(keepingCapacity: true)
        }

        for bloc in self {
            if case .verses(let suite) = bloc {
                tampon.append(contentsOf: suite)
            } else {
                vider()
                resultat.append(bloc)
            }
        }
        vider()
        return resultat
    }
}

extension Block {
    /// La citation qui est aussi un verset de l'unité — `> ⁶³ …` dans le vault.
    ///
    /// Une unité peut numéroter ses citations de l'Écriture dans la suite de
    /// ses versets, mais le numéro n'existe qu'en texte, en tête du premier
    /// nœud : « ⁶³ ». On le lit et on le retire, pour que la liseuse traite la
    /// citation comme un verset — sélection, surlignage, partage — et pose son
    /// numéro comme celui des autres.
    ///
    /// Laissé en texte, il mêlait deux tables de caractères : `⁶` (U+2076) et
    /// `³` (U+00B3) n'ont pas la même taille dans la police de lecture. C'est le
    /// « 6 » plus petit que le « 3 » que Gloire voyait.
    public var quotedVerse: Verse? {
        guard case .quote(let nodes) = self, case .text(let first)? = nodes.first else {
            return nil
        }
        let superscriptDigits: [Character: Int] = [
            "⁰": 0, "¹": 1, "²": 2, "³": 3, "⁴": 4, "⁵": 5, "⁶": 6, "⁷": 7, "⁸": 8, "⁹": 9,
        ]
        let isBlank: (Character) -> Bool = { $0 == " " || $0 == "\u{00A0}" || $0 == "\u{202F}" }
        let head = first.drop(while: isBlank)
        let digits = head.prefix(while: { superscriptDigits[$0] != nil })
        guard !digits.isEmpty, digits.count <= 4 else { return nil }
        let number = digits.compactMap { superscriptDigits[$0] }.reduce(0) { $0 * 10 + $1 }
        let rest = String(head.dropFirst(digits.count).drop(while: isBlank))
        var body = Array(nodes.dropFirst())
        if !rest.isEmpty { body.insert(.text(rest), at: 0) }
        return Verse(n: number, nodes: body)
    }
}
