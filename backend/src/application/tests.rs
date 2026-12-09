//! Les cas d'usage, éprouvés sur des doublures en mémoire.
//!
//! Aucun réseau, aucun compte AWS : c'est tout l'intérêt des ports. On teste
//! la logique — rotation des jetons, arbitrage des conflits, création de
//! compte — et non la capacité d'AWS à répondre.

use std::collections::HashMap;
use std::sync::Mutex;

use super::*;
use crate::domain::sync::{Highlight, Position, ProfilLecteur};
use crate::domain::ExternalIdentity;

// ─────────────────────────────────────────────────────────────────────────────
// Doublures
// ─────────────────────────────────────────────────────────────────────────────

pub(crate) struct FakeProvider {
    identity: ExternalIdentity,
    accept: bool,
}

#[async_trait::async_trait]
impl IdentityProvider for FakeProvider {
    async fn exchange(
        &self,
        _provider: Provider,
        _origine: Origine,
        _code: &str,
        _redirect_uri: &str,
        _verifier: Option<&str>,
    ) -> Result<ExternalIdentity, DomainError> {
        if self.accept {
            Ok(self.identity.clone())
        } else {
            Err(DomainError::ProviderRejected)
        }
    }
}

/// Un fournisseur qui rend **une identité distincte par fournisseur**.
///
/// `FakeProvider` porte une identité fixe, qu'il rend quel que soit le
/// fournisseur demandé. Il ne peut donc pas servir ici : lier Google à un
/// compte Apple exige deux identités distinctes, et un faux qui rendrait la
/// même ferait passer la liaison pour idempotente — l'épreuve du compte unique
/// mesurerait alors son propre montage.
pub(crate) struct FakeProviders;

#[async_trait::async_trait]
impl IdentityProvider for FakeProviders {
    async fn exchange(
        &self,
        provider: Provider,
        _origine: Origine,
        _code: &str,
        _redirect_uri: &str,
        _verifier: Option<&str>,
    ) -> Result<ExternalIdentity, DomainError> {
        Ok(ExternalIdentity {
            provider,
            subject: format!("sujet-chez-{}", provider.as_str()),
            email: None,
            prenom: None,
            nom: None,
            bio: None,
        })
    }
}

#[derive(Default)]
pub(crate) struct FakeUsers {
    identities: Mutex<HashMap<String, UserId>>,
    refresh: Mutex<HashMap<String, UserId>>,
    erased: Mutex<Vec<UserId>>,
}

#[async_trait::async_trait]
impl UserRepository for FakeUsers {
    async fn find_by_identity(
        &self,
        identity: &ExternalIdentity,
    ) -> Result<Option<UserId>, DomainError> {
        Ok(self
            .identities
            .lock()
            .unwrap()
            .get(&identity.key())
            .cloned())
    }

    async fn create(&self, identity: &ExternalIdentity) -> Result<UserId, DomainError> {
        let user = UserId::new();
        self.identities
            .lock()
            .unwrap()
            .insert(identity.key(), user.clone());
        Ok(user)
    }

