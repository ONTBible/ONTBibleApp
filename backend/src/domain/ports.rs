//! Les ports — ce que le domaine attend du monde extérieur.
//!
//! Des traits plutôt que des appels directs à DynamoDB ou à reqwest : c'est
//! ce qui permet de tester la logique d'authentification et de fusion sans
//! réseau ni compte AWS. Les implémentations réelles vivent dans
//! `infrastructure/`.

use std::sync::Arc;

use async_trait::async_trait;

use super::diffusion::{Annonce, Appareil};
use super::nom_d_usage::{NomDUsage, Reservation};
use super::sync::{Highlight, Position, ProfilLecteur};
use super::token::UserId;
use super::workshop::{Workshop, WorkshopChannel};
use super::{DomainError, ExternalIdentity, LienDIdentite, Origine, Provider};

/// Échange un code d'autorisation contre une identité.
///
/// C'est la seule chose qu'on demande à Apple, Google et GitHub — et c'est
/// aussi tout ce qu'on veut savoir d'eux.
#[async_trait]
pub trait IdentityProvider: Send + Sync {
    async fn exchange(
        &self,
        provider: Provider,
        origine: Origine,
        code: &str,
        redirect_uri: &str,
        verifier: Option<&str>,
    ) -> Result<ExternalIdentity, DomainError>;
}

/// Le stockage des comptes et des sessions.
#[async_trait]
pub trait UserRepository: Send + Sync {
    /// Retrouve le compte rattaché à une identité externe, s'il existe.
    async fn find_by_identity(
        &self,
        identity: &ExternalIdentity,
    ) -> Result<Option<UserId>, DomainError>;

    /// Crée le compte et le lie à l'identité externe.
    async fn create(&self, identity: &ExternalIdentity) -> Result<UserId, DomainError>;

