import Testing

@testable import ONTKit

/// La forme sous laquelle un sujet du registre s'affiche.
///
/// Le serveur rend un nom d'usage **nu** ; la configuration l'écrit avec
/// l'arobase, et l'en-tête du profil aussi. Le site a la même règle
/// (`SujetDuRegistre::tel_qu_ecrit()`) — ces épreuves gardent l'accord.
@Suite("Un sujet du registre s'écrit comme dans la configuration")
struct RegistryEntryTests {

    private func entry(_ subject: String, _ kind: String) -> RegistryEntry {
        RegistryEntry(subject: subject, rawKind: kind, rights: [], designates: true)
    }

    @Test("un nom d'usage prend son arobase")
    func nameGetsItsAt() {
        #expect(entry("gloiiire_", "nom").asWritten == "@gloiiire_")
    }

    /// Le témoin négatif : sans lui, une règle qui préfixe **tout** passerait
    /// l'épreuve du dessus — et un identifiant deviendrait `@edcd7cb1-…`, qui ne
    /// désigne rien dans la configuration.
    @Test("un identifiant reste tel quel")
    func identifierStaysBare() {
        let uuid = "edcd7cb1-c715-4007-9cf5-e678b7b8b6b0"
        #expect(entry(uuid, "identifiant").asWritten == uuid)
    }

    @Test("une nature inconnue n'est pas devinée en nom")
    func unknownKindIsNotGuessed() {
        #expect(entry("x", "groupe").asWritten == "x")
    }
}
