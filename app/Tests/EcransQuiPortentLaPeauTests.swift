import Foundation
import Testing

/// Tout écran de premier niveau applique `ontScreen()`.
///
/// # La règle était écrite, et personne ne la faisait respecter
///
/// `ONTScreen.swift` la porte en toutes lettres :
///
/// > « **Tout écran de premier niveau doit l'appliquer.** C'est la règle qui
/// >   garantit que l'app a une seule couleur de peau. »
///
/// Elle expliquait même pourquoi : « `scrollContentBackground(.hidden)` est la
/// clé : c'est le seul moyen de retirer le fond qu'une `List` ou un `Form`
/// dessine par-dessus le nôtre ».
///
/// `ComptesLies` ne l'appliquait pas. Son fond restait celui de `List` — noir
/// pur sur iOS sombre, au lieu de la peau de l'app. L'auteur l'a vu avant moi,
/// sur sa capture : *« t'as mal fait l'UI de l'app iOS, regarde le fond. T'es
/// sûr que tu utilises correctement le design system ? »*
///
/// > ==Une règle écrite dans un commentaire est une intention ; une règle
/// > qu'une épreuve relève est une règle.== Celle-ci existait depuis des mois
/// > et n'avait jamais empêché personne de l'enfreindre.
///
/// # Pourquoi lire la source
///
/// Un modificateur SwiftUI ne laisse aucune trace observable : la vue qui en
/// résulte n'expose pas ce qu'on lui a appliqué. Un relevé à l'exécution
/// demanderait de **comparer des pixels**, ce qui dépend du simulateur, du
/// thème et du système.
///
/// Lire le fichier est grossier — il tient à la mise en forme — et c'est le
/// prix d'une question que le compilateur ne laisse pas poser autrement.
@Suite("Les écrans portent la peau de l'app")
struct EcransQuiPortentLaPeauTests {

    private static let presentation = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Packages/ONTFeatures/Sources/YouFeature/Presentation")

    /// Les écrans de l'onglet Vous, et ce qu'ils doivent porter.
    ///
    /// On relève ceux qui **ouvrent une `List` ou un `Form` de premier
    /// niveau** : ce sont eux que `List` repeint. Une vue qui ne fait que
    /// composer des sections dans la liste d'un autre n'a rien à appliquer.
    static let ecrans = [
        "ComptesLies.swift",
        "ProfilDuLecteur.swift",
        "YouTab.swift",
    ]

    @Test("chaque écran applique ontScreen()", arguments: ecrans)
    func chaqueEcranAppliqueOntScreen(fichier: String) throws {
        let source = try String(
            contentsOf: Self.presentation.appending(path: fichier),
            encoding: .utf8
        )

        // Les commentaires sont écartés : ce fichier-ci en parle, et d'autres
        // citent la règle en la documentant.
        let code = source
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")

        let listes = code.components(separatedBy: "List {").count - 1
            + code.components(separatedBy: "Form {").count - 1
        let peaux = code.components(separatedBy: ".ontScreen()").count - 1

        // **Autant de peaux que de listes**, et non « au moins une ».
        //
        // Mon premier jet relevait `peaux >= 1`. Je l'ai éprouvé en retirant
        // le `.ontScreen()` de l'écran réel : l'épreuve est restée **verte**,
        // parce qu'un autre `.ontScreen()` subsistait — celui de l'aperçu de
        // développement, vingt lignes plus haut.
        //
        // > ==Un seuil de un ne garde rien dès qu'il y a deux choses à
        // > garder.== Il mesure la présence du geste dans le fichier, pas son
        // > application à chaque écran.
        #expect(
            peaux >= listes,
            """
            \(fichier) ouvre \(listes) liste(s) de premier niveau pour \(peaux) \
            appel(s) à ontScreen() : au moins un écran garde le fond que List \
            dessine, et non la peau de l'app.
            """
        )
    }

    /// **Et aucune démonstration n'atteint la production.**
    ///
    /// `ComptesLies(demonstration:)` marque Apple « Lié » **en dur**, quel que
    /// soit l'état réel du compte. Il a paru dans l'app de l'auteur, hors de
    /// tout bloc de développement, et rien ne le distinguait à l'écran de la
    /// chose qu'il imite.
    ///
    /// > ==Une démonstration qui atteint la production ment avec l'autorité
    /// > d'une mesure.==
    @Test("aucune démonstration hors du bloc de développement", arguments: ecrans)
    func aucuneDemonstrationHorsDebug(fichier: String) throws {
        let source = try String(
            contentsOf: Self.presentation.appending(path: fichier),
            encoding: .utf8
        )

        var profondeur = 0
        for (numero, ligne) in source.components(separatedBy: .newlines).enumerated() {
            let nu = ligne.trimmingCharacters(in: .whitespaces)
            if nu.hasPrefix("#if DEBUG") { profondeur += 1 }
            if nu.hasPrefix("#endif") { profondeur = max(0, profondeur - 1) }
            // **Un appel, non une déclaration.**
            //
            // Mon premier jet cherchait `demonstration:` et attrapait le champ
            // privé et le paramètre d'initialiseur — les deux endroits où le
            // mot *doit* paraître pour que l'API existe.
            //
            // > ==Chercher le mot au lieu du geste.== Déclarer la possibilité
            // > d'une démonstration n'est pas en faire une ; c'est même ce qui
            // > permet aux aperçus d'en avoir une sans que personne d'autre y
            // > touche.
            //
            // On cherche donc `Vue(demonstration:` — une construction, avec une
            // majuscule devant la parenthèse.
            guard !nu.hasPrefix("//") else { continue }
            let estUnAppel = nu.range(
                of: "[A-Z][A-Za-z]*\\(demonstration:", options: .regularExpression
            ) != nil
            guard estUnAppel else { continue }

            #expect(
                profondeur > 0,
                "\(fichier):\(numero + 1) construit une démonstration en production"
            )
        }
    }
}
