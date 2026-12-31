//! Les cas d'usage, éprouvés sur des doublures en mémoire.
//!
//! Aucun réseau, aucun compte AWS : c'est tout l'intérêt des ports. On teste
//! la logique — rotation des jetons, arbitrage des conflits, création de
//! compte — et non la capacité d'AWS à répondre.

use std::collections::HashMap;
use std::sync::Mutex;

use super::*;
use crate::domain::nom_d_usage::{NomDUsage, Reservation};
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
    /// Les noms d'usage réservés, par leur clé en minuscules.
    noms: Mutex<HashMap<String, UserId>>,
    /// Empreinte → le compte, et l'empreinte qu'elle remplace.
    refresh: Mutex<HashMap<String, (UserId, Option<String>)>>,
    erased: Mutex<Vec<UserId>>,
    /// Les miroirs d'identité, par (compte, clé d'identité).
    ///
    /// ## Pourquoi ils ne sont pas les liens
    ///
    /// `identities()` lisait `self.identities` — l'index des **liens**, celui
    /// que `find_by_identity` emploie. La doublure ne pouvait donc pas
    /// représenter l'état mesuré en production : un compte parfaitement
    /// authentifiable, dont l'écran « Comptes liés » paraît vierge.
    ///
    /// En vrai ce sont deux écritures distinctes : le lien est dans la
    /// transaction de `create`, le miroir est posé après et son échec est
    /// toléré. C'est précisément cet écart qui a laissé le compte de l'auteur
    /// sans miroir.
    ///
    /// > ==Une doublure qui fusionne deux écritures ne peut pas dire laquelle
    /// > a manqué.== Troisième fois aujourd'hui qu'une doublure trop simple
    /// > rend une épreuve verte par construction.
    miroirs: Mutex<std::collections::HashSet<(String, String)>>,
    /// Les comptes dont la **ligne de compte** existe.
    ///
    /// ## Pourquoi ce n'est pas « pas effacé »
    ///
    /// `exists` relevait `!erased.contains(user)`. La doublure ne pouvait donc
    /// pas représenter l'état qu'on a mesuré en production le 9 décembre 2026 :
    /// un compte **vivant**, avec son profil, sa position et ses jetons, dont
    /// la ligne de compte manque.
    ///
    /// Une doublure qui ne sait pas dire l'incohérence rend l'épreuve de sa
    /// réparation impossible — elle serait verte par construction.
    ///
    /// > ==Une doublure modélise ce qui peut arriver, pas ce qu'on souhaite.==
    comptes: Mutex<std::collections::HashSet<String>>,
}

impl FakeUsers {
    /// Pour les épreuves : retirer la ligne de compte **sans rien d'autre**.
    ///
    /// C'est l'état mesuré en production le 9 décembre 2026 — un compte
    /// vivant, avec son profil et ses jetons, privé de la seule ligne que
    /// `exists` relève. Aucun chemin du domaine ne le produit, et c'est bien
    /// le problème : il a existé quand même.
    pub(crate) fn oublier_la_ligne_de_compte(&self, user: &UserId) {
        self.comptes.lock().unwrap().remove(&user.0);
    }

    /// Pour les épreuves : retirer les miroirs d'identité **en laissant la
    /// ligne de compte**.
    ///
    /// C'est l'autre moitié de l'état mesuré en production, et celle que ma
    /// première garde ne voyait pas : un compte parfaitement authentifiable
    /// dont l'écran « Comptes liés » paraît vierge.
    pub(crate) fn oublier_les_miroirs(&self, user: &UserId) {
        self.miroirs.lock().unwrap().retain(|(u, _)| *u != user.0);
    }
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
        // La ligne de compte naît avec le compte, comme la transaction de
        // `create` le fait en vrai.
        self.comptes.lock().unwrap().insert(user.0.clone());
        // Et le miroir est posé **après**, hors transaction — comme en vrai.
        self.miroirs
            .lock()
            .unwrap()
            .insert((user.0.clone(), identity.key()));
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
                // Le miroir va avec le lien, comme en vrai — c'est lui que
                // l'écran « Comptes liés » lit.
                self.miroirs
                    .lock()
                    .unwrap()
                    .insert((user.0.clone(), identity.key()));
                Ok(LienDIdentite::Neuf)
            }
        }
    }

    /// **La doublure imite le vrai dépôt, elle ne le simplifie pas.**
    ///
    /// Un faux qui réserverait toujours ferait passer l'épreuve du nom pris en
    /// mesurant un comportement qu'aucune implémentation n'a — la faute que
    /// `FakeProviders` existe pour éviter, et qui s'écrit aussi bien ici.
    ///
    /// Trois réponses, donc : libre, déjà à moi, à un autre. Et l'ancien nom
    /// se libère, parce que le vrai le fait.
    async fn reposer_la_ligne_de_compte(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<(), DomainError> {
        self.comptes.lock().unwrap().insert(user.0.clone());
        self.miroirs
            .lock()
            .unwrap()
            .insert((user.0.clone(), identity.key()));
        Ok(())
    }

    async fn reserver_le_nom(
        &self,
        user: &UserId,
        nom: &NomDUsage,
        ancien: Option<&str>,
    ) -> Result<Reservation, DomainError> {
        let mut noms = self.noms.lock().unwrap();
        match noms.get(nom.cle()) {
            Some(porteur) if porteur.0 == user.0 => Ok(Reservation::DejaAMoi),
            Some(_) => Err(DomainError::NomDejaPris),
            None => {
                noms.insert(nom.cle().to_owned(), user.clone());
                if let Some(ancien) = ancien.filter(|a| !nom.meme_nom(a)) {
                    if let Ok(ancien) = NomDUsage::lire(ancien) {
                        // Conditionné au propriétaire, comme le vrai : on ne
                        // retire pas à autrui un nom qu'il porterait.
                        if noms.get(ancien.cle()).is_some_and(|p| p.0 == user.0) {
                            noms.remove(ancien.cle());
                        }
                    }
                }
                Ok(Reservation::Prise)
            }
        }
    }

    async fn qui_porte_le_nom(&self, cle: &str) -> Result<Option<UserId>, DomainError> {
        Ok(self.noms.lock().unwrap().get(cle).cloned())
    }

    async fn identities(&self, user: &UserId) -> Result<Vec<String>, DomainError> {
        Ok(self
            .miroirs
            .lock()
            .unwrap()
            .iter()
            .filter(|(proprietaire, _)| proprietaire == &user.0)
            .map(|(_, cle)| cle.clone())
            .collect())
    }

    async fn store_refresh(
        &self,
        user: &UserId,
        digest: &str,
        replaces: Option<&str>,
        _expires_at: i64,
    ) -> Result<(), DomainError> {
        self.refresh.lock().unwrap().insert(
            digest.to_string(),
            (user.clone(), replaces.map(str::to_string)),
        );
        Ok(())
    }

    async fn redeem_refresh(&self, digest: &str) -> Result<UserId, DomainError> {
        let mut tokens = self.refresh.lock().unwrap();
        let (user, replaces) = tokens
            .get(digest)
            .cloned()
            .ok_or(DomainError::SessionInvalid)?;
        if let Some(replaced) = replaces {
            tokens.remove(&replaced);
        }
        Ok(user)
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
        // Et le nom d'usage, qui redevient libre. Le garder ferait d'un compte
        // effacé un propriétaire perpétuel.
        self.noms
            .lock()
            .unwrap()
            .retain(|_, proprietaire| proprietaire.0 != user.0);
        // `erase` supprime toute la partition, ligne de compte et miroirs
        // compris.
        self.comptes.lock().unwrap().remove(&user.0);
        self.miroirs.lock().unwrap().retain(|(u, _)| *u != user.0);
        self.erased.lock().unwrap().push(user.clone());
        Ok(())
    }

    /// **La doublure imite le vrai dépôt, elle ne le simplifie pas.** Chez
    /// DynamoDB, `erase` supprime la partition entière, profil compris : un
    /// compte effacé n'existe plus. Une doublure qui répondrait toujours `true`
    /// rendrait vertes des épreuves qui ne mesurent rien — c'est exactement ce
    /// qui laisse un trou d'authentification passer.
    async fn exists(&self, user: &UserId) -> Result<bool, DomainError> {
        Ok(self.comptes.lock().unwrap().contains(&user.0)
            && !self.erased.lock().unwrap().contains(user))
    }
}

