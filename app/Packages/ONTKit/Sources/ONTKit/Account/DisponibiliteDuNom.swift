import Foundation

/// L'état d'un nom d'usage pendant qu'on le tape.
///
/// # Pourquoi un état, et pas un simple booléen
///
/// Demande de l'auteur, le 9 décembre 2026 : *« que le choix de l'username soit
/// aussi important que sur Instagram »*. Ce qui rend ce champ-là différent d'un
/// champ de texte ordinaire, ce n'est pas la règle — l'app la tenait déjà — mais
/// le fait qu'**un nom puisse être bien formé et pourtant indisponible**.
///
/// Un booléen ne sait pas dire la différence entre « pas encore demandé »,
/// « en train de demander » et « demandé, c'est non ». Le lecteur, lui, la voit :
/// il attend pendant la troisième et ne devrait rien attendre pendant la
/// première.
///
/// ```
///     vide ──frappe──► aAttendre ──délai──► interrogation ──► libre
///                           ▲                     │              pris
///                           └──frappe───────────────┘             refuse
/// ```
///
/// # Chaque cas porte ce que le lecteur voit
///
/// | état | ce qui s'affiche | le bouton |
/// |---|---|---|
/// | `.vide` | l'aide — « ce par quoi les autres vous nommeront » | actif |
/// | `.malForme` | le reproche précis | **inactif** |
/// | `.aAttendre` | rien — le nom change encore | inactif |
/// | `.interrogation` | un tourniquet discret | inactif |
/// | `.libre` | « disponible », en accord | actif |
/// | `.leMien` | « c'est le vôtre » | actif |
/// | `.pris` | « déjà pris », en refus | **inactif** |
/// | `.silence` | « impossible de vérifier » | actif |
///
/// ## `.silence` laisse passer, et c'est délibéré
///
/// Si le serveur ne répond pas, on ne sait pas. Bloquer le bouton
/// **empêcherait de corriger sa bio** parce qu'un nom qu'on ne change pas n'a
/// pas pu être vérifié — et le serveur refusera de toute façon un nom pris,
/// parce que c'est lui qui réserve.
///
/// > **Le client guide, le serveur garde.** Un client qui garde à la place du
/// > serveur refuse ce qui est permis le jour où il perd le réseau.
public enum DisponibiliteDuNom: Equatable, Sendable {
    case vide
    case malForme(String)
    case aAttendre
    case interrogation
    case libre
    case leMien
    case pris
    case silence

    /// Le bouton d'enregistrement peut-il s'activer ?
    ///
    /// Seuls `.malForme`, `.pris` et les deux états d'attente le retiennent.
    /// Les retenir **tous** ferait attendre le lecteur qui n'a pas touché à son
    /// nom du tout.
    public var permetDEnregistrer: Bool {
        switch self {
        case .vide, .libre, .leMien, .silence: true
        case .malForme, .aAttendre, .interrogation, .pris: false
        }
    }

    /// Ce qui s'affiche sous le champ, ou `nil` quand l'aide ordinaire suffit.
    public var phrase: String? {
        switch self {
        case .vide: nil
        case .malForme(let reproche): reproche
        case .aAttendre: nil
        case .interrogation: String(localized: "Vérification…")
        case .libre: String(localized: "Ce nom est disponible.")
        case .leMien: String(localized: "C'est déjà votre nom.")
        case .pris: String(localized: "Ce nom est déjà pris.")
        case .silence: String(localized: "Impossible de vérifier pour l'instant.")
        }
    }

    /// Le registre de la phrase — ce qui décide de sa couleur.
    ///
    /// Nommé plutôt que choisi à l'affichage : une vue qui déciderait elle-même
    /// « rouge si pris » devrait connaître tous les cas, et en oublierait un au
    /// prochain ajout. Ici le compilateur l'exige.
    public enum Registre: Sendable { case neutre, accord, refus }

    public var registre: Registre {
        switch self {
        case .vide, .aAttendre, .interrogation, .silence: .neutre
        case .libre, .leMien: .accord
        case .malForme, .pris: .refus
        }
    }

    /// Un tourniquet doit-il tourner ?
    public var attend: Bool { self == .interrogation }
}

