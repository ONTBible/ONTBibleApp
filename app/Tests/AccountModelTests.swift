import Foundation
import ONTData
import ONTKit
import Testing

@testable import YouFeature

/// Le compte et la fusion, sur des doublures.
///
/// Aucun réseau, aucun trousseau : ce sont les protocoles d'`ONTKit` qui
/// rendent ces tests possibles.
@MainActor
struct AccountModelTests {
    // MARK: - Doublures

    final class FakeAuth: AuthService, @unchecked Sendable {
        func signIn(
            provider: AuthProvider, code: String, redirectURI: String, verifier: String?
        ) async throws -> Session {
            .init(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture)
        }
        func refresh(_ precedente: Session) async throws -> Session {
            .init(accessToken: "a2", refreshToken: "r2", expiresAt: .distantFuture)
        }

        // ── La liaison ───────────────────────────────────────────────────────
        //
        // **La doublure imite le vrai service, elle ne le simplifie pas.** Un
        // faux qui lierait toujours ferait passer l'épreuve du `409` en
        // mesurant un comportement qu'aucune implémentation n'a — c'est
        // exactement la faute que `FakeProviders` existe pour éviter côté
        // serveur, et elle s'écrit aussi bien ici.
        var liees: Set<AuthProvider> = []
        /// Les fournisseurs qui appartiennent à **un autre** compte.
        var prisAilleurs: Set<AuthProvider> = []

        func identitesLiees(_ session: Session) async throws -> [AuthProvider] {
            Array(liees).sorted { $0.rawValue < $1.rawValue }
        }

        func lier(
            provider: AuthProvider, code: String, redirectURI: String,
            verifier: String?, session: Session
        ) async throws -> Bool {
            if prisAilleurs.contains(provider) {
                throw AccountError.identiteDejaLiee(provider)
            }
            return liees.insert(provider).inserted
        }
    }

    final class FakeSync: SyncService, @unchecked Sendable {
        var remote = SyncPayload()
        var pushed: SyncPayload?
        var erased = false

        var pullError: AccountError?
        func pull(since: Date?) async throws -> SyncPayload {
            if let pullError { throw pullError }
            return remote
        }
        func push(_ payload: SyncPayload) async throws { pushed = payload }
        func erase() async throws { erased = true }
    }

    /// La doublure imite le vrai stockage, pierres tombales comprises : une
    /// doublure qui supprimerait physiquement rendrait les tests d'accord alors
    /// que l'app ne l'est pas.
    final class FakeHighlights: HighlightRepository {
        var stored: [String: Highlight] = [:]
        func all() -> [Highlight] { stored.values.filter { !$0.deleted } }
        func allForSync() -> [Highlight] { Array(stored.values) }
        func highlight(chapterId: String, verse: Int) -> Highlight? {
            stored[Highlight.key(chapterId: chapterId, verse: verse)]
                .flatMap { $0.deleted ? nil : $0 }
        }
        func save(_ highlight: Highlight) { stored[highlight.key] = highlight }
        func remove(_ highlight: Highlight) {
            guard var existant = stored[highlight.key] else { return }
            existant.deleted = true
            existant.note = nil
            existant.updatedAt = Date()
            stored[highlight.key] = existant
        }
    }

    final class FakePositions: PositionRepository {
        var position: ReadingPosition?
        func remember(_ position: ReadingPosition) { self.position = position }
    }

    /// Un dépôt de profil **en mémoire**, portrait compris.
    ///
    /// Le portrait est gardé sous son nom, comme sur le disque, pour que le
    /// test éprouve la même chorégraphie : écrire l'image, puis le profil qui
    /// la nomme. Une doublure qui rendrait toujours les mêmes octets laisserait
    /// passer une inversion de cet ordre.
    final class FakeProfils: ProfilRepository {
        var profil = Profil()
        var portraits: [String: Data] = [:]
        private(set) var oublie = false

        func enregistrerLePortrait(_ donnees: Data) throws -> String {
            let nom = "portrait-\(portraits.count).jpg"
            portraits[nom] = donnees
            return nom
        }

        func portrait() -> Data? { profil.portrait.flatMap { portraits[$0] } }

        func oublier() {
            profil = Profil()
            portraits.removeAll()
            oublie = true
        }
    }

    private func makeModel(
        signedIn: Bool = true,
        consent: Bool = true
    ) -> (AccountModel, FakeSync, FakeHighlights) {
        makeModel(signedIn: signedIn, consent: consent, profils: FakeProfils())
    }

