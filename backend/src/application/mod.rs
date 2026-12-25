//! Les cas d'usage — la logique, sans axum ni AWS.

use std::collections::BTreeSet;
use std::sync::Arc;

use time::OffsetDateTime;

use crate::domain::capacites::Capacite;
use crate::domain::droits::{ChangementDeDroits, Droit, Registre, Sujet};
use crate::domain::nom_d_usage::{NomDUsage, Reservation};
use crate::domain::passkey::{self as webauthn, PasskeyPurpose, StoredPasskey};
use crate::domain::ports::{
    AppareilRepository, Clock, DroitsRepository, IdentityProvider, Notificateur, PasskeyRepository,
    SyncRepository, UserRepository, WorkshopStore,
};
use crate::domain::sync::{resolve, ProfilLecteur, PullResponse, PushRequest};
use crate::domain::token::{RefreshToken, TokenIssuer, UserId, REFRESH_TTL};
use crate::domain::workshop::{Workshop, WorkshopChannel};
use crate::domain::{DomainError, ExternalIdentity, LienDIdentite, Origine, Provider};

/// Ce qu'une connexion réussie rend au client.
#[derive(Debug, Clone, serde::Serialize)]
pub struct Session {
    pub access_token: String,
    pub refresh_token: String,
    /// Secondes avant expiration du jeton d'accès.
    pub expires_in: i64,
    /// Vrai si le compte vient d'être créé — le client peut alors proposer
    /// de téléverser les annotations déjà prises hors ligne.
    pub created: bool,
    /// L'adresse rendue par le fournisseur, quand il en donne une.
    ///
    /// **On la rend, on ne la garde pas.** Le compte est identifié par le
    /// `subject` du fournisseur, jamais par l'adresse : celle-ci change, se
    /// masque — Apple propose un relais —, et n'a de valeur que pour dire au
    /// lecteur *sous quel compte il est connecté*.
    ///
    /// Absente au rafraîchissement, où l'on n'a pas réinterrogé le
    /// fournisseur. Le client conserve alors celle qu'il avait.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub email: Option<String>,
}

#[derive(Clone)]
pub struct App {
    pub identity: Arc<dyn IdentityProvider>,
    /// Le registre des appareils. `None` tant que la clé APNs n'est pas
    /// fournie : les routes répondent alors `503`, et le reste du backend
    /// fonctionne — une notification manquante ne doit pas empêcher de lire.
    pub appareils: Option<Arc<dyn AppareilRepository>>,
    /// Les passkeys — `None` dans les épreuves qui n'en ont pas l'usage.
    pub passkeys: Option<Arc<dyn PasskeyRepository>>,
    pub notificateur: Option<Arc<dyn Notificateur>>,
    /// Le secret que le déploiement présente pour déclencher une diffusion.
    pub secret_diffusion: Option<String>,
    pub users: Arc<dyn UserRepository>,
    pub sync: Arc<dyn SyncRepository>,
    pub tokens: TokenIssuer,
    pub clock: Arc<dyn Clock>,
    /// Ce que **ce** déploiement offre, calculé une fois au démarrage.
    ///
    /// Ici plutôt que recalculé à chaque requête : la configuration ne change
    /// pas pendant la vie du processus, et une valeur figée est une valeur
    /// qu'on peut comparer d'un appel à l'autre.
    pub capacites: BTreeSet<Capacite>,
    /// Le **socle** des droits — `ONT_DROITS`, lu une fois au démarrage.
    ///
    /// Jusqu'au 10 décembre 2026, ce champ portait l'invariant inverse de
    /// celui d'aujourd'hui : « il n'existe aucun chemin par lequel un droit
    /// s'obtiendrait à l'exécution. Ni route, ni écran, ni écriture en table. »
    /// Gloire a décidé d'ouvrir la gestion depuis l'app et le site, **avec ce
    /// socle**. La garantie a changé de forme, elle n'a pas disparu :
    ///
    /// - ce qui est accordé depuis les apps vit dans `accordes`, et ne peut
    ///   qu'**ajouter** au socle — jamais retirer un droit que `ONT_DROITS`
    ///   donne ;
    /// - le dernier administrateur du socle le reste donc quoi que fasse un
    ///   écran : on ne peut pas s'enfermer dehors ;
    /// - et une panne du stockage retire les droits accordés, jamais n'en
    ///   ajoute — voir [`App::registre_effectif`].
    pub droits: Registre,
    /// Les droits accordés depuis les apps, et leur journal.
    ///
    /// `None` est un état valide, le patron d'`appareils` : un déploiement
    /// sans ce stockage n'a que son socle, et l'écriture répond alors une
    /// erreur au lieu d'écrire nulle part.
    pub accordes: Option<Arc<dyn DroitsRepository>>,
    /// Le corpus d'atelier, chargé une fois au démarrage.
    ///
    /// `None` est un état valide — le patron d'`appareils`, et pour la même
    /// raison : lire le corpus public ne dépend pas de savoir servir l'atelier.
    /// `GET /atelier` répond alors `503`, **après** la garde du droit.
    pub workshop: Option<Arc<Workshop>>,
    /// Le canal d'essai de l'atelier, servi à qui porte `atelier-essai`.
    /// Absent, le publié répond à tous.
    pub workshop_preview: Option<Arc<Workshop>>,
    /// Le stockage des paquets de l'atelier — S3 en production (#605).
    ///
    /// Il passe **avant** les deux paquets du zip ci-dessus, qui restent le
    /// repli : un canal que le stockage ne connaît pas, ou qu'il ne sait pas
    /// lire, est servi depuis le zip. `None` quand aucun bucket n'est
    /// configuré — le déploiement d'avant #605.
    pub workshop_store: Option<Arc<dyn WorkshopStore>>,
}

