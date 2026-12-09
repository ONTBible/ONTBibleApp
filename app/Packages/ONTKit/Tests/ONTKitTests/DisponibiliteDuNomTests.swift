import Foundation
import Testing

@testable import ONTKit

/// Le nom d'usage se vérifie pendant qu'on le tape.
///
/// Demande de l'auteur, le 9 décembre 2026 : « que le choix de l'username soit
/// aussi important que sur Instagram ». Ce qui suit mesure les deux choses qui
/// rendent ce champ différent d'un champ de texte : **il interroge le réseau**,
/// et **il ne doit pas l'interroger à chaque lettre**.
@Suite("Disponibilité du nom d'usage")
struct DisponibiliteDuNomTests {

    /// Un espion qui compte les interrogations et dit ce qu'il a vu passer.
    ///
    /// `actor` parce que le vérificateur l'appelle depuis ses tâches : un
    /// compteur ordinaire serait lu et écrit depuis deux contextes, et Swift
    /// refuse de compiler ça.
    actor Espion {
        private(set) var demandes: [String] = []
        private var verdicts: [String: DisponibiliteDuNom] = [:]

        init(verdicts: [String: DisponibiliteDuNom] = [:]) { self.verdicts = verdicts }

        func repondre(_ nom: String) -> DisponibiliteDuNom {
            demandes.append(nom)
            return verdicts[nom] ?? .libre
        }
    }

