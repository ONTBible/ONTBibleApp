import Foundation
import Testing

@testable import ONTKit

/// Lire l'identifiant de son propre compte.
///
/// ## Ce que ces épreuves gardent
///
/// Sans cette lecture, l'auteur ne pourrait pas s'accorder le droit `atelier` :
/// `ONT_DROITS` désigne un compte par un UUID que rien ne lui montrerait. Le
/// mécanisme entier existerait sans chemin pour s'en servir.
///
/// Et deux pièges d'encodage, qui font rendre `nil` sur une entrée valide — on
/// conclut alors que le jeton est cassé :
///
/// | | |
/// |---|---|
/// | `-` et `_` au lieu de `+` et `/` | base64url, pour passer dans une URL |
/// | pas de remplissage par `=` | il se déduit de la longueur |
struct IdentifiantDuCompteTests {
    /// Fabrique un JWT de papier — signature quelconque, puisqu'on ne la lit pas.
    private static func jeton(charge: String) -> String {
        func b64url(_ texte: String) -> String {
            Data(texte.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return "\(b64url(#"{"alg":"HS256"}"#)).\(b64url(charge)).signature-quelconque"
    }

    @Test("le sujet se lit dans la charge utile")
    func leSujetSeLit() {
        let j = Self.jeton(charge: #"{"sub":"4f3c8e12-9a7b-4d55-8c21-ab3f9e7d1c04","exp":1}"#)
        #expect(IdentifiantDuCompte.depuis(j) == "4f3c8e12-9a7b-4d55-8c21-ab3f9e7d1c04")
    }

    /// **Le remplissage omis ne doit pas faire échouer la lecture.**
    ///
    /// Les JWT suppriment les `=` de fin. `Data(base64Encoded:)` les exige et
    /// rend `nil` sans eux — sur un jeton parfaitement valide.
    ///
    /// L'épreuve couvre les trois restes possibles (0, 2, 3 octets) en faisant
    /// varier la longueur du sujet : un seul cas pourrait tomber sur le reste
    /// qui marche par chance.
    @Test("un jeton sans remplissage se lit, quelle que soit sa longueur")
    func leRemplissageOmisSeLit() {
        for n in 1...8 {
            let sujet = String(repeating: "a", count: n)
            let j = Self.jeton(charge: "{\"sub\":\"\(sujet)\"}")
            #expect(
                IdentifiantDuCompte.depuis(j) == sujet,
                "longueur \(n) : le remplissage a fait échouer la lecture")
        }
    }

    /// Un sujet contenant des octets que le base64url encode avec `-` ou `_`.
    ///
    /// Sans la conversion, `Data(base64Encoded:)` rend `nil` — et l'identifiant
    /// paraîtrait illisible alors qu'il ne l'est pas.
    @Test("les caractères propres au base64url se lisent")
    func lesCaracteresDeBase64urlSeLisent() {
        // `~~~?` encode en base64 avec `+` et `/`, donc en base64url avec `-` et `_`.
        let j = Self.jeton(charge: #"{"sub":"ab~~~?cd","exp":1}"#)
        #expect(IdentifiantDuCompte.depuis(j) == "ab~~~?cd")
    }

    // ── Ce qui doit rendre nil ──────────────────────────────────────────────

    /// **Un jeton d'une forme inattendue est absent, non vide.**
    ///
    /// Rendre `""` afficherait un identifiant vide comme s'il valait quelque
    /// chose, et l'auteur le recopierait dans `ONT_DROITS` — où un sujet vide
    /// est refusé, sans qu'il sache pourquoi.
    @Test("une forme inattendue rend nil")
    func uneFormeInattendueRendNil() {
        for mauvais in [
            "",
            "pas-un-jeton",
            "deux.parties",
            "une.deux.trois.quatre",
            "a.!!!pas-du-base64!!!.c",
        ] {
            #expect(
                IdentifiantDuCompte.depuis(mauvais) == nil,
                "accepté à tort : \(mauvais)")
        }
    }

    /// Une charge sans `sub`, ou avec un `sub` vide, rend `nil`.
    @Test("une charge sans sujet rend nil")
    func uneChargeSansSujetRendNil() {
        #expect(IdentifiantDuCompte.depuis(Self.jeton(charge: #"{"exp":1}"#)) == nil)
        #expect(IdentifiantDuCompte.depuis(Self.jeton(charge: #"{"sub":""}"#)) == nil)
        #expect(IdentifiantDuCompte.depuis(Self.jeton(charge: #"{"sub":42}"#)) == nil)
        #expect(IdentifiantDuCompte.depuis(Self.jeton(charge: "pas du json")) == nil)
    }
}
