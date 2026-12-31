import Foundation
import ONTKit
import Observation

/// Le compte et la synchronisation.
///
/// Deux principes qui gouvernent tout ce fichier :
///
/// 1. **Le local fait foi.** La synchronisation ajoute, elle ne commande pas.
///    L'app doit rester entièrement utilisable sans compte et sans réseau —
///    une liseuse qui ne s'ouvre pas dans le métro a raté son sujet.
/// 2. **Le consentement précède l'envoi.** Les surlignages d'un lecteur de
///    Bible révèlent des convictions religieuses (RGPD, article 9). Rien ne
///    part tant que l'accord n'est pas donné, explicitement et séparément.
@MainActor
@Observable
public final class AccountModel {
    public enum State: Equatable {
        case signedOut
        case working
        case signedIn
        case failed(String)
    }

    private let auth: any AuthService
    private let sync: any SyncService
    private let store: any SessionStore
    private let highlights: any HighlightRepository
    private let positions: any PositionRepository
    private let profils: any ProfilRepository
    private let flow: SignInFlow
    /// `nil` sur un montage qui ne négocie pas — les épreuves, et tout appelant
    /// d'avant cette négociation. L'offre reste alors inconnue, donc permissive.
    private let capacitesService: (any CapacitesService)?
    /// Ce qui demande au serveur les droits du compte. Facultatif comme les
    /// capacités : une app montée sans lui — une épreuve, un aperçu — n'a
    /// simplement aucun droit à montrer.
    private let rightsService: (any RightsService)?
    private let reporter: any Reporter

    // ── Le nom d'usage, vérifié pendant la saisie ───────────────────────────
    //
    // Demande de l'auteur, le 9 décembre 2026 : « que le choix de l'username
    // soit aussi important que sur Instagram ».
    //
    // Deux pièces, et leur séparation est le sujet :
    //
    // | pièce | ce qu'elle tient |
    // |---|---|
    // | `verificateurDeNom` | le **rythme** — quand demander, quoi ignorer |
    // | `demanderLaDisponibilite` | le **transport** — l'URL, le jeton |
    //
    // Facultatif : une app montée sans service de noms — les épreuves
    // d'interface, un aperçu SwiftUI — garde un champ qui marche, simplement
    // sans verdict de disponibilité. Le rendre obligatoire ferait planter des
    // écrans qui n'ont rien à voir avec les noms.
    private let verificateurDeNom: VerificateurDeNom?

    /// Ce que l'écran affiche à droite du champ, et sous lui.
    ///
    /// `.vide` au repos : un profil qu'on ouvre sans rien taper n'a aucun
    /// verdict à montrer, et le bouton doit rester actif pour qui ne modifie
    /// que sa bio.
    public private(set) var disponibiliteDuNom: DisponibiliteDuNom = .vide

    /// Ce que le serveur annonce savoir faire.
    ///
    /// Inconnue tant qu'on n'a pas pu demander — et **inconnue ne retire
    /// rien** : hors ligne, ou branché sur un serveur d'avant la route, le
    /// lecteur garde tous ses boutons. Voir [`Offre`].
    public private(set) var capacites: Offre = .inconnue

    /// Les droits que le serveur accorde au compte connecté — `GET /droits`.
    ///
    /// **Vide par défaut, et vide sur toute panne.** Ce n'est pas une garde :
    /// le registre revérifie le droit à chaque lecture, côté serveur, et
    /// refuse en 403 sans lui. Une panne de `/droits` ne fait donc que
    /// **masquer** une entrée — elle ne peut rien ouvrir.
    public private(set) var rights: Set<String> = []

    /// Vrai si le compte peut ouvrir le registre des droits.
    public var canAdminister: Bool { rights.contains(AccountRight.administration) }

    public private(set) var state: State = .signedOut
    public private(set) var lastSync: Date?
    public private(set) var syncing = false

    /// Le lecteur a perdu sa session sans l'avoir demandé, et ne le sait pas
    /// encore. Sans ce signal, la synchronisation s'arrêtait en silence — un
    /// jour entier, le 25 décembre 2026 (#1062).
    public private(set) var sessionLossToAnnounce = false

    /// Les annotations que le compte porte déjà sur le serveur, proposées
    /// **une fois, juste après la connexion**, tant que la synchronisation des
    /// annotations est éteinte sur cet appareil.
    ///
    /// Décision de l'auteur, le 23 décembre 2026 : un appareil neuf ne montrait
    /// rien de ses surlignages, et rien ne disait qu'ils existaient. On propose ;
    /// « oui » allume la synchronisation. Rien ne quitte l'appareil sans ce choix.
    public private(set) var pendingAnnotationOffer: Int?
    private var offerAnnotationsAfterSignIn = false

