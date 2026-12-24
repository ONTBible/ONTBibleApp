//! Point d'entrée.
//!
//! Le même binaire tourne en Lambda et en local : `lambda_http` prend la main
//! quand `AWS_LAMBDA_FUNCTION_NAME` est présent, sinon on sert en HTTP sur le
//! port 3000 — ce qui permet de développer sans déployer.

use std::sync::Arc;

use ont_backend::application::App;
use ont_backend::domain::diffusion::Environnement;
use ont_backend::domain::ports::{AppareilRepository, Notificateur, SystemClock, WorkshopStore};
use ont_backend::domain::token::TokenIssuer;
use ont_backend::domain::workshop::Workshop;
use ont_backend::infrastructure::apns::Apns;
use ont_backend::infrastructure::config::Config;
use ont_backend::infrastructure::dynamo::Dynamo;
use ont_backend::infrastructure::providers::HttpIdentityProvider;
use ont_backend::infrastructure::workshop_s3::{CachedWorkshopStore, S3Objects, REVALIDATE_AFTER};
use ont_backend::interface::router;

/// Vide la file d'envoi de Sentry avant que la réponse ne parte.
///
/// **Sans ça, rien n'arrive jamais.** Sentry envoie ses événements depuis un
/// fil d'arrière-plan ; Lambda gèle l'environnement d'exécution dès que la
/// réponse est rendue, et ce fil ne reprend plus la main. L'événement reste
/// dans la file, gelé, jusqu'à ce qu'un prochain appel dégèle la machine —
/// ou jamais, si l'environnement est recyclé.
///
/// Le vidage est borné à deux secondes : mieux vaut perdre un événement
/// qu'ajouter deux secondes à la latence d'un lecteur.
async fn vider_sentry(
    request: axum::extract::Request,
    next: axum::middleware::Next,
) -> axum::response::Response {
    let response = next.run(request).await;

    // Le client est capturé ici, sur le fil de la requête : `Hub::current()`
    // est local au fil, et ne rendrait rien depuis le fil bloquant.
    if let Some(client) = sentry::Hub::current().client() {
        let _ = tokio::task::spawn_blocking(move || {
            client.flush(Some(std::time::Duration::from_secs(2)));
        })
        .await;
    }
    response
}

/// Une variable d'environnement sous son nom neuf, sinon sous celui d'avant
/// le renommage atelier → workshop (#929). Terraform pose encore l'ancien :
/// renommer chez lui est un `terraform apply`, donc une décision de Gloire, et
/// le backend doit marcher avant comme après.
fn renamed_env(new: &str, legacy: &str, lookup: impl Fn(&str) -> Option<String>) -> Option<String> {
    [new, legacy]
        .into_iter()
        .filter_map(lookup)
        .find(|value| !value.trim().is_empty())
}

fn process_env(name: &str) -> Option<String> {
    std::env::var(name).ok()
}