/// Un paquet d'atelier, le canal qui le sert, et d'où il vient.
pub struct ServedWorkshop {
    pub package: Arc<Workshop>,
    pub channel: WorkshopChannel,
    /// Vrai quand il vient du stockage (S3), faux quand c'est le zip de repli.
    pub from_store: bool,
}

impl App {
    /// Le paquet servi sur un canal : celui du stockage s'il en a un, sinon
    /// celui du zip.
    pub async fn workshop_package(&self, channel: WorkshopChannel) -> Option<Arc<Workshop>> {
        self.served_workshop(channel)
            .await
            .map(|served| served.package)
    }

    /// Le paquet servi sur un canal, **avec sa provenance** : seul un paquet
    /// venu du stockage peut se télécharger par une adresse signée — le zip de
    /// la Lambda n'a pas d'objet à désigner.
    pub async fn served_workshop(&self, channel: WorkshopChannel) -> Option<ServedWorkshop> {
        if let Some(store) = &self.workshop_store {
            if let Some(package) = store.package(channel).await {
                return Some(ServedWorkshop {
                    package,
                    channel,
                    from_store: true,
                });
            }
        }
        let zip = match channel {
            WorkshopChannel::Published => self.workshop.clone(),
            WorkshopChannel::Preview => self.workshop_preview.clone(),
        };
        // Avec un stockage branché, le zip est un repli : il se dit, avec ce
        // qu'il sert, pour qu'une publication qui n'arrive pas se voie au
        // journal (11 décembre 2026).
        if self.workshop_store.is_some() {
            tracing::info!(
                canal = ?channel,
                genere = ?zip.as_deref().map(|workshop| workshop.manifeste.genere.as_str()),
                "atelier : servi depuis le zip de la Lambda"
            );
        }
        zip.map(|package| ServedWorkshop {
            package,
            channel,
            from_store: false,
        })
    }

    /// L'adresse signée du paquet d'un canal, si le stockage sait la donner.
    pub async fn workshop_download_url(
        &self,
        channel: WorkshopChannel,
        valid_for: std::time::Duration,
    ) -> Option<String> {
        self.workshop_store
            .as_ref()?
            .download_url(channel, valid_for)
            .await
    }

    /// Les droits **effectifs** : le socle, réuni à ce qui a été accordé.
    ///
    /// ## Une panne retire, elle n'ajoute jamais
    ///
    /// Si le stockage ne répond pas, on rend **le socle seul**. Un droit accordé
    /// disparaît le temps de la panne — un administrateur ajouté depuis l'app
    /// perd son écran quelques minutes —, mais aucun droit n'apparaît jamais
    /// par erreur. C'est l'invariant du module des droits : le défaut est
    /// « rien », jamais « tout ».
    pub async fn registre_effectif(&self) -> Registre {
        let Some(accordes) = &self.accordes else {
            return self.droits.clone();
        };
        match accordes.accordes().await {
            Ok(accordes) => self.droits.reunion(&accordes),
            Err(erreur) => {
                tracing::warn!(
                    ?erreur,
                    "droits accordés illisibles — le socle seul fait foi"
                );
                self.droits.clone()
            }
        }
    }

