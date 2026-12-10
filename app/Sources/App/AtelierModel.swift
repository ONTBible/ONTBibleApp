import Foundation
import ONTData
import OSLog
import SwiftUI

/// Ce que l'app a à dire de l'atelier, et quand.
///
/// # Le cycle, tel que l'auteur l'a décrit
///
/// ```text
/// lancement       le dossier est choisi une fois, ici              ← figé
///     │
///     └─ en tâche de fond : le manifeste, puis les octets s'il faut
///                │
///                └─ bascule atomique dans Application Support/atelier
///     ↓
///   bandeau : « Atelier mis à jour — actif à la prochaine ouverture »
///     ↓
/// lancement suivant   le disque recouvre le bundle                 ← 225 chapitres
/// ```
///
/// # Pourquoi « à la prochaine ouverture » et non tout de suite
///
/// `Composition` choisit le dossier du corpus **une fois**, au démarrage, et le
/// passe à sept lecteurs de disque. Basculer à chaud demanderait de les
/// reconstruire tous, de vider l'index de recherche en mémoire et de rafraîchir
/// chaque vue ouverte — pour une donnée qui change au plus quelques fois par
/// jour.
///
/// Le coût serait permanent, le gain occasionnel. Et le risque est celui qu'on
/// ne voit pas : un écran qui garde une référence vers l'ancien corpus pendant
/// qu'un autre lit le neuf, donc deux versions d'un même verset à l'écran en
/// même temps.
///
/// ==Un état qu'on ne recharge qu'au démarrage est un état qu'on ne peut pas
/// trouver à moitié rechargé.==
///
/// # Le bandeau informe, il n'exige pas
///
/// iOS ne permet pas à une app de se relancer, et une app qui *demande* à son
/// lecteur de le faire fait porter un geste qu'elle ne sait pas faire. Le
/// bandeau dit donc ce qui est prêt, nomme la génération, et se laisse écarter.
@MainActor
@Observable
public final class AtelierModel {
    /// Ce que le bandeau doit annoncer, ou `nil` quand il n'y a rien à dire.
    public enum Annonce: Equatable, Sendable {
        /// Un atelier neuf est posé, et sera lu au prochain lancement.
        case posee(unites: Int, genere: String)
        /// Le passage a échoué. Sans conséquence : l'atelier déjà posé reste lu.
        case contretemps(String)
    }

    public private(set) var annonce: Annonce?

    /// Le manifeste de l'atelier **actuellement lu**, relevé au lancement.
    ///
    /// Distinct de celui que `synchroniser` vient de poser : entre les deux il y
    /// a un lancement. Les confondre ferait annoncer comme actif un corpus que
    /// personne ne lit encore — exactement ce que le bandeau existe pour éviter.
    public let lu: AtelierUpdater.Manifeste?

    private let updater: AtelierUpdater

    public init(updater: AtelierUpdater, lu: AtelierUpdater.Manifeste? = nil) {
        self.updater = updater
        self.lu = lu ?? AtelierUpdater.manifestePose()
        if let force = Self.annonceForcee() {
            annonce = force
            Logger(subsystem: "com.labibleont.ONT", category: "atelier")
                .info("bandeau forcé par argument de lancement")
        }
    }

    /// L'argument de lancement qui montre le bandeau sans backend.
    ///
    /// ## Pourquoi il existe
    ///
    /// Le bandeau n'apparaît qu'après une synchronisation réussie — donc
    /// derrière un déploiement portant le droit **et** le corpus. Le regarder
    /// demanderait de monter toute la chaîne, et personne ne le ferait pour
    /// vérifier un alignement.
    ///
    /// C'est le patron des trois drapeaux de la vitrine — `-les-deux-registres`,
    /// `-corpusDuBundle`, `-lecteurJetable` — et pour la même raison : ==ce
    /// qu'on ne peut pas regarder sans tout monter ne se regarde jamais.==
    ///
    ///     xcrun simctl launch <sim> com.labibleont.ONT -bandeauDeLAtelier
    ///     xcrun simctl launch <sim> com.labibleont.ONT -bandeauDeLAtelier contretemps
    ///
    /// ## Il ne force **que** l'affichage
    ///
    /// Aucun corpus n'est posé, aucun dossier n'est choisi, `lu` n'est pas
    /// touché. Un drapeau qui changerait aussi la donnée ferait regarder un
    /// écran que l'app ne produit pas — et c'est exactement ce qu'une vitrine
    /// doit éviter.
    public static let argumentDuBandeau = "-bandeauDeLAtelier"