#[derive(Default)]
pub(crate) struct FakeSync {
    highlights: Mutex<Vec<Highlight>>,
    position: Mutex<Option<Position>>,
    /// **Un profil par compte**, comme chez DynamoDB.
    ///
    /// La doublure n'en portait qu'un seul et ignorait son `user`. Deux
    /// comptes partageaient donc le même profil — et une épreuve qui en
    /// poussait un chez l'un le lisait chez l'autre.
    ///
    /// Le défaut s'est vu en écrivant la réservation du nom d'usage : le
    /// second compte se heurtait à l'arbitrage d'horodatage **du premier**, et
    /// son profil n'était jamais accepté. L'épreuve mesurait donc l'arbitrage,
    /// pas la réservation — et elle serait restée verte si la réservation
    /// n'avait jamais été appelée.
    profils: Mutex<HashMap<String, ProfilLecteur>>,
}

impl FakeSync {
    /// Le seul profil écrit, quand il n'y en a qu'un.
    ///
    /// Les épreuves de connexion ne connaissent pas l'identifiant engendré par
    /// `sign_in` : il naît dans le dépôt. Elles demandent « qu'est-ce qui a été
    /// écrit », pas « qu'est-ce que porte le compte `x` » — et c'est cette
    /// question-là qu'il faut leur laisser poser.
    ///
    /// Rend `None` s'il y en a zéro **ou plusieurs** : au-delà d'un, « le seul »
    /// n'a plus de sens, et rendre le premier venu ferait passer une épreuve
    /// sur un profil qui n'est pas celui qu'elle vise.
    pub(crate) fn le_seul_profil(&self) -> Option<ProfilLecteur> {
        let profils = self.profils.lock().unwrap();
        (profils.len() == 1)
            .then(|| profils.values().next().cloned())
            .flatten()
    }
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

    async fn profil(&self, user: &UserId) -> Result<Option<ProfilLecteur>, DomainError> {
        Ok(self.profils.lock().unwrap().get(&user.0).cloned())
    }