    /// Pose ce qu'un sujet porte **par accord** — sans toucher au socle.
    ///
    /// `apres` remplace ce que le sujet portait par accord, et un ensemble
    /// vide retire la ligne. L'autorisation est vérifiée par l'appelant, comme
    /// pour toute route gardée ; `par` est le compte que le jeton désigne,
    /// jamais ce que la requête prétendrait.
    ///
    /// Rend le changement tel qu'il a été inscrit au journal — `avant` compris,
    /// pour que l'écran puisse dire ce qui a bougé.
    pub async fn administrer(
        &self,
        par: &UserId,
        sujet: Sujet,
        apres: BTreeSet<Droit>,
    ) -> Result<ChangementDeDroits, DomainError> {
        let Some(accordes) = &self.accordes else {
            return Err(DomainError::Storage);
        };
        let avant = accordes.accordes().await?.du_sujet(&sujet);
        let changement = ChangementDeDroits {
            quand: self.clock.now(),
            par: par.clone(),
            sujet,
            avant,
            apres,
        };
        accordes.accorder(&changement).await?;
        tracing::info!(
            sujet = %changement.sujet.ecriture(),
            avant = ?changement.avant,
            apres = ?changement.apres,
            "droits accordés modifiés"
        );
        Ok(changement)
    }

    /// Les derniers changements de droits, du plus récent au plus ancien.
    pub async fn journal_des_droits(
        &self,
        limite: usize,
    ) -> Result<Vec<ChangementDeDroits>, DomainError> {
        match &self.accordes {
            Some(accordes) => accordes.journal(limite).await,
            None => Ok(Vec::new()),
        }
    }

    /// Connexion : code d'autorisation → session.
    ///
    /// Le compte est créé à la volée si l'identité est inconnue. Aucun
    /// formulaire d'inscription : le fournisseur a déjà fait le travail, en
    /// demander plus ne servirait qu'à collecter des données dont on n'a pas
    /// l'usage.
    pub async fn sign_in(
        &self,
        provider: Provider,
        origine: Origine,
        code: &str,
        redirect_uri: &str,
        verifier: Option<&str>,
    ) -> Result<Session, DomainError> {
        let identity = self
            .identity
            .exchange(provider, origine, code, redirect_uri, verifier)
            .await?;

        let (user, created) = match self.users.find_by_identity(&identity).await? {
            Some(existing) => (existing, false),
            None => (self.users.create(&identity).await?, true),
        };

        // ── La ligne de compte doit exister, et on le vérifie ici ────────────
        //
        // ## Le défaut, mesuré le 9 décembre 2026
        //
        // Le compte de l'auteur portait 31 lignes — son profil du 30 novembre,
        // sa position, 29 jetons de rafraîchissement — et **pas la ligne
        // `PROFILE`**, celle qui dit « ce compte existe ».
        //
        // `authentifier` la lit à chaque requête :
        //
        // ```rust
        // if !app.users.exists(&user).await? { return Err(Unauthorized) }
        // ```
        //
        // Donc `/sync` rendait `401` sur un jeton que `/auth/refresh` venait
        // d'émettre **1,2 seconde plus tôt**. La session du site l'a relevé avec
        // ses quatre nombres, et ce décalage entre deux routes est ce qui a
        // écarté l'expiration, le secret et la forme de l'en-tête.
        //
        // ## Pourquoi c'est sûr de la reposer
        //
        // `erase` supprime **toute** la partition, lien d'identité compris.
        // Après une suppression de compte, `find_by_identity` ne trouve donc
        // rien et `create` refait tout. Il n'existe aucun état légitime où le
        // lien existe sans sa ligne de compte.
        //
        // > ==Un lien qui désigne un compte sans ligne de compte est une
        // > incohérence, pas un état.== La reposer ne ressuscite rien ; elle
        // > rend cohérent ce qui ne pouvait pas l'être.
        //
        // ## Et pourquoi ici plutôt qu'au premier `401`
        //
        // Réparer à la lecture ferait d'`authentifier` un écrivain — une route
        // de lecture qui modifie la table sous la charge, et une garde qui se
        // désarme elle-même. Ici, c'est le point où l'on sait **qui** se
        // connecte et par quelle identité, et il est traversé une fois par
        // session, non à chaque requête.
        //
        // ## Appelé à **chaque** connexion, et non seulement quand la ligne
        // ## manque
        //
        // Mon premier jet le conditionnait à `!exists()`. Il reposait donc la
        // ligne de compte, et **jamais le miroir d'identité** — puisque dès que
        // la ligne revient, la condition cesse d'être vraie.
        //
        // Mesuré une heure plus tard chez l'auteur : ligne de compte revenue,
        // zéro miroir, et son écran « Comptes liés » affichant « Lier » devant
        // le fournisseur par lequel il venait d'ouvrir sa session.
        //
        // > ==Une réparation conditionnée par un seul de ses symptômes ne
        // > répare que celui-là.== La condition mesurait l'un des deux états,
        // > et je l'ai écrite comme si elle les mesurait tous.
        //
        // Les deux écritures sont conditionnées par `attribute_not_exists` :
        // les appeler à chaque fois ne coûte que deux refus de condition, et ne
        // remplace jamais ce qui est déjà là.
        if !created {
            self.users
                .reposer_la_ligne_de_compte(&user, &identity)
                .await?;
        }

        if created {
            self.amorcer_le_profil(&user, &identity).await;
        }

        self.open_session(user, created, identity.email, true, None)
            .await
    }