    static func annonceForcee(
        _ arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> Annonce? {
        guard let i = arguments.firstIndex(of: argumentDuBandeau) else { return nil }
        let suivant = arguments.indices.contains(i + 1) ? arguments[i + 1] : ""
        if suivant == "contretemps" {
            return .contretemps("Le réseau n'a pas répondu.")
        }
        return .posee(unites: 225, genere: "2026-12-09T12:12:37Z")
    }

    /// Un passage, et ce qu'il faut en dire.
    ///
    /// ## Ce qui ne produit **aucune** annonce
    ///
    /// - `pasConcerne` — pas de droit, ou pas d'atelier sur ce déploiement.
    ///   C'est l'état de presque tous les comptes, et l'annoncer serait dire à
    ///   un lecteur qu'il n'a pas accès à une chose dont il ignore l'existence ;
    /// - `dejaAJour` — le cas normal de tous les lancements suivants. Un bandeau
    ///   « rien n'a changé » à chaque ouverture ferait cesser de les lire.
    public func synchroniser() async {
        // **Le drapeau fige l'affichage.**
        //
        // Sans ceci, l'annonce posée à l'initialisation est effacée trois
        // lignes plus bas : sans jeton, le passage rend `pasConcerne`, qui
        // remet `annonce` à `nil`. Le bandeau apparaissait et disparaissait
        // dans le même lancement.
        //
        // Mesuré à la capture, et **seulement** à la capture : la compilation
        // passait, les neuf épreuves passaient, et l'écran était vide. Un
        // drapeau de vitrine ne se vérifie qu'en regardant.
        guard Self.annonceForcee() == nil else { return }

        do {
            switch try await updater.synchroniser() {
            case .pasConcerne, .dejaAJour:
                annonce = nil
            case .posee(let manifeste):
                // Le cas où le corpus posé est **celui qu'on lit déjà** : il
                // vient d'être réécrit à l'identique — même empreinte, donc
                // `dejaAJour` l'aurait intercepté. S'il arrive ici, c'est que
                // quelque chose a changé, et le dire est juste.
                annonce = .posee(unites: manifeste.unites, genere: manifeste.genere)
            }
        } catch {
            // **Un échec ne remplace pas ce qui est posé.**
            //
            // L'atelier déjà sur le disque reste lu : un réseau coupé ne doit
            // pas priver l'auteur de son texte. Le bandeau le dit, et la
            // tentative reprendra au prochain lancement.
            annonce = .contretemps(error.localizedDescription)
        }
    }

    public func ecarter() {
        annonce = nil
    }

    /// Le texte du bandeau, ou `nil` quand il n'y a rien à montrer.
    ///
    /// Construit ici et non dans la vue : le libellé dit **une mesure** — le
    /// compte d'unités, la date de génération — et une vue qui le composerait
    /// aurait à connaître les deux. C'est aussi ce qui le rend éprouvable sans
    /// monter d'interface.
    public var bandeau: (titre: String, detail: String, contretemps: Bool)? {
        switch annonce {
        case .none:
            return nil
        case .posee(let unites, let genere):
            return (
                "Atelier mis à jour",
                "\(unites) unités · \(Self.lisible(genere)) — actif à la prochaine ouverture",
                false
            )
        case .contretemps(let quoi):
            return (
                "L'atelier n'a pas pu être mis à jour",
                "\(quoi) Nouvelle tentative au prochain lancement.",
                true
            )
        }
    }

    /// `2026-12-09T12:12:37Z` → `9 décembre, 12:12`.
    ///
    /// ## Pourquoi pas la chaîne brute
    ///
    /// Elle est exacte et illisible. Le bandeau existe pour que l'auteur
    /// reconnaisse **sa** génération — « c'est bien celle de ce matin » — et un
    /// `2026-12-09T12:12:37Z` demande de la déchiffrer au lieu de la lire.
    ///
    /// ## Et pourquoi l'heure locale
    ///
    /// L'estampille est en UTC, par contrainte du corpus : « en UTC, terminée
    /// par `Z`, et c'est une contrainte, pas un goût ». Mais l'auteur écrit à
    /// Paris : lui montrer 12:12 pour un commit de 13:12 lui ferait croire que
    /// le corpus date d'une heure plus tôt qu'il ne date.
    ///
    /// La donnée reste en UTC ; seul l'affichage est local.
    static func lisible(_ estampille: String) -> String {
        let iso = ISO8601DateFormatter()
        guard let date = iso.date(from: estampille) else {
            // Une estampille illisible s'affiche telle quelle plutôt que de
            // disparaître : mieux vaut une chaîne brute qu'un bandeau muet sur
            // la seule chose qu'il avait à dire.
            return estampille
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.setLocalizedDateFormatFromTemplate("d MMMM, HH:mm")
        return f.string(from: date)
    }
}
