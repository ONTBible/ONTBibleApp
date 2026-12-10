import Foundation
import Testing

@testable import ONTKit

/// La sélection d'un lien ne va qu'à l'unité qu'il vise — PRO-275.
///
/// # Le témoin qui compte est négatif
///
/// Une voisine qui demande repart les mains vides, **et la sélection reste**
/// pour la bonne. Une version qui rendrait la sélection à n'importe quelle vue
/// passerait l'épreuve positive seule : c'était le code d'avant, où la première
/// vue restaurée prenait tout.
@MainActor
struct SelectionAdresseeTests {
    @Test("une voisine ne prend pas la sélection d'un lien, et la laisse à la bonne")
    func neighbourGetsNothing() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit/bereshit-19?v=3")!))
        #expect(router.takeSelection(for: "bereshit-18") == nil)
        #expect(router.takeSelection(for: "bereshit-20") == nil)
        #expect(router.takeSelection(for: "bereshit-19")?.verses == [3])
    }

    @Test("prise une fois, la sélection est effacée")
    func takenOnce() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit/bereshit-19?v=12-15,20")!))
        #expect(router.takeSelection(for: "bereshit-19")?.verses == [12, 13, 14, 15, 20])
        #expect(router.takeSelection(for: "bereshit-19") == nil)
        #expect(router.pendingSelection.isEmpty)
    }

    @Test("le partage d'un lien ne part que depuis son unité")
    func shareGoesToItsUnit() {
        let router = Router()
        #expect(router.open(URL(string: "ont://share/bereshit/bereshit-5?v=9")!))
        #expect(router.takeSelection(for: "bereshit-4") == nil)
        #expect(router.pendingShare, "une voisine ne doit pas éteindre le partage")
        let recue = router.takeSelection(for: "bereshit-5")
        #expect(recue == Router.ReceivedSelection(verses: [9], share: true))
        #expect(!router.pendingShare)
    }

    @Test("désigner depuis l'app adresse aussi la sélection")
    func designerAddressesItsUnit() {
        let router = Router()
        router.designer(book: "bereshit", chapter: "bereshit-7", verse: 4)
        #expect(router.takeSelection(for: "bereshit-1") == nil)
        #expect(router.takeSelection(for: "bereshit-7")?.verses == [4])
    }

    @Test("un lien vers un livre seul n'adresse sa sélection à personne")
    func bookLinkAddressesNobody() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit?v=3")!))
        #expect(router.takeSelection(for: "bereshit-1") == nil)
    }

    @Test("un second lien remplace le destinataire du premier")
    func laterLinkWins() {
        let router = Router()
        #expect(router.open(URL(string: "ont://read/bereshit/bereshit-1?v=2")!))
        #expect(router.open(URL(string: "ont://read/bereshit/bereshit-19?v=3")!))
        #expect(router.takeSelection(for: "bereshit-1") == nil)
        #expect(router.takeSelection(for: "bereshit-19")?.verses == [3])
    }
}