    /// Rattache une seconde identité à un compte déjà connecté.
    ///
    /// ## Le défaut que ça répare
    ///
    /// `find_by_identity` cherche par `IDP#<fournisseur>#<sujet>`. Se connecter
    /// par Google après s'être créé un compte par Apple ne retrouvait rien, et
    /// `sign_in` fabriquait **un second compte** : autres annotations, autre
    /// position de lecture, autres droits. Trois fournisseurs installés, jusqu'à
    /// trois comptes pour une seule personne — et rien ne le disait.
    ///
    /// ## L'échange a lieu **avant** la liaison, et il est entier
    ///
    /// Le code d'autorisation passe par `exchange`, comme à la connexion. Lier
    /// sur un `sub` reçu du client, sans l'échanger, laisserait n'importe qui
    /// rattacher à son compte l'identité d'un autre en devinant un identifiant
    /// — et les droits suivraient le compte.
    ///
    /// **C'est la seule garantie qui compte ici :** l'identité liée est celle que
    /// le fournisseur vient de confirmer, et non celle que la requête affirme.
    ///
    /// ## Ce qui n'est pas fait, et pourquoi
    ///
    /// Le profil **n'est pas réamorcé**. `amorcer_le_profil` ne s'exécute qu'à la
    /// création, pour la raison écrite plus bas : le lecteur verrait le nom qu'il
    /// a corrigé chez nous remplacé par celui de son compte GitHub. Lier une
    /// identité n'est pas une création, et ne doit pas en avoir les effets.
    pub async fn lier_une_identite(
        &self,
        user: &UserId,
        provider: Provider,
        origine: Origine,
        code: &str,
        redirect_uri: &str,
        verifier: Option<&str>,
    ) -> Result<LienDIdentite, DomainError> {
        let identity = self
            .identity
            .exchange(provider, origine, code, redirect_uri, verifier)
            .await?;

        self.users.link_identity(user, &identity).await
    }

    /// Réserve le nom d'usage d'un profil entrant, s'il en porte un.
    ///
    /// ## Un profil sans nom passe
    ///
    /// Le champ est facultatif — un compte sans nom d'usage est un compte
    /// valide, et c'est celui de tous jusqu'à ce qu'on en choisisse un. Exiger
    /// un nom ici bloquerait la synchronisation de tout lecteur qui n'a jamais
    /// ouvert son profil.
    ///
    /// ## Et un nom inchangé ne se re-réserve pas pour rien
    ///
    /// Si le nom entrant est le même que celui déjà enregistré — casse
    /// comprise — il n'y a rien à faire. Le cas est le plus fréquent de tous :
    /// chaque synchronisation renvoie le profil entier, nom inclus.
    /// **Le nom qu'un profil porte déjà, réservé s'il ne l'a jamais été.**
    ///
    /// ## Le trou que la réservation avait laissé derrière elle
    ///
    /// L'app envoie le nom d'usage avec le profil depuis le 28 août 2026 (#130) ;
    /// le serveur ne le réserve que depuis le 9 décembre 2026 (PRO-189), et
    /// seulement quand un nom **nouveau** arrive. Un nom posé entre les deux
    /// vivait donc dans le profil sans ligne `NAME#` — et rien ne la créait
    /// jamais : `push` ne regarde le nom que si le profil reçu est plus récent,
    /// et `reserver_le_nom_du_profil` sort aussitôt quand le nom n'a pas changé.
    ///
    /// Deux effets, relevés le 10 décembre 2026 sur un compte de testeuse :
    ///
    /// - l'écran des droits disait « personne ne le porte », parce qu'il lit
    ///   la réservation — alors que le droit, qui lit le profil, passait ;
    /// - n'importe quel autre compte pouvait encore prendre ce nom.
    ///
    /// ## Pourquoi ici, et jamais en échec
    ///
    /// Chaque synchronisation d'un profil le rattrape : aucune migration à
    /// lancer, chaque compte se répare à sa prochaine ouverture de l'app.
    ///
    /// **Et rien ici ne fait échouer la synchronisation.** Un nom stocké qu'un
    /// autre compte a réservé entre-temps est un conflit d'avant la règle : le
    /// refuser casserait pour toujours la synchronisation d'un lecteur qui n'y
    /// peut rien. On le journalise, et un humain tranche.
    async fn backfill_name_reservation(&self, user: &UserId, stocke: &ProfilLecteur) {
        let brut = stocke.nom_dusage.trim();
        if brut.is_empty() {
            return;
        }
        // Un nom que les règles d'aujourd'hui refusent — un accent posé avant
        // a37c8af — n'a rien à réserver : aucun compte ne peut plus le prendre.
        let Ok(nom) = NomDUsage::lire(brut) else {
            return;
        };
        match self.users.qui_porte_le_nom(nom.cle()).await {
            Ok(Some(porteur)) if porteur == *user => {}
            Ok(Some(_)) => tracing::warn!(
                nom = nom.affiche(),
                "nom stocké réservé par un autre compte — conflit d'avant la réservation, à trancher"
            ),
            Ok(None) => match self.users.reserver_le_nom(user, &nom, None).await {
                Ok(_) => tracing::info!(
                    nom = nom.affiche(),
                    "nom d'usage d'avant la réservation, rattrapé"
                ),
                Err(error) => tracing::warn!(?error, "rattrapage d'un nom d'usage"),
            },
            Err(error) => tracing::warn!(?error, "lecture d'une réservation"),
        }
    }