    /// Le faux dépôt doit rendre **les trois** réponses, et pas seulement la
    /// facile.
    ///
    /// Un faux qui lierait toujours sans regarder rendrait vertes les épreuves
    /// du vol d'identité et de l'idempotence, en mesurant un comportement
    /// qu'aucune implémentation réelle n'a. Il réimplémente donc la règle :
    /// libre → `Neuf`, à moi → `DejaAuMien`, à un autre → refus.
    async fn link_identity(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<LienDIdentite, DomainError> {
        let mut identites = self.identities.lock().unwrap();
        match identites.get(&identity.key()) {
            Some(proprietaire) if proprietaire.0 == user.0 => Ok(LienDIdentite::DejaAuMien),
            Some(_) => Err(DomainError::IdentiteDejaLiee),
            None => {
                identites.insert(identity.key(), user.clone());
                Ok(LienDIdentite::Neuf)
            }
        }
    }

    async fn identities(&self, user: &UserId) -> Result<Vec<String>, DomainError> {
        Ok(self
            .identities
            .lock()
            .unwrap()
            .iter()
            .filter(|(_, proprietaire)| proprietaire.0 == user.0)
            .map(|(cle, _)| cle.clone())
            .collect())
    }

    async fn store_refresh(
        &self,
        user: &UserId,
        digest: &str,
        _expires_at: i64,
    ) -> Result<(), DomainError> {
        self.refresh
            .lock()
            .unwrap()
            .insert(digest.to_string(), user.clone());
        Ok(())
    }

    async fn consume_refresh(&self, digest: &str) -> Result<UserId, DomainError> {
        self.refresh
            .lock()
            .unwrap()
            .remove(digest)
            .ok_or(DomainError::SessionInvalid)
    }

    /// **Et l'effacement emporte les liens d'identité**, comme chez DynamoDB.
    ///
    /// La doublure ne le faisait pas — elle n'enregistrait que le compte effacé.
    /// L'épreuve du jeton qui ne survit pas à l'effacement passait donc sans
    /// jamais mesurer la suppression du lien, et une reconnexion par le même
    /// fournisseur aurait retrouvé un compte censé effacé sans rien faire
    /// rougir.
    ///
    /// Le vrai dépôt réunit deux sources — les miroirs `IDENTITY#…` et
    /// l'attribut `idp` du profil. Ici, une seule table porte les deux rôles :
    /// retirer toutes les entrées de ce compte équivaut aux deux.
    async fn erase(&self, user: &UserId) -> Result<(), DomainError> {
        self.identities
            .lock()
            .unwrap()
            .retain(|_, proprietaire| proprietaire.0 != user.0);
        self.erased.lock().unwrap().push(user.clone());
        Ok(())
    }

    /// **La doublure imite le vrai dépôt, elle ne le simplifie pas.** Chez
    /// DynamoDB, `erase` supprime la partition entière, profil compris : un
    /// compte effacé n'existe plus. Une doublure qui répondrait toujours `true`
    /// rendrait vertes des épreuves qui ne mesurent rien — c'est exactement ce
    /// qui laisse un trou d'authentification passer.
    async fn exists(&self, user: &UserId) -> Result<bool, DomainError> {
        Ok(!self.erased.lock().unwrap().contains(user))
    }
}

#[derive(Default)]
pub(crate) struct FakeSync {
    highlights: Mutex<Vec<Highlight>>,
    position: Mutex<Option<Position>>,
    profil: Mutex<Option<ProfilLecteur>>,
}

#[async_trait::async_trait]
impl SyncRepository for FakeSync {
    async fn highlights(
        &self,
        _user: &UserId,
        since: Option<i64>,
    ) -> Result<Vec<Highlight>, DomainError> {
        let all = self.highlights.lock().unwrap().clone();
        Ok(match since {
            Some(cutoff) => all.into_iter().filter(|h| h.updated_at > cutoff).collect(),
            None => all,
        })
    }

    async fn position(&self, _user: &UserId) -> Result<Option<Position>, DomainError> {
        Ok(self.position.lock().unwrap().clone())
    }

    async fn profil(&self, _user: &UserId) -> Result<Option<ProfilLecteur>, DomainError> {
        Ok(self.profil.lock().unwrap().clone())
    }

    async fn set_profil(&self, _user: &UserId, profil: &ProfilLecteur) -> Result<(), DomainError> {
        *self.profil.lock().unwrap() = Some(profil.clone());
        Ok(())
    }

    async fn upsert_highlight(
        &self,
        _user: &UserId,
        highlight: &Highlight,
    ) -> Result<(), DomainError> {
        let mut all = self.highlights.lock().unwrap();
        match all
            .iter_mut()
            .find(|h| h.sort_key() == highlight.sort_key())
        {
            Some(existing) => *existing = highlight.clone(),
            None => all.push(highlight.clone()),
        }
        Ok(())
    }