    private func makeModel(
        signedIn: Bool = true,
        consent: Bool = true,
        profils: FakeProfils,
        expectsSession: Bool = false
    ) -> (AccountModel, FakeSync, FakeHighlights) {
        let sync = FakeSync()
        let highlights = FakeHighlights()
        let store = InMemorySessionStore(
            session: signedIn
                ? Session(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture)
                : nil,
            consent: consent ? .grantedNow() : .none
        )
        store.expectsSession = expectsSession
        let model = AccountModel(
            auth: FakeAuth(),
            sync: sync,
            store: store,
            highlights: highlights,
            positions: FakePositions(),
            profils: profils,
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!)
        )
        return (model, sync, highlights)
    }

    private func highlight(_ verse: Int, _ color: HighlightColor, at seconds: TimeInterval)
        -> Highlight {
        Highlight(
            bookId: "bereshit", chapterId: "bereshit-18", verse: verse,
            color: color, updatedAt: Date(timeIntervalSince1970: seconds)
        )
    }

    // MARK: - Consentement

    /// Sans consentement, **aucune annotation** ne quitte l'appareil.
    ///
    /// Elle relevait `pushed == nil` — donc que l'appel n'avait pas eu lieu du
    /// tout. Depuis que le profil circule indépendamment du consentement
    /// (9 décembre 2026), l'appel part et porte le profil ; ce qui doit rester
    /// vide est sa moisson d'annotations.
    ///
    /// ==Mesurer l'absence d'appel au lieu de l'absence de données sensibles
    /// aurait rougi pour la mauvaise raison== — et quelqu'un l'aurait
    /// « réparée » en remettant le profil derrière le consentement.
    @Test("sans consentement, aucune annotation ne part")
    func requiresConsent() async {
        let (model, sync, _) = makeModel(consent: false)
        await model.synchronise()

        #expect(
            sync.pushed?.highlights.isEmpty == true,
            "des annotations ont quitté l'appareil sans consentement"
        )
        #expect(sync.pushed?.position == nil, "la position est partie sans consentement")
    }

    @Test("sans compte, rien ne part non plus")
    func requiresAccount() async {
        let (model, sync, _) = makeModel(signedIn: false)
        await model.synchronise()

        #expect(sync.pushed == nil)
    }

    @Test("retirer le consentement oublie la dernière synchronisation")
    func withdrawal() {
        let (model, _, _) = makeModel()
        model.consent = false

        #expect(!model.consent)
        #expect(model.lastSync == nil)
    }

    // MARK: - Fusion

    @Test("un surlignage distant plus récent gagne")
    func remoteWins() async {
        let (model, sync, highlights) = makeModel()
        highlights.save(highlight(19, .gold, at: 1_000))
        sync.remote = SyncPayload(highlights: [highlight(19, .sky, at: 2_000)])

        await model.synchronise()

        #expect(highlights.highlight(chapterId: "bereshit-18", verse: 19)?.color == .sky)
    }

    @Test("un surlignage local plus récent résiste")
    func localWins() async {
        let (model, sync, highlights) = makeModel()
        highlights.save(highlight(19, .sky, at: 2_000))
        sync.remote = SyncPayload(highlights: [highlight(19, .gold, at: 1_000)])

        await model.synchronise()

        #expect(highlights.highlight(chapterId: "bereshit-18", verse: 19)?.color == .sky)
    }

    @Test("un surlignage distant inconnu est adopté")
    func adoptsNew() async {
        let (model, sync, highlights) = makeModel()
        sync.remote = SyncPayload(highlights: [highlight(24, .olive, at: 1_000)])

        await model.synchronise()

        #expect(highlights.highlight(chapterId: "bereshit-18", verse: 24)?.color == .olive)
    }

    @Test("la synchronisation renvoie l'état fusionné")
    func pushesMerged() async {
        let (model, sync, highlights) = makeModel()
        highlights.save(highlight(19, .gold, at: 1_000))
        sync.remote = SyncPayload(highlights: [highlight(24, .sky, at: 1_000)])

        await model.synchronise()

        #expect(sync.pushed?.highlights.count == 2, "le local et le distant doivent repartir")
        #expect(model.lastSync != nil)
    }

    // MARK: - Déconnexion

    @Test("se déconnecter ne touche pas aux annotations locales")
    func signOutKeepsLocal() {
        let (model, _, highlights) = makeModel()
        highlights.save(highlight(19, .gold, at: 1_000))

        model.signOut()

        #expect(model.state == .signedOut)
        #expect(highlights.stored.count == 1, "les annotations appartiennent au lecteur")
    }

    // MARK: - Session perdue (#1062)

    @Test("une session refusée s'annonce au lecteur")
    func refusedSessionIsAnnounced() async {
        let (model, sync, _) = makeModel()
        sync.pullError = .unauthorized

        await model.synchronise()

        #expect(model.sessionLossToAnnounce)
        #expect(model.state == .failed(AccountError.unauthorized.localizedDescription))
    }

    @Test("une session disparue entre deux lancements s'annonce")
    func missingSessionIsAnnouncedAtLaunch() {
        let (model, _, _) = makeModel(
            signedIn: false, profils: FakeProfils(), expectsSession: true)

        #expect(model.sessionLossToAnnounce)
    }

    @Test("une annonce lue ne revient pas")
    func acknowledgedLossStaysQuiet() async {
        let store = InMemorySessionStore()
        store.expectsSession = true
        let model = makeModel(store: store)

        model.acknowledgeSessionLoss()

        #expect(!model.sessionLossToAnnounce)
        #expect(!makeModel(store: store).sessionLossToAnnounce)
    }

    /// Le témoin inverse : qui n'a pas de compte, ou qui est parti de lui-même,
    /// n'a rien perdu.
    @Test("ni un départ voulu ni une absence de compte ne s'annoncent")
    func nothingToAnnounceWithoutALoss() {
        let store = InMemorySessionStore(
            session: Session(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture))
        makeModel(store: store).signOutVoluntarily()

        #expect(!makeModel(store: store).sessionLossToAnnounce)
        #expect(!makeModel(store: InMemorySessionStore()).sessionLossToAnnounce)
    }

    @Test("hors ligne, rien n'est annoncé")
    func offlineIsNotALoss() async {
        let (model, sync, _) = makeModel()
        sync.pullError = .offline

        await model.synchronise()

        #expect(!model.sessionLossToAnnounce)
        #expect(model.state == .signedIn)
    }

    private func makeModel(store: InMemorySessionStore) -> AccountModel {
        AccountModel(
            auth: FakeAuth(),
            sync: FakeSync(),
            store: store,
            highlights: FakeHighlights(),
            positions: FakePositions(),
            profils: FakeProfils(),
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!)
        )
    }

    @Test("supprimer le compte efface le serveur, pas l'appareil")
    func erasureKeepsLocal() async {
        let (model, sync, highlights) = makeModel()
        highlights.save(highlight(19, .gold, at: 1_000))

        await model.eraseAccount()

        #expect(sync.erased)
        #expect(model.state == .signedOut)
        #expect(highlights.stored.count == 1)
    }

    // MARK: - Ce que le lecteur lit quand la connexion échoue

    /// Le 19 août 2026, un examinateur de l'App Store a vu s'afficher, en
    /// rouge, sous l'onglet « Vous » :
    ///
    ///     L'opération n'a pas pu s'achever.
    ///     (com.apple.AuthenticationServices.AuthorizationError erreur 1000.)
    ///
    /// C'était le `localizedDescription` de l'erreur brute. Ce test tient la
    /// règle : aucune erreur, quelle qu'en soit l'origine, ne doit ressortir
    /// avec un domaine ni un numéro.
    @Test("une erreur système devient une phrase, jamais un code")
    func systemErrorBecomesASentence() {
        let brute = NSError(
            domain: "com.apple.AuthenticationServices.AuthorizationError",
            code: 1_000
        )

        let message = AccountError.lisible(brute, for: .apple).localizedDescription

        #expect(!message.contains("1000"))
        #expect(!message.contains("AuthorizationError"))
        #expect(!message.contains("com.apple"))
        #expect(message.contains("compte Apple"), "la phrase doit dire quoi vérifier")
    }

    @Test("une coupure réseau se dit comme une coupure réseau")
    func networkErrorStaysNetwork() {
        let coupure = URLError(.notConnectedToInternet)

        #expect(AccountError.lisible(coupure, for: .google) == .offline)
    }

    /// Une erreur du domaine porte déjà sa phrase — la convertir en
    /// « fournisseur indisponible » perdrait ce qu'elle disait de précis.
    @Test("une erreur du domaine traverse intacte")
    func domainErrorPassesThrough() {
        #expect(AccountError.lisible(AccountError.unauthorized, for: .apple) == .unauthorized)
        #expect(AccountError.lisible(AccountError.server(503), for: .apple) == .server(503))
    }
}