    async fn reserver_le_nom_du_profil(
        &self,
        user: &UserId,
        entrant: &ProfilLecteur,
        serveur: Option<&ProfilLecteur>,
    ) -> Result<(), DomainError> {
        let brut = entrant.nom_dusage.trim();
        if brut.is_empty() {
            return Ok(());
        }

        let ancien = serveur
            .map(|p| p.nom_dusage.trim())
            .filter(|n| !n.is_empty());
        if ancien.is_some_and(|a| a == brut) {
            return Ok(());
        }

        let nom = NomDUsage::lire(brut).map_err(DomainError::NomRefuse)?;
        match self.users.reserver_le_nom(user, &nom, ancien).await? {
            Reservation::Prise => {
                tracing::info!(nom = nom.affiche(), "nom d'usage réservé");
            }
            Reservation::DejaAMoi => {}
        }
        Ok(())
    }

    /// Pose ce que le fournisseur sait du lecteur, **à la création seulement**.
    ///
    /// ## Pourquoi seulement à la création
    ///
    /// Le profil appartient au lecteur dès qu'il existe. Le réécrire à chaque
    /// connexion écraserait le nom qu'il aurait corrigé chez nous par celui de
    /// son compte GitHub, et il verrait sa correction se défaire sans
    /// comprendre — une fois par connexion, sur chacun de ses appareils.
    ///
    /// ## Pourquoi ça n'échoue pas la connexion
    ///
    /// Un profil non amorcé est un profil vide, et un profil vide est un état
    /// parfaitement valide — c'est celui de tout compte créé avant aujourd'hui.
    /// Refuser la connexion pour ça reviendrait à interdire de lire parce qu'on
    /// n'a pas su écrire un prénom.
    ///
    /// L'échec est donc avalé, et c'est l'un des rares endroits où c'est juste :
    /// **ce qu'on tente est une amélioration, pas une étape.**
    async fn amorcer_le_profil(&self, user: &UserId, identity: &ExternalIdentity) {
        let prenom = identity.prenom.clone().unwrap_or_default();
        let nom = identity.nom.clone().unwrap_or_default();
        let bio = identity.bio.clone().unwrap_or_default();
        if prenom.is_empty() && nom.is_empty() && bio.is_empty() {
            return;
        }

        let profil = ProfilLecteur {
            // **Le nom d'usage reste vide.** C'est le seul champ du profil qui
            // soit un identifiant : c'est par lui qu'un lecteur en nommera un
            // autre dans le Qahal. Le déduire du fournisseur poserait un
            // pseudonyme que le lecteur n'a pas choisi, et qui pourrait déjà
            // être pris.
            nom_dusage: String::new(),
            prenom,
            nom,
            bio,
            // **L'adresse du fournisseur ne devient pas l'adresse du profil**,
            // pour la même famille de raison que le nom d'usage ci-dessus.
            //
            // Deux motifs, et le second est le plus fort : celle d'Apple peut
            // être un relais `@privaterelay.appleid.com`, donc inutilisable
            // pour joindre quelqu'un ; et une adresse pré-remplie que le
            // lecteur n'a pas relue est une adresse qu'il croira avoir
            // validée. Le consentement qui suivrait porterait alors sur une
            // adresse qu'il n'a jamais donnée.
            courriel: String::new(),
            // Jamais consenti par défaut. Un consentement ne s'amorce pas.
            courriels_consentis: None,
            portrait: None,
            updated_at: self.clock.now().unix_timestamp(),
        };
        let _ = self.sync.set_profil(user, &profil).await;
    }

    // ── Les passkeys ─────────────────────────────────────────────────────────
    //
    // Décision de Gloire du 11 décembre 2026 : une passkey **s'ajoute** à un
    // compte ouvert par Apple, Google ou GitHub, et ne crée jamais un compte
    // seule. Elle vaut sur le site comme dans l'app — une seule origine,
    // `https://ontbible.com`. La vérification vit dans `domain::passkey`.