    /// Rattache une identité externe à un compte **qui existe déjà**.
    ///
    /// ## Ce que ça répare
    ///
    /// `find_by_identity` cherche par `IDP#<fournisseur>#<sujet>`. Se connecter
    /// par Google après s'être créé un compte par Apple ne retrouvait donc rien,
    /// et `create` fabriquait **un second compte** — autre `UserId`, autres
    /// annotations, autres droits. Trois fournisseurs installés, jusqu'à trois
    /// comptes pour une seule personne, sans que rien ne le dise.
    ///
    /// ## Les trois réponses, et pourquoi la troisième est un refus
    ///
    /// | l'identité est… | la réponse |
    /// |---|---|
    /// | libre | [`LienDIdentite::Neuf`] |
    /// | déjà à ce compte | [`LienDIdentite::DejaAuMien`] — idempotent |
    /// | déjà à un autre | [`DomainError::IdentiteDejaLiee`] |
    ///
    /// Le troisième cas ne doit **jamais** déplacer un lien. Le faire volerait
    /// l'identité d'un autre lecteur, et le volerait par un chemin que personne
    /// ne regarde : une connexion ordinaire.
    ///
    /// ## L'implémentation doit être atomique
    ///
    /// Deux appareils qui lient la même identité au même instant ne doivent pas
    /// poser deux liens. Une lecture suivie d'une écriture laisse cette fenêtre
    /// ouverte ; l'écriture doit être **conditionnée** à l'absence du lien, et
    /// le cas « déjà posé » déduit de l'échec de la condition.
    async fn link_identity(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<LienDIdentite, DomainError>;

    /// Repose la ligne de compte d'un compte qui l'a perdue.
    ///
    /// ## Quand ça sert
    ///
    /// `exists` lit une ligne précise — celle que `create` écrit à
    /// l'inscription. Un compte qui l'a perdue garde tout le reste (profil,
    /// position, jetons) et se fait pourtant refuser par `authentifier`, qui
    /// rend `401` sur un jeton parfaitement valide.
    ///
    /// Mesuré le 9 décembre 2026 sur le compte de l'auteur : 31 lignes, et pas
    /// celle-là.
    ///
    /// ## Idempotent, et sans rien écraser
    ///
    /// Si la ligne est déjà là, l'implémentation ne doit rien changer : la
    /// connexion passe par ce chemin à chaque fois, et un écrasement
    /// remplacerait la date d'inscription à chaque ouverture de session.
    async fn reposer_la_ligne_de_compte(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<(), DomainError>;

    /// Réserve un nom d'usage pour ce compte.
    ///
    /// ## Ce que ça ferme
    ///
    /// Avant, le nom était un champ du profil : chacun écrivait le sien, et
    /// rien n'empêchait deux comptes de porter le même. Un droit accordé par
    /// `@nom` suivait alors **le nom**, non la personne — et quelqu'un qui
    /// reprenait un nom libéré héritait de ce droit.
    ///
    /// ## Les trois réponses
    ///
    /// | le nom est… | la réponse |
    /// |---|---|
    /// | libre | [`Reservation::Prise`] |
    /// | déjà à ce compte | [`Reservation::DejaAMoi`] — changement de casse |
    /// | à un autre | [`DomainError::NomDejaPris`] |
    ///
    /// ## L'écriture doit être conditionnée
    ///
    /// Deux comptes qui demandent le même nom au même instant ne doivent pas
    /// l'obtenir tous les deux. Une lecture suivie d'une écriture laisse cette
    /// fenêtre ouverte — c'est exactement la course que `link_identity` ferme
    /// par `attribute_not_exists`, et la même parade vaut ici.
    ///
    /// ## Et l'ancien nom se libère
    ///
    /// Changer de nom rend le précédent. Le garder ferait d'un compte un
    /// collectionneur : chaque renommage retirerait un nom du monde sans que
    /// personne ne le porte.
    async fn reserver_le_nom(
        &self,
        user: &UserId,
        nom: &NomDUsage,
        ancien: Option<&str>,
    ) -> Result<Reservation, DomainError>;

    /// À qui appartient ce nom, s'il est pris.
    ///
    /// Sert à la vérification en direct pendant la saisie : l'app demande, et
    /// répond « libre » ou « pris » avant que le lecteur ait validé.
    async fn qui_porte_le_nom(&self, cle: &str) -> Result<Option<UserId>, DomainError>;

    /// Les identités rattachées à ce compte, par leur clé `IDP#…`.
    ///
    /// Sert à l'effacement : sans cette liste, `erase` ne connaîtrait qu'un seul
    /// lien — celui que `create` a recopié sur le profil — et les autres
    /// survivraient au compte. C'est exactement le défaut que l'attribut `idp`
    /// avait déjà corrigé pour un lien unique.
    async fn identities(&self, user: &UserId) -> Result<Vec<String>, DomainError>;

    /// Enregistre l'empreinte d'un jeton de rafraîchissement, et celle du
    /// jeton qu'il remplace — aucune après une connexion.
    async fn store_refresh(
        &self,
        user: &UserId,
        digest: &str,
        replaces: Option<&str>,
        expires_at: i64,
    ) -> Result<(), DomainError>;

    /// Rend le compte d'une empreinte, et retire celle qu'elle remplaçait.
    ///
    /// **L'empreinte présentée reste valable** jusqu'à ce que son successeur
    /// serve à son tour. La retirer ici déconnectait le lecteur dès que la
    /// réponse se perdait — app fermée, réseau coupé : il gardait un jeton
    /// que le serveur ne connaissait plus (#1062). L'usage du successeur est
    /// la seule preuve qu'il est arrivé.
    ///
    /// Le prix : un jeton volé reste utilisable jusqu'au renouvellement
    /// suivant du lecteur, au lieu d'une seule fois.
    async fn redeem_refresh(&self, digest: &str) -> Result<UserId, DomainError>;

    /// Efface tout d'un lecteur — comptes, sessions, annotations.
    async fn erase(&self, user: &UserId) -> Result<(), DomainError>;

    /// Le compte existe-t-il encore ?
    ///
    /// ## Ce que ça répare
    ///
    /// **Un JWT ne se révoque pas.** Une fois signé, il vaut jusqu'à son
    /// expiration — c'est écrit en tête de `domain/token.rs`, et le remède posé
    /// là-bas est de le garder court : une heure.
    ///
    /// Une heure, c'est court pour une fuite. Ce n'est **pas** court pour un
    /// effacement de compte : le lecteur demande `DELETE /me`, le serveur
    /// répond `204`, et son jeton continue d'ouvrir `PUT /sync` pendant
    /// cinquante-neuf minutes. Il peut donc **réécrire** ce qu'il vient de
    /// faire effacer — et c'est l'app elle-même qui le ferait, en poussant sa
    /// file locale sans savoir que le compte n'est plus.
    ///
    /// L'effacement cesse alors d'être final, et rien ne le dit.
    ///
    /// ## Pourquoi le profil, et pas une liste de révocation
    ///
    /// Une liste de révocation demanderait un type d'objet neuf, un TTL à tenir,
    /// et un endroit de plus où l'oubli d'une écriture rouvre le trou.
    ///
    /// Le profil, lui, **existe déjà** et `erase` le supprime avec toute la
    /// partition. « Le compte existe-t-il » est donc la même question que « ce
    /// jeton vaut-il encore », posée à un objet qu'on tient déjà. Un objet de
    /// moins, un invariant de moins à maintenir.
    ///
    /// ## Ce que ça coûte
    ///
    /// Une lecture `GetItem` par requête authentifiée. C'est le prix du
    /// caractère final de l'effacement, et il se paie sur la route la plus
    /// chargée — `GET /sync`, qui en fait déjà d'autres.
    ///
    /// L'alternative gratuite serait une écriture conditionnelle sur `PUT
    /// /sync` seulement : elle fermerait la réécriture sans rien coûter, mais
    /// laisserait un compte effacé lire, s'enregistrer comme appareil et
    /// diffuser. Une révocation qui ne vaut que sur une route n'est pas une
    /// révocation.
    async fn exists(&self, user: &UserId) -> Result<bool, DomainError>;
}

/// Le stockage de ce que le lecteur produit.
#[async_trait]
pub trait SyncRepository: Send + Sync {
    async fn highlights(
        &self,
        user: &UserId,
        since: Option<i64>,
    ) -> Result<Vec<Highlight>, DomainError>;

    async fn position(&self, user: &UserId) -> Result<Option<Position>, DomainError>;

    async fn upsert_highlight(
        &self,
        user: &UserId,
        highlight: &Highlight,
    ) -> Result<(), DomainError>;

    async fn set_position(&self, user: &UserId, position: &Position) -> Result<(), DomainError>;

    async fn profil(&self, user: &UserId) -> Result<Option<ProfilLecteur>, DomainError>;

    async fn set_profil(&self, user: &UserId, profil: &ProfilLecteur) -> Result<(), DomainError>;
}

/// Le registre des appareils à joindre.
///
/// Séparé de `UserRepository` **à dessein**, et pas seulement pour la forme :
/// un appareil n'appartient à personne ici. Mettre ces méthodes sur le dépôt
/// des comptes rendrait la jointure tentante, et un jour quelqu'un la ferait.
#[async_trait]
pub trait AppareilRepository: Send + Sync {
    /// Enregistre, ou recouvre si l'appareil est déjà connu.
    async fn enregistrer(&self, appareil: &Appareil) -> Result<(), DomainError>;

    /// Retire un appareil — au retrait du consentement, ou sur un `410` d'Apple.
    async fn oublier(&self, empreinte: &str) -> Result<(), DomainError>;

    /// Tous les appareils à joindre.
    ///
    /// Une diffusion les prend d'un bloc : il n'y a pas de ciblage, et il ne
    /// doit pas y en avoir. Tout le monde reçoit la même annonce, ou personne.
    async fn tous(&self) -> Result<Vec<Appareil>, DomainError>;
}

/// Les passkeys d'un lecteur, et les défis en cours.
///
/// Une passkey vit dans la partition de son compte : effacer le compte
/// l'emporte avec lui, sans ligne orpheline qui désignerait un compte disparu.
#[async_trait]
pub trait PasskeyRepository: Send + Sync {
    async fn store_challenge(
        &self,
        challenge: &str,
        purpose: crate::domain::passkey::PasskeyPurpose,
        user: Option<&UserId>,
        expires_at: i64,
    ) -> Result<(), DomainError>;

    /// Lit **et supprime** le défi : il ne sert qu'une fois, échéance ou pas.
    /// `PasskeyRefused` s'il n'existe pas — jamais émis, déjà servi.
    async fn consume_challenge(
        &self,
        challenge: &str,
    ) -> Result<(crate::domain::passkey::PasskeyPurpose, Option<UserId>, i64), DomainError>;

    async fn store_passkey(
        &self,
        user: &UserId,
        passkey: &crate::domain::passkey::StoredPasskey,
    ) -> Result<(), DomainError>;

    /// Le compte qui détient une passkey, retrouvé par son seul identifiant —
    /// c'est tout ce que l'appareil présente à la connexion.
    async fn find_passkey(
        &self,
        id: &str,
    ) -> Result<Option<(UserId, crate::domain::passkey::StoredPasskey)>, DomainError>;

    async fn touch_passkey(
        &self,
        user: &UserId,
        id: &str,
        counter: u32,
        used_at: i64,
    ) -> Result<(), DomainError>;

    async fn passkeys(
        &self,
        user: &UserId,
    ) -> Result<Vec<crate::domain::passkey::StoredPasskey>, DomainError>;

    async fn remove_passkey(&self, user: &UserId, id: &str) -> Result<(), DomainError>;
}

/// L'envoi proprement dit, chez Apple.
#[async_trait]
pub trait Notificateur: Send + Sync {
    /// Rend les empreintes des appareils qu'Apple déclare morts — `410 Gone`.
    ///
    /// C'est le seul moyen de purger : un lecteur qui désinstalle l'app ne
    /// peut plus rien retirer lui-même, et son jeton resterait sinon
    /// indéfiniment dans la table.
    async fn diffuser(
        &self,
        appareils: &[Appareil],
        annonce: &Annonce,
    ) -> Result<Vec<String>, DomainError>;
}

/// L'horloge — injectée pour que les tests d'expiration soient déterministes.
/// Les droits accordés **depuis les apps**, et le journal de leurs changements.
///
/// Distinct du socle — `ONT_DROITS`, lu au démarrage — et c'est tout le
/// point : ce dépôt ne peut qu'**ajouter** au socle. Rien de ce qui est
/// écrit ici ne retire un droit que la déclaration donne.
#[async_trait]
pub trait DroitsRepository: Send + Sync {
    /// Tout ce qui a été accordé, en un registre.
    async fn accordes(&self) -> Result<crate::domain::droits::Registre, DomainError>;

    /// Pose ce que `changement.sujet` porte désormais — `changement.apres` —
    /// et inscrit le changement au journal, **ensemble** : un droit posé sans
    /// sa ligne de journal serait un changement que personne ne pourrait
    /// retracer. Un ensemble vide retire la ligne.
    async fn accorder(
        &self,
        changement: &crate::domain::droits::ChangementDeDroits,
    ) -> Result<(), DomainError>;

    /// Les derniers changements, du plus récent au plus ancien.
    async fn journal(
        &self,
        limite: usize,
    ) -> Result<Vec<crate::domain::droits::ChangementDeDroits>, DomainError>;
}

pub trait Clock: Send + Sync {
    fn now(&self) -> time::OffsetDateTime;
}

pub struct SystemClock;

impl Clock for SystemClock {
    fn now(&self) -> time::OffsetDateTime {
        time::OffsetDateTime::now_utc()
    }
}

/// D'où viennent les paquets de l'atelier — S3 en production (#605).
///
/// Il remplace le **chargement**, pas le choix : c'est toujours `workshop_for`
/// qui décide quel canal un droit lit. Rendre `None` veut dire « je n'ai rien
/// pour ce canal » ; l'appelant retombe alors sur le paquet du zip de la
/// Lambda, qui reste le repli.
#[async_trait]
pub trait WorkshopStore: Send + Sync {
    async fn package(&self, channel: WorkshopChannel) -> Option<Arc<Workshop>>;

    /// Une adresse de lecture **directe et temporaire** du paquet de ce canal,
    /// ou `None` si ce stockage ne sait pas en donner.
    ///
    /// Elle existe parce qu'une réponse Lambda plafonne à 6 Mo, base64
    /// compris : un paquet de 5,87 Mo gzippés en fait ~7,5 sur le fil
    /// (23 décembre 2026). Le client télécharge alors l'objet lui-même, et la
    /// Lambda ne lui rend que l'adresse.
    ///
    /// `None` par défaut : un stockage sans adresse laisse la route servir le
    /// corps, comme avant.
    async fn download_url(
        &self,
        _channel: WorkshopChannel,
        _valid_for: std::time::Duration,
    ) -> Option<String> {
        None
    }
}