    /// Ce que le lecteur dit de lui — privé aujourd'hui, profil du Qahal
    /// demain.
    ///
    /// Doublé en mémoire pour que SwiftUI voie le changement, comme les
    /// réglages de lecture : le dépôt persiste, cette propriété notifie.
    public var profil: Profil {
        didSet { profils.profil = profil }
    }

    /// Adopte le profil du serveur s'il est plus récent que le nôtre.
    ///
    /// **Le portrait est écrit avant le profil**, jamais l'inverse : le profil
    /// ne porte que le *nom* du fichier, et l'enregistrer avant que le fichier
    /// existe laisserait, entre les deux écritures, un profil qui pointe vers
    /// rien. C'est court, mais c'est exactement l'instant où l'app peut être
    /// tuée par le système.
    private func fusionnerLeProfil(_ recu: ProfilEnVol?) {
        guard let recu else { return }

        // ## Un profil vide ne gagne aucun arbitrage
        //
        // `updatedAt` départage deux **écritures**. Mais un profil qu'on n'a
        // jamais écrit porte quand même une date : celle de sa création,
        // `Date()` dans l'initialiseur — c'est-à-dire **maintenant**, au
        // premier lancement sur un appareil neuf.
        //
        // Il se présente donc à l'arbitrage comme s'il venait d'être saisi, et
        // il bat le vrai profil, qui date d'il y a quinze jours.
        //
        // > ==Un profil qu'on n'a jamais écrit ne doit pas se présenter comme
        // > écrit à l'instant.== Il ne porte aucune information ; il n'a rien à
        // > gagner.
        //
        // **Mesuré le 9 décembre 2026** : le Mac de l'auteur affichait
        // « Ajouter votre nom » devant un profil du 30 novembre portant son
        // nom, sa bio et son portrait. L'app était connectée, la
        // synchronisation branchée, le réseau bon — et le vide gagnait.
        //
        // Je l'avais même **rencontré dans une épreuve** une heure plus tôt :
        // mon profil distant daté de 1970 se faisait rejeter par un local créé
        // à l'instant. J'ai corrigé la date de l'épreuve et poursuivi, au lieu
        // de voir que l'arbitrage laissait un vide l'emporter.
        //
        // Le sens inverse n'a pas besoin de garde : `synchronise` n'envoie un
        // profil que s'il porte quelque chose, donc un distant vide ne vient
        // jamais d'un appareil — seulement d'un compte neuf, où le local l'est
        // aussi.
        guard recu.updatedAt > profil.updatedAt || profil.estVide else { return }

        var nomDuFichier = profil.portrait
        if let octets = recu.portrait {
            nomDuFichier = try? profils.enregistrerLePortrait(octets)
        } else {
            // Le serveur n'a pas de portrait **et** il est plus récent : il a
            // donc été retiré ailleurs. Le garder ici ferait revivre une photo
            // que le lecteur croit supprimée.
            nomDuFichier = nil
        }
        profil = recu.versLeProfil(portrait: nomDuFichier)
    }

    /// Les octets du portrait, relus du disque.
    ///
    /// Une fonction et non une propriété : c'est une lecture de fichier, et une
    /// propriété laisserait croire qu'elle ne coûte rien.
    public func portrait() -> Data? { profils.portrait() }

    /// La session ouverte, pour ce que l'écran a besoin d'en dire — par quoi
    /// on s'est connecté, et sous quelle adresse.
    ///
    /// **En lecture seule.** Une vue n'a aucune raison d'écrire une session, et
    /// l'exposer autrement rendrait possible d'en poser une sans passer par la
    /// connexion.
    public var session: Session? { store.session }

    /// Enregistre un portrait et l'attache au profil.
    public func poserLePortrait(_ donnees: Data) {
        guard let nom = try? profils.enregistrerLePortrait(donnees) else { return }
        profil.portrait = nom
    }

    /// Le consentement à la synchronisation, distinct du fait d'avoir un compte.
    public var consent: Bool {
        get { store.consent.granted }
        set {
            store.consent = newValue ? .grantedNow() : .none
            if !newValue { lastSync = nil }
        }
    }