/// Interroge le serveur sur un nom, sans le noyer.
///
/// # Le problème que ça résout
///
/// Taper `gloiiire_` fait neuf changements de texte. Neuf requêtes pour une
/// réponse utile — et les huit premières répondent sur des noms que le lecteur
/// n'a jamais voulus : il verrait « déjà pris » clignoter sur `g`, `gl`, `glo`.
///
/// ## Le mot : *debounce*
///
/// De l'anglais *bounce*, rebondir — le terme vient de l'électronique, où un
/// contact mécanique qui se ferme **rebondit** quelques millisecondes et émet
/// plusieurs impulsions pour une seule pression. *Debouncing* est le circuit
/// qui n'en garde qu'une.
///
/// Ici le rebond est la frappe : on attend que le lecteur s'arrête avant de
/// demander. En JS/TS, c'est le `debounce` de Lodash ou un `setTimeout` qu'on
/// annule ; en Swift, une `Task` qu'on remplace — et c'est le même geste, parce
/// que c'est le même problème.
///
/// ## Pourquoi un `actor`
///
/// Deux frappes rapprochées veulent toutes deux annuler la tâche précédente et
/// en poser une neuve. Sans isolation, les deux lisent `enCours` avant que
/// l'autre l'écrive, et **deux tâches survivent** — celle du nom le plus ancien
/// peut répondre en dernier, et le lecteur voit un verdict qui n'est pas celui
/// de son nom.
///
/// C'est une *data race* ordinaire, et `actor` est ce que Swift offre pour la
/// fermer : un seul accès à la fois à l'état interne, garanti par le
/// compilateur. L'équivalent Rust serait un `Mutex<Option<JoinHandle>>` ; la
/// différence est que Swift refuse de compiler l'oubli, alors que Rust refuse
/// seulement l'accès non protégé.
public actor VerificateurDeNom {
    /// Le délai d'arrêt de frappe, en nanosecondes.
    ///
    /// 400 ms : au-dessous, on interroge entre deux lettres d'un même mot ;
    /// au-dessus, le lecteur a fini de taper et attend devant un champ muet.
    /// C'est l'ordre de grandeur qu'emploient Instagram et GitHub, et il tient
    /// à la vitesse de frappe, non à une préférence.
    public static let delai: UInt64 = 400_000_000

    private let demander: @Sendable (String) async -> DisponibiliteDuNom
    private var enCours: Task<Void, Never>?

    /// - Parameter demander: ce qui interroge le serveur. Injecté plutôt
    ///   qu'écrit ici : une épreuve peut alors mesurer le *debounce* sans
    ///   réseau, et c'est la seule façon de mesurer qu'une requête **n'a pas**
    ///   eu lieu.
    public init(demander: @escaping @Sendable (String) async -> DisponibiliteDuNom) {
        self.demander = demander
    }

    /// Le nom a changé. Annonce l'état immédiat, puis le verdict.
    ///
    /// - Parameter rendre: appelé une fois tout de suite — pour `.aAttendre` ou
    ///   `.malForme` —, puis une seconde fois avec le verdict si l'attente
    ///   aboutit. Appelé sur l'acteur ; à la vue de revenir au fil principal.
    public func nomAChange(
        _ brut: String,
        rendre: @escaping @Sendable (DisponibiliteDuNom) async -> Void
    ) {
        // **La tâche précédente meurt d'abord.** C'est tout le debounce : une
        // frappe de plus et l'interrogation qui allait partir ne part pas.
        enCours?.cancel()

        let nom = brut.trimmingCharacters(in: .whitespaces)

        // Les cas qui ne demandent rien au réseau se tranchent ici, sans
        // attente : le lecteur voit son reproche tout de suite, et un champ
        // vide n'interroge personne.
        if nom.isEmpty {
            enCours = Task { await rendre(.vide) }
            return
        }
        if let reproche = NomDUsage.reproche(nom) {
            enCours = Task { await rendre(.malForme(reproche)) }
            return
        }

        let demander = self.demander
        enCours = Task {
            await rendre(.aAttendre)
            do {
                try await Task.sleep(nanoseconds: Self.delai)
            } catch {
                // Annulée pendant l'attente — une frappe de plus est arrivée.
                // Ne rien rendre : la tâche qui l'a remplacée le fera, et
                // écrire ici écraserait son état par celui d'un nom périmé.
                return
            }
            await rendre(.interrogation)
            let verdict = await demander(nom)

            // **Annulée pendant la requête ?** Le verdict porte sur un nom que
            // le lecteur ne tape plus. Le poser quand même ferait voir « déjà
            // pris » sous un nom qui est libre — le défaut que tout champ
            // vérifié en direct finit par avoir s'il ne le ferme pas.
            guard !Task.isCancelled else { return }
            await rendre(verdict)
        }
    }

    /// Pour les épreuves : attendre que l'interrogation en cours s'achève.
    public func attendre() async { _ = await enCours?.value }
}