    async fn set_position(&self, _user: &UserId, position: &Position) -> Result<(), DomainError> {
        *self.position.lock().unwrap() = Some(position.clone());
        Ok(())
    }
}

pub(crate) struct FixedClock(OffsetDateTime);

impl Clock for FixedClock {
    fn now(&self) -> OffsetDateTime {
        self.0
    }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Une identité **sans nom** — celle d'Apple, qui n'en donne jamais au serveur.
fn identity() -> ExternalIdentity {
    ExternalIdentity {
        provider: Provider::Apple,
        subject: "001234.abcdef".into(),
        email: Some("lecteur@example.com".into()),
        prenom: None,
        nom: None,
        bio: None,
    }
}

/// Une identité **avec un nom** — celle de Google ou de GitHub.
fn identite_nommee() -> ExternalIdentity {
    ExternalIdentity {
        provider: Provider::Google,
        subject: "google-001".into(),
        email: Some("lecteur@example.com".into()),
        prenom: Some("Gloire".into()),
        nom: Some("Bikouta".into()),
        bio: None,
    }
}

fn app(accept: bool) -> (App, Arc<FakeUsers>, Arc<FakeSync>) {
    app_avec(identity(), accept)
}

/// Le même montage, avec l'identité qu'on veut éprouver.
fn app_avec(identite: ExternalIdentity, accept: bool) -> (App, Arc<FakeUsers>, Arc<FakeSync>) {
    let users = Arc::new(FakeUsers::default());
    let sync = Arc::new(FakeSync::default());

    let app = App {
        droits: Default::default(),
        atelier: None,
        // La diffusion n'est pas branchée dans ces tests : ils portent sur
        // l'authentification et la synchronisation, où un appareil n'a rien à
        // faire. `None` est ici l'état correct, pas un raccourci.
        appareils: None,
        notificateur: None,
        secret_diffusion: None,
        identity: Arc::new(FakeProvider {
            identity: identite,
            accept,
        }),
        users: users.clone(),
        sync: sync.clone(),
        tokens: TokenIssuer::new("secret-de-test"),
        clock: Arc::new(FixedClock(OffsetDateTime::now_utc())),
        // Ces épreuves portent sur l'authentification et la synchronisation,
        // pas sur ce qui est installé : on offre tout, pour que l'offre ne soit
        // jamais la raison d'un échec ici.
        capacites: crate::domain::capacites::Capacite::CONNUES
            .into_iter()
            .collect(),
    };
    (app, users, sync)
}

/// Un backend dont les trois fournisseurs rendent trois identités distinctes.
fn app_multi() -> (App, Arc<FakeUsers>) {
    let users = Arc::new(FakeUsers::default());
    let app = App {
        droits: Default::default(),
        atelier: None,
        appareils: None,
        notificateur: None,
        secret_diffusion: None,
        identity: Arc::new(FakeProviders),
        users: users.clone(),
        sync: Arc::new(FakeSync::default()),
        tokens: TokenIssuer::new("secret-de-test"),
        clock: Arc::new(FixedClock(OffsetDateTime::now_utc())),
        capacites: crate::domain::capacites::Capacite::CONNUES
            .into_iter()
            .collect(),
    };
    (app, users)
}

/// Une connexion par ce fournisseur, et le compte qu'elle ouvre.
async fn connexion(app: &App, provider: Provider) -> UserId {
    let session = app
        .sign_in(provider, Origine::App, "code", "ont://retour", None)
        .await
        .expect("une session");
    app.tokens
        .verify(&session.access_token)
        .expect("un jeton lisible")
}

/// Lier ce fournisseur au compte que porte ce jeton.
async fn lier(app: &App, user: &UserId, provider: Provider) -> Result<LienDIdentite, DomainError> {
    app.lier_une_identite(user, provider, Origine::App, "code", "ont://retour", None)
        .await
}

fn highlight(verse: u32, color: &str, updated_at: i64) -> Highlight {
    Highlight {
        id: format!("h{verse}"),
        book_id: "bereshit".into(),
        chapter_id: "bereshit-18".into(),
        verse,
        color: color.into(),
        note: None,
        updated_at,
        deleted: false,
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Connexion
// ─────────────────────────────────────────────────────────────────────────────

#[tokio::test]
async fn une_premiere_connexion_cree_le_compte() {
    let (app, _, _) = app(true);

    let session = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    assert!(session.created, "le compte doit être signalé comme neuf");
    assert!(app.tokens.verify(&session.access_token).is_ok());
}

#[tokio::test]
async fn une_seconde_connexion_retrouve_le_meme_compte() {
    let (app, _, _) = app(true);

    let first = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();
    let second = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    assert!(!second.created);
    assert_eq!(
        app.tokens.verify(&first.access_token).unwrap(),
        app.tokens.verify(&second.access_token).unwrap(),
        "la même identité externe doit rendre le même compte"
    );
}

#[tokio::test]
async fn un_code_refuse_par_le_fournisseur_ne_cree_rien() {
    let (app, users, _) = app(false);

    assert!(app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .is_err());
    assert!(users.identities.lock().unwrap().is_empty());
}

// ─────────────────────────────────────────────────────────────────────────────
// Rafraîchissement
// ─────────────────────────────────────────────────────────────────────────────

#[tokio::test]
async fn un_jeton_de_rafraichissement_rend_une_nouvelle_paire() {
    let (app, _, _) = app(true);
    let session = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    let renewed = app.refresh(&session.refresh_token).await.unwrap();

    assert!(app.tokens.verify(&renewed.access_token).is_ok());
    assert_ne!(renewed.refresh_token, session.refresh_token);
}

#[tokio::test]
async fn un_jeton_de_rafraichissement_ne_sert_qu_une_fois() {
    let (app, _, _) = app(true);
    let session = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    app.refresh(&session.refresh_token).await.unwrap();

    // Rejouer le même jeton est le signe d'une fuite : ça doit échouer.
    assert!(app.refresh(&session.refresh_token).await.is_err());
}

#[tokio::test]
async fn un_jeton_de_rafraichissement_inventé_est_rejeté() {
    let (app, _, _) = app(true);
    assert!(app.refresh("pas-un-vrai-jeton").await.is_err());
}

// ─────────────────────────────────────────────────────────────────────────────
// Synchronisation
// ─────────────────────────────────────────────────────────────────────────────

#[tokio::test]
async fn un_ecrit_plus_recent_ecrase_le_serveur() {
    let (app, _, sync) = app(true);
    let user = UserId::new();

    app.push(
        &user,
        PushRequest {
            highlights: vec![highlight(19, "gold", 1_000)],
            position: None,
            profil: None,
        },
    )
    .await
    .unwrap();

    app.push(
        &user,
        PushRequest {
            highlights: vec![highlight(19, "sky", 2_000)],
            position: None,
            profil: None,
        },
    )
    .await
    .unwrap();

    let stored = sync.highlights.lock().unwrap();
    assert_eq!(stored.len(), 1, "le même verset ne doit pas se dédoubler");
    assert_eq!(stored[0].color, "sky");
}

#[tokio::test]
async fn un_appareil_en_retard_n_ecrase_pas_le_serveur() {
    let (app, _, sync) = app(true);
    let user = UserId::new();

    app.push(
        &user,
        PushRequest {
            highlights: vec![highlight(19, "sky", 2_000)],
            position: None,
            profil: None,
        },
    )
    .await
    .unwrap();

    // Un appareil resté hors ligne renvoie une version plus ancienne.
    app.push(
        &user,
        PushRequest {
            highlights: vec![highlight(19, "gold", 1_000)],
            position: None,
            profil: None,
        },
    )
    .await
    .unwrap();

    assert_eq!(sync.highlights.lock().unwrap()[0].color, "sky");
}

#[tokio::test]
async fn la_recuperation_incrementale_ne_rend_que_les_changements() {
    let (app, _, _) = app(true);
    let user = UserId::new();

    app.push(
        &user,
        PushRequest {
            highlights: vec![highlight(1, "gold", 1_000), highlight(2, "sky", 3_000)],
            position: None,
            profil: None,
        },
    )
    .await
    .unwrap();

    let all = app.pull(&user, None).await.unwrap();
    assert_eq!(all.highlights.len(), 2);

    let recent = app.pull(&user, Some(2_000)).await.unwrap();
    assert_eq!(recent.highlights.len(), 1);
    assert_eq!(recent.highlights[0].verse, 2);
}

#[tokio::test]
async fn effacer_le_compte_est_transmis_au_stockage() {
    let (app, users, _) = app(true);
    let user = UserId::new();

    app.erase(&user).await.unwrap();

    assert_eq!(users.erased.lock().unwrap().as_slice(), &[user]);
}

// ─────────────────────────────────────────────────────────────────────────────
// Le profil du lecteur
// ─────────────────────────────────────────────────────────────────────────────

/// Une requête qui ne porte **que** le profil.
fn avec(profil: ProfilLecteur) -> PushRequest {
    PushRequest {
        highlights: vec![],
        position: None,
        profil: Some(profil),
    }
}

fn profil(updated_at: i64, prenom: &str) -> ProfilLecteur {
    ProfilLecteur {
        nom_dusage: "gloiiire_".into(),
        prenom: prenom.into(),
        nom: "Bikouta".into(),
        bio: String::new(),
        courriel: String::new(),
        courriels_consentis: None,
        portrait: None,
        updated_at,
    }
}

/// **Le profil s'arbitre comme un surlignage** : dernier écrit gagné.
///
/// Un appareil resté longtemps hors ligne ne doit pas réimposer un nom
/// qu'on a changé ailleurs entre-temps.
#[tokio::test]
async fn le_profil_le_plus_recent_gagne() {
    let (app, _, _) = app(true);
    let lecteur = UserId::new();

    app.push(&lecteur, avec(profil(200, "Gloire")))
        .await
        .unwrap();
    app.push(&lecteur, avec(profil(100, "Ancien")))
        .await
        .unwrap();

    let rendu = app.pull(&lecteur, None).await.unwrap().profil.unwrap();
    assert_eq!(rendu.prenom, "Gloire");
}

/// Et il descend **sans condition de `since`**.
///
/// Un appareil neuf reçoit `since` à jour pour tout le reste ; s'il était
/// filtré comme les surlignages, le lecteur repartirait sans son propre nom.
#[tokio::test]
async fn le_profil_descend_meme_avec_un_since_recent() {
    let (app, _, _) = app(true);
    let lecteur = UserId::new();
    app.push(&lecteur, avec(profil(100, "Gloire")))
        .await
        .unwrap();

    let rendu = app.pull(&lecteur, Some(9_999_999)).await.unwrap();
    assert!(rendu.profil.is_some(), "le profil a été filtré par `since`");
}

/// **Un portrait trop grand est refusé, et nommé.**
///
/// Laisser DynamoDB échouer rendrait une erreur de stockage, que le client
/// lit comme une panne du serveur — et il réessaierait indéfiniment avec la
/// même image.
#[tokio::test]
async fn un_portrait_trop_grand_est_refuse() {
    let (app, _, _) = app(true);
    let lecteur = UserId::new();

    let mut trop = profil(100, "Gloire");
    trop.portrait = Some("A".repeat(crate::domain::sync::PORTRAIT_MAX + 1));

    let erreur = app
        .push(&lecteur, avec(trop))
        .await
        .expect_err("un portrait hors borne ne peut pas être accepté");
    assert!(matches!(erreur, DomainError::PortraitTropGrand));

    // Et rien n'a été écrit : un envoi refusé ne laisse pas la moitié de
    // lui-même derrière lui.
    assert!(app.pull(&lecteur, None).await.unwrap().profil.is_none());
}

// ─────────────────────────────────────────────────────────────────────────────
// Le profil amorcé par le fournisseur

/// **Ce que Google et GitHub savent, le compte le sait dès sa première ligne.**
///
/// Sans ça, un lecteur qui vient de se connecter voit « Vous » dans sa barre
/// latérale alors que son fournisseur venait de dire comment il s'appelle. On
/// lui demanderait de retaper ce qu'on avait sous la main.
#[tokio::test]
async fn un_compte_neuf_porte_le_nom_du_fournisseur() {
    let (app, _, sync) = app_avec(identite_nommee(), true);

    let session = app
        .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .expect("la connexion aboutit");
    assert!(session.created, "le compte est neuf");

    let profil = sync
        .profil(&UserId("peu-importe".into()))
        .await
        .unwrap()
        .expect("le profil a été amorcé");
    assert_eq!(profil.prenom, "Gloire");
    assert_eq!(profil.nom, "Bikouta");
}

/// **Le nom d'usage n'est jamais deviné.**
///
/// C'est le seul champ du profil qui soit un identifiant : c'est par lui qu'un
/// lecteur en nommera un autre dans le Qahal. Le déduire du fournisseur
/// poserait un pseudonyme que le lecteur n'a pas choisi, et qui pourrait déjà
/// être pris par quelqu'un d'autre.
#[tokio::test]
async fn le_nom_d_usage_reste_au_lecteur() {
    let (app, _, sync) = app_avec(identite_nommee(), true);

    app.sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();

    let profil = sync.profil(&UserId("x".into())).await.unwrap().unwrap();
    assert!(profil.nom_dusage.is_empty());
}

/// **Apple ne donne rien au serveur, et on n'écrit donc rien.**
///
/// Écrire un profil vide serait pire que ne rien écrire : il porterait une date
/// de mise à jour, et la fusion — dernier écrit gagné — ferait alors effacer par
/// le serveur le nom que le client venait de poser. Apple ne donne le nom qu'au
/// client, et c'est lui qui l'écrit.
#[tokio::test]
async fn une_identite_sans_nom_n_ecrit_aucun_profil() {
    let (app, _, sync) = app(true);

    app.sign_in(Provider::Apple, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();

    assert!(
        sync.profil(&UserId("x".into())).await.unwrap().is_none(),
        "aucun profil ne doit être écrit quand le fournisseur ne dit rien"
    );
}

/// **Une reconnexion ne réécrit pas le profil.**
///
/// Le profil appartient au lecteur dès qu'il existe. Le réécrire à chaque
/// connexion écraserait le nom qu'il aurait corrigé chez nous par celui de son
/// compte GitHub — une fois par connexion, sur chacun de ses appareils, et sans
/// qu'il comprenne pourquoi sa correction se défait.
#[tokio::test]
async fn une_reconnexion_laisse_le_profil_tel_quel() {
    let (app, _, sync) = app_avec(identite_nommee(), true);

    app.sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();

    // Le lecteur corrige son nom.
    let mut corrige = sync.profil(&UserId("x".into())).await.unwrap().unwrap();
    corrige.prenom = "Sha'eliel".into();
    sync.set_profil(&UserId("x".into()), &corrige)
        .await
        .unwrap();

    let session = app
        .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();
    assert!(!session.created, "le compte existait déjà");

    let apres = sync.profil(&UserId("x".into())).await.unwrap().unwrap();
    assert_eq!(apres.prenom, "Sha'eliel", "la correction du lecteur a tenu");
}

/// Un `App` monté sur des doublures, pour les épreuves qui n'ont pas besoin
/// d'un vrai stockage.
///
/// Exposé pour que les épreuves de l'interface l'emploient : `/capacites` ne
/// touche ni au stockage ni au réseau, mais `State<App>` en demande quand même
/// — la fabrique évite d'en recopier un jeu là-bas.
pub(crate) fn app_de_test(
    capacites: std::collections::BTreeSet<crate::domain::capacites::Capacite>,
) -> App {
    App {
        droits: Default::default(),
        atelier: None,
        appareils: None,
        notificateur: None,
        secret_diffusion: None,
        identity: Arc::new(FakeProvider {
            identity: identity(),
            accept: true,
        }),
        users: Arc::new(FakeUsers::default()),
        sync: Arc::new(FakeSync::default()),
        tokens: TokenIssuer::new("secret-de-test"),
        clock: Arc::new(FixedClock(OffsetDateTime::now_utc())),
        capacites,
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Lier une seconde identité
// ─────────────────────────────────────────────────────────────────────────────

/// **Le défaut, mesuré avant le correctif.**
///
/// `find_by_identity` cherche par `IDP#<fournisseur>#<sujet>`. Sans liaison, se
/// connecter par Google après Apple ne retrouve rien, et `sign_in` fabrique un
/// second compte : autres annotations, autre position, autres droits.
///
/// Cette épreuve fixe le comportement **non corrigé**, pour qu'on sache ce qui
/// se passe quand on ne lie pas — et pour que celle d'après mesure un vrai écart.
#[tokio::test]
async fn sans_liaison_deux_fournisseurs_font_deux_comptes() {
    let (app, _) = app_multi();

    let par_apple = connexion(&app, Provider::Apple).await;
    let par_google = connexion(&app, Provider::Google).await;

    assert_ne!(
        par_apple.0, par_google.0,
        "les deux fournisseurs ont rendu le même compte sans qu'on ait rien lié"
    );
}

/// **L'épreuve qui compte.** Après liaison, le second fournisseur ouvre **le
/// même** compte.
///
/// C'est tout l'objet de la liaison : un lecteur, un compte, quelle que soit la
/// porte. Si elle rougissait, l'auteur devrait s'accorder un droit par
/// fournisseur, et ses annotations vivraient dans trois comptes séparés.
#[tokio::test]
async fn apres_liaison_le_second_fournisseur_ouvre_le_meme_compte() {
    let (app, _) = app_multi();

    let compte = connexion(&app, Provider::Apple).await;
    assert_eq!(
        lier(&app, &compte, Provider::Google)
            .await
            .expect("la liaison"),
        LienDIdentite::Neuf
    );

    let retour = connexion(&app, Provider::Google).await;
    assert_eq!(
        retour.0, compte.0,
        "le second fournisseur a ouvert un autre compte malgré la liaison"
    );
}

/// Lier deux fois est sans effet, et le dit.
///
/// `DejaAuMien` plutôt que `Neuf` : l'app montre « ton compte Google est
/// maintenant lié » sur `Neuf`, et les confondre ferait annoncer une nouveauté
/// à chaque reconnexion.
#[tokio::test]
async fn lier_deux_fois_est_idempotent_et_le_dit() {
    let (app, _) = app_multi();
    let compte = connexion(&app, Provider::Apple).await;

    assert_eq!(
        lier(&app, &compte, Provider::Google).await.expect("la 1re"),
        LienDIdentite::Neuf
    );
    assert_eq!(
        lier(&app, &compte, Provider::Google).await.expect("la 2de"),
        LienDIdentite::DejaAuMien
    );
}

/// Lier l'identité dont on est **déjà** le propriétaire est aussi idempotent.
///
/// Le cas se produit en vrai : l'app propose « lier Apple » à un compte créé
/// par Apple, parce qu'elle ne sait pas encore quelles identités il porte.
#[tokio::test]
async fn lier_sa_propre_identite_d_origine_ne_change_rien() {
    let (app, _) = app_multi();
    let compte = connexion(&app, Provider::Apple).await;

    assert_eq!(
        lier(&app, &compte, Provider::Apple)
            .await
            .expect("la liaison"),
        LienDIdentite::DejaAuMien
    );
    assert_eq!(connexion(&app, Provider::Apple).await.0, compte.0);
}

/// **Le refus qui protège un autre lecteur.**
///
/// Une identité rattachée à un autre compte n'est **jamais** déplacée. La
/// déplacer la volerait, par un chemin que personne ne regarde — une connexion
/// ordinaire — et les droits suivraient le compte.
#[tokio::test]
async fn lier_l_identite_d_un_autre_est_refuse_et_ne_la_deplace_pas() {
    let (app, _) = app_multi();

    let premier = connexion(&app, Provider::Google).await;
    let second = connexion(&app, Provider::Apple).await;

    let refus = lier(&app, &second, Provider::Google).await;
    assert!(
        matches!(refus, Err(DomainError::IdentiteDejaLiee)),
        "attendu IdentiteDejaLiee, reçu {refus:?}"
    );

    // Et surtout : le lien n'a pas bougé.
    assert_eq!(
        connexion(&app, Provider::Google).await.0,
        premier.0,
        "le lien a été déplacé malgré le refus"
    );
}

/// Un code refusé par le fournisseur ne lie rien.
///
/// L'échange a lieu **avant** la liaison, et c'est la seule garantie qui compte :
/// l'identité liée est celle que le fournisseur vient de confirmer, et non celle
/// que la requête affirme.
#[tokio::test]
async fn un_code_refuse_ne_lie_rien() {
    let (app, _, _) = app(false); // le fournisseur refuse
    let compte = UserId("u-1".into());

    let refus = app
        .lier_une_identite(
            &compte,
            Provider::Google,
            Origine::App,
            "code",
            "ont://r",
            None,
        )
        .await;
    assert!(matches!(refus, Err(DomainError::ProviderRejected)));
}

/// **L'effacement emporte toutes les identités, pas la première.**
///
/// C'est le défaut que la liaison réintroduisait en silence : `erase` ne
/// connaissait qu'un seul lien — celui que `create` recopie dans l'attribut
/// `idp` du profil — et les autres survivaient à un compte vidé. Une
/// reconnexion par Google aurait retrouvé un compte censé effacé, et
/// l'effacement répond `204` dans les deux cas.
#[tokio::test]
async fn l_effacement_emporte_toutes_les_identites_liees() {
    let (app, users) = app_multi();

    let compte = connexion(&app, Provider::Apple).await;
    lier(&app, &compte, Provider::Google)
        .await
        .expect("la liaison");
    lier(&app, &compte, Provider::Github)
        .await
        .expect("la liaison");
    assert_eq!(
        users
            .identities(&compte)
            .await
            .expect("les identités")
            .len(),
        3
    );

    app.erase(&compte).await.expect("l'effacement");

    // Chacune des trois portes doit ouvrir un compte **neuf**.
    for provider in [Provider::Apple, Provider::Google, Provider::Github] {
        let apres = connexion(&app, provider).await;
        assert_ne!(
            apres.0,
            compte.0,
            "{} a retrouvé un compte effacé",
            provider.as_str()
        );
    }
}