/// Où chercher le corpus d'atelier.
///
/// `ONT_WORKSHOP_DIR` (ou l'ancien `ONT_ATELIER_DIR`) quand elle est posée,
/// sinon le dossier du binaire — c'est
/// là que l'archive de la Lambda dépose ses fichiers, à côté de `bootstrap`.
///
/// Pas le répertoire courant : une Lambda démarre dans `/`, et le corpus serait
/// introuvable sans que rien ne dise pourquoi.
fn workshop_dir() -> std::path::PathBuf {
    if let Some(dossier) = renamed_env("ONT_WORKSHOP_DIR", "ONT_ATELIER_DIR", process_env) {
        return std::path::PathBuf::from(dossier);
    }
    std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(std::path::Path::to_path_buf))
        .unwrap_or_else(|| std::path::PathBuf::from("."))
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error + Send + Sync>> {
    // `sentry_tracing` transforme les événements `tracing::error!` en
    // événements Sentry. Sans cette couche, les couches HTTP de sentry-tower
    // créent bien des transactions, mais **aucune erreur ne remonte** : nos
    // `tracing::error!` finiraient uniquement dans CloudWatch.
    use tracing_subscriber::layer::SubscriberExt;
    use tracing_subscriber::util::SubscriberInitExt;

    let format = tracing_subscriber::fmt::layer()
        .json()
        // CloudWatch horodate déjà chaque ligne ; le répéter double le volume
        // ingéré, qui est facturé au gigaoctet.
        .without_time();

    tracing_subscriber::registry()
        .with(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "info,ont_backend=debug".into()),
        )
        .with(format)
        .with(sentry_tracing::layer())
        .init();

    let config = Config::from_env().map_err(|_| "configuration incomplète")?;

    // Sentry avant tout le reste : une panique pendant la construction du
    // client AWS doit déjà être remontée.
    //
    // Le garde doit vivre jusqu'à la fin du processus — le lâcher vide la
    // file d'envoi, et les événements en attente sont perdus.
    let _sentry = (!config.sentry_dsn.is_empty()).then(|| {
        sentry::init((
            config.sentry_dsn.clone(),
            sentry::ClientOptions {
                release: sentry::release_name!(),
                environment: Some("production".into()),
                traces_sample_rate: 0.2,
                // Aucune donnée personnelle par défaut : ni adresse IP, ni
                // en-tête d'autorisation. Ce backend transporte des
                // annotations qui révèlent des convictions religieuses
                // (RGPD, article 9) — la télémétrie n'a pas à les voir.
                send_default_pii: false,
                // Et ce que le SDK ne filtre pas de lui-même meurt ici :
                // en-tête maison du secret, query strings d'URL (C02,
                // audit du 8 septembre 2026). Voir `observabilite`.
                before_send: Some(Arc::new(ont_backend::observabilite::expurger)),
                ..Default::default()
            },
        ))
    });

    let aws = aws_config::load_defaults(aws_config::BehaviorVersion::latest()).await;
    let dynamo = Arc::new(Dynamo::new(
        aws_sdk_dynamodb::Client::new(&aws),
        config.table.clone(),
    ));

    // La diffusion s'allume seulement si la clé est là. Sans elle, les routes
    // d'appareils répondent `503` et tout le reste fonctionne : ne pas savoir
    // notifier n'est pas une raison d'empêcher de lire.
    let notificateur: Option<Arc<dyn Notificateur>> = config.apns.as_ref().map(|a| {
        let mut cles = std::collections::HashMap::new();
        cles.insert(
            Environnement::Production,
            (a.key_id.clone(), a.private_key.clone().into_bytes()),
        );
        // La sandbox n'est pas exigée : sans elle, les builds de debug ne sont
        // pas joints, et c'est un état acceptable en développement. On le dit
        // au démarrage plutôt que de le laisser découvrir.
        match (&a.sandbox_key_id, &a.sandbox_private_key) {
            (Some(id), Some(pem)) => {
                cles.insert(
                    Environnement::Sandbox,
                    (id.clone(), pem.clone().into_bytes()),
                );
            }
            _ => tracing::info!(
                "aucune clé APNs de sandbox — les builds de debug ne seront pas joints"
            ),
        }
        Arc::new(Apns::new(a.team_id.clone(), cles, a.topic.clone())) as Arc<dyn Notificateur>
    });

    let app = App {
        identity: Arc::new(HttpIdentityProvider::new(config.clone())),
        users: dynamo.clone(),
        sync: dynamo.clone(),
        appareils: notificateur
            .as_ref()
            .map(|_| dynamo.clone() as Arc<dyn AppareilRepository>),
        notificateur,
        passkeys: Some(dynamo.clone() as Arc<dyn ont_backend::domain::ports::PasskeyRepository>),
        secret_diffusion: config.secret_diffusion.clone(),
        tokens: TokenIssuer::new(&config.jwt_secret),
        clock: Arc::new(SystemClock),
        // Dérivée de la configuration, jamais écrite en dur : une capacité
        // disparaît de la liste dès que ce qui la sert disparaît.
        capacites: ont_backend::domain::capacites::offertes(&config),
        droits: config.droits.clone(),
        // Les droits accordés depuis les apps : la même table, une partition à
        // part. Toujours branchés en production — `None` n'existe que pour les
        // épreuves qui n'en ont pas l'usage.
        accordes: Some(dynamo.clone() as Arc<dyn ont_backend::domain::ports::DroitsRepository>),
        // Chargé **une fois**, comme les capacités et les droits : le corpus ne
        // change pas pendant la vie du processus, et une valeur figée est une
        // valeur qu'on peut comparer d'un appel à l'autre.
        //
        // À côté du binaire, et non dans le binaire. `include_bytes!` aurait
        // lié la compilation du backend à la présence du corpus — un backend
        // qui ne compile plus faute de texte serait un couplage absurde.
        workshop: Workshop::charger(&workshop_dir()).map(std::sync::Arc::new),
        // Le canal d'essai vit dans `preview/`, à côté du publié.
        workshop_preview: Workshop::charger(&workshop_dir().join("preview"))
            .map(std::sync::Arc::new),
        // Les deux canaux lus dans S3 quand un bucket est configuré (#605) ;
        // les paquets du zip ci-dessus restent le repli.
        workshop_store: renamed_env("ONT_WORKSHOP_BUCKET", "ONT_ATELIER_BUCKET", process_env).map(
            |bucket| {
                tracing::info!(%bucket, "paquets de l'atelier lus dans S3");
                Arc::new(CachedWorkshopStore::new(
                    S3Objects::new(aws_sdk_s3::Client::new(&aws), bucket),
                    REVALIDATE_AFTER,
                )) as Arc<dyn WorkshopStore>
            },
        ),
    };

    // Les couches Sentry enveloppent chaque requête : une transaction par
    // appel, et un scope isolé pour que le contexte d'une requête ne fuite
    // pas dans la suivante.
    //
    // La couche de vidage vient **en dernier**, donc s'exécute en premier à
    // l'aller et en dernier au retour : elle doit voir la réponse une fois
    // que les couches Sentry ont fini d'enregistrer.
    let router = router(app)
        .layer(sentry_tower::SentryHttpLayer::new().enable_transaction())
        .layer(sentry_tower::NewSentryLayer::new_from_top())
        .layer(axum::middleware::from_fn(vider_sentry));

    if std::env::var("AWS_LAMBDA_FUNCTION_NAME").is_ok() {
        lambda_http::run(router).await?;
    } else {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:3000").await?;
        tracing::info!("http://127.0.0.1:3000");
        axum::serve(listener, router).await?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::renamed_env;

    fn env<'a>(vars: &'a [(&'a str, &'a str)]) -> impl Fn(&str) -> Option<String> + 'a {
        move |name| {
            vars.iter()
                .find(|(n, _)| *n == name)
                .map(|(_, v)| (*v).to_owned())
        }
    }

    /// Le nom neuf l'emporte, l'ancien sert de repli, et une valeur vide ne
    /// compte pour rien — sans quoi une variable posée vide masquerait l'autre.
    #[test]
    fn le_nom_neuf_d_abord_puis_l_ancien() {
        let lire = |vars| renamed_env("ONT_WORKSHOP_BUCKET", "ONT_ATELIER_BUCKET", env(vars));
        assert_eq!(
            lire(&[
                ("ONT_WORKSHOP_BUCKET", "neuf"),
                ("ONT_ATELIER_BUCKET", "ancien")
            ]),
            Some("neuf".into())
        );
        assert_eq!(
            lire(&[("ONT_ATELIER_BUCKET", "ancien")]),
            Some("ancien".into())
        );
        assert_eq!(
            lire(&[
                ("ONT_WORKSHOP_BUCKET", " "),
                ("ONT_ATELIER_BUCKET", "ancien")
            ]),
            Some("ancien".into())
        );
        assert_eq!(lire(&[]), None);
    }
}
