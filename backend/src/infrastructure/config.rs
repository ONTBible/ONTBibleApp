//! La configuration, lue des variables d'environnement de la Lambda.
//!
//! Aucun secret n'est jamais écrit dans le dépôt ni dans le binaire iOS :
//! c'est toute la raison d'être de ce proxy. Un `.ipa` se désassemble en
//! quelques minutes ; une variable d'environnement Lambda, non.

use crate::domain::droits::Registre;
use crate::domain::DomainError;

#[derive(Clone)]
pub struct OAuthCredentials {
    pub client_id: String,
    pub client_secret: String,
}

/// Apple n'a pas de secret statique : il faut le fabriquer à chaque échange,
/// signé avec la clé `.p8` téléchargée une seule fois depuis le portail
/// développeur.
#[derive(Clone)]
pub struct AppleCredentials {
    /// Le Services ID, pour les codes venus d'un navigateur.
    ///
    /// La clé `.p8`, elle, sert aux deux flux : c'est l'identifiant qui
    /// change, pas la signature. Absent tant que le site n'est pas branché —
    /// et son absence doit se **dire**, pas se traduire par un refus d'Apple.
    pub services_id: Option<String>,
    /// L'identifiant de l'**app** (`com.labibleont.ONT`) — surtout pas un
    /// Services ID : le flux natif accorde l'autorisation à l'app, et Apple
    /// refuse l'échange si les deux diffèrent.
    pub client_id: String,
    pub team_id: String,
    pub key_id: String,
    /// Le contenu PEM du fichier `.p8`.
    pub private_key: String,
}

#[derive(Clone)]
pub struct Config {
    pub table: String,
    /// La clé de signature de nos propres jetons.
    pub jwt_secret: String,
    /// Le DSN Sentry. Vide = observabilité désactivée, ce qui doit rester un
    /// mode de fonctionnement valide : un backend qui refuse de démarrer
    /// faute de télémétrie est un backend fragile.
    pub sentry_dsn: String,
    pub apple: Option<AppleCredentials>,
    pub google: Option<OAuthCredentials>,
    pub github: Option<OAuthCredentials>,
    /// Une seconde application GitHub pour le site, **facultative**.
    ///
    /// Absente, l'échange web emploie `github`. Voir `providers.rs` : la
    /// contrainte qui l'imposait — une seule adresse de retour par application —
    /// n'existe pas.
    pub github_web: Option<OAuthCredentials>,
    /// De quoi signer les notifications. `None` désactive la diffusion sans
    /// empêcher le reste : lire ne dépend pas de savoir notifier.
    pub apns: Option<ApnsCredentials>,
    /// Le secret que le déploiement présente pour déclencher une diffusion.
    pub secret_diffusion: Option<String>,
    /// Qui porte quels droits — `ONT_DROITS`, au format `sujet=droit,droit;…`.
    ///
    /// Vide est l'état normal : presque aucun déploiement n'accorde de droit, et
    /// un backend qui refuserait de démarrer sans cette variable ferait d'un
    /// réglage facultatif une panne. Voir `domain/droits.rs` pour la raison
    /// d'écrire les droits ici plutôt que dans la table.
    pub droits: Registre,
}

/// La clé APNs.
///
/// **Distincte de celle de Sign in with Apple**, même si les trois premiers
/// champs se ressemblent. Une clé du portail développeur porte des capacités
/// précises : celle qui signe les connexions ne signe pas les notifications,
/// et Apple répond alors un `403` qui ne nomme pas la cause.
#[derive(Clone, Debug)]
pub struct ApnsCredentials {
    pub team_id: String,
    /// La clé de **production** — celle qui joint les lecteurs.
    pub key_id: String,
    pub private_key: String,
    /// La clé de **sandbox**, facultative.
    ///
    /// Une clé du portail ne couvre qu'un environnement : celle de production
    /// se fait refuser par le serveur de sandbox avec un
    /// `BadEnvironmentKeyInToken`, et réciproquement. Sans celle-ci, les builds
    /// de debug ne reçoivent rien — supportable en développement, mais qui
    /// mérite d'être su plutôt que découvert.
    pub sandbox_key_id: Option<String>,
    pub sandbox_private_key: Option<String>,
    /// Le « topic » — le bundle de l'app.
    pub topic: String,
}