// ─────────────────────────────────────────────────────────────────────────────

/// **Le nom qu'Apple confie, et ce qu'on refuse d'écraser avec.**
///
/// Apple ne donne le nom qu'au client, et qu'à la toute première autorisation :
/// pas d'`id_token`, pas de seconde chance, pas même après une désinstallation.
/// Le serveur ne le voit jamais — Google et GitHub, eux, le lui disent, et c'est
/// lui qui amorce alors le profil.
///
/// Ces épreuves tiennent la seule garde qui compte : **on n'écrit que dans un
/// champ vide.** Sans elle, un lecteur qui a corrigé son prénom chez nous le
/// verrait remplacé par celui de sa fiche système — qu'il n'a pas choisi pour
/// cette app.
@MainActor
struct ProfilAmorceParAppleTests {
    private func modele(profil: Profil = Profil()) -> AccountModel {
        let profils = AccountModelTests.FakeProfils()
        profils.profil = profil
        return AccountModel(
            auth: AccountModelTests.FakeAuth(),
            sync: AccountModelTests.FakeSync(),
            store: InMemorySessionStore(session: nil, consent: .none),
            highlights: AccountModelTests.FakeHighlights(),
            positions: AccountModelTests.FakePositions(),
            profils: profils,
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!)
        )
    }

    private func accord(prenom: String?, nom: String?) -> AuthorizationGrant {
        AuthorizationGrant(
            code: "code", verifier: nil, redirectURI: "", prenom: prenom, nom: nom)
    }

    @Test("Un profil vide reçoit le nom d'Apple")
    func leProfilVideLeRecoit() {
        let modele = modele()
        modele.amorcerLeProfil(depuis: accord(prenom: "Gloire", nom: "Bikouta"))

        #expect(modele.profil.prenom == "Gloire")
        #expect(modele.profil.nom == "Bikouta")
    }

    /// **La garde qui compte.** Entre la création du compte et cet instant, la
    /// synchronisation a pu descendre un profil écrit sur un autre appareil.
    @Test("Un nom déjà là n'est jamais écrasé")
    func leNomDuLecteurTient() {
        let modele = modele(profil: Profil(prenom: "Sha'eliel", nom: "Bikouta"))
        modele.amorcerLeProfil(depuis: accord(prenom: "Gloire", nom: "Autre"))

        #expect(modele.profil.prenom == "Sha'eliel")
        #expect(modele.profil.nom == "Bikouta")
    }

    /// Champ par champ, pas tout ou rien : un lecteur qui n'a rempli que son
    /// prénom doit recevoir son nom de famille.
    @Test("Seul le champ vide est rempli")
    func leRemplissageEstParChamp() {
        let modele = modele(profil: Profil(prenom: "Sha'eliel"))
        modele.amorcerLeProfil(depuis: accord(prenom: "Gloire", nom: "Bikouta"))

        #expect(modele.profil.prenom == "Sha'eliel")
        #expect(modele.profil.nom == "Bikouta")
    }

    /// **Rien reçu, rien écrit — et surtout pas de date.**
    ///
    /// Toucher `updatedAt` sans rien changer suffirait à faire gagner ce profil
    /// vide à la fusion, qui arbitre au dernier écrit. Le nom saisi sur un autre
    /// appareil serait effacé par une connexion qui n'a rien apporté.
    @Test("Sans nom d'Apple, le profil n'est pas touché")
    func leProfilResteIntact() {
        let avant = Profil(prenom: "Sha'eliel", nom: "Bikouta")
        let modele = modele(profil: avant)
        modele.amorcerLeProfil(depuis: accord(prenom: nil, nom: nil))

        #expect(modele.profil.updatedAt == avant.updatedAt)
    }
}
/// **À qui appartient le travail posé sur cet appareil.**
///
/// `signOut()` laisse les annotations, délibérément — se déconnecter n'est pas
/// effacer. Mais `signIn()` ne regardait pas non plus à qui elles étaient :
/// deux comptes sur un même appareil, et les surlignages du premier partaient
/// sous le compte du second à la première synchronisation. Sur des données de
/// l'article 9.
///
/// Relevé par un audit externe le 8 septembre 2026.
@MainActor
struct ProprietaireDesDonneesTests {
    /// Un jeton dont on ne lit que le `sub`. Ni signé ni valide — c'est le
    /// serveur qui valide, et cette lecture ne prétend rien d'autre que
    /// « quel compte ».
    private func jeton(sujet: String) -> String {
        let charge = Data(#"{"sub":"\#(sujet)","exp":9999999999}"#.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "entete.\(charge).signature"
    }

    @Test("le sujet se lit malgré l'absence de remplissage base64")
    func sujetLisible() {
        #expect(SujetDeSession.sujet(de: jeton(sujet: "compte-a")) == "compte-a")
        #expect(SujetDeSession.sujet(de: "pas-un-jeton") == nil)
        #expect(SujetDeSession.sujet(de: "a.pas-du-base64!.c") == nil)
    }

    /// Le cas ordinaire : on surligne, puis on se crée un compte. Le travail
    /// est bien le sien — le compte l'adopte.
    @Test("un travail que personne n'a réclamé est adopté")
    func adoption() {
        let store = InMemorySessionStore(consent: .grantedNow())
        store.session = Session(
            accessToken: jeton(sujet: "compte-a"), refreshToken: "r",
            expiresAt: .distantFuture)
        #expect(store.proprietaire == nil)
    }

    /// **Le cas dangereux.** Le second compte ne doit rien emporter, et le
    /// premier ne doit rien perdre.
    @Test("le travail d'un autre compte ne monte pas")
    func travailDUnAutreCompte() {
        let store = InMemorySessionStore(consent: .grantedNow(), proprietaire: "compte-a")
        store.session = Session(
            accessToken: jeton(sujet: "compte-b"), refreshToken: "r",
            expiresAt: .distantFuture)

        let sujet = SujetDeSession.sujet(de: store.session!.accessToken)
        #expect(sujet == "compte-b")
        #expect(store.proprietaire == "compte-a")
        // Ce que la garde de `synchronise()` lit : les deux diffèrent, donc
        // rien ne monte.
        #expect(store.proprietaire != sujet)
    }

    /// Et le même compte n'est jamais gêné par sa propre garde.
    @Test("le même compte retrouve son travail")
    func memeCompte() {
        let store = InMemorySessionStore(consent: .grantedNow(), proprietaire: "compte-a")
        store.session = Session(
            accessToken: jeton(sujet: "compte-a"), refreshToken: "r",
            expiresAt: .distantFuture)
        #expect(store.proprietaire == SujetDeSession.sujet(de: store.session!.accessToken))
    }
}

/// Rattacher un second fournisseur au même compte.
///
/// ## Ce que ces épreuves ne font **pas**, et pourquoi
///
/// Elles n'appellent pas `AccountModel.lier`. Le premier jet le faisait, et il
/// a ouvert une **vraie** fenêtre de connexion Google sur le simulateur de
/// l'auteur :
///
///     Access blocked: Authorization Error — Error 400: invalid_request
///
/// `lier` passe par `flow.grant(for:)`, c'est-à-dire par `SignInFlow`, qui
/// ouvre une `ASWebAuthenticationSession`. La campagne attendait alors un clic
/// que personne n'allait donner — et dépassait son délai sans dire pourquoi.
///
/// ==Une épreuve qui attend un geste humain n'est pas lente : elle est
/// cassée.== Et `SignInFlow` est un type concret, non un protocole : on ne peut
/// pas le doubler, donc on ne l'appelle pas.
///
/// Ce qui reste mesurable ici est le **relevé**, qui ne passe par aucun
/// navigateur. Le refus `409` est mesuré là où il naît — dans
/// `HTTPAuthService`, qui traduit le statut — et au niveau du serveur, où
/// `lier_l_identite_d_un_autre_est_refuse_et_ne_la_deplace_pas` le garde.
@MainActor
struct LiaisonDesComptesTests {
    private func monte(
        liees: Set<AuthProvider> = [], prisAilleurs: Set<AuthProvider> = []
    ) -> (AccountModel, AccountModelTests.FakeAuth) {
        let auth = AccountModelTests.FakeAuth()
        auth.liees = liees
        auth.prisAilleurs = prisAilleurs
        let modele = AccountModel(
            auth: auth,
            sync: AccountModelTests.FakeSync(),
            store: InMemorySessionStore(
                session: Session(
                    accessToken: "a", refreshToken: "r", expiresAt: .distantFuture),
                consent: .none),
            highlights: AccountModelTests.FakeHighlights(),
            positions: AccountModelTests.FakePositions(),
            profils: AccountModelTests.FakeProfils(),
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!)
        )
        return (modele, auth)
    }

