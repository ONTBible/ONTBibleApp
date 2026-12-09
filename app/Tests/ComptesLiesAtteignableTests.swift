import Foundation
import Testing

/// Le rattachement d'identité est atteignable **en production**.
///
/// # Le défaut que ça garde
///
/// `EntreeDesComptesLies` vivait dans la section « Développement » de l'onglet
/// Vous, derrière un `#if DEBUG`. Elle n'existait donc pas dans un build
/// distribué : le backend savait rattacher une identité depuis le matin du
/// 9 décembre 2026 (#411), et aucune porte n'y menait.
///
/// > ==Une fonctionnalité qu'aucun écran n'ouvre n'est pas une fonctionnalité,
/// > c'est une intention.== Le code la rend vraie pour le serveur, pas pour le
/// > lecteur.
///
/// Le défaut s'est vu **par son effet, chez quelqu'un d'autre** : la session du
/// site a mesuré un compte web vide pendant que l'iPhone avait tout — deux
/// identités Apple pour un seul lecteur. Le remède existait, hors d'atteinte.
///
/// # Pourquoi une épreuve sur le texte du fichier
///
/// Un `#if DEBUG` ne se mesure pas à l'exécution : la cible de test est
/// elle-même compilée en Debug, donc tout ce qu'il cache lui est visible.
/// **Un relevé à l'exécution passerait au vert alors que le build de l'App
/// Store n'aurait rien.**
///
/// Lire la source est donc le seul instrument qui pose la bonne question. Il
/// est grossier — il tient à la mise en forme —, et c'est le prix d'une
/// question que le compilateur ne laisse pas poser autrement.
@Suite("Les comptes liés sont atteignables en production")
struct ComptesLiesAtteignableTests {

    private var youTab: String {
        get throws {
            // Le chemin part du fichier d'épreuve, non du répertoire courant :
            // `xcodebuild` ne promet pas où il lance ses tests.
            let ici = URL(fileURLWithPath: #filePath)
            let racine = ici
                .deletingLastPathComponent()  // Tests/
                .deletingLastPathComponent()  // app/
            let fichier = racine.appending(
                path: "Packages/ONTFeatures/Sources/YouFeature/Presentation/YouTab.swift"
            )
            return try String(contentsOf: fichier, encoding: .utf8)
        }
    }

    /// **L'entrée n'est pas dans un bloc `#if DEBUG`.**
    ///
    /// On compte les `#if DEBUG` et les `#endif` qui précèdent l'appel : si
    /// l'un est ouvert au moment où il paraît, l'entrée n'existe pas en
    /// production.
    ///
    /// C'est une analyse naïve — elle ignore `#else` et les conditions
    /// imbriquées d'un autre genre. Elle suffit ici parce que le fichier n'en
    /// porte qu'un seul genre, et une épreuve qui comprendrait tout le
    /// préprocesseur serait un compilateur.
    @Test("L'entrée des comptes liés n'est pas derrière #if DEBUG")
    func lEntreeNEstPasDerriereDebug() throws {
        let source = try youTab
        let lignes = source.components(separatedBy: .newlines)

        guard let indexEntree = lignes.firstIndex(where: {
            let nu = $0.trimmingCharacters(in: .whitespaces)
            return nu.contains("ComptesLies()") && !nu.hasPrefix("//")
        }) else {
            Issue.record("EntreeDesComptesLies() ne paraît plus dans YouTab")
            return
        }

        var profondeur = 0
        for ligne in lignes[..<indexEntree] {
            let nu = ligne.trimmingCharacters(in: .whitespaces)
            if nu.hasPrefix("#if DEBUG") { profondeur += 1 }
            if nu.hasPrefix("#endif") { profondeur = max(0, profondeur - 1) }
        }

        #expect(
            profondeur == 0,
            """
            L'entrée des comptes liés est redevenue invisible en production. \
            Le backend sait rattacher une identité ; sans cette entrée, aucun \
            lecteur ne peut le lui demander.
            """
        )
    }

    /// **Et une seule porte.**
    ///
    /// Deux appels, dont un seul existe selon la configuration, feraient deux
    /// chemins vers le même écran — et personne ne saurait lequel il vient
    /// d'emprunter en relisant un rapport de bogue.
    @Test("Il n'y a qu'une entrée vers les comptes liés")
    func uneSeuleEntree() throws {
        let source = try youTab
        // On compte l'écran lui-même, non le raccourci de navigation.
        //
        // Ma première version comptait `EntreeDesComptesLies()` et ne voyait
        // donc pas `ComptesLies()`, rendu inline vingt lignes plus bas. Elle a
        // validé un doublon : deux lignes « Comptes liés » l'une au-dessus de
        // l'autre, que l'auteur a vues avant moi.
        //
        // > ==Compter une chose et conclure sur une autre.== Le relevé était
        // > exact ; il ne portait pas sur ce que l'épreuve prétendait garder.
        // **Les commentaires sont écartés d'abord.**
        //
        // Mon premier compte les incluait — et mon propre commentaire, qui
        // nomme `ComptesLies()` pour expliquer le doublon, faisait rougir
        // l'épreuve qui gardait ce doublon. Une épreuve qui lit la source lit
        // aussi ce qu'on écrit *sur* la source.
        //
        // > Ce qui est écrit à propos du code n'est pas le code.
        let code = source
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")

        let lien = code.components(separatedBy: "EntreeDesComptesLies()").count - 1
        let total = code.components(separatedBy: "ComptesLies()").count - 1
        let deplie = total - lien

        #expect(lien == 1, "\(lien) lignes « Comptes liés » au lieu d'une")
        #expect(
            deplie == 0,
            "l'écran est aussi déplié dans la liste — c'est le doublon que l'auteur a vu"
        )
    }

    /// Le témoin négatif : le fichier porte bien un `#if DEBUG` quelque part.
    ///
    /// Sans lui, l'épreuve ci-dessus passerait au vert sur un fichier d'où le
    /// bloc aurait entièrement disparu — un vert qui ne mesurerait plus rien,
    /// puisque la profondeur serait nulle faute de bloc.
    @Test("Le fichier porte encore une section de développement")
    func leFichierPorteEncoreUnBlocDebug() throws {
        let source = try youTab
        #expect(
            source.contains("#if DEBUG"),
            "plus aucun #if DEBUG : l'épreuve de profondeur ne mesure plus rien"
        )
    }
}