    /// Les états recueillis par la vue, dans l'ordre.
    actor Journal {
        private(set) var etats: [DisponibiliteDuNom] = []
        func noter(_ etat: DisponibiliteDuNom) { etats.append(etat) }
        var dernier: DisponibiliteDuNom? { etats.last }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Ce qui ne demande rien au réseau
    // ─────────────────────────────────────────────────────────────────────────

    /// **Un champ vide n'interroge personne.**
    ///
    /// Le nom d'usage est facultatif : un compte sans nom est un compte valide.
    /// Demander « est-ce que le vide est pris » serait absurde, et le bouton
    /// doit rester actif pour qui modifie seulement sa bio.
    @Test("Un champ vide n'interroge personne")
    func videNInterrogePersonne() async {
        let espion = Espion()
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("") { await journal.noter($0) }
        await v.attendre()

        #expect(await espion.demandes.isEmpty, "le vide a été envoyé au serveur")
        #expect(await journal.dernier == .vide)
        #expect(DisponibiliteDuNom.vide.permetDEnregistrer)
    }

    /// **Un nom mal formé n'interroge pas non plus.**
    ///
    /// La règle est connue du client : l'envoyer au serveur ferait attendre
    /// quatre cents millisecondes pour apprendre ce qu'on savait déjà.
    @Test("Un nom mal formé reste chez le client")
    func malFormeResteChezLeClient() async {
        let espion = Espion()
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("ab") { await journal.noter($0) }
        await v.attendre()

        #expect(await espion.demandes.isEmpty, "un nom trop court a été envoyé")
        if case .malForme(let reproche) = await journal.dernier {
            #expect(!reproche.isEmpty, "le reproche est muet")
        } else {
            Issue.record("attendu .malForme, reçu \(String(describing: await journal.dernier))")
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Le debounce — ce qui mesure qu'une requête *n'a pas* eu lieu
    // ─────────────────────────────────────────────────────────────────────────

    /// **Le cœur.** Taper neuf lettres ne fait pas neuf requêtes.
    ///
    /// Sans cette garde, le lecteur verrait « déjà pris » clignoter sur `g`,
    /// `gl`, `glo` — des noms qu'il n'a jamais voulus. Et le serveur recevrait
    /// huit requêtes inutiles par nom choisi.
    ///
    /// C'est le genre d'épreuve qui ne peut se faire que par injection : on
    /// mesure une **absence**, et une absence ne se lit pas dans un résultat.
    @Test("Neuf frappes ne font qu'une requête")
    func neufFrappesUneSeuleRequete() async {
        let espion = Espion()
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        for prefixe in ["g", "gl", "glo", "gloi", "gloii", "gloiii", "gloiiir", "gloiiire", "gloiiire_"] {
            await v.nomAChange(prefixe) { await journal.noter($0) }
        }
        await v.attendre()

        let demandes = await espion.demandes
        #expect(demandes.count == 1, "\(demandes.count) requêtes au lieu d'une : \(demandes)")
        #expect(demandes.first == "gloiiire_", "la requête porte sur \(demandes.first ?? "rien")")
    }

    /// **Un verdict périmé ne s'affiche pas.**
    ///
    /// Si la réponse arrive après que le lecteur a changé de nom, elle porte
    /// sur un nom qu'il ne tape plus. L'afficher ferait voir « déjà pris » sous
    /// un nom libre — le défaut que tout champ vérifié en direct finit par
    /// avoir s'il ne le ferme pas.
    @Test("Un verdict périmé ne s'affiche pas")
    func verdictPerimeNeSAfficherPas() async {
        let espion = Espion(verdicts: ["premiernom": .pris, "secondnom": .libre])
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("premiernom") { await journal.noter($0) }
        await v.nomAChange("secondnom") { await journal.noter($0) }
        await v.attendre()

        #expect(await espion.demandes == ["secondnom"], "le premier nom a été interrogé")
        #expect(await journal.dernier == .libre, "un verdict périmé s'est affiché")
        let etats = await journal.etats
        #expect(!etats.contains(.pris), "« déjà pris » a paru sous un nom libre")
    }

    /// **Une réponse interrompue *en vol* ne s'affiche pas non plus.**
    ///
    /// L'épreuve précédente ne mesurait pas cela, et je l'ai vu en retirant la
    /// garde : elle restait verte. La raison est que l'annulation y arrive
    /// pendant l'**attente** — la tâche meurt dans le `catch` du `sleep` et
    /// n'atteint jamais la requête. Le `guard` posé *après* la requête ne sert
    /// que dans l'autre cas : la requête est déjà partie, et le lecteur tape
    /// pendant qu'elle vole.
    ///
    /// > ==Un garde-fou qu'aucune épreuve ne fait rougir n'est pas gardé : on
    /// > cesse de vérifier ce qu'on croit tenu.==
    ///
    /// Pour l'atteindre il faut une réponse **lente** — plus lente que le délai
    /// de frappe — et une frappe qui tombe au milieu. C'est le cas réel d'un
    /// réseau mobile lent, où il est le plus visible.
    @Test("Une réponse interrompue en vol ne s'affiche pas")
    func reponseInterrompueEnVol() async {
        let espion = Espion(verdicts: ["premiernom": .pris, "secondnom": .libre])
        let journal = Journal()

        // La réponse met 300 ms — moins que le délai de frappe, mais assez
        // pour qu'une frappe tombe pendant qu'elle vole.
        let v = VerificateurDeNom { nom in
            if nom == "premiernom" {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            return await espion.repondre(nom)
        }

        await v.nomAChange("premiernom") { await journal.noter($0) }

        // On laisse passer le délai de frappe : la requête part vraiment.
        try? await Task.sleep(nanoseconds: VerificateurDeNom.delai + 100_000_000)
        #expect(
            await espion.demandes.isEmpty,
            "la requête lente a déjà répondu — l'épreuve ne mesure plus le vol"
        )

        // Et la frappe tombe **pendant** la requête.
        await v.nomAChange("secondnom") { await journal.noter($0) }
        await v.attendre()

        // Le premier nom a bien été demandé — c'est ce qui distingue cette
        // épreuve de la précédente.
        #expect(await espion.demandes.contains("premiernom"), "la requête n'est jamais partie")

        let etats = await journal.etats
        #expect(!etats.contains(.pris), "« déjà pris » a paru sous un nom libre")
        #expect(await journal.dernier == .libre)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Les verdicts, et ce qu'ils permettent
    // ─────────────────────────────────────────────────────────────────────────

    @Test("Un nom libre s'annonce et laisse enregistrer")
    func nomLibre() async {
        let espion = Espion(verdicts: ["gloiiire_": .libre])
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("gloiiire_") { await journal.noter($0) }
        await v.attendre()

        #expect(await journal.dernier == .libre)
        #expect(DisponibiliteDuNom.libre.permetDEnregistrer)
        #expect(DisponibiliteDuNom.libre.registre == .accord)
    }

    /// **Un nom pris retient le bouton.**
    ///
    /// C'est la seule garde que le client pose vraiment : laisser envoyer un
    /// nom qu'on sait pris ferait échouer la synchronisation entière, et le
    /// lecteur verrait sa bio ne pas s'enregistrer sans comprendre pourquoi.
    @Test("Un nom pris retient le bouton")
    func nomPrisRetientLeBouton() async {
        let espion = Espion(verdicts: ["gloiiire": .pris])
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("gloiiire") { await journal.noter($0) }
        await v.attendre()

        #expect(await journal.dernier == .pris)
        #expect(!DisponibiliteDuNom.pris.permetDEnregistrer, "un nom pris laisse enregistrer")
        #expect(DisponibiliteDuNom.pris.registre == .refus)
    }

    /// **Son propre nom ne lui paraît pas pris.**
    ///
    /// Le cas arrive dès qu'on ouvre son profil sans rien changer. Le montrer
    /// comme indisponible serait incompréhensible.
    @Test("Son propre nom ne paraît pas pris")
    func sonPropreNomNeParaitPasPris() async {
        let espion = Espion(verdicts: ["gloiiire_": .leMien])
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("gloiiire_") { await journal.noter($0) }
        await v.attendre()

        #expect(await journal.dernier == .leMien)
        #expect(DisponibiliteDuNom.leMien.permetDEnregistrer)
        #expect(DisponibiliteDuNom.leMien.registre == .accord)
    }

    /// **Le silence du réseau laisse passer.**
    ///
    /// > Le client guide, le serveur garde.
    ///
    /// Bloquer le bouton empêcherait de corriger sa bio parce qu'un nom qu'on
    /// ne change pas n'a pas pu être vérifié. Et le serveur refusera de toute
    /// façon un nom pris : c'est lui qui réserve.
    @Test("Le silence du réseau laisse passer")
    func silenceLaissePasser() async {
        let espion = Espion(verdicts: ["gloiiire_": .silence])
        let journal = Journal()
        let v = VerificateurDeNom { await espion.repondre($0) }

        await v.nomAChange("gloiiire_") { await journal.noter($0) }
        await v.attendre()

        #expect(await journal.dernier == .silence)
        #expect(
            DisponibiliteDuNom.silence.permetDEnregistrer,
            "une panne de réseau empêche de modifier sa bio"
        )
        #expect(DisponibiliteDuNom.silence.registre == .neutre)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Ce que chaque état doit porter
    // ─────────────────────────────────────────────────────────────────────────

    /// **Tout état qui retient le bouton dit pourquoi.**
    ///
    /// Un bouton gris sans phrase est le pire des deux mondes : le lecteur voit
    /// qu'il ne peut pas, et rien ne lui dit ce qu'il faut changer.
    ///
    /// Les deux états d'attente font exception — ils ne retiennent qu'un
    /// instant, et `.interrogation` porte quand même son tourniquet.
    @Test("Tout état qui retient le bouton dit pourquoi")
    func toutRefusDitPourquoi() {
        let retiennent: [DisponibiliteDuNom] = [.malForme("Trop court."), .pris]
        for etat in retiennent {
            #expect(!etat.permetDEnregistrer)
            #expect(etat.phrase?.isEmpty == false, "\(etat) retient sans rien dire")
        }
        #expect(DisponibiliteDuNom.interrogation.attend, "l'attente ne tourne pas")
    }

    /// Les trois registres sont employés, et le refus ne porte que sur un refus.
    @Test("Les registres disent la bonne chose")
    func registresJustes() {
        #expect(DisponibiliteDuNom.vide.registre == .neutre)
        #expect(DisponibiliteDuNom.aAttendre.registre == .neutre)
        #expect(DisponibiliteDuNom.malForme("x").registre == .refus)
        #expect(DisponibiliteDuNom.libre.registre == .accord)

        // Le registre de refus implique un bouton retenu — l'inverse n'est pas
        // vrai (`.aAttendre` retient sans rien reprocher).
        for etat: DisponibiliteDuNom in [.malForme("x"), .pris] {
            #expect(etat.registre == .refus)
            #expect(!etat.permetDEnregistrer, "\(etat) reproche mais laisse passer")
        }
    }

    /// Le délai est celui d'un arrêt de frappe, non d'une préférence.
    @Test("Le délai reste dans l'ordre de grandeur d'une frappe")
    func delaiPlausible() {
        let ms = VerificateurDeNom.delai / 1_000_000
        #expect(ms >= 250, "\(ms) ms interroge entre deux lettres")
        #expect(ms <= 600, "\(ms) ms laisse le lecteur devant un champ muet")
    }
}