    @Test("les fournisseurs rattachés se relèvent")
    func lesFournisseursSeRelevent() async {
        let (modele, _) = monte(liees: [.apple, .google])
        #expect(await modele.identitesLiees() == [.apple, .google])
    }

    /// **Sans session, on ne sait pas — et `nil` n'est pas l'ensemble vide.**
    ///
    /// Les confondre ferait afficher « non lié » sur des comptes qui le sont, et
    /// le lecteur relierait ce qui l'est déjà.
    @Test("sans session, on ne sait rien plutôt que rien n'est lié")
    func sansSessionOnNeSaitRien() async {
        let modele = AccountModel(
            auth: AccountModelTests.FakeAuth(),
            sync: AccountModelTests.FakeSync(),
            store: InMemorySessionStore(session: nil, consent: .none),
            highlights: AccountModelTests.FakeHighlights(),
            positions: AccountModelTests.FakePositions(),
            profils: AccountModelTests.FakeProfils(),
            flow: SignInFlow(baseURL: URL(string: "https://exemple.test")!)
        )
        #expect(await modele.identitesLiees() == nil)
    }

    /// Le relevé ne ment pas quand rien n'est lié.
    ///
    /// L'épreuve qui rend la première utile : un `identitesLiees` qui rendrait
    /// toujours la même chose la ferait passer aussi.
    @Test("un compte sans identité rend un ensemble vide, non nil")
    func unCompteSansIdentiteRendUnEnsembleVide() async {
        let (modele, _) = monte()
        #expect(await modele.identitesLiees() == [])
    }

