import ONTKit
import SwiftUI

// **Le champ de la barre d'onglets filtre l'onglet où l'on est.**
//
// Sur iOS 26, `.searchable` posé sur la `TabView` — pour que l'onglet de
// recherche se change en champ, comme dans Téléphone — se propage à chaque
// onglet : la Bible et les Chuqqot reçoivent le même champ en haut d'écran. Un
// champ qui ne fait rien est un piège ; Gloire a demandé qu'il serve ou qu'il
// parte. Il sert : chaque onglet le lit comme un filtre sur ce qu'il montre.
// La requête est la même que celle de l'onglet de recherche — une seule saisie,
// deux lectures : des livres ici, des passages là-bas.

extension EnvironmentValues {
    /// Ce que le lecteur a tapé dans le champ de la barre d'onglets ; vide
    /// partout où ce champ n'existe pas.
    @Entry public var ontTabFilter: String = ""
}

public enum ONTTabFilter {
    /// Vrai si l'un des libellés contient la requête — sans égard aux accents
    /// ni à la casse, comme la recherche du système. Une requête vide garde tout.
    public static func matches(_ query: String, _ labels: String...) -> Bool {
        matches(query, in: labels)
    }

    public static func matches(_ query: String, in labels: [String]) -> Bool {
        // Le repli de la recherche, et non `localizedStandardContains` : celui-ci
        // gardait les demi-anneaux, et « malakhi » ne trouvait pas *Malʾakhi*
        // dans un onglet alors que la recherche le trouvait (21/12/26).
        let needle = SearchEngine.foldQuery(query)
        guard !needle.isEmpty else { return true }
        return labels.contains { SearchEngine.fold($0).contains(needle) }
    }

    /// Vrai si la requête filtre quelque chose.
    public static func isActive(_ query: String) -> Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