    async fn set_profil(&self, user: &UserId, profil: &ProfilLecteur) -> Result<(), DomainError> {
        self.profils
            .lock()
            .unwrap()
            .insert(user.0.clone(), profil.clone());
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
        accordes: None,
        workshop: None,
        workshop_preview: None,
        workshop_store: None,
        // La diffusion n'est pas branchée dans ces tests : ils portent sur
        // l'authentification et la synchronisation, où un appareil n'a rien à
        // faire. `None` est ici l'état correct, pas un raccourci.
        appareils: None,
        passkeys: None,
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
        accordes: None,
        workshop: None,
        workshop_preview: None,
        workshop_store: None,
        appareils: None,
        passkeys: None,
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

/// L'app fermée ou le réseau coupé pendant l'échange : elle n'a jamais reçu
/// la nouvelle paire, et ne peut représenter que l'ancienne (#1062).
#[tokio::test]
async fn a_lost_renewal_answer_does_not_sign_the_reader_out() {
    let (app, _, _) = app(true);
    let session = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    let _lost = app.refresh(&session.refresh_token).await.unwrap();

    let retried = app.refresh(&session.refresh_token).await.unwrap();
    assert!(app.refresh(&retried.refresh_token).await.is_ok());
}

/// Le témoin inverse : l'ancien jeton meurt dès que le nouveau a servi.
#[tokio::test]
async fn a_replaced_refresh_token_dies_once_its_successor_is_used() {
    let (app, _, _) = app(true);
    let session = app
        .sign_in(Provider::Apple, Origine::App, "code", "uri", None)
        .await
        .unwrap();

    let renewed = app.refresh(&session.refresh_token).await.unwrap();
    app.refresh(&renewed.refresh_token).await.unwrap();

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

    let profil = sync.le_seul_profil().expect("le profil a été amorcé");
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

    let profil = sync.le_seul_profil().expect("un profil écrit");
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
        sync.le_seul_profil().is_none(),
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

    let premiere = app
        .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();

    // Le lecteur corrige son nom.
    //
    // L'écriture vise le **vrai** compte, tiré du jeton : la doublure porte
    // désormais un profil par compte, comme le dépôt réel, et écrire sous un
    // identifiant inventé en créerait un second — « le seul profil » n'aurait
    // plus de sens, et l'épreuve lirait celui qu'elle n'a pas écrit.
    let compte = app
        .tokens
        .verify(&premiere.access_token)
        .expect("un jeton lisible");
    let mut corrige = sync.le_seul_profil().expect("un profil écrit");
    corrige.prenom = "Sha'eliel".into();
    sync.set_profil(&compte, &corrige).await.unwrap();

    let session = app
        .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
        .await
        .unwrap();
    assert!(!session.created, "le compte existait déjà");

    let apres = sync.le_seul_profil().expect("un profil écrit");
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
        accordes: None,
        workshop: None,
        workshop_preview: None,
        workshop_store: None,
        appareils: None,
        passkeys: None,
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

// ─────────────────────────────────────────────────────────────────────────────
// Le nom d'usage, réservé
// ─────────────────────────────────────────────────────────────────────────────

/// Un nom appartient à un seul compte, et le choix est définitif comme sur
/// Instagram.
///
/// ## Ce que ces épreuves ferment
///
/// Avant, le nom était un champ du profil : chacun écrivait le sien, et rien
/// n'empêchait deux comptes de porter le même. Un droit accordé par `@nom`
/// suivait alors **le nom**, non la personne — et quelqu'un qui reprenait un
/// nom libéré héritait du droit de lire le texte non relu de l'auteur.
///
/// > Une clé de recherche peut collider. Une clé de jointure ne peut pas.
mod noms_reserves {
    use super::*;
    use crate::domain::nom_d_usage::NomDUsage;

    fn profil_nomme(nom: &str, quand: i64) -> ProfilLecteur {
        // Les huit champs nommés : `ProfilLecteur` ne dérive pas `Default`,
        // et c'est délibéré côté domaine — un profil vide n'est pas une valeur
        // par défaut, c'est un état qu'on choisit.
        ProfilLecteur {
            nom_dusage: nom.to_owned(),
            prenom: String::new(),
            nom: String::new(),
            bio: String::new(),
            courriel: String::new(),
            courriels_consentis: None,
            portrait: None,
            updated_at: quand,
        }
    }

    async fn pousser(app: &App, user: &str, nom: &str, quand: i64) -> Result<(), DomainError> {
        // `PushRequest` ne dérive pas `Default` — ses trois champs sont
        // nommés ici, ce qui dit aussi que seule le profil nous intéresse.
        app.push(
            &UserId(user.into()),
            PushRequest {
                highlights: Vec::new(),
                position: None,
                profil: Some(profil_nomme(nom, quand)),
            },
        )
        .await
    }

    /// **Un nom posé avant la réservation se rattrape à la synchronisation.**
    ///
    /// Le profil est écrit directement, comme il l'était entre le 28 août et
    /// le 9 décembre 2026 : sans ligne `NAME#`. La poussée suivante — le même
    /// profil, inchangé, donc refusé par l'arbitrage — doit quand même la
    /// créer. Sans elle, le nom resterait libre pour tout autre compte.
    #[tokio::test]
    async fn un_nom_pose_avant_la_reservation_se_rattrape() {
        let (app, users) = app_multi();
        let u1 = UserId("u-1".into());
        app.sync
            .set_profil(&u1, &profil_nomme("mely", 10))
            .await
            .expect("écrit");
        assert_eq!(
            users.qui_porte_le_nom("mely").await.expect("lu"),
            None,
            "le décor : un nom stocké, jamais réservé"
        );

        pousser(&app, "u-1", "mely", 10).await.expect("accepté");

        assert_eq!(
            users
                .qui_porte_le_nom("mely")
                .await
                .expect("lu")
                .map(|p| p.0),
            Some("u-1".to_owned())
        );
    }

    /// **Un conflit d'avant la règle ne casse pas la synchronisation.**
    ///
    /// Deux comptes ont pu poser le même nom avant que la réservation existe.
    /// Celui qui ne l'a pas réservé doit continuer de se synchroniser — et le
    /// nom ne change pas de main pour autant.
    #[tokio::test]
    async fn un_nom_stocke_tenu_par_un_autre_ne_fait_pas_echouer() {
        let (app, users) = app_multi();
        pousser(&app, "u-2", "mely", 10)
            .await
            .expect("u-2 le réserve");
        let u1 = UserId("u-1".into());
        app.sync
            .set_profil(&u1, &profil_nomme("mely", 10))
            .await
            .expect("écrit");

        pousser(&app, "u-1", "mely", 10)
            .await
            .expect("la synchronisation passe");

        assert_eq!(
            users
                .qui_porte_le_nom("mely")
                .await
                .expect("lu")
                .map(|p| p.0),
            Some("u-2".to_owned()),
            "le nom a changé de main"
        );
    }

    #[tokio::test]
    async fn un_nom_libre_se_prend() {
        let (app, users) = app_multi();
        pousser(&app, "u-1", "gloiiire_", 10)
            .await
            .expect("accepté");

        let porteur = users.qui_porte_le_nom("gloiiire_").await.expect("lu");
        assert_eq!(porteur.map(|p| p.0), Some("u-1".to_owned()));
    }

    /// **Le cœur.** Un second compte ne peut pas prendre le même nom.
    ///
    /// Si cette épreuve rougissait, deux personnes porteraient un nom que le
    /// système croit unique — et un droit accordé par `@nom` irait aux deux.
    #[tokio::test]
    async fn un_nom_pris_est_refuse_au_suivant() {
        let (app, users) = app_multi();
        pousser(&app, "u-1", "gloiiire_", 10)
            .await
            .expect("le premier");

        let refus = pousser(&app, "u-2", "gloiiire_", 10).await;
        assert!(
            matches!(refus, Err(DomainError::NomDejaPris)),
            "attendu NomDejaPris, reçu {refus:?}"
        );

        // Et le nom n'a pas changé de main.
        assert_eq!(
            users
                .qui_porte_le_nom("gloiiire_")
                .await
                .expect("lu")
                .map(|p| p.0),
            Some("u-1".to_owned()),
            "le nom a été volé malgré le refus"
        );
    }

    /// **La casse ne libère pas un nom.**
    ///
    /// `Gloiiire_` et `gloiiire_` sont le même nom. Sinon la réservation ne
    /// servirait à rien : il suffirait d'une majuscule pour contourner.
    #[tokio::test]
    async fn la_casse_ne_contourne_pas_la_reservation() {
        let (app, _) = app_multi();
        pousser(&app, "u-1", "gloiiire_", 10)
            .await
            .expect("le premier");

        for variante in ["Gloiiire_", "GLOIIIRE_", "GloIIIre_"] {
            let refus = pousser(&app, "u-2", variante, 10).await;
            assert!(
                matches!(refus, Err(DomainError::NomDejaPris)),
                "{variante} a contourné la réservation"
            );
        }
    }

    /// Changer la casse de **son propre** nom passe.
    ///
    /// C'est le cas qui arrive en vrai : on corrige une majuscule. Se heurter
    /// à sa propre réservation serait incompréhensible.
    #[tokio::test]
    async fn changer_la_casse_de_son_nom_passe() {
        let (app, users) = app_multi();
        pousser(&app, "u-1", "gloiiire_", 10)
            .await
            .expect("d'abord");
        pousser(&app, "u-1", "Gloiiire_", 20)
            .await
            .expect("ensuite");

        assert_eq!(
            users
                .qui_porte_le_nom("gloiiire_")
                .await
                .expect("lu")
                .map(|p| p.0),
            Some("u-1".to_owned())
        );
    }

    /// **L'ancien nom se libère**, et un autre peut le prendre.
    ///
    /// Le garder ferait d'un compte un collectionneur : chaque renommage
    /// retirerait un nom du monde sans que personne ne le porte.
    #[tokio::test]
    async fn changer_de_nom_libere_l_ancien() {
        let (app, users) = app_multi();
        pousser(&app, "u-1", "gloire", 10).await.expect("d'abord");
        pousser(&app, "u-1", "gloiiire_", 20)
            .await
            .expect("ensuite");

        assert!(
            users
                .qui_porte_le_nom("gloire")
                .await
                .expect("lu")
                .is_none(),
            "l'ancien nom est resté pris"
        );
        pousser(&app, "u-2", "gloire", 10)
            .await
            .expect("libre pour un autre");
    }

    /// Un profil **sans** nom passe — c'est l'état de tout compte neuf.
    #[tokio::test]
    async fn un_profil_sans_nom_passe() {
        let (app, _) = app_multi();
        pousser(&app, "u-1", "", 10).await.expect("accepté");
        pousser(&app, "u-1", "   ", 20)
            .await
            .expect("accepté aussi");
    }

    /// Un nom mal formé est refusé **avec sa raison**, non par un « invalide ».
    #[tokio::test]
    async fn un_nom_mal_forme_dit_pourquoi() {
        let (app, _) = app_multi();
        let refus = pousser(&app, "u-1", "ab", 10).await;
        assert!(
            matches!(refus, Err(DomainError::NomRefuse(_))),
            "attendu NomRefuse, reçu {refus:?}"
        );
    }

    /// **Le profil ne s'écrit pas si le nom est refusé.**
    ///
    /// L'ordre est toute la garantie : écrire d'abord laisserait un profil
    /// portant un nom qui appartient à quelqu'un d'autre.
    #[tokio::test]
    async fn un_nom_refuse_n_ecrit_pas_le_profil() {
        let (app, _) = app_multi();
        pousser(&app, "u-1", "gloiiire_", 10)
            .await
            .expect("le premier");

        let avant = app.sync.profil(&UserId("u-2".into())).await.expect("lu");
        let _ = pousser(&app, "u-2", "gloiiire_", 10).await;
        let apres = app.sync.profil(&UserId("u-2".into())).await.expect("lu");

        assert_eq!(
            avant.map(|p| p.nom_dusage),
            apres.map(|p| p.nom_dusage),
            "le profil a été écrit malgré le refus du nom"
        );
    }

    /// `NomDUsage::meme_nom` sert au cas de la casse ; on le fixe ici aussi,
    /// parce que c'est lui qui décide si l'ancien nom se libère.
    #[test]
    fn meme_nom_ignore_la_casse_et_les_espaces() {
        let n = NomDUsage::lire("Gloiiire_").expect("valide");
        for autre in ["gloiiire_", "GLOIIIRE_", "  gloiiire_  "] {
            assert!(n.meme_nom(autre), "{autre} n'a pas été reconnu");
        }
        assert!(!n.meme_nom("gloire"));
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// La ligne de compte, reposée à la connexion
// ─────────────────────────────────────────────────────────────────────────────

/// Un compte qui a perdu sa ligne de compte la retrouve en se connectant.
///
/// # Le défaut, mesuré en production le 9 décembre 2026
///
/// Le compte de l'auteur portait **31 lignes** — son profil du 30 novembre, sa
/// position, 29 jetons de rafraîchissement — et pas celle que `exists` lit :
///
/// ```text
/// pk = USER#edcd7cb1-…   sk = PROFILE     ← absente
/// ```
///
/// `authentifier` la relève à chaque requête, et rend `401` quand elle manque.
/// Donc `/sync` refusait un jeton que `/auth/refresh` venait d'émettre **1,2
/// seconde plus tôt** — relevé par la session du site, avec ses quatre nombres.
///
/// > Ce décalage entre deux routes est ce qui a écarté l'expiration, le secret
/// > et la forme de l'en-tête. Aucune des trois n'explique qu'une route accepte
/// > ce que l'autre refuse dans la même requête.
///
/// # Pourquoi reposer la ligne est sûr
///
/// `erase` supprime **toute** la partition, lien d'identité compris. Après une
/// suppression de compte, `find_by_identity` ne trouve donc rien et `create`
/// refait tout.
///
/// ==Il n'existe aucun état légitime où le lien existe sans sa ligne de
/// compte.== La reposer ne ressuscite rien ; elle rend cohérent ce qui ne
/// pouvait pas l'être.
mod ligne_de_compte {
    use super::*;

    /// **Le cœur.** Un compte amputé de sa ligne la retrouve à la connexion.
    #[tokio::test]
    async fn la_connexion_repose_la_ligne_manquante() {
        let (app, users) = app_multi();

        let session = app
            .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la première connexion");
        let user = app
            .tokens
            .verify(&session.access_token)
            .expect("un jeton lisible");
        assert!(
            users.exists(&user).await.expect("lu"),
            "le compte neuf n'existe pas"
        );

        // On ampute : la ligne de compte disparaît, tout le reste demeure.
        users.oublier_la_ligne_de_compte(&user);
        assert!(
            !users.exists(&user).await.expect("lu"),
            "l'amputation n'a pas pris"
        );

        // La reconnexion la repose.
        app.sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la reconnexion");

        assert!(
            users.exists(&user).await.expect("lu"),
            "la ligne de compte n'a pas été reposée — /sync rendra 401"
        );
    }

    /// **Le miroir d'identité revient aussi.**
    ///
    /// ## Le défaut que ça ferme, et qui est né de ma première réparation
    ///
    /// `identities` lit les lignes `IDENTITY#…` ; c'est ce que montre l'écran
    /// « Comptes liés ». `create` les écrit **hors de la transaction**, et son
    /// commentaire l'assume : « son échec ne fait pas échouer la connexion ».
    ///
    /// Mesuré chez l'auteur le 9 décembre 2026 : **zéro miroir**, alors qu'il
    /// est connecté par Apple depuis des semaines. L'écran affichait « Lier »
    /// devant le fournisseur par lequel il venait d'ouvrir sa session.
    ///
    /// > ==Une écriture dont l'échec est toléré est une écriture qui manquera
    /// > un jour.== Le commentaire avait raison sur les conséquences —
    /// > l'effacement retrouve l'identité par `idp` — et tort sur ce qu'on
    /// > verrait : un compte sans miroir n'a pas l'air cassé, il a l'air
    /// > vierge.
    ///
    /// ## Et ma garde ne l'aurait jamais reposé
    ///
    /// Elle était conditionnée à `!exists()`. Dès que la ligne de compte
    /// revient, la condition cesse d'être vraie — donc le miroir restait
    /// absent, pour toujours.
    ///
    /// ==Une réparation conditionnée par un seul de ses symptômes ne répare
    /// que celui-là.==
    #[tokio::test]
    async fn la_connexion_repose_le_miroir_d_identite() {
        let (app, users) = app_multi();

        let session = app
            .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la première connexion");
        let user = app
            .tokens
            .verify(&session.access_token)
            .expect("un jeton lisible");

        // On ampute le miroir **en laissant la ligne de compte** : c'est l'état
        // mesuré, et c'est celui que ma première garde ne voyait pas.
        users.oublier_les_miroirs(&user);
        assert!(
            users.exists(&user).await.expect("lu"),
            "la ligne doit rester"
        );
        assert!(
            users.identities(&user).await.expect("lu").is_empty(),
            "l'amputation n'a pas pris"
        );

        app.sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la reconnexion");

        assert!(
            !users.identities(&user).await.expect("lu").is_empty(),
            "le miroir n'a pas été reposé — l'écran dira « Lier » sur un compte lié"
        );
    }

    /// **Et un compte effacé ne revient pas.**
    ///
    /// Le témoin qui compte le plus : sans lui, la réparation ci-dessus
    /// pourrait être « reposer la ligne à chaque connexion », ce qui
    /// ressusciterait un compte que le lecteur a demandé à supprimer.
    ///
    /// Ce qui l'en empêche n'est pas une garde de plus, c'est `erase` : il
    /// supprime le **lien d'identité**, donc la connexion suivante ne retrouve
    /// pas le compte et en crée un neuf.
    #[tokio::test]
    async fn un_compte_efface_ne_ressuscite_pas() {
        let (app, users) = app_multi();

        let session = app
            .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la connexion");
        let ancien = app
            .tokens
            .verify(&session.access_token)
            .expect("un jeton lisible");

        app.erase(&ancien).await.expect("l'effacement");
        assert!(!users.exists(&ancien).await.expect("lu"));

        let neuve = app
            .sign_in(Provider::Google, Origine::App, "code", "app://retour", None)
            .await
            .expect("la connexion suivante");
        let nouveau = app
            .tokens
            .verify(&neuve.access_token)
            .expect("un jeton lisible");

        assert_ne!(nouveau.0, ancien.0, "le compte effacé a été rendu tel quel");
        assert!(
            !users.exists(&ancien).await.expect("lu"),
            "l'ancien compte est revenu à la vie"
        );
    }

    /// Reposer deux fois ne change rien.
    ///
    /// Le chemin est traversé à chaque connexion : une écriture
    /// inconditionnelle remplacerait la date d'inscription à chaque ouverture
    /// de session, et un compte de novembre paraîtrait né aujourd'hui.
    #[tokio::test]
    async fn reposer_est_idempotent() {
        let (_app, users) = app_multi();
        let user = UserId("u-1".into());
        let identite = identity();

        users
            .reposer_la_ligne_de_compte(&user, &identite)
            .await
            .expect("la première");
        users
            .reposer_la_ligne_de_compte(&user, &identite)
            .await
            .expect("la seconde");

        assert!(users.exists(&user).await.expect("lu"));
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Gérer les droits depuis les apps
// ─────────────────────────────────────────────────────────────────────────────

/// Les droits accordés, en mémoire, avec leur journal — ou un stockage qui
/// échoue toujours, pour éprouver qu'une panne **retombe sur le socle**.
#[derive(Default)]
pub(crate) struct FakeDroits {
    pub(crate) lignes:
        Mutex<std::collections::BTreeMap<crate::domain::droits::Sujet, BTreeSet<Droit>>>,
    pub(crate) journal: Mutex<Vec<ChangementDeDroits>>,
    pub(crate) en_panne: bool,
}

#[async_trait::async_trait]
impl DroitsRepository for FakeDroits {
    async fn accordes(&self) -> Result<Registre, DomainError> {
        if self.en_panne {
            return Err(DomainError::Storage);
        }
        Ok(Registre::depuis(self.lignes.lock().unwrap().clone()))
    }

    async fn accorder(&self, changement: &ChangementDeDroits) -> Result<(), DomainError> {
        if self.en_panne {
            return Err(DomainError::Storage);
        }
        let mut lignes = self.lignes.lock().unwrap();
        if changement.apres.is_empty() {
            lignes.remove(&changement.sujet);
        } else {
            lignes.insert(changement.sujet.clone(), changement.apres.clone());
        }
        self.journal.lock().unwrap().push(changement.clone());
        Ok(())
    }

    async fn journal(&self, limite: usize) -> Result<Vec<ChangementDeDroits>, DomainError> {
        Ok(self
            .journal
            .lock()
            .unwrap()
            .iter()
            .rev()
            .take(limite)
            .cloned()
            .collect())
    }
}

mod gerer_les_droits {
    use super::*;
    use crate::domain::droits::Sujet;

    fn app_gerante(socle: &str, droits: Arc<FakeDroits>) -> App {
        let mut app = app_de_test(BTreeSet::new());
        app.droits = Registre::lire(socle).0;
        app.accordes = Some(droits);
        app
    }

    fn compte(id: &str) -> UserId {
        UserId(id.into())
    }

    const ADMIN: &str = "11111111-1111-4111-8111-111111111111";
    const LECTEUR: &str = "22222222-2222-4222-8222-222222222222";

    #[tokio::test]
    async fn un_droit_accorde_compte_sans_redeployer() {
        let app = app_gerante(&format!("{ADMIN}=administration"), Arc::default());
        let lecteur = Sujet::Identifiant(LECTEUR.into());

        assert!(!app
            .registre_effectif()
            .await
            .porte(&compte(LECTEUR), None, Droit::ReadWorkshop));

        app.administrer(
            &compte(ADMIN),
            lecteur,
            BTreeSet::from([Droit::ReadWorkshop]),
        )
        .await
        .expect("l'accord");

        assert!(
            app.registre_effectif()
                .await
                .porte(&compte(LECTEUR), None, Droit::ReadWorkshop),
            "le droit accordé doit compter tout de suite, sans redémarrer"
        );
    }

    /// L'invariant qui rend la gestion sûre : on ne s'enferme pas dehors.
    #[tokio::test]
    async fn retirer_par_accord_ne_touche_pas_au_socle() {
        let app = app_gerante(&format!("{ADMIN}=administration"), Arc::default());
        let admin = Sujet::Identifiant(ADMIN.into());

        app.administrer(&compte(ADMIN), admin, BTreeSet::new())
            .await
            .expect("le retrait");

        assert!(
            app.registre_effectif()
                .await
                .porte(&compte(ADMIN), None, Droit::LireLAdministration),
            "le dernier administrateur du socle a perdu son droit — on pourrait s'enfermer dehors"
        );
    }

    /// Une panne ferme une porte, elle n'en ouvre jamais.
    #[tokio::test]
    async fn une_panne_du_stockage_retombe_sur_le_socle() {
        let droits = Arc::new(FakeDroits {
            en_panne: true,
            ..Default::default()
        });
        let app = app_gerante(&format!("{ADMIN}=administration"), droits);
        let effectif = app.registre_effectif().await;

        assert!(effectif.porte(&compte(ADMIN), None, Droit::LireLAdministration));
        assert!(!effectif.porte(&compte(LECTEUR), None, Droit::ReadWorkshop));
        assert!(
            app.administrer(
                &compte(ADMIN),
                Sujet::Identifiant(LECTEUR.into()),
                BTreeSet::new()
            )
            .await
            .is_err(),
            "une écriture sur un stockage en panne doit échouer, pas réussir en silence"
        );
    }

    #[tokio::test]
    async fn chaque_changement_est_au_journal_avec_son_avant() {
        let droits = Arc::new(FakeDroits::default());
        let app = app_gerante(&format!("{ADMIN}=administration"), droits.clone());
        let lecteur = Sujet::Identifiant(LECTEUR.into());

        app.administrer(
            &compte(ADMIN),
            lecteur.clone(),
            BTreeSet::from([Droit::ReadWorkshop]),
        )
        .await
        .unwrap();
        app.administrer(&compte(ADMIN), lecteur.clone(), BTreeSet::new())
            .await
            .unwrap();

        let journal = app.journal_des_droits(10).await.unwrap();
        assert_eq!(journal.len(), 2);
        // Du plus récent au plus ancien : le retrait d'abord, et il sait ce
        // que le sujet portait.
        assert_eq!(journal[0].avant, BTreeSet::from([Droit::ReadWorkshop]));
        assert!(journal[0].apres.is_empty());
        assert_eq!(journal[0].par, compte(ADMIN));
    }

    #[tokio::test]
    async fn sans_stockage_on_n_ecrit_nulle_part() {
        let mut app = app_de_test(BTreeSet::new());
        app.accordes = None;
        assert!(app
            .administrer(
                &compte(ADMIN),
                Sujet::Identifiant(LECTEUR.into()),
                BTreeSet::new()
            )
            .await
            .is_err());
    }
}

/// Les passkeys de bout en bout : une vraie clé P-256, un faux stockage qui
/// tient les mêmes promesses que DynamoDB — un défi se supprime en se lisant,
/// une passkey ne s'écrit pas deux fois.
pub(crate) mod passkeys {
    use super::*;
    use crate::domain::passkey::{StoredPasskey, ORIGINS, RP_ID};

    const ORIGIN: &str = ORIGINS[0];
    use ring::digest::{digest, SHA256};
    use ring::rand::SystemRandom;
    use ring::signature::{EcdsaKeyPair, KeyPair, ECDSA_P256_SHA256_ASN1_SIGNING};

    type Pending = (PasskeyPurpose, Option<UserId>, i64);

    #[derive(Default)]
    pub(crate) struct FakePasskeys {
        challenges: Mutex<HashMap<String, Pending>>,
        keys: Mutex<Vec<(UserId, StoredPasskey)>>,
    }

    #[async_trait::async_trait]
    impl PasskeyRepository for FakePasskeys {
        async fn store_challenge(
            &self,
            challenge: &str,
            purpose: PasskeyPurpose,
            user: Option<&UserId>,
            expires_at: i64,
        ) -> Result<(), DomainError> {
            self.challenges
                .lock()
                .unwrap()
                .insert(challenge.to_string(), (purpose, user.cloned(), expires_at));
            Ok(())
        }
        async fn consume_challenge(
            &self,
            challenge: &str,
        ) -> Result<(PasskeyPurpose, Option<UserId>, i64), DomainError> {
            self.challenges
                .lock()
                .unwrap()
                .remove(challenge)
                .ok_or(DomainError::PasskeyRefused)
        }
        async fn store_passkey(&self, user: &UserId, p: &StoredPasskey) -> Result<(), DomainError> {
            let mut keys = self.keys.lock().unwrap();
            if keys.iter().any(|(_, k)| k.id == p.id) {
                return Err(DomainError::PasskeyRefused);
            }
            keys.push((user.clone(), p.clone()));
            Ok(())
        }
        async fn find_passkey(
            &self,
            id: &str,
        ) -> Result<Option<(UserId, StoredPasskey)>, DomainError> {
            Ok(self
                .keys
                .lock()
                .unwrap()
                .iter()
                .find(|(_, k)| k.id == id)
                .cloned())
        }
        async fn touch_passkey(
            &self,
            user: &UserId,
            id: &str,
            counter: u32,
            used_at: i64,
        ) -> Result<(), DomainError> {
            for (u, k) in self.keys.lock().unwrap().iter_mut() {
                if u == user && k.id == id {
                    // La condition de DynamoDB : avancer, ou rester à 0.
                    if !(k.counter < counter || (k.counter == 0 && counter == 0)) {
                        return Err(DomainError::PasskeyRefused);
                    }
                    k.counter = counter;
                    k.last_used_at = Some(used_at);
                }
            }
            Ok(())
        }
        async fn passkeys(&self, user: &UserId) -> Result<Vec<StoredPasskey>, DomainError> {
            Ok(self
                .keys
                .lock()
                .unwrap()
                .iter()
                .filter(|(u, _)| u == user)
                .map(|(_, k)| k.clone())
                .collect())
        }
        async fn remove_passkey(&self, user: &UserId, id: &str) -> Result<(), DomainError> {
            self.keys
                .lock()
                .unwrap()
                .retain(|(u, k)| !(u == user && k.id == id));
            Ok(())
        }
    }

    struct Device {
        key: EcdsaKeyPair,
        rng: SystemRandom,
    }

    impl Device {
        fn new() -> Self {
            let rng = SystemRandom::new();
            let pkcs8 =
                EcdsaKeyPair::generate_pkcs8(&ECDSA_P256_SHA256_ASN1_SIGNING, &rng).unwrap();
            let key =
                EcdsaKeyPair::from_pkcs8(&ECDSA_P256_SHA256_ASN1_SIGNING, pkcs8.as_ref(), &rng)
                    .unwrap();
            Self { key, rng }
        }

        fn client_data(&self, kind: &str, challenge: &str) -> Vec<u8> {
            format!(r#"{{"type":"{kind}","challenge":"{challenge}","origin":"{ORIGIN}"}}"#)
                .into_bytes()
        }

        fn auth_data(&self, extra: &[u8], with_attested: bool) -> Vec<u8> {
            let mut out = digest(&SHA256, RP_ID.as_bytes()).as_ref().to_vec();
            out.push(0x01 | 0x04 | if with_attested { 0x40 } else { 0 });
            out.extend_from_slice(&0u32.to_be_bytes());
            out.extend_from_slice(extra);
            out
        }

        /// `(clientDataJSON, attestationObject)` pour un défi de création.
        fn create(&self, challenge: &str) -> (Vec<u8>, Vec<u8>) {
            use ciborium::value::Value;
            let point = self.key.public_key().as_ref();
            let cose = Value::Map(vec![
                (Value::Integer(1.into()), Value::Integer(2.into())),
                (Value::Integer(3.into()), Value::Integer((-7).into())),
                (Value::Integer((-1).into()), Value::Integer(1.into())),
                (
                    Value::Integer((-2).into()),
                    Value::Bytes(point[1..33].to_vec()),
                ),
                (
                    Value::Integer((-3).into()),
                    Value::Bytes(point[33..65].to_vec()),
                ),
            ]);
            let mut cose_bytes = Vec::new();
            ciborium::into_writer(&cose, &mut cose_bytes).unwrap();
            let id = b"cle-de-test";
            let mut attested = vec![0u8; 16];
            attested.extend_from_slice(&(id.len() as u16).to_be_bytes());
            attested.extend_from_slice(id);
            attested.extend_from_slice(&cose_bytes);
            let object = Value::Map(vec![
                (Value::Text("fmt".into()), Value::Text("none".into())),
                (Value::Text("attStmt".into()), Value::Map(vec![])),
                (
                    Value::Text("authData".into()),
                    Value::Bytes(self.auth_data(&attested, true)),
                ),
            ]);
            let mut out = Vec::new();
            ciborium::into_writer(&object, &mut out).unwrap();
            (self.client_data("webauthn.create", challenge), out)
        }

        /// `(clientDataJSON, authenticatorData, signature)` pour un défi de connexion.
        fn get(&self, challenge: &str) -> (Vec<u8>, Vec<u8>, Vec<u8>) {
            let cd = self.client_data("webauthn.get", challenge);
            let ad = self.auth_data(&[], false);
            let mut message = ad.clone();
            message.extend_from_slice(digest(&SHA256, &cd).as_ref());
            let sig = self
                .key
                .sign(&self.rng, &message)
                .unwrap()
                .as_ref()
                .to_vec();
            (cd, ad, sig)
        }
    }

    async fn setup() -> (App, Arc<FakeUsers>, Arc<FakePasskeys>, UserId) {
        let (mut app, users, _) = app(true);
        let store = Arc::new(FakePasskeys::default());
        app.passkeys = Some(store.clone());
        let user = users.create(&identity()).await.unwrap();
        (app, users, store, user)
    }

    fn challenge_of(options: &serde_json::Value) -> String {
        options["challenge"].as_str().unwrap().to_string()
    }

    async fn registered(app: &App, user: &UserId, device: &Device) -> StoredPasskey {
        let options = app
            .passkey_register_start(user, "Gloire", Some(app.clock.now().unix_timestamp()))
            .await
            .unwrap();
        let (cd, ao) = device.create(&challenge_of(&options));
        app.passkey_register_finish(user, &cd, &ao, Some("iPhone"))
            .await
            .unwrap()
    }

    #[tokio::test]
    async fn a_passkey_added_to_an_account_then_opens_a_session() {
        let (app, _, store, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        assert_eq!(stored.name, "iPhone");

        let options = app.passkey_login_start().await.unwrap();
        assert_eq!(options["rpId"], RP_ID);
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        let session = app
            .passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
            .await
            .expect("la passkey ouvre une session");
        assert!(
            !session.created,
            "une passkey n'ouvre jamais un compte neuf"
        );
        assert!(store.passkeys(&user).await.unwrap()[0]
            .last_used_at
            .is_some());
    }

    /// Un défi ne sert qu'une fois — rejouer la même signature est refusé.
    #[tokio::test]
    async fn a_challenge_cannot_be_replayed() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        assert!(app
            .passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
            .await
            .is_ok());
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// Un défi de création émis pour un autre compte ne pose rien ici.
    #[tokio::test]
    async fn a_challenge_issued_to_another_account_is_refused() {
        let (app, users, _, user) = setup().await;
        let other = users
            .create(&ExternalIdentity {
                subject: "quelqu-un-d-autre".into(),
                ..identity()
            })
            .await
            .unwrap();
        let options = app
            .passkey_register_start(&other, "", Some(app.clock.now().unix_timestamp()))
            .await
            .unwrap();
        let (cd, ao) = Device::new().create(&challenge_of(&options));
        assert!(matches!(
            app.passkey_register_finish(&user, &cd, &ao, None).await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// Un défi de connexion ne sert pas à créer, ni l'inverse.
    #[tokio::test]
    async fn a_login_challenge_does_not_register() {
        let (app, _, _, user) = setup().await;
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ao) = Device::new().create(&challenge_of(&options));
        assert!(matches!(
            app.passkey_register_finish(&user, &cd, &ao, None).await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    #[tokio::test]
    async fn an_expired_challenge_is_refused() {
        let (app, _, store, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        let options = app.passkey_login_start().await.unwrap();
        let challenge = challenge_of(&options);
        store
            .challenges
            .lock()
            .unwrap()
            .get_mut(&challenge)
            .unwrap()
            .2 = 0;
        let (cd, ad, sig) = device.get(&challenge);
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// L'appareil annonce un autre compte que celui qui détient la clé.
    #[tokio::test]
    async fn a_mismatched_user_handle_is_refused() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(b"un-autre"))
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    #[tokio::test]
    async fn a_removed_passkey_no_longer_opens_anything() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        app.remove_passkey(&user, &stored.id).await.unwrap();
        assert!(app.passkeys(&user).await.unwrap().is_empty());
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    #[tokio::test]
    async fn without_storage_passkeys_say_so() {
        let (app, _, _) = app(true);
        assert!(matches!(
            app.passkey_login_start().await,
            Err(DomainError::PasskeysUnavailable)
        ));
    }

    #[tokio::test]
    async fn a_missing_user_handle_is_refused() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, None)
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// Un compte effacé n'ouvre plus rien, même si sa passkey a survécu ailleurs.
    #[tokio::test]
    async fn an_erased_account_cannot_sign_in() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        app.erase(&user).await.unwrap();
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        assert!(matches!(
            app.passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
                .await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// Le même identifiant ne s'enregistre pas sur deux comptes.
    #[tokio::test]
    async fn an_identifier_held_by_another_account_is_refused() {
        let (app, users, _, user) = setup().await;
        let device = Device::new();
        registered(&app, &user, &device).await;
        let other = users
            .create(&ExternalIdentity {
                subject: "quelqu-un-d-autre".into(),
                ..identity()
            })
            .await
            .unwrap();
        let options = app
            .passkey_register_start(&other, "", Some(app.clock.now().unix_timestamp()))
            .await
            .unwrap();
        let (cd, ao) = device.create(&challenge_of(&options));
        assert!(matches!(
            app.passkey_register_finish(&other, &cd, &ao, None).await,
            Err(DomainError::PasskeyRefused)
        ));
    }

    /// Ajouter une passkey demande une connexion de moins de dix minutes —
    /// un jeton valide ne suffit pas.
    #[tokio::test]
    async fn adding_a_passkey_needs_a_recent_sign_in() {
        let (app, _, _, user) = setup().await;
        let now = app.clock.now().unix_timestamp();
        for signed_in_at in [None, Some(now - 601), Some(now + 60)] {
            assert!(
                matches!(
                    app.passkey_register_start(&user, "", signed_in_at).await,
                    Err(DomainError::ReauthenticationRequired)
                ),
                "{signed_in_at:?}"
            );
        }
        assert!(app
            .passkey_register_start(&user, "", Some(now - 599))
            .await
            .is_ok());
    }

    /// Une connexion par fournisseur ou par passkey date le jeton ; un
    /// rafraîchissement ne le date pas.
    #[tokio::test]
    async fn only_a_real_sign_in_dates_the_token() {
        let (app, _, _, user) = setup().await;
        let device = Device::new();
        let stored = registered(&app, &user, &device).await;
        let options = app.passkey_login_start().await.unwrap();
        let (cd, ad, sig) = device.get(&challenge_of(&options));
        let session = app
            .passkey_login_finish(&stored.id, &cd, &ad, &sig, Some(user.0.as_bytes()))
            .await
            .unwrap();
        assert!(app
            .tokens
            .authenticated_at(&session.access_token)
            .unwrap()
            .is_some());
        let refreshed = app.refresh(&session.refresh_token).await.unwrap();
        assert_eq!(
            app.tokens
                .authenticated_at(&refreshed.access_token)
                .unwrap(),
            None
        );
    }

    /// Une connexion par fournisseur date le jeton, comme une passkey.
    #[tokio::test]
    async fn a_provider_sign_in_dates_the_token() {
        let (app, _, _) = app(true);
        let session = app
            .sign_in(
                Provider::Apple,
                Origine::App,
                "code",
                "ontbible://retour",
                None,
            )
            .await
            .unwrap();
        assert!(app
            .tokens
            .authenticated_at(&session.access_token)
            .unwrap()
            .is_some());
    }
}
