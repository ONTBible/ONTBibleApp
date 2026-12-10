import Foundation
import Testing

@testable import ONTKit

/// Ce qu'une ligne du registre permet de basculer, et ce qu'on envoie alors.
///
/// # Les témoins qui comptent sont négatifs
///
/// Un droit du socle ne se bascule jamais, ni celui d'une ligne qui ne dit pas
/// son socle. Une règle qui laisserait tout basculer passerait les épreuves
/// positives seules, et l'écran proposerait de retirer ce que la route ne
/// retirera pas.
struct RegistryEditingTests {
    private func entry(base: Set<String>?, granted: Set<String>?) -> RegistryEntry {
        RegistryEntry(
            subject: "lecteur",
            rawKind: "nom",
            rights: Array((base ?? []).union(granted ?? [])).sorted(),
            designates: true,
            baseRights: base,
            grantedRights: granted
        )
    }

    @Test("un droit du socle ne se bascule pas")
    func baseRightIsLocked() {
        let sut = entry(base: [AccountRight.workshop], granted: [])
        #expect(!sut.canToggle(AccountRight.workshop))
        #expect(sut.grants(setting: AccountRight.workshop, to: false) == nil)
    }

    @Test("une ligne qui ne dit pas son socle reste en lecture seule")
    func unknownBaseIsReadOnly() {
        let sut = entry(base: nil, granted: nil)
        #expect(!sut.isEditable)
        for right in AccountRight.all {
            #expect(!sut.canToggle(right))
            #expect(sut.grants(setting: right, to: true) == nil)
        }
    }

    @Test("activer envoie les accords plus le droit, sans toucher aux autres")
    func enablingAddsToGrants() {
        let sut = entry(base: [], granted: [AccountRight.workshop])
        #expect(
            sut.grants(setting: AccountRight.administration, to: true)
                == [AccountRight.workshop, AccountRight.administration]
        )
    }

    @Test("désactiver envoie les accords moins le droit")
    func disablingRemovesFromGrants() {
        let sut = entry(base: [], granted: [AccountRight.workshop, AccountRight.administration])
        #expect(sut.grants(setting: AccountRight.workshop, to: false) == [AccountRight.administration])
    }

    @Test("le socle n'entre jamais dans ce qu'on envoie")
    func baseIsNeverSent() {
        let sut = entry(base: [AccountRight.administration], granted: [])
        #expect(sut.grants(setting: AccountRight.workshop, to: true) == [AccountRight.workshop])
    }

    @Test("une ligne prend l'état que le serveur rend")
    func applyingAChange() {
        let sut = entry(base: [AccountRight.administration], granted: [])
        let after = sut.applying(
            RightsChange(
                subject: "lecteur", rawKind: "nom",
                before: [], granted: [AccountRight.workshop], base: [AccountRight.administration]
            )
        )
        #expect(after.grantedRights == [AccountRight.workshop])
        #expect(after.baseRights == [AccountRight.administration])
        #expect(Set(after.rights) == [AccountRight.workshop, AccountRight.administration])
        #expect(after.id == sut.id)
    }

    @Test("le journal dit ce qui a été ajouté et retiré")
    func journalDiff() {
        let line = RightsJournalEntry(
            date: nil, author: "u-1", subject: "lecteur", rawKind: "nom",
            before: [AccountRight.administration], after: [AccountRight.workshop]
        )
        #expect(line.added == [AccountRight.workshop])
        #expect(line.removed == [AccountRight.administration])
        #expect(line.subjectAsWritten == "@lecteur")
    }

    @Test("ajouter à une personne déjà présente garde ses accords")
    func addingKeepsExistingGrants() {
        let registre = [entry(base: [], granted: [AccountRight.workshop])]
        #expect(
            registre.grants(adding: [AccountRight.administration], to: " @Lecteur ")
                == [AccountRight.workshop, AccountRight.administration]
        )
    }

    @Test("le nom actuel s'écrit avec son arobase, une seule")
    func currentNameIsWrittenWithItsAt() {
        let sans = RegistryEntry(subject: "u-1", rawKind: "identifiant", rights: [], designates: true,
                                 currentName: "gloiiire_")
        let avec = RegistryEntry(subject: "u-1", rawKind: "identifiant", rights: [], designates: true,
                                 currentName: "@gloiiire_")
        #expect(sans.currentNameAsWritten == "@gloiiire_")
        #expect(avec.currentNameAsWritten == "@gloiiire_")
    }

    @Test("ajouter une personne absente n'envoie que ses droits")
    func addingANewcomer() {
        let registre = [entry(base: [], granted: [AccountRight.workshop])]
        #expect(registre.grants(adding: [AccountRight.administration], to: "@autre")
            == [AccountRight.administration])
    }
}
