import Foundation

/// Lire l'identifiant de son propre compte, sans réseau.
///
/// # Pourquoi c'est nécessaire
///
/// Un droit s'accorde sur le déploiement par `ONT_DROITS`, qui désigne un compte
/// par son identifiant interne — un UUID engendré par le backend, et non le
/// `sub` du fournisseur d'identité.
///
/// **Sans cette lecture, le mécanisme serait inutilisable** : l'auteur ne
/// pourrait pas s'accorder un droit sur un identifiant qu'il n'a aucun moyen de
/// voir. `GET /droits` le rend aussi, mais demande un aller-retour — et c'est
/// précisément ce qu'on veut éviter pour un écran de réglages qui doit répondre
/// hors ligne.
///
/// # Ce que ceci fait, et ce que ça ne fait **pas**
///
/// Un JWT est **signé, pas chiffré** : ses trois parties sont du base64url, et
/// n'importe qui détenant le jeton peut lire sa charge utile. C'est par
/// construction — le secret sert à prouver qu'elle n'a pas été modifiée, non à
/// la cacher.
///
/// > **Ceci lit une donnée, ça ne vérifie rien.**
///
/// La signature n'est pas contrôlée, et elle n'a pas à l'être ici : le jeton
/// vient de notre propre trousseau, et ce qu'on en tire n'ouvre aucun accès —
/// c'est une chaîne qu'on affiche pour que son propriétaire la recopie.
///
/// Une fonction qui lirait un jeton **reçu d'ailleurs** pour en croire le
/// contenu serait un trou d'authentification. Celle-ci ne doit jamais servir à
/// cela, et son nom le dit : elle rend un identifiant, pas une identité.
public enum IdentifiantDuCompte {
    /// Le `sub` porté par ce jeton d'accès, ou `nil` s'il est illisible.
    ///
    /// Rend `nil` plutôt que de deviner : un jeton d'une forme inattendue doit
    /// se voir comme absent, non comme un identifiant vide qu'on afficherait
    /// comme s'il valait quelque chose.
    public static func depuis(_ jeton: String) -> String? {
        let parties = jeton.split(separator: ".", omittingEmptySubsequences: false)
        guard parties.count == 3 else { return nil }

        guard let octets = base64url(String(parties[1])),
            let charge = try? JSONSerialization.jsonObject(with: octets) as? [String: Any],
            let sujet = charge["sub"] as? String,
            !sujet.isEmpty
        else { return nil }

        return sujet
    }

    /// Décode du base64url — l'encodage des JWT, qui n'est pas le base64 usuel.
    ///
    /// Deux différences, et chacune fait échouer `Data(base64Encoded:)` :
    ///
    /// - `-` et `_` remplacent `+` et `/`, pour qu'un jeton passe dans une URL ;
    /// - le remplissage par `=` est **omis**, parce qu'il se déduit de la
    ///   longueur.
    ///
    /// C'est le genre de détail qui fait rendre `nil` à un décodeur correct sur
    /// une entrée parfaitement valide — et on conclut alors que le jeton est
    /// cassé.
    private static func base64url(_ brut: String) -> Data? {
        var texte =
            brut
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let reste = texte.count % 4
        if reste > 0 { texte += String(repeating: "=", count: 4 - reste) }
        return Data(base64Encoded: texte)
    }
}