    public init(
        auth: any AuthService,
        sync: any SyncService,
        store: any SessionStore,
        highlights: any HighlightRepository,
        positions: any PositionRepository,
        profils: any ProfilRepository,
        flow: SignInFlow,
        capacites capacitesService: (any CapacitesService)? = nil,
        reporter: any Reporter = SilentReporter(),
        /// Ce qui demande au serveur si un nom est libre.
        ///
        /// Injecté plutôt qu'écrit ici : ONTFeatures ne connaît pas
        /// `URLSession`, et une épreuve peut alors mesurer le rythme sans
        /// réseau — c'est la seule façon de vérifier qu'une requête **n'a
        /// pas** eu lieu.
        disponibiliteDuNom demanderLaDisponibilite: (
            @Sendable (String) async -> DisponibiliteDuNom
        )? = nil,
        rights rightsService: (any RightsService)? = nil
    ) {
        self.auth = auth
        self.sync = sync
        self.store = store
        self.highlights = highlights
        self.positions = positions
        self.profils = profils
        self.flow = flow
        self.capacitesService = capacitesService
        self.rightsService = rightsService
        self.reporter = reporter
        verificateurDeNom = demanderLaDisponibilite.map(VerificateurDeNom.init(demander:))
        profil = profils.profil
        if store.session != nil {
            store.expectsSession = true
            state = .signedIn
        } else if store.sessionIsLost {
            announceLostSession()
        }
    }

    private func announceLostSession() {
        state = .failed(AccountError.unauthorized.localizedDescription)
        sessionLossToAnnounce = true
        reporter.report(AccountError.unauthorized, context: "session perdue")
    }