impl Config {
    pub fn from_env() -> Result<Self, DomainError> {
        let var = |name: &str| std::env::var(name).ok().filter(|v| !v.is_empty());

        let droits = Self::lire_les_droits(var("ONT_DROITS"));

        let jwt_secret = var("JWT_SECRET").ok_or_else(|| {
            tracing::error!("JWT_SECRET absent — impossible d'émettre des sessions");
            DomainError::Storage
        })?;

        // Les quatre ensemble, ou rien. Une clé sans son identifiant d'équipe
        // ne signe pas, et l'erreur ne se verrait qu'au premier envoi.
        let apns = match (
            var("APNS_TEAM_ID"),
            var("APNS_KEY_ID"),
            var("APNS_PRIVATE_KEY"),
            var("APNS_TOPIC"),
        ) {
            (Some(team_id), Some(key_id), Some(private_key), Some(topic)) => {
                Some(ApnsCredentials {
                    team_id,
                    key_id,
                    private_key,
                    sandbox_key_id: var("APNS_SANDBOX_KEY_ID"),
                    sandbox_private_key: var("APNS_SANDBOX_PRIVATE_KEY"),
                    topic,
                })
            }
            _ => {
                tracing::info!("APNs non configuré — la diffusion est désactivée");
                None
            }
        };

        let pair = |id: &str, secret: &str| match (var(id), var(secret)) {
            (Some(client_id), Some(client_secret)) => Some(OAuthCredentials {
                client_id,
                client_secret,
            }),
            _ => None,
        };

        let apple = match (
            var("APPLE_CLIENT_ID"),
            var("APPLE_TEAM_ID"),
            var("APPLE_KEY_ID"),
            var("APPLE_PRIVATE_KEY"),
        ) {
            (Some(client_id), Some(team_id), Some(key_id), Some(private_key)) => {
                Some(AppleCredentials {
                    client_id,
                    services_id: var("APPLE_SERVICES_ID"),
                    team_id,
                    key_id,
                    // La clé passe par l'environnement avec des « \n »
                    // échappés — on les restitue.
                    private_key: private_key.replace("\\n", "\n"),
                })
            }
            _ => None,
        };

        Ok(Self {
            table: var("TABLE_NAME").unwrap_or_else(|| "ont".into()),
            sentry_dsn: var("SENTRY_DSN").unwrap_or_default(),
            jwt_secret,
            apple,
            google: pair("GOOGLE_CLIENT_ID", "GOOGLE_CLIENT_SECRET"),
            github: pair("GITHUB_CLIENT_ID", "GITHUB_CLIENT_SECRET"),
            // Facultatif : sans lui, le site emploie l'application de l'app.
            // Contrairement à `APPLE_SERVICES_ID`, qui lui n'est pas
            // remplaçable — Apple signe le secret client avec l'identité à qui
            // l'autorisation a été accordée, et l'App ID ne peut pas jouer ce
            // rôle pour un code venu d'un navigateur.
            github_web: pair("GITHUB_WEB_CLIENT_ID", "GITHUB_WEB_CLIENT_SECRET"),
            apns,
            secret_diffusion: var("SECRET_DIFFUSION"),
            droits,
        })
    }

    /// Lit `ONT_DROITS` et **trace ce qu'elle n'a pas comprise**.
    ///
    /// Les anomalies partent en `warn!` plutôt qu'en erreur fatale : un droit mal
    /// orthographié ne doit pas empêcher un déploiement de servir ceux qui
    /// n'en demandent aucun — c'est-à-dire presque tout le monde.
    ///
    /// Mais il faut qu'elles sortent. Sans cette trace, une clé au pluriel rend
    /// un registre vide, la route répond `403`, et **rien ne distingue ce cas
    /// d'un compte légitimement sans droit**. On chercherait dans le jeton, dans
    /// la route, dans l'app — et le défaut serait dans un `s`.
    fn lire_les_droits(declaration: Option<String>) -> Registre {
        let (registre, anomalies) = Registre::lire(declaration.as_deref().unwrap_or_default());

        for anomalie in &anomalies {
            tracing::warn!(%anomalie, "ONT_DROITS : entrée ignorée");
        }
        tracing::info!(
            comptes = registre.comptes(),
            anomalies = anomalies.len(),
            "droits chargés"
        );

        registre
    }
}

/// Ce que cette configuration installe, dit au domaine.
///
/// L'inversion de dépendance, concrètement : `capacites::offertes` ne connaît
/// ni `Config`, ni les variables d'environnement, ni AWS. Il demande « ce
/// fournisseur est-il installé ? » et cette implémentation répond. C'est ce
/// qui rend l'offre éprouvable sans rien déployer.
impl crate::domain::capacites::Installation for Config {
    fn fournisseur_installe(&self, provider: crate::domain::Provider) -> bool {
        match provider {
            crate::domain::Provider::Apple => self.apple.is_some(),
            crate::domain::Provider::Google => self.google.is_some(),
            crate::domain::Provider::Github => self.github.is_some(),
        }
    }

    /// La diffusion demande **les deux** : de quoi signer les notifications, et
    /// le secret que le déploiement présente pour en déclencher une. L'une sans
    /// l'autre ne sert à rien, et l'annoncer serait mentir à moitié.
    fn diffusion_installee(&self) -> bool {
        self.apns.is_some() && self.secret_diffusion.is_some()
    }
}