    fn passkey_store(&self) -> Result<&Arc<dyn PasskeyRepository>, DomainError> {
        self.passkeys
            .as_ref()
            .ok_or(DomainError::PasskeysUnavailable)
    }

    async fn new_challenge(
        &self,
        purpose: PasskeyPurpose,
        user: Option<&UserId>,
    ) -> Result<String, DomainError> {
        use ring::rand::SecureRandom;
        let mut challenge = [0u8; 32];
        ring::rand::SystemRandom::new()
            .fill(&mut challenge)
            .map_err(|_| DomainError::Storage)?;
        let challenge = webauthn::b64(&challenge);
        let expires_at = self.clock.now().unix_timestamp() + PASSKEY_CHALLENGE_TTL;
        self.passkey_store()?
            .store_challenge(&challenge, purpose, user, expires_at)
            .await?;
        Ok(challenge)
    }

    /// Le défi annoncé par le client, **consommé** : il ne servira plus.
    async fn take_challenge(
        &self,
        client_data_json: &[u8],
        purpose: PasskeyPurpose,
    ) -> Result<(Vec<u8>, Option<UserId>), DomainError> {
        let announced = webauthn::announced_challenge(client_data_json).map_err(passkey_refused)?;
        let (stored, owner, expires_at) =
            self.passkey_store()?.consume_challenge(&announced).await?;
        // Le `ttl` de la table n'efface qu'avec retard : l'échéance se vérifie
        // ici, à la lecture, comme pour les jetons de rafraîchissement.
        if stored != purpose || expires_at <= self.clock.now().unix_timestamp() {
            return Err(DomainError::PasskeyRefused);
        }
        Ok((webauthn::unb64(&announced).map_err(passkey_refused)?, owner))
    }

    /// Les options de création, au format JSON de WebAuthn — celles que
    /// `PublicKeyCredential.parseCreationOptionsFromJSON` lit telles quelles.
    pub async fn passkey_register_start(
        &self,
        user: &UserId,
        display_name: &str,
        signed_in_at: Option<i64>,
    ) -> Result<serde_json::Value, DomainError> {
        // **Une connexion récente, et pas seulement un jeton valide.** Le
        // défi de création ne s'émet que si le jeton date d'une connexion de
        // moins de dix minutes : un jeton volé ne pose pas de passkey.
        let now = self.clock.now().unix_timestamp();
        if !signed_in_at.is_some_and(|at| at <= now && now - at <= RECENT_SIGN_IN) {
            return Err(DomainError::ReauthenticationRequired);
        }
        let challenge = self
            .new_challenge(PasskeyPurpose::Register, Some(user))
            .await?;
        // Les passkeys déjà posées sur ce compte : l'appareil qui en tient une
        // refuse d'en créer une seconde, au lieu d'en empiler.
        let exclude: Vec<serde_json::Value> = self
            .passkey_store()?
            .passkeys(user)
            .await?
            .into_iter()
            .map(|p| serde_json::json!({ "type": "public-key", "id": p.id }))
            .collect();
        let name = display_name.trim();
        let name = if name.is_empty() {
            "La Bible ONT"
        } else {
            name
        };
        Ok(serde_json::json!({
            "challenge": challenge,
            "rp": { "id": webauthn::RP_ID, "name": "La Bible ONT" },
            "user": {
                "id": webauthn::b64(user.0.as_bytes()),
                "name": name,
                "displayName": name,
            },
            "pubKeyCredParams": [
                { "type": "public-key", "alg": webauthn::ALG_ES256 },
                { "type": "public-key", "alg": webauthn::ALG_RS256 },
            ],
            "timeout": PASSKEY_CHALLENGE_TTL * 1000,
            "attestation": "none",
            "authenticatorSelection": {
                "residentKey": "required",
                "requireResidentKey": true,
                "userVerification": "required",
            },
            "excludeCredentials": exclude,
        }))
    }

    pub async fn passkey_register_finish(
        &self,
        user: &UserId,
        client_data_json: &[u8],
        attestation_object: &[u8],
        name: Option<&str>,
    ) -> Result<StoredPasskey, DomainError> {
        let (challenge, owner) = self
            .take_challenge(client_data_json, PasskeyPurpose::Register)
            .await?;
        // Le défi a été émis pour **ce** compte : un défi volé à un autre
        // lecteur ne pose pas de passkey ici.
        if owner.as_ref() != Some(user) {
            return Err(DomainError::PasskeyRefused);
        }
        let credential =
            webauthn::verify_registration(client_data_json, attestation_object, &challenge)
                .map_err(passkey_refused)?;
        let id = webauthn::b64(&credential.id);
        // L'unicité de l'identifiant ne se vérifie pas ici par une lecture
        // préalable : le stockage la garantit **à l'écriture**, d'un seul geste,
        // et refuse le doublon — sur ce compte comme sur un autre.
        let name: String = name
            .map(str::trim)
            .filter(|n| !n.is_empty())
            .unwrap_or("Passkey")
            .chars()
            .take(64)
            .collect();
        let stored = StoredPasskey {
            id,
            cose_key: webauthn::b64(&credential.cose_key),
            counter: credential.counter,
            name,
            created_at: self.clock.now().unix_timestamp(),
            last_used_at: None,
        };
        self.passkey_store()?.store_passkey(user, &stored).await?;
        Ok(stored)
    }

