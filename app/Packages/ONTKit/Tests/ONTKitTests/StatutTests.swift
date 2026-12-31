import Foundation
import Testing

@testable import ONTKit

/// Ce qu'un statut implique.
///
/// ## Le défaut que ces épreuves gardent
///
/// `Status` a gagné `atelier` — les unités de `in-writing/`, que `dist/` ne
/// porte pas. Les `switch` exhaustifs des deux `SchemaMapping` ont rougi, comme
/// voulu. Mais **trois comparaisons n'ont rien dit** :
///
/// ```swift
/// if stub.status == .brouillon { … }     // BibleTab
/// if chapter.status == .brouillon { … }  // ChapterView
/// brouillon: unite.status == .brouillon  // ReferencePicker
/// ```
///
/// Chacune rend `false` pour `.atelier` : l'unité non relue s'affichait **sans
/// son avertissement**, et le compilateur restait muet — comparer deux statuts
/// est légitime en soi.
///
/// ==Un `enum` Swift sans valeur associée est implicitement `Equatable`.== On ne
/// peut donc pas interdire `==` ; on peut le rendre inutile.
struct StatutTests {
    /// **L'invariant qui garde le lecteur.** Tout statut qui ne fait pas
    /// référence porte un avertissement, et cet avertissement a un texte.
    ///
    /// Écrite sur `allCases` plutôt que sur une liste recopiée : une liste
    /// recopiée ne grandit pas avec l'enum, et c'est précisément le trou qu'on
    /// vient de fermer un étage plus bas.
    @Test("tout statut qui ne fait pas référence porte un avertissement nommé")
    func toutStatutNonReferenceAvertit() {
        for statut in Status.allCases where !statut.faitReference {
            #expect(
                statut.porteUnAvertissement,
                "\(statut.rawValue) ne fait pas référence et n'avertit pas")
            #expect(
                statut.avertissement?.isEmpty == false,
                "\(statut.rawValue) avertit sans rien dire")
        }
    }

    /// Et la réciproque, sans quoi la précédente passerait aussi sur un
    /// `faitReference` qui rendrait toujours `true`.
    @Test("un statut qui fait référence n'avertit pas")
    func leReferenceNAvertitPas() {
        for statut in Status.allCases where statut.faitReference {
            #expect(!statut.porteUnAvertissement)
            #expect(statut.avertissement == nil)
        }
    }

    /// `locked` est le **seul** à faire référence — la définition du §12.
    ///
    /// Formulée comme un compte et non comme une liste de cas : un statut neuf
    /// qui se déclarerait « fait référence » par mégarde la fait rougir, alors
    /// qu'un `#expect(Status.locked.faitReference)` ne dirait rien de lui.
    @Test("un seul statut fait référence")
    func unSeulFaitReference() {
        let referents = Status.allCases.filter(\.faitReference)
        #expect(referents == [.locked], "\(referents.map(\.rawValue))")
    }

    /// **L'atelier n'est pas publiable, et il est le seul.**
    ///
    /// C'est la réponse Swift à la garde de `scripts/corpus.sh`. Les deux
    /// peuvent diverger — l'une est un `grep` sur du JSON, l'autre un `switch` —
    /// et une liseuse qui recevrait de l'atelier dans le corpus public saurait
    /// le dire au lieu de l'afficher comme le reste.
    @Test("l'atelier est le seul statut non publiable")
    func onlyTheWorkshopIsUnpublishable() {
        let interdits = Status.allCases.filter { !$0.publiable }
        #expect(interdits == [.workshop], "\(interdits.map(\.rawValue))")
    }

    /// Deux avertissements distincts, et la distinction compte pour l'auteur.
    ///
    /// Un brouillon est **rédigé** et attend sa relecture ; une unité d'atelier
    /// est **en cours d'écriture** et peut changer sous ses yeux. Un libellé
    /// unique lui ferait prendre un chantier pour un texte fini.
    @Test("chaque avertissement est distinct")
    func chaqueAvertissementEstDistinct() {
        let textes = Status.allCases.compactMap(\.avertissement)
        #expect(Set(textes).count == textes.count, "deux statuts disent la même chose")
    }

    /// La clé de sérialisation de chaque statut, qui est un contrat.
    ///
    /// Elle voyage dans le JSON jusqu'aux trois liseuses, et
    /// `scripts/corpus.sh` cherche littéralement `"status":"atelier"` pour
    /// refuser de publier. Renommer une clé casserait les deux à la fois —
    /// silencieusement pour le second, qui ne trouverait simplement plus rien.
    @Test("les clés de sérialisation sont celles du pipeline")
    func lesClesSontCellesDuPipeline() {
        #expect(Status.locked.rawValue == "locked")
        #expect(Status.brouillon.rawValue == "brouillon")
        #expect(Status.workshop.rawValue == "atelier")
        #expect(Status.allCases.count == 3, "un statut est arrivé sans sa clé")
    }
}