    /// Le lecteur a lu l'annonce : elle ne revient pas au lancement suivant.
    public func acknowledgeSessionLoss() {
        sessionLossToAnnounce = false
        store.expectsSession = false
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Le nom d'usage
    // ─────────────────────────────────────────────────────────────────────────

    /// Le lecteur a changé son nom d'usage.
    ///
    /// Appelé à **chaque frappe** — c'est `VerificateurDeNom` qui décide de ne
    /// pas interroger le serveur à chaque fois. Lui confier ce choix plutôt que
    /// de le faire ici garde la règle en un seul endroit, éprouvable sans
    /// réseau.
    ///
    /// ## Sans service, le champ marche quand même
    ///
    /// L'état retombe sur ce que le client sait seul : la **forme**. Un lecteur
    /// hors ligne, ou une app montée sans service de noms, garde donc son
    /// reproche de forme — il perd seulement le verdict de disponibilité.
    public func verifierLeNom(_ saisie: String) {
        guard let verificateurDeNom else {
            let nom = saisie.trimmingCharacters(in: .whitespaces)
            disponibiliteDuNom =
                nom.isEmpty
                ? .vide
                : NomDUsage.reproche(nom).map(DisponibiliteDuNom.malForme) ?? .silence
            return
        }

        // **Une capture forte, et c'est ce qui se passait déjà.** Le rappel
        // capturait `[weak self]`, mais le `Task` qui l'enveloppe capturait
        // `self` fortement pour pouvoir le lui passer : le `weak` ne protégeait
        // rien — c'est ce que disait l'avertissement « 'weak' ownership of
        // capture 'self' differs from implicitly-captured strong reference ».
        //
        // Écrire le `weak` au niveau du `Task` ne vaut pas mieux : une capture
        // faible est une variable, et Swift 6 refuse qu'une fermeture
        // concurrente en capture une. Et il n'y a rien à protéger : le modèle
        // du compte vit autant que l'app, et la vérification se termine en
        // quelques centaines de millisecondes.
        Task {
            await verificateurDeNom.nomAChange(saisie) { etat in
                // **Au fil principal**, parce que ça peint.
                //
                // `VerificateurDeNom` est un `actor` : son rappel arrive sur
                // l'exécuteur de l'acteur, pas sur `MainActor`. Écrire un
                // `@Observable` depuis là ferait un accès concurrent à l'état
                // de l'interface — ce que Swift 6 refuse de compiler, et ce qui
                // plantait avant qu'il le refuse.
                await MainActor.run { self.disponibiliteDuNom = etat }
            }
        }
    }

    /// Le bouton d'enregistrement peut-il s'activer ?
    ///
    /// Posé ici plutôt que dans la vue : la vue devrait sinon connaître tous
    /// les états, et en oublierait un au prochain ajout.
    public var peutEnregistrerLeProfil: Bool {
        disponibiliteDuNom.permetDEnregistrer
    }

    /// Demander au serveur ce qu'il sait faire.
    ///
    /// **Ne lève jamais.** Un échec laisse l'offre inconnue, ce qui rend à
    /// l'app son comportement d'avant la négociation : tout est proposé. C'est
    /// délibéré — une négociation qui casserait la connexion quand elle échoue
    /// serait pire que pas de négociation du tout.
    ///
    /// Rien n'est remonté non plus : un serveur d'avant cette route rend `404`,
    /// et c'est un état normal pendant toute la fenêtre où l'app est en avance
    /// sur lui. Le signaler noierait les vraies pannes.
    public func negocier() async {
        guard let capacitesService else { return }
        guard let offertes = try? await capacitesService.offertes() else { return }
        capacites = Offre(offertes)
    }

    // MARK: - Connexion

    /// Ce qu'une demande de liaison a produit.
    public enum Liaison: Sendable, Equatable {
        /// L'identité est rattachée — neuve, ou déjà à ce compte.
        case lie
        /// Elle appartient à **un autre** compte ONT, et n'a pas été déplacée.
        case dejaAilleurs
        case echec(String)
    }

    /// Les fournisseurs rattachés à ce compte, ou `nil` si on ne sait pas.
    ///
    /// `nil` plutôt qu'une liste vide quand la demande échoue : les confondre
    /// ferait afficher « non lié » sur des comptes qui le sont, et le lecteur
    /// relierait ce qui l'est déjà.
    public func identitesLiees() async -> Set<AuthProvider>? {
        guard let session = store.session else { return nil }
        guard let liees = try? await auth.identitesLiees(session) else { return nil }
        return Set(liees)
    }

    /// Rattache un fournisseur au compte courant.
    ///
    /// ## L'échange a lieu **avant** la liaison, comme à la connexion
    ///
    /// Le même `flow.grant` que `signIn` : le lecteur voit la feuille du
    /// fournisseur, autorise, et c'est le code reçu qui part. Lier sur autre
    /// chose qu'un échange frais laisserait rattacher une identité qu'on n'a
    /// pas prouvé posséder.
    ///
    /// ## Le profil n'est **pas** réamorcé
    ///
    /// `amorcerLeProfil` ne s'exécute qu'à la création, pour la raison écrite
    /// plus bas : le lecteur verrait le nom qu'il a corrigé chez nous remplacé
    /// par celui de son compte GitHub. Lier n'est pas créer.
    public func lier(_ provider: AuthProvider) async -> Liaison {
        guard let session = store.session else { return .echec(String(localized: "Aucune session.")) }
        do {
            let grant = try await flow.grant(for: provider)
            _ = try await auth.lier(
                provider: provider,
                code: grant.code,
                redirectURI: grant.redirectURI,
                verifier: grant.verifier,
                session: session
            )
            return .lie
        } catch AccountError.cancelled {
            // Annuler n'est pas une erreur — la même règle qu'à la connexion.
            return .echec("")
        } catch AccountError.identiteDejaLiee {
            return .dejaAilleurs
        } catch {
            reporter.report(error, context: "liaison \(provider.rawValue)")
            return .echec(
                (error as? LocalizedError)?.errorDescription
                    ?? String(localized: "La liaison n'a pas abouti."))
        }
    }

    public func signIn(with provider: AuthProvider) async {
        state = .working
        do {
            let grant = try await flow.grant(for: provider)
            let session = try await auth.signIn(
                provider: provider,
                code: grant.code,
                redirectURI: grant.redirectURI,
                verifier: grant.verifier
            )
            await completeSignIn(session, grant: grant)
        } catch AccountError.cancelled {
            // Annuler n'est pas une erreur.
            state = .signedOut
        } catch {
            // Une connexion qui échoue est un vrai signal : le fournisseur a
            // changé quelque chose, ou nos identifiants ont expiré.
            //
            // On remonte l'erreur **d'origine**, puis on affiche la phrase.
            // L'ordre compte : convertir d'abord perdrait le code exact, seul
            // renseignement qui dise quoi corriger.
            reporter.report(error, context: "connexion \(provider.rawValue)")
            let lisible = AccountError.lisible(error, for: provider)
            state = .failed(lisible.localizedDescription)
        }
    }

    /// Ce qui suit l'accord du fournisseur, séparé de `signIn` pour être
    /// éprouvé : `SignInFlow` parle à `ASAuthorizationController`, qu'aucune
    /// épreuve ne peut faire répondre.
    func completeSignIn(_ session: Session, grant: AuthorizationGrant) async {
        store.session = session
        store.expectsSession = true
        sessionLossToAnnounce = false
        reconnaitreLeProprietaire(de: session)
        amorcerLeProfil(depuis: grant)
        state = .signedIn
        // Le profil du compte descend tout de suite, et les annotations qui
        // attendent sur le serveur se proposent.
        offerAnnotationsAfterSignIn = true
        await synchronise(declenchee: .automatique)
    }

    /// Pose le nom qu'Apple vient de confier, **et seulement s'il y a la place**.
    ///
    /// ## Pourquoi le client s'en charge pour Apple seul
    ///
    /// Google et GitHub disent le nom au serveur, qui amorce le profil
    /// lui-même. Apple ne le dit **qu'au client**, et **qu'à la toute première
    /// autorisation** : il accompagne l'autorisation, pas l'`id_token`, et une
    /// seconde connexion ne le redonne à personne — pas même après une
    /// désinstallation. Si on ne l'écrit pas ici, il est perdu pour toujours.
    ///
    /// ## Une seule garde, et pourquoi la seconde serait de trop
    ///
    /// On n'écrit que dans un champ **vide**. J'avais d'abord ajouté « et
    /// seulement si le compte est neuf » — `created`, que le serveur rend. Deux
    /// raisons de l'avoir retiré :
    ///
    /// - **elle n'apporte rien.** Apple ne donne le nom qu'une fois dans la vie
    ///   du couple app-lecteur. Recevoir un nom *est* la preuve qu'on est à
    ///   cette première fois ;
    /// - **elle coûtait un champ transitoire sur `Session`**, qui est persistée.
    ///   Un drapeau vrai une seconde puis relu faux à chaque lancement est un
    ///   piège qu'on se tend.
    ///
    /// La garde du champ vide, elle, est indispensable et le reste : entre la
    /// création du compte et cet instant, la synchronisation a pu descendre un
    /// profil écrit sur un autre appareil. On n'écrase donc jamais rien —
    /// d'autant que le nom d'Apple est souvent celui de la fiche du système,
    /// que le lecteur n'a pas choisi pour cette app.
    /// Interne et non privée : `SignInFlow` est un type concret qui parle à
    /// `ASAuthorizationController`, donc on ne peut pas lui faire rendre un
    /// accord d'Apple depuis une épreuve. C'est ce geste-ci qu'on éprouve, et
    /// il est celui qui peut effacer le nom d'un lecteur.
    func amorcerLeProfil(depuis grant: AuthorizationGrant) {
        guard grant.prenom != nil || grant.nom != nil else { return }

        var neuf = profil
        var change = false
        if let prenom = grant.prenom, neuf.prenom.isEmpty {
            neuf.prenom = prenom
            change = true
        }
        if let nom = grant.nom, neuf.nom.isEmpty {
            neuf.nom = nom
            change = true
        }
        guard change else { return }

        // ## Le nom d'Apple n'est pas une écriture du lecteur
        //
        // Il était daté de maintenant, « comme toute écriture ». Le
        // 23 décembre 2026, l'auteur s'est connecté sur un appareil neuf :
        // Apple y a redonné son nom d'état civil, daté de la seconde même. La
        // fusion a jugé le profil du serveur plus ancien, et l'envoi qui a
        // suivi l'a écrasé : nom d'usage, prénom choisi, courriel et portrait.
        // L'iPhone l'a ensuite adopté à son tour.
        //
        // > ==Une valeur que le lecteur n'a pas écrite ne bat jamais une valeur
        // > qu'il a écrite.==
        //
        // Sur un profil vide, le nom d'Apple est donc daté du plus loin
        // possible : le profil du compte, s'il en existe un, gagne toujours,
        // et un compte neuf garde le nom d'Apple, qui monte au premier envoi
        // (le serveur accepte tout profil quand il n'en a aucun). Sur un profil
        // déjà rempli, la date ne bouge pas.
        neuf.updatedAt = profil.estVide ? .distantPast : profil.updatedAt
        profil = neuf
    }

    /// Déconnecte l'appareil.
    ///
    // ─────────────────────────────────────────────────────────────────────────
    // Les droits
    // ─────────────────────────────────────────────────────────────────────────

    /// Redemande au serveur les droits du compte connecté.
    ///
    /// Sans session, ou sur toute panne, les droits retombent à vide : l'écran
    /// masque alors l'entrée « Administrer » au lieu d'afficher une erreur.
    /// C'est le bon défaut **parce que la section n'est pas une garde** — le
    /// serveur refuse le registre en 403 à qui n'a pas le droit, quoi que
    /// l'app affiche.
    public func refreshRights() async {
        guard state == .signedIn, let rightsService else {
            rights = []
            return
        }
        rights = (try? await rightsService.ownRights()) ?? []
    }

    /// Le registre entier des droits. Lève `RightsError` — l'écran a besoin de
    /// distinguer « refusé » de « injoignable » pour dire la bonne chose.
    public func registry() async throws -> [RegistryEntry] {
        guard let rightsService else { throw RightsError.notSignedIn }
        return try await rightsService.registry()
    }

    /// Pose les droits **accordés** à un sujet : l'état voulu, pas un ajout.
    /// Lève `RightsError`.
    ///
    /// Les droits du compte sont relus ensuite : celui qui administre a pu se
    /// changer lui-même, et l'entrée « Administration » doit le suivre.
    public func setGrantedRights(
        _ rights: Set<String>, for subject: String
    ) async throws -> RightsChange {
        guard let rightsService else { throw RightsError.notSignedIn }
        let change = try await rightsService.setGrantedRights(rights, for: subject)
        await refreshRights()
        return change
    }

    /// Le journal des changements de droits, le plus récent d'abord. Lève
    /// `RightsError`.
    public func rightsJournal() async throws -> [RightsJournalEntry] {
        guard let rightsService else { throw RightsError.notSignedIn }
        return try await rightsService.journal()
    }

    /// Ce qui suit une déconnexion **voulue** — le bouton « Se déconnecter » —,
    /// et seulement elle : l'app y oublie l'atelier (Gloire, 16 décembre
    /// 2026). Une session refusée par le serveur passe aussi par `signOut`,
    /// mais elle n'est pas un départ : elle ne l'appelle pas.
    public var onVoluntarySignOut: (@MainActor () -> Void)?

    /// La déconnexion demandée par le lecteur : `signOut`, puis ce qui suit un
    /// départ voulu.
    public func signOutVoluntarily() {
        signOut()
        onVoluntarySignOut?()
    }

    /// N'efface **rien** en local : les annotations appartiennent au lecteur,
    /// et se déconnecter n'est pas renoncer à ce qu'on a écrit.
    public func signOut() {
        store.session = nil
        store.expectsSession = false
        sessionLossToAnnounce = false
        state = .signedOut
        lastSync = nil
        pendingAnnotationOffer = nil
        offerAnnotationsAfterSignIn = false
        // Les droits appartiennent au compte, pas à l'appareil : un lecteur qui
        // se connecte ensuite ne doit pas hériter, même un instant, de
        // l'entrée « Administrer » du précédent.
        rights = []
        // **Le propriétaire ne s'efface pas ici**, et c'est tout le point : le
        // travail reste sur l'appareil, donc la question « à qui est-il ? »
        // reste posée. L'effacer reviendrait à le rendre adoptable par le
        // prochain compte qui se connecte — exactement le défaut qu'on ferme.
    }

    /// **À qui appartient le travail déjà posé sur cet appareil.**
    ///
    /// Trois cas, et un seul est dangereux :
    ///
    /// - **personne** — aucun compte ne l'a réclamé. C'est le lecteur qui a
    ///   surligné avant de se créer un compte : le travail est le sien, le
    ///   compte l'adopte ;
    /// - **le même compte** — rien à faire ;
    /// - **un autre compte** — on n'adopte pas, on n'efface pas, et **on ne
    ///   synchronise plus**. Le travail du premier reste intact sur l'appareil,
    ///   et il ne monte pas sous le nom du second.
    ///
    /// Le consentement retombe à `.none` dans ce dernier cas : celui du premier
    /// lecteur n'autorise pas le second à faire monter quoi que ce soit. Un
    /// consentement est donné par quelqu'un, pas par un appareil.
    ///
    /// **On ne purge jamais.** Le commentaire d'`eraseAccount` dit la règle de
    /// la maison — « le local est laissé intact : c'est la copie distante qui
    /// disparaît, pas le travail du lecteur ». Purger ici détruirait le travail
    /// de quelqu'un qui se déconnecte simplement pour changer de compte.
    ///
    /// Un jeton sans `sub` lisible laisse tout en l'état : on ne sait pas, donc
    /// on ne décide pas.
    private func reconnaitreLeProprietaire(de session: Session) {
        guard let sujet = SujetDeSession.sujet(de: session.accessToken) else { return }
        switch store.proprietaire {
        case .none:
            store.proprietaire = sujet
        case .some(sujet):
            break
        case .some:
            store.consent = .none
        }
    }

    /// Vrai quand le travail posé ici appartient à un **autre** compte.
    ///
    /// L'écran s'en sert pour le dire au lecteur : ses annotations sont là,
    /// elles ne sont pas perdues, et elles ne monteront pas sous ce compte-ci.
    public var donneesDUnAutreCompte: Bool {
        guard let session = store.session,
            let sujet = SujetDeSession.sujet(de: session.accessToken),
            let proprietaire = store.proprietaire
        else { return false }
        return proprietaire != sujet
    }

    /// Efface le compte côté serveur — le droit à l'effacement du RGPD.
    ///
    /// Le local, là encore, est laissé intact : c'est la copie distante qui
    /// disparaît, pas le travail du lecteur.
    public func eraseAccount() async {
        guard state == .signedIn else { return }
        state = .working
        do {
            try await sync.erase()
            store.session = nil
            store.expectsSession = false
            store.consent = .none
            // **Le profil part avec le compte.** Il n'a de sens qu'attaché à
            // lui — c'est ce qui deviendra visible au Qahal —, et le garder
            // après un effacement laisserait sur l'appareil un portrait et un
            // nom que le lecteur croit avoir supprimés.
            //
            // Une simple déconnexion, elle, le laisse : on se reconnecte, et
            // ressaisir son nom à chaque fois n'aurait aucun sens.
            profils.oublier()
            profil = Profil()
            state = .signedOut
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: - Synchronisation

    /// Un aller-retour complet : on récupère, on fusionne, on renvoie.
    ///
    /// La fusion est **dernier écrit gagné**, arbitrée verset par verset — la
    /// même règle que côté serveur, appliquée des deux bords pour qu'un
    /// appareil resté longtemps hors ligne n'écrase rien en bloc.
    /// Synchroniser **sans qu'on le demande**, quand l'occasion s'y prête.
    ///
    /// ## Le défaut que ça ferme
    ///
    /// `synchronise()` n'était appelée que par le bouton « Synchroniser
    /// maintenant », dans l'onglet Vous, sous un interrupteur de consentement.
    /// Rien ne partait au lancement, rien au départ de l'app, rien après un
    /// surlignage.
    ///
    /// Mesuré par la session du site le 9 décembre 2026 : **aucune ligne de
    /// surlignage dans toute la table**, pour personne. L'auteur surligne sur
    /// son iPhone depuis des mois ; rien n'était jamais monté.
    ///
    /// > ==Une synchronisation qui attend un geste n'est pas lente : elle
    /// > n'existe pas.== Personne n'ouvre un écran de réglages pour appuyer sur
    /// > un bouton qui, bien fait, n'aurait pas eu à exister.
    ///
    /// Et le site promettait déjà le contraire, en toutes lettres : « Vos
    /// surlignages suivent entre ce site et l'application. » La phrase était
    /// vraie du serveur et fausse de l'app.
    ///
    /// ## Les gardes restent entières
    ///
    /// Le consentement n'est pas contourné — il est **la condition**. Les
    /// annotations d'un lecteur de Bible révèlent des convictions religieuses
    /// (RGPD, article 9), et rien ne part sans qu'il l'ait dit.
    ///
    /// Ce qui change est seulement **qui appuie** : l'app plutôt que le
    /// lecteur, aux moments où il ne regarde pas.
    ///
    /// ## Pourquoi un appel distinct du bouton
    ///
    /// Les deux font le même travail, mais pas le même bruit. Le bouton doit
    /// montrer son tourniquet et sa date ; l'automatique doit être invisible et
    /// ne jamais faire paraître une erreur — un lecteur qui ouvre l'app dans le
    /// métro n'a pas à voir « hors ligne ».
    ///
    /// La distinction se lit dans `declenchee`, que les remontées portent : un
    /// relevé pourra dire lesquelles aboutissent sans qu'on ait à deviner si
    /// quelqu'un a appuyé.
    public func synchroniseSiPossible() async {
        // **Aucune garde ici, et c'est délibéré.**
        //
        // Mon premier jet répétait `guard state == .signedIn, consent, …`.
        // Je l'ai retirée pour voir, et l'épreuve du consentement est restée
        // verte : `synchronise(declenchee:)` porte déjà la même, et c'est le
        // seul chemin vers l'envoi.
        //
        // ==Une protection dupliquée fait croire à deux verrous là où il n'y en
        // a qu'un — et le second ne peut pas rougir, donc personne ne saura
        // jamais s'il tient.== Le jour où quelqu'un corrige l'un des deux, il
        // croira avoir corrigé la règle.
        //
        // La garde vit donc en un seul endroit, éprouvable, et cette méthode
        // ne fait que nommer d'où vient l'appel.
        await synchronise(declenchee: .automatique)
    }

    /// D'où vient une synchronisation.
    ///
    /// Nommé plutôt que passé en booléen : `synchronise(auto: true)` au point
    /// d'appel ne dit pas ce que `true` veut dire, et il faut aller lire la
    /// signature pour le savoir.
    public enum Declencheur: String, Sendable {
        case bouton
        case automatique
    }

    /// « Les retrouver » : le lecteur accorde la synchronisation des
    /// annotations, et elles descendent aussitôt.
    public func acceptAnnotationOffer() async {
        pendingAnnotationOffer = nil
        consent = true
        await synchronise(declenchee: .automatique)
    }

    /// « Pas maintenant » : rien ne change, l'interrupteur reste éteint.
    public func declineAnnotationOffer() {
        pendingAnnotationOffer = nil
    }

    public func synchronise() async {
        await synchronise(declenchee: .bouton)
    }

    public func synchronise(declenchee: Declencheur) async {
        // ## Le consentement porte sur les annotations, pas sur le profil
        //
        // Son texte le dit en toutes lettres : « **Vos surlignages et vos
        // notes** disent ce que vous lisez et ce qui vous arrête. Tant que cet
        // interrupteur est éteint, ils ne quittent pas cet appareil. »
        //
        // Il retenait pourtant tout le canal — profil compris, et **dans les
        // deux sens**. L'auteur l'a vu le 9 décembre 2026 : son Mac affichait
        // « Ajouter votre nom » alors que son profil était sur le serveur
        // depuis le 30 novembre, avec son portrait. Il était connecté ; un
        // interrupteur sur les surlignages l'empêchait de recevoir son propre
        // nom.
        //
        // > ==Un réglage qui retient plus que ce qu'il nomme est un réglage
        // > qu'on ne peut pas donner.== Le lecteur accorde ce qu'il lit, et
        // > perd ce qu'il n'a pas vu passer dans la phrase.
        //
        // **Pourquoi le profil peut circuler sans ce consentement-là.**
        // L'article 9 du RGPD vise les données qui révèlent des convictions
        // religieuses — ce que montrent les versets qu'on surligne. Un prénom,
        // une bio et un portrait, saisis **pour** un compte qui vit sur le
        // serveur, n'en relèvent pas : c'est l'exécution du service demandé.
        //
        // Et recevoir ce qu'on a soi-même écrit ne demande rien à personne.
        //
        // `donneesDUnAutreCompte` reste en tête des refus : c'est le seul qui
        // protège quelqu'un d'autre que le lecteur courant, et il vaut pour
        // tout — profil compris.
        guard state == .signedIn, !donneesDUnAutreCompte, !syncing else { return }
        syncing = true
        defer { syncing = false }

        do {
            let remote = try await sync.pull(since: nil)

            if offerAnnotationsAfterSignIn {
                offerAnnotationsAfterSignIn = false
                let waiting = remote.highlights.filter { !$0.deleted }.count
                if !consent, waiting > 0 { pendingAnnotationOffer = waiting }
            }

            // **La descente est filtrée, pas refusée.** Sans consentement, on
            // prend le profil et l'on jette les annotations — plutôt que de ne
            // rien demander du tout. Le serveur n'apprend rien de plus : il
            // répondait déjà la même chose, c'est l'app qui ne l'appelait pas.
            merge(consent ? remote : SyncPayload(
                highlights: [],
                position: nil,
                profil: remote.profil
            ))

            reporter.breadcrumb(
                "fusion \(declenchee.rawValue) : "
                    + "\(consent ? remote.highlights.count : 0) surlignages reçus, "
                    + "\(consent ? highlights.allForSync().count : 0) envoyés, "
                    + "profil \(remote.profil == nil ? "absent" : "reçu")"
            )

            try await sync.push(
                SyncPayload(
                    // **Les annotations, elles, attendent le consentement.**
                    // C'est ce que l'interrupteur promet, et c'est tout ce
                    // qu'il doit tenir.
                    //
                    // `allForSync` et non `all` : le second masque les pierres
                    // tombales, et un envoi sans elles perdrait les
                    // suppressions.
                    highlights: consent ? highlights.allForSync() : [],
                    position: consent ? positions.position : nil,
                    // **Le profil ne monte que s'il porte quelque chose.**
                    // Envoyer un profil vide écraserait celui d'un autre
                    // appareil si son horodatage était plus récent — et il le
                    // serait, puisqu'un profil vide vient d'être créé.
                    profil: profil.estVide ? nil : ProfilEnVol(profil, portrait: profils.portrait())
                )
            )
            lastSync = Date()
        } catch AccountError.unauthorized {
            signOut()
            store.expectsSession = true
            announceLostSession()
        } catch AccountError.offline {
            // Hors ligne n'est pas une panne : c'est le mode normal de l'app.
            state = .signedIn
        } catch {
            // Un échec de synchronisation n'est pas une erreur pour le
            // lecteur — ses annotations sont intactes sur son appareil — mais
            // c'en est une pour nous. Sans remontée, elle serait invisible :
            // l'interface ne montre rien, et le lecteur ne signalera jamais
            // ce qu'il n'a pas vu.
            reporter.report(error, context: "synchronisation")
            state = .signedIn
        }
    }

    private func merge(_ remote: SyncPayload) {
        fusionnerLeProfil(remote.profil)

        // La comparaison se fait sur **toutes** les lignes, pierres tombales
        // comprises : `highlight(chapterId:verse:)` ne rend que le vivant, donc
        // une suppression locale y paraîtrait comme une absence, et le serveur
        // la réécraserait avec sa version d'avant.
        let locales = Dictionary(
            highlights.allForSync().map { ($0.key, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        for incoming in remote.highlights {
            let local = locales[incoming.key]
            guard local == nil || incoming.updatedAt > local!.updatedAt else { continue }

            if incoming.deleted {
                // Une suppression reçue s'applique — et se garde comme pierre
                // tombale, sans quoi cet appareil renverrait le surlignage au
                // prochain échange.
                if let local, !local.deleted {
                    highlights.remove(local)
                }
            } else {
                highlights.save(incoming)
            }
        }

        if let position = remote.position {
            let local = positions.position
            if local == nil || position.date > local!.date {
                positions.remember(position)
            }
        }
    }
}