    /// Les options de connexion : sans liste de passkeys permises — elles sont
    /// découvrables, c'est l'appareil qui propose les siennes, et c'est ce qui
    /// permet le remplissage automatique.
    pub async fn passkey_login_start(&self) -> Result<serde_json::Value, DomainError> {
        let challenge = self.new_challenge(PasskeyPurpose::Login, None).await?;
        Ok(serde_json::json!({
            "challenge": challenge,
            "rpId": webauthn::RP_ID,
            "timeout": PASSKEY_CHALLENGE_TTL * 1000,
            "userVerification": "required",
            "allowCredentials": [],
        }))
    }

    pub async fn passkey_login_finish(
        &self,
        id: &str,
        client_data_json: &[u8],
        authenticator_data: &[u8],
        signature: &[u8],
        user_handle: Option<&[u8]>,
    ) -> Result<Session, DomainError> {
        let (challenge, _) = self
            .take_challenge(client_data_json, PasskeyPurpose::Login)
            .await?;
        let (user, stored) = self
            .passkey_store()?
            .find_passkey(id)
            .await?
            .ok_or(DomainError::PasskeyRefused)?;
        // Le compte que l'appareil annonce doit être celui qui détient la clé.
        // En flux découvrable, l'appareil le donne toujours (§7.2) : son
        // absence est un refus, pas une tolérance.
        if user_handle != Some(user.0.as_bytes()) {
            return Err(DomainError::PasskeyRefused);
        }
        if !self.users.exists(&user).await? {
            return Err(DomainError::PasskeyRefused);
        }
        let credential = webauthn::Credential {
            id: webauthn::unb64(&stored.id).map_err(passkey_refused)?,
            cose_key: webauthn::unb64(&stored.cose_key).map_err(passkey_refused)?,
            counter: stored.counter,
        };
        let counter = webauthn::verify_assertion(
            client_data_json,
            authenticator_data,
            signature,
            &challenge,
            &credential,
        )
        .map_err(passkey_refused)?;
        self.passkey_store()?
            .touch_passkey(
                &user,
                &stored.id,
                counter,
                self.clock.now().unix_timestamp(),
            )
            .await?;
        self.open_session(user, false, None, true, None).await
    }

    pub async fn passkeys(&self, user: &UserId) -> Result<Vec<StoredPasskey>, DomainError> {
        self.passkey_store()?.passkeys(user).await
    }

    pub async fn remove_passkey(&self, user: &UserId, id: &str) -> Result<(), DomainError> {
        self.passkey_store()?.remove_passkey(user, id).await
    }

    /// Rafraîchissement : un jeton long contre une nouvelle paire.
    ///
    /// Le jeton présenté reste valable tant que son remplaçant n'a pas servi :
    /// une réponse perdue en route se redemande (#1062). Voir
    /// `UserRepository::redeem_refresh`.
    pub async fn refresh(&self, token: &str) -> Result<Session, DomainError> {
        let digest = RefreshToken(token.to_string()).digest();
        let user = self.users.redeem_refresh(&digest).await?;
        self.open_session(user, false, None, false, Some(&digest))
            .await
    }

    async fn open_session(
        &self,
        user: UserId,
        created: bool,
        email: Option<String>,
        signed_in: bool,
        replaces: Option<&str>,
    ) -> Result<Session, DomainError> {
        let now = self.clock.now();

        // Une vraie connexion date le jeton (`auth_time`) ; un rafraîchissement
        // ne le date pas — ajouter une passkey redemandera alors une connexion.
        let access = if signed_in {
            self.tokens.issue_after_sign_in(&user, now)
        } else {
            self.tokens.issue(&user, now)
        }
        .map_err(|_| DomainError::SessionInvalid)?;

        let refresh = RefreshToken::generate();
        let expires_at = (now + REFRESH_TTL).unix_timestamp();
        self.users
            .store_refresh(&user, &refresh.digest(), replaces, expires_at)
            .await?;

        Ok(Session {
            access_token: access,
            refresh_token: refresh.0,
            expires_in: crate::domain::token::ACCESS_TTL.whole_seconds(),
            created,
            email,
        })
    }