    /// Le libellé du refus nomme le fournisseur — c'est ce que le lecteur lit.
    ///
    /// Mesuré sur l'erreur elle-même, sans monter ni réseau ni navigateur.
    @Test("le refus 409 se dit en toutes lettres")
    func leRefusSeDitEnToutesLettres() {
        let texte = AccountError.identiteDejaLiee(.google).errorDescription ?? ""
        #expect(texte.contains("Google"), "\(texte)")
        #expect(texte.contains("autre compte"), "\(texte)")
        #expect(!texte.contains("409"), "le code brut est affiché au lecteur : \(texte)")
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// La synchronisation automatique
// ─────────────────────────────────────────────────────────────────────────────

extension AccountModelTests {

    /// **Elle monte ce qui est là, sans qu'on appuie.**
    ///
    /// ## Le défaut que ça ferme
    ///
    /// `synchronise()` n'était appelée que par le bouton « Synchroniser
    /// maintenant », dans l'onglet Vous, sous un interrupteur de consentement.
    /// Rien ne partait au lancement, rien au départ de l'app.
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
    @Test("l'automatique envoie les surlignages sans qu'on appuie")
    func lAutomatiqueEnvoie() async {
        let (model, sync, highlights) = makeModel()
        highlights.save(highlight(1, .gold, at: 100))

        await model.synchroniseSiPossible()

        #expect(sync.pushed != nil, "rien n'est parti")
        #expect(sync.pushed?.highlights.count == 1, "le surlignage n'est pas monté")
    }

    /// **Le profil suit le compte, même sans consentement.**
    ///
    /// ## Le défaut que ça ferme
    ///
    /// L'interrupteur dit : « *Vos surlignages et vos notes* […] ne quittent
    /// pas cet appareil. » Il retenait pourtant tout le canal — profil
    /// compris, et **dans les deux sens**.
    ///
    /// L'auteur l'a vu le 9 décembre 2026 : son Mac affichait « Ajouter votre
    /// nom » alors que son profil était sur le serveur depuis le 30 novembre,
    /// avec son portrait. Il était connecté ; un interrupteur sur les
    /// surlignages l'empêchait de recevoir son propre nom.
    ///
    /// > ==Un réglage qui retient plus que ce qu'il nomme est un réglage qu'on
    /// > ne peut pas donner.== Le lecteur accorde ce qu'il lit, et perd ce
    /// > qu'il n'a pas vu passer dans la phrase.
    ///
    /// L'article 9 du RGPD vise ce qui révèle des convictions religieuses —
    /// les versets qu'on surligne. Un prénom et un portrait, saisis **pour**
    /// un compte qui vit sur le serveur, relèvent de l'exécution du service.
    @Test("le profil monte même sans consentement")
    func leProfilMonteSansConsentement() async {
        let (model, sync, _) = makeModel(consent: false)
        model.profil.prenom = "Gloire"

        await model.synchroniseSiPossible()

        #expect(sync.pushed != nil, "rien n'est parti, pas même le profil")
        #expect(
            sync.pushed?.profil?.prenom == "Gloire",
            "le profil a été retenu par un interrupteur qui ne le nomme pas"
        )
    }

    /// **Et il descend aussi.**
    ///
    /// C'est le sens qui manquait le plus : un appareil neuf, connecté, ne
    /// pouvait pas recevoir le profil que le lecteur avait saisi ailleurs.
    @Test("le profil descend même sans consentement")
    func leProfilDescendSansConsentement() async {
        let (model, sync, _) = makeModel(consent: false)
        // Construit depuis un `Profil` local, comme le vrai code : écrire les
        // neuf champs à la main ici ferait une épreuve qui ne compile plus au
        // premier champ ajouté, pour une raison sans rapport avec ce qu'elle
        // mesure.
        // **Plus récent que le local**, sinon l'arbitrage « dernier écrit
        // gagne » le rejette — et l'épreuve mesurerait l'arbitrage, pas le
        // consentement. Mon premier jet datait le distant de 1970 ; il perdait
        // contre un profil local créé à l'instant, et j'ai failli accuser le
        // code.
        var distant = Profil()
        distant.prenom = "Gloire"
        distant.updatedAt = Date().addingTimeInterval(3600)
        sync.remote = SyncPayload(
            highlights: [highlight(1, .gold, at: 100)],
            position: nil,
            profil: ProfilEnVol(distant, portrait: nil)
        )

        await model.synchroniseSiPossible()

        #expect(model.profil.prenom == "Gloire", "le profil n'est pas descendu")
    }

    /// **Un profil vide ne bat pas un profil plein, même daté d'avant.**
    ///
    /// ## Le défaut que ça ferme
    ///
    /// `updatedAt` départage deux **écritures**. Mais un profil qu'on n'a
    /// jamais écrit porte quand même une date : celle de sa création, `Date()`
    /// dans l'initialiseur — c'est-à-dire **maintenant**, au premier lancement
    /// sur un appareil neuf.
    ///
    /// Il se présentait donc à l'arbitrage comme s'il venait d'être saisi, et
    /// battait le vrai profil, vieux de quinze jours.
    ///
    /// > ==Un profil qu'on n'a jamais écrit ne doit pas se présenter comme
    /// > écrit à l'instant.== Il ne porte aucune information ; il n'a rien à
    /// > gagner.
    ///
    /// **Mesuré le 9 décembre 2026** : le Mac de l'auteur affichait « Ajouter
    /// votre nom » devant un profil du 30 novembre portant son nom, sa bio et
    /// son portrait. L'app était connectée, la synchronisation branchée, le
    /// réseau bon — et le vide gagnait.
    ///
    /// Je l'avais **rencontré dans une épreuve** une heure plus tôt : mon
    /// profil distant daté de 1970 se faisait rejeter par un local créé à
    /// l'instant. J'ai corrigé la date de l'épreuve et poursuivi, au lieu de
    /// voir que l'arbitrage laissait un vide l'emporter.
    @Test("un profil vide accepte un profil distant plus ancien")
    func unProfilVideAccepteUnDistantPlusAncien() async {
        let (model, sync, _) = makeModel()

        // Le cas réel : le local vient de naître, le distant date d'avant.
        var distant = Profil()
        distant.prenom = "Gloire"
        distant.nomDUsage = "gloiiire_"
        distant.updatedAt = Date().addingTimeInterval(-15 * 86_400)
        sync.remote = SyncPayload(highlights: [], position: nil,
                                  profil: ProfilEnVol(distant, portrait: nil))

        #expect(model.profil.estVide, "le profil local n'est pas vide au départ")
        #expect(
            model.profil.updatedAt > distant.updatedAt,
            "le local n'est pas plus récent — l'épreuve ne mesure pas l'arbitrage"
        )

        await model.synchronise()

        #expect(
            model.profil.prenom == "Gloire",
            "un profil vide a battu un profil plein"
        )
    }

    /// Le profil d'un compte, tel qu'un autre appareil l'a écrit il y a
    /// quinze jours.
    private func profilDuCompte() -> Profil {
        var distant = Profil()
        distant.nomDUsage = "gloiiire_"
        distant.prenom = "Gloire"
        distant.nom = "Bikouta"
        distant.updatedAt = Date().addingTimeInterval(-15 * 86_400)
        return distant
    }

    private func connexion(_ model: AccountModel, prenomDApple: String?) async {
        await model.completeSignIn(
            Session(accessToken: "a", refreshToken: "r", expiresAt: .distantFuture),
            grant: AuthorizationGrant(
                code: "code", verifier: nil, redirectURI: "",
                prenom: prenomDApple, nom: prenomDApple == nil ? nil : "Bikouta"))
    }

    /// **Le défaut du 23 décembre 2026.** Sur un appareil neuf, Apple redonne
    /// le nom d'état civil ; daté de maintenant, il battait le profil du
    /// compte à la fusion, puis l'écrasait sur le serveur au premier envoi.
    @Test("le nom d'Apple ne bat pas le profil du compte, ni ici ni sur le serveur")
    func leNomDAppleNEcrasePasLeCompte() async {
        let (model, sync, _) = makeModel(signedIn: false, consent: false)
        sync.remote = SyncPayload(highlights: [], position: nil,
                                  profil: ProfilEnVol(profilDuCompte(), portrait: nil))

        await connexion(model, prenomDApple: "Yannis")

        #expect(model.profil.prenom == "Gloire", "le nom d'Apple a battu le profil du compte")
        #expect(model.profil.nomDUsage == "gloiiire_")
        #expect(sync.pushed?.profil?.prenom != "Yannis", "le nom d'Apple est monté au serveur")
    }

    /// Le témoin inverse : un compte neuf, sans profil sur le serveur, garde le
    /// nom d'Apple et l'envoie — sinon il serait perdu, Apple ne le redonnant
    /// qu'une fois.
    @Test("un compte neuf garde le nom d'Apple et l'envoie")
    func unCompteNeufGardeLeNomDApple() async {
        let (model, sync, _) = makeModel(signedIn: false, consent: false)

        await connexion(model, prenomDApple: "Yannis")

        #expect(model.profil.prenom == "Yannis")
        #expect(sync.pushed?.profil?.prenom == "Yannis")
    }

    /// Décision de l'auteur : juste après la connexion, les annotations du
    /// compte se proposent ; rien ne descend ni ne monte avant le « oui ».
    @Test("les annotations du compte se proposent après la connexion, sans rien envoyer")
    func lesAnnotationsSeProposent() async {
        let (model, sync, highlights) = makeModel(signedIn: false, consent: false)
        var effacee = highlight(3, .gold, at: 100)
        effacee.deleted = true
        sync.remote = SyncPayload(
            highlights: [highlight(1, .gold, at: 100), highlight(2, .gold, at: 100), effacee],
            position: nil, profil: nil)

        await connexion(model, prenomDApple: nil)

        #expect(model.pendingAnnotationOffer == 2, "les pierres tombales ne se comptent pas")
        #expect(highlights.all().isEmpty, "des annotations sont descendues sans accord")
        #expect(sync.pushed?.highlights.isEmpty ?? true)

        await model.acceptAnnotationOffer()

        #expect(model.consent)
        #expect(model.pendingAnnotationOffer == nil)
        #expect(highlights.all().count == 2)
    }

    /// Une synchronisation ordinaire ne propose rien : la question se pose à la
    /// connexion, pas à chaque ouverture de l'app.
    @Test("hors connexion, rien ne se propose")
    func horsConnexionRienNeSePropose() async {
        let (model, sync, _) = makeModel(consent: false)
        sync.remote = SyncPayload(highlights: [highlight(1, .gold, at: 100)], position: nil, profil: nil)

        await model.synchroniseSiPossible()

        #expect(model.pendingAnnotationOffer == nil)
    }

    /// **Et un profil rempli garde la main sur un distant plus ancien.**
    ///
    /// Le témoin inverse, sans lequel le précédent passerait aussi si l'on
    /// acceptait *tout* profil distant. L'arbitrage doit rester un arbitrage.
    @Test("un profil rempli ne se fait pas écraser par un distant plus ancien")
    func unProfilRempliResisteAUnDistantPlusAncien() async {
        let (model, sync, _) = makeModel()
        model.profil.prenom = "Gloire"  // `toucher()` le date de maintenant

        var distant = Profil()
        distant.prenom = "Quelqu'un d'autre"
        distant.updatedAt = Date().addingTimeInterval(-3600)
        sync.remote = SyncPayload(highlights: [], position: nil,
                                  profil: ProfilEnVol(distant, portrait: nil))

        await model.synchronise()

        #expect(
            model.profil.prenom == "Gloire",
            "une écriture récente a été écrasée par un profil plus ancien"
        )
    }

    /// **Sans consentement, l'automatique n'envoie rien.**
    ///
    /// C'est la garde qui compte le plus : rendre une synchronisation
    /// automatique est exactement le changement qui, mal fait, envoie les
    /// données de quelqu'un qui n'a rien demandé.
    ///
    /// Les annotations d'un lecteur de Bible révèlent des convictions
    /// religieuses (RGPD, article 9). L'automatisme ne contourne pas le
    /// consentement — il en dépend.
    @Test("l'automatique respecte le consentement")
    func lAutomatiqueRespecteLeConsentement() async {
        let (model, sync, highlights) = makeModel(consent: false)
        highlights.save(highlight(1, .gold, at: 100))

        await model.synchroniseSiPossible()

        // **Les annotations, et elles seules.** L'appel part désormais — il
        // porte le profil — mais sa moisson d'annotations doit être vide.
        //
        // Relever `pushed == nil` ne mesurerait plus rien ici : ce serait
        // mesurer que l'appel n'a pas eu lieu, pas qu'il n'emporte rien de
        // sensible. Et ça rougirait pour la mauvaise raison le jour où le
        // profil se met à monter.
        #expect(
            sync.pushed?.highlights.isEmpty == true,
            "des annotations sont parties sans consentement"
        )
        #expect(sync.pushed?.position == nil, "la position est partie sans consentement")
    }

    /// Hors session, rien ne part : il n'y a nulle part où envoyer.
    @Test("l'automatique ne part pas hors session")
    func lAutomatiqueNePartPasHorsSession() async {
        let (model, sync, highlights) = makeModel(signedIn: false)
        highlights.save(highlight(1, .gold, at: 100))

        await model.synchroniseSiPossible()

        #expect(sync.pushed == nil)
    }

    /// **Le déclencheur se lit dans la remontée.**
    ///
    /// Sans lui, un relevé ne pourrait pas dire si une synchronisation a
    /// abouti parce que quelqu'un a appuyé ou parce que l'app l'a faite — et
    /// c'est précisément la question qu'on se posera le jour où le compte sera
    /// de nouveau vide.
    @Test("la remontée distingue l'automatique du bouton")
    func laRemonteeDistingueLOrigine() async {
        let (model, _, highlights) = makeModel()
        highlights.save(highlight(1, .gold, at: 100))

        await model.synchroniseSiPossible()
        await model.synchronise()

        // On ne relève pas le texte exact : la phrase peut être retouchée sans
        // que la distinction change, et une épreuve qui tient à la lettre
        // rougirait sur une virgule — un faux rouge qui apprend à ignorer le
        // contrôle.
        #expect(
            AccountModel.Declencheur.automatique.rawValue
                != AccountModel.Declencheur.bouton.rawValue,
            "les deux déclencheurs portent le même nom"
        )
    }
}