    /// Récupère ce qui a changé depuis `since`.
    pub async fn pull(
        &self,
        user: &UserId,
        since: Option<i64>,
    ) -> Result<PullResponse, DomainError> {
        Ok(PullResponse {
            highlights: self.sync.highlights(user, since).await?,
            position: self.sync.position(user).await?,
            // **Le profil ne suit pas `since`.** Il n'y en a qu'un, minuscule,
            // et un client qui l'a déjà ne perd rien à le relire ; en revanche
            // un client qui vient de se connecter sur un appareil neuf a
            // `since` à jour pour tout le reste et repartirait sans son propre
            // nom.
            profil: self.sync.profil(user).await?,
            server_time: millis(self.clock.now()),
        })
    }

    /// Enregistre ce que le client envoie.
    ///
    /// Chaque surlignage est arbitré individuellement contre sa version
    /// serveur : un appareil resté longtemps hors ligne ne doit pas écraser
    /// en bloc ce qu'un autre a fait entre-temps.
    pub async fn push(&self, user: &UserId, request: PushRequest) -> Result<(), DomainError> {
        // Le profil d'abord, et arbitré comme un surlignage : dernier écrit
        // gagné. Un appareil resté longtemps hors ligne ne doit pas réimposer
        // un nom qu'on a changé ailleurs entre-temps.
        if let Some(entrant) = &request.profil {
            if !entrant.portrait_tient() {
                // **Refusé, et nommé.** Laisser DynamoDB échouer rendrait une
                // erreur de stockage, que le client lit comme une panne — et il
                // réessaierait indéfiniment avec la même image.
                tracing::warn!(
                    taille = entrant.portrait.as_ref().map(|p| p.len()),
                    "portrait trop grand — profil refusé"
                );
                return Err(DomainError::PortraitTropGrand);
            }
            let serveur = self.sync.profil(user).await?;
            if let Some(stocke) = &serveur {
                self.backfill_name_reservation(user, stocke).await;
            }
            let accepte = match &serveur {
                Some(serveur) => entrant.updated_at > serveur.updated_at,
                None => true,
            };
            if accepte {
                // ── Le nom se réserve **avant** que le profil s'écrive ────────
                //
                // L'ordre est toute la garantie. Écrire d'abord et réserver
                // ensuite laisserait, entre les deux, un profil portant un nom
                // qui appartient à quelqu'un d'autre — et si la réservation
                // échoue, il y resterait.
                //
                // Un nom refusé fait donc **échouer la synchronisation
                // entière**. C'est volontaire : un profil à moitié accepté —
                // la bio oui, le nom non — serait pire, parce que le lecteur
                // verrait sa bio changer et croirait que tout est passé.
                self.reserver_le_nom_du_profil(user, entrant, serveur.as_ref())
                    .await?;
                self.sync.set_profil(user, entrant).await?;
            }
        }

        let existing = self.sync.highlights(user, None).await?;

        for incoming in &request.highlights {
            let current = existing
                .iter()
                .find(|candidate| candidate.sort_key() == incoming.sort_key());

            let accept = match current {
                Some(server) => resolve(server, incoming),
                None => true,
            };
            if accept {
                self.sync.upsert_highlight(user, incoming).await?;
            }
        }

        if let Some(position) = &request.position {
            let current = self.sync.position(user).await?;
            let accept = current
                .map(|server| position.updated_at > server.updated_at)
                .unwrap_or(true);
            if accept {
                self.sync.set_position(user, position).await?;
            }
        }

        Ok(())
    }

    /// Efface le compte et tout ce qui s'y rattache.
    ///
    /// Exigé par le RGPD, et d'autant moins négociable que ces données
    /// relèvent de l'article 9.
    pub async fn erase(&self, user: &UserId) -> Result<(), DomainError> {
        self.users.erase(user).await
    }
}

fn millis(time: OffsetDateTime) -> i64 {
    time.unix_timestamp() * 1_000 + i64::from(time.millisecond())
}

/// Les doublures de test, partagées.
///
/// `pub(crate)` sous `cfg(test)` : les épreuves de l'interface ont besoin des
/// mêmes faux dépôts que celles de l'application. Les recopier là-bas aurait
/// donné deux jeux à tenir à jour — exactement le défaut qu'on passe la journée
/// à corriger ailleurs.
#[cfg(test)]
pub(crate) mod tests;

/// Le temps d'une cérémonie de passkey : cinq minutes pour toucher l'écran.
const PASSKEY_CHALLENGE_TTL: i64 = 300;

/// Ajouter une passkey : une connexion de moins de dix minutes.
const RECENT_SIGN_IN: i64 = 600;

/// La règle qui a refusé va au journal ; le client n'apprend que le refus.
fn passkey_refused(error: webauthn::PasskeyError) -> DomainError {
    tracing::warn!(?error, "passkey refusée");
    DomainError::PasskeyRefused
}
