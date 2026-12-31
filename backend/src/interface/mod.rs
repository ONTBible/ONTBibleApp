//! Les routes HTTP.
//!
//! ```text
//! POST   /auth/:provider   code d'autorisation → session
//! POST   /auth/refresh     jeton long → nouvelle session
//! GET    /sync?since=…     ce qui a changé
//! PUT    /sync             ce que le client a produit
//! DELETE /me               effacement du compte (RGPD)
//! GET    /health           sonde
//!
//! Et ce qui s'adresse à un navigateur ou à iOS — voir `web` :
//!
//! ```text
//! GET    /.well-known/apple-app-site-association
//! GET    /fr/lire/{livre}/{unité}
//! ```

use axum::extract::{Path, Query, State};
use axum::http::{header, HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::routing::{delete, get, post};
use axum::{Json, Router};
use serde::Deserialize;

use crate::application::App;
use crate::domain::diffusion::{Annonce, Appareil, Environnement};
use crate::domain::droits::{Droit, Sujet};
use crate::domain::nom_d_usage::NomDUsage;
use crate::domain::sync::PushRequest;
use crate::domain::token::UserId;
use crate::domain::workshop::WorkshopChannel;
use crate::domain::Origine;
use crate::domain::{DomainError, Provider};

pub mod web;

pub fn router(app: App) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/capacites", get(capacites))
        .route("/auth/refresh", post(refresh))
        .route("/auth/{provider}", post(sign_in))
        .route("/auth/{provider}/callback", get(oauth_callback))
        .route("/sync", get(pull).put(push))
        .route("/me", delete(erase))
        .route("/droits", get(droits))
        // L'administration : le registre entier, pour l'écran `/admin`
        // du site. Gardée par son propre droit — elle expose des données
        // d'autres comptes, ce que `/droits` ne fait jamais.
        .route(
            "/administration/droits",
            get(administration_droits).put(administrer_les_droits),
        )
        .route("/administration/journal", get(journal_des_droits))
        // Deux noms pour une même route depuis le renommage (#929) : les apps
        // d'avant le renommage appellent `/atelier`, et doivent continuer de
        // recevoir leur paquet. Mêmes droits, même `304`, mêmes octets.
        .route("/workshop", get(workshop))
        .route("/workshop/manifest", get(workshop_manifest))
        .route("/atelier", get(workshop))
        .route("/atelier/manifeste", get(workshop_manifest))
        .route("/identites", get(identites))
        // Les passkeys — ONTBibleApp/backend, 11 décembre 2026. Les cérémonies
        // sous `/auth/passkey/…`, plus longues que `/auth/{provider}` d'un
        // segment au moins, donc sans collision avec lui ; la gestion à part.
        .route("/auth/passkey/register/start", post(passkey_register_start))
        .route(
            "/auth/passkey/register/finish",
            post(passkey_register_finish),
        )
        .route("/auth/passkey/login/start", post(passkey_login_start))
        .route("/auth/passkey/login/finish", post(passkey_login_finish))
        .route("/passkeys", get(passkeys))
        .route("/passkeys/{id}", delete(remove_passkey))
        .route("/noms/{nom}", get(nom_disponible))
        .route("/identites/{provider}", post(lier))
        // Les appareils à joindre. **Sans compte, et c'est le point** : un
        // iPhone qui vient d'installer l'app doit pouvoir s'enregistrer, et
        // rien ici ne relie un jeton à une personne.
        .route("/appareils", post(enregistrer_appareil))
        .route("/appareils/{empreinte}", delete(oublier_appareil))
        // La diffusion, déclenchée par le déploiement du site quand une
        // parution part en ligne.
        .route("/diffuser", post(diffuser))
        // Les liens publics. Sans état : ni compte, ni jeton, ni base — ces
        // deux routes doivent répondre à un iPhone qui vient d'installer
        // l'app, donc avant toute connexion.
        .route(
            "/.well-known/apple-app-site-association",
            get(web::apple_app_site_association),
        )
        .route("/fr/lire/{livre}/{unite}", get(web::passage))
        .with_state(app)
}

async fn health() -> &'static str {
    "ok"
}

/// Ce que ce déploiement sait faire.
///
/// **Distincte de `/health`, et pour une raison de fond** : l'une dit que le
/// serveur *répond*, l'autre ce qu'il *sait faire*. Les mêler donnerait une
/// route qui change de forme chaque fois qu'une capacité s'ajoute, alors que
/// la sonde de vie du déploiement doit rester la chose la plus stable du
/// système.
///
/// Sans authentification, délibérément. Elle ne dit rien qu'un lecteur ne voie
/// déjà : les fournisseurs proposés sont sur l'écran de connexion. Et l'exiger
/// authentifiée la rendrait inutile — l'app doit pouvoir demander *avant* de
/// savoir si la connexion est possible.
async fn capacites(State(app): State<App>) -> Response {
    #[derive(serde::Serialize)]
    struct Corps {
        capacites: Vec<&'static str>,
    }

    Json(Corps {
        capacites: app.capacites.iter().map(|c| c.cle()).collect(),
    })
    .into_response()
}

/// Le jeton d'un appareil qui veut être prévenu.
#[derive(Deserialize)]
struct AppareilEntrant {
    jeton: String,
    environnement: Environnement,
}

/// Enregistre un appareil.
///
/// **Aucune authentification**, et ce n'est pas un oubli : un lecteur qui vient
/// d'installer l'app n'a pas de compte, et l'obliger à s'en créer un pour être
/// prévenu d'une parution reviendrait à faire payer la notification d'une
/// identité. Le jeton ne dit rien d'autre que « cet appareil veut être joint ».
///
/// Ce que la route refuse en échange : ce qui n'est pas un jeton. Sans cette
/// validation, une porte ouverte laisserait entrer n'importe quelle chaîne, et
/// chaque parution la pousserait à Apple pour un refus.
async fn enregistrer_appareil(
    State(app): State<App>,
    Json(entrant): Json<AppareilEntrant>,
) -> Response {
    let Some(appareils) = app.appareils.as_ref() else {
        return (StatusCode::SERVICE_UNAVAILABLE, "diffusion non configurée").into_response();
    };
    let appareil = Appareil {
        jeton: entrant.jeton,
        environnement: entrant.environnement,
    };
    if !appareil.valide() {
        return (StatusCode::BAD_REQUEST, "jeton mal formé").into_response();
    }
    match appareils.enregistrer(&appareil).await {
        Ok(()) => (StatusCode::NO_CONTENT, ()).into_response(),
        Err(e) => ApiError::from(e).into_response(),
    }
}

/// Retire un appareil — le lecteur a coupé les notifications.
///
/// Par l'**empreinte** et non par le jeton : le jeton en clair dans une URL
/// finirait dans les journaux d'accès, les traces et les rapports d'erreur.
/// L'app connaît son jeton, elle sait en calculer l'empreinte.
async fn oublier_appareil(State(app): State<App>, Path(empreinte): Path<String>) -> Response {
    let Some(appareils) = app.appareils.as_ref() else {
        return (StatusCode::SERVICE_UNAVAILABLE, "diffusion non configurée").into_response();
    };
    // Une empreinte SHA-256 fait soixante-quatre caractères hexadécimaux.
    if empreinte.len() != 64 || !empreinte.chars().all(|c| c.is_ascii_hexdigit()) {
        return (StatusCode::BAD_REQUEST, "empreinte mal formée").into_response();
    }
    match appareils.oublier(&empreinte).await {
        Ok(()) => (StatusCode::NO_CONTENT, ()).into_response(),
        Err(e) => ApiError::from(e).into_response(),
    }
}

/// Diffuse une annonce à tous les appareils.
///
/// Appelée par le déploiement du site, une fois le corpus publié — c'est lui
/// qui sait ce qui vient de paraître, puisqu'il compare l'ancien plan au neuf.
///
/// **Protégée par un secret partagé**, pas par un compte : ce n'est pas un
/// lecteur qui déclenche, c'est une chaîne de publication. La comparaison est
/// faite en temps constant — un `==` sur une chaîne rend son verdict d'autant
/// plus vite qu'il diverge tôt, et ce délai se mesure.
async fn diffuser(
    State(app): State<App>,
    headers: HeaderMap,
    Json(annonce): Json<Annonce>,
) -> Response {
    let (Some(attendu), Some(appareils), Some(notificateur)) = (
        app.secret_diffusion.as_ref(),
        app.appareils.as_ref(),
        app.notificateur.as_ref(),
    ) else {
        return (StatusCode::SERVICE_UNAVAILABLE, "diffusion non configurée").into_response();
    };

    // Le secret voyage dans `Authorization: Bearer` — l'en-tête que le SDK
    // Sentry filtre nativement, transactions comprises. L'en-tête maison
    // `x-secret-diffusion` partait dans la télémétrie (C02, audit du
    // 8 septembre 2026) ; il reste accepté le temps que l'annonceur du site
    // bascule, puis tombera. Choisir l'en-tête ne dépend pas du secret :
    // la comparaison en temps constant reste la seule qui le touche.
    let bearer = headers
        .get(axum::http::header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .unwrap_or_default();
    let herite = headers
        .get("x-secret-diffusion")
        .and_then(|v| v.to_str().ok())
        .unwrap_or_default();
    let presente = if bearer.is_empty() { herite } else { bearer };
    if !constant_eq(presente.as_bytes(), attendu.as_bytes()) {
        return (StatusCode::UNAUTHORIZED, "secret invalide").into_response();
    }

    let liste = match appareils.tous().await {
        Ok(l) => l,
        Err(e) => return ApiError::from(e).into_response(),
    };
    let morts = match notificateur.diffuser(&liste, &annonce).await {
        Ok(m) => m,
        Err(e) => return ApiError::from(e).into_response(),
    };
    // Ce qu'Apple déclare mort est retiré aussitôt. C'est le seul moment où on
    // peut le savoir : un lecteur qui désinstalle ne prévient personne.
    for empreinte in &morts {
        let _ = appareils.oublier(empreinte).await;
    }
    let joints = liste.len() - morts.len();
    tracing::info!(joints, retires = morts.len(), "diffusion");

    // **Dire ce qu'on a joint, et pas seulement qu'on a fini.**
    //
    // Cette route rendait `204` quoi qu'il arrive : zéro appareil joint ou
    // mille, la réponse était identique. Le compte n'allait que dans les
    // journaux du serveur, invisibles de qui appelle.
    //
    // Le 30 août 2026, le déploiement du site a écrit « diffusé, code 204 » et
    // l'auteur n'a rien reçu — sa parution était partie vers personne, et rien
    // dans la réponse ne pouvait le dire. Une réponse qui ne distingue pas la
    // réussite du vide ne mesure rien.
    //
    // `200` avec les comptes plutôt que `204` : c'est la seule différence, et
    // elle rend l'appelant capable de s'étonner.
    Json(serde_json::json!({ "joints": joints, "retires": morts.len() })).into_response()
}

/// Comparaison à durée constante.
///
/// Un `==` sur des chaînes s'arrête au premier octet qui diffère : le temps de
/// réponse dit alors combien de caractères du secret sont justes, et l'on
/// remonte le secret octet par octet. Le coût de s'en prémunir est nul.
fn constant_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    a.iter().zip(b).fold(0u8, |acc, (x, y)| acc | (x ^ y)) == 0
}

/// Le retour du navigateur, pour Google et GitHub.
///
/// Ces deux-là exigent une adresse de retour en **HTTPS** — un schéma
/// personnalisé comme `ont://` leur est refusé. On leur en donne une, et on
/// rebondit aussitôt vers l'app.
///
/// Rien n'est échangé ici : on ne fait que faire suivre le code. Il reste
/// inutilisable sans le secret client, qui ne quitte jamais cette Lambda —
/// et sans le vérificateur PKCE, que seule l'app détient.
async fn oauth_callback(
    Path(provider): Path<String>,
    Query(params): Query<std::collections::HashMap<String, String>>,
) -> Response {
    let target = match (params.get("code"), params.get("error")) {
        (Some(code), _) => format!(
            "ont://auth/callback?provider={}&code={}",
            urlencode(&provider),
            urlencode(code)
        ),
        (None, Some(error)) => {
            format!("ont://auth/callback?error={}", urlencode(error))
        }
        _ => "ont://auth/callback?error=invalid_response".to_string(),
    };

    (StatusCode::FOUND, [(axum::http::header::LOCATION, target)]).into_response()
}

/// Encodage minimal pour un composant d'URL — les codes d'autorisation sont
/// alphanumériques, mais un message d'erreur peut contenir n'importe quoi.
fn urlencode(value: &str) -> String {
    value
        .bytes()
        .map(|byte| match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                (byte as char).to_string()
            }
            _ => format!("%{byte:02X}"),
        })
        .collect()
}

// ─────────────────────────────────────────────────────────────────────────────

#[derive(Deserialize)]
struct SignInBody {
    code: String,
    redirect_uri: String,
    /// Le vérificateur PKCE, pour Google et GitHub. Absent pour Apple, dont
    /// le flux natif n'en a pas besoin.
    #[serde(default)]
    code_verifier: Option<String>,
    /// D'où vient le code : `"app"` ou `"webapp"`.
    ///
    /// **Absent vaut `app`**, et ce n'est pas une commodité : les versions
    /// déjà installées ne l'envoient pas et ne le pourront jamais
    /// rétroactivement. Un défaut à `web` les casserait toutes le jour du
    /// déploiement. Le site, lui, est mis à jour d'un coup et peut l'envoyer.
    ///
    /// `webapp` et non `web` : c'est déjà le nom du dépôt et celui du Services
    /// ID d'Apple, et un nom qui traverse trois dépôts vaut mieux unique.
    #[serde(default)]
    origine: Origine,
}

async fn sign_in(
    State(app): State<App>,
    Path(provider): Path<String>,
    Json(body): Json<SignInBody>,
) -> Result<Response, ApiError> {
    let provider = Provider::parse(&provider).ok_or(ApiError::UnknownProvider)?;
    let session = app
        .sign_in(
            provider,
            body.origine,
            &body.code,
            &body.redirect_uri,
            body.code_verifier.as_deref(),
        )
        .await?;
    Ok(Json(session).into_response())
}

/// Rattache une seconde identité au compte déjà connecté.
///
/// ## Deux choses doivent être vraies en même temps
///
/// Le jeton `Authorization` dit **à quel compte** rattacher ; le code
/// d'autorisation dans le corps dit **quelle identité**. Les deux sont
/// vérifiés, et aucun ne remplace l'autre :
///
/// ```text
/// jeton absent / compte effacé  →  401
/// code refusé par le fournisseur →  401   (ProviderRejected)
/// identité déjà à un autre compte → 409
/// identité libre, ou déjà au mien →  200
/// ```
///
/// ## Le `409`, qui est le fond de cette route
///
/// Une identité déjà rattachée à un autre compte **n'est pas déplacée**. La
/// déplacer volerait l'identité d'un autre lecteur, par un chemin que personne
/// ne regarde — une connexion ordinaire — et les droits suivraient le compte.
///
/// Fusionner deux comptes existants est une autre opération : il faudrait
/// arbitrer entre deux jeux d'annotations, et un arbitrage déclenché par
/// accident au moment d'une connexion est le pire endroit pour décider lequel
/// perd. C'est un chantier distinct, qui devra le demander au lecteur.
async fn lier(
    State(app): State<App>,
    headers: HeaderMap,
    Path(provider): Path<String>,
    Json(body): Json<SignInBody>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    let provider = Provider::parse(&provider).ok_or(ApiError::UnknownProvider)?;

    let lien = app
        .lier_une_identite(
            &user,
            provider,
            body.origine,
            &body.code,
            &body.redirect_uri,
            body.code_verifier.as_deref(),
        )
        .await?;

    #[derive(serde::Serialize)]
    struct Corps {
        /// Vrai quand l'identité vient d'être rattachée ; faux quand elle
        /// l'était déjà à ce compte.
        ///
        /// La distinction sert l'app : `true` mérite d'être montré — « ton
        /// compte Google est maintenant lié » —, `false` non. Les confondre
        /// ferait annoncer une nouveauté à chaque reconnexion.
        nouveau: bool,
    }

    Ok(Json(Corps {
        nouveau: lien == crate::domain::LienDIdentite::Neuf,
    })
    .into_response())
}

#[derive(Deserialize)]
struct RefreshBody {
    refresh_token: String,
}

async fn refresh(
    State(app): State<App>,
    Json(body): Json<RefreshBody>,
) -> Result<Response, ApiError> {
    Ok(Json(app.refresh(&body.refresh_token).await?).into_response())
}

// ─────────────────────────────────────────────────────────────────────────────

#[derive(Deserialize)]
struct SinceQuery {
    since: Option<i64>,
}

async fn pull(
    State(app): State<App>,
    headers: HeaderMap,
    Query(query): Query<SinceQuery>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    Ok(Json(app.pull(&user, query.since).await?).into_response())
}

async fn push(
    State(app): State<App>,
    headers: HeaderMap,
    Json(body): Json<PushRequest>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    app.push(&user, body).await?;
    Ok(StatusCode::NO_CONTENT.into_response())
}

/// **La seule route qui ne vérifie que la signature**, et c'est délibéré.
///
/// `DELETE` doit être idempotent : un second appel sur un compte déjà effacé
/// n'a rien à effacer et ne doit pas se plaindre. Y exiger l'existence du
/// compte rendrait `401` sur une opération qui a réussi.
///
/// Et il n'y a rien à protéger ici : un jeton dont le compte est parti ne peut
/// rien obtenir de cette route qu'il n'ait déjà obtenu.
async fn erase(State(app): State<App>, headers: HeaderMap) -> Result<Response, ApiError> {
    let user = signature_valide(&app, &headers)?;
    app.erase(&user).await?;
    Ok(StatusCode::NO_CONTENT.into_response())
}

/// Vérifie le jeton d'accès porté par l'en-tête `Authorization`.
///
/// La vérification se fait dans le processus plutôt que par un autorisateur
/// API Gateway : l'autorisateur JWT intégré ne sait valider que des jetons
/// asymétriques via un JWKS public, et un autorisateur Lambda ajouterait une
/// invocation facturée à chaque requête. Ici, c'est une vérification de
/// signature en mémoire — quelques microsecondes.
fn signature_valide(app: &App, headers: &HeaderMap) -> Result<UserId, ApiError> {
    let token = headers
        .get("authorization")
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .ok_or(ApiError::Unauthorized)?;

    app.tokens.verify(token).map_err(|_| ApiError::Unauthorized)
}

/// La signature **et** l'existence du compte.
///
/// ## Ce que la signature seule laissait passer
///
/// Un JWT ne se révoque pas : une fois signé, il vaut jusqu'à son expiration.
/// Le remède posé dans `domain/token.rs` est de le garder court — une heure.
///
/// Une heure est courte pour une fuite. Elle ne l'est **pas** pour un
/// effacement de compte : le lecteur demande `DELETE /me`, reçoit `204`, et son
/// jeton continue d'ouvrir `PUT /sync` pendant cinquante-neuf minutes. Il peut
/// donc réécrire ce qu'il vient de faire effacer.
///
/// **Et ce n'est pas un scénario d'attaquant.** C'est l'app elle-même qui le
/// ferait : elle pousse sa file locale à la prochaine occasion, sans savoir que
/// le compte n'est plus. L'effacement cesse d'être final, et personne ne le
/// voit — ni le lecteur, ni le journal.
///
/// ## Le profil comme preuve de vie
///
/// `erase` supprime toute la partition du lecteur, profil compris. « Le compte
/// existe-t-il » et « ce jeton vaut-il encore » sont donc la même question,
/// posée à un objet qui existe déjà. Une liste de révocation demanderait un
/// type d'objet neuf, un TTL à tenir, et un endroit de plus où l'oubli d'une
/// écriture rouvre le trou.
async fn authentifier(app: &App, headers: &HeaderMap) -> Result<UserId, ApiError> {
    let user = signature_valide(app, headers)?;
    if !app.users.exists(&user).await.map_err(ApiError::Domain)? {
        return Err(ApiError::Unauthorized);
    }
    Ok(user)
}

/// Authentifie, **puis** vérifie le droit.
///
/// ## L'ordre n'est pas interchangeable
///
/// `authentifier` d'abord : sans jeton valide il n'y a pas de compte à qui
/// demander un droit, et répondre `403` à un inconnu lui apprendrait que la
/// route existe et que seul un droit lui manque.
///
/// ## Ce que cette fonction porte, et que les routes ne doivent pas reposer
///
/// La vérification vit **ici, en un seul endroit**, et les routes la demandent
/// par leur première ligne. Une route qui vérifierait elle-même serait une route
/// qui peut oublier — et l'oubli serait muet : elle servirait l'atelier à tous,
/// avec une réponse `200` parfaitement normale.
///
/// C'est la même forme que la datation du profil réparée dans PRO-175 : la règle
/// se pose sur le passage obligé, pas sur chacun de ceux qui l'empruntent.
/// Le paquet d'atelier que reçoit l'appelant, ou `None` si le déploiement
/// n'en porte aucun.
///
/// **Deux canaux**, décision de Gloire du 11 décembre 2026 : l'essai pour qui
/// porte `atelier-essai`, le publié pour qui porte `atelier`. L'app ne sait
/// rien des canaux, c'est ici qu'on choisit. Un essai absent du déploiement
/// laisse le publié répondre : porter le droit d'essai ne retire rien.
async fn workshop_for(
    app: &App,
    headers: &HeaderMap,
) -> Result<Option<crate::application::ServedWorkshop>, ApiError> {
    let user = authentifier(app, headers).await?;
    let registre = app.registre_effectif().await;
    let nom = nom_d_usage_si_utile(app, &registre, &user).await;
    let preview = registre.porte(&user, nom.as_deref(), Droit::PreviewWorkshop);
    if !preview && !registre.porte(&user, nom.as_deref(), Droit::ReadWorkshop) {
        tracing::info!(droit = Droit::ReadWorkshop.cle(), "droit refusé");
        return Err(ApiError::Forbidden);
    }
    if preview {
        if let Some(essai) = app.served_workshop(WorkshopChannel::Preview).await {
            return Ok(Some(essai));
        }
    }
    Ok(app.served_workshop(WorkshopChannel::Published).await)
}

/// Ce que l'app envoie dans `Accept` pour recevoir **l'adresse** de l'atelier
/// plutôt que ses octets.
pub const WORKSHOP_POINTER_MEDIA_TYPE: &str = "application/vnd.ont.workshop-pointer+json";

/// Le même type sous son nom d'avant le renommage (#929) — celui qu'envoient
/// les apps installées avant lui. Elles reconnaissent la réponse à son
/// `Content-Type` : on leur répond donc dans le nom qu'elles ont demandé.
pub const LEGACY_WORKSHOP_POINTER_MEDIA_TYPE: &str = "application/vnd.ont.atelier-pointer+json";

/// Combien de temps vaut l'adresse signée : le temps de la télécharger, pas
/// celui de la garder. Elle n'ouvre qu'un objet, en lecture.
const WORKSHOP_POINTER_LIFETIME: std::time::Duration = std::time::Duration::from_secs(5 * 60);

/// Le corps d'une réponse pointeur.
#[derive(serde::Serialize)]
struct WorkshopPointer {
    url: String,
    /// Le même que l'en-tête `ETag` — celui des octets servis, pas celui que
    /// S3 rendra : c'est lui que le client renvoie dans `If-None-Match`.
    etag: String,
}

/// Le type de pointeur que l'appelant demande, ou `None` s'il veut les
/// octets. Le nom neuf l'emporte quand les deux sont présents.
fn requested_pointer_type(headers: &HeaderMap) -> Option<&'static str> {
    let asks_for = |wanted: &str| {
        headers
            .get_all(header::ACCEPT)
            .iter()
            .filter_map(|value| value.to_str().ok())
            .flat_map(|value| value.split(','))
            .any(|media| {
                media
                    .split(';')
                    .next()
                    .is_some_and(|kind| kind.trim().eq_ignore_ascii_case(wanted))
            })
    };
    [
        WORKSHOP_POINTER_MEDIA_TYPE,
        LEGACY_WORKSHOP_POINTER_MEDIA_TYPE,
    ]
    .into_iter()
    .find(|kind| asks_for(kind))
}

async fn autoriser(app: &App, headers: &HeaderMap, droit: Droit) -> Result<UserId, ApiError> {
    let user = authentifier(app, headers).await?;
    // **Le registre effectif**, socle et accords réunis : un administrateur
    // ajouté depuis l'app doit passer cette garde sans redéploiement. Et une
    // panne du stockage le fait retomber sur le socle seul — voir
    // `App::registre_effectif` — : elle peut fermer une porte, jamais en ouvrir.
    let registre = app.registre_effectif().await;
    let nom = nom_d_usage_si_utile(app, &registre, &user).await;

    if !registre.porte(&user, nom.as_deref(), droit) {
        tracing::info!(droit = droit.cle(), "droit refusé");
        return Err(ApiError::Forbidden);
    }
    Ok(user)
}

/// Le nom d'usage du compte, **et seulement quand il peut servir**.
///
/// ## Pourquoi cette condition, et non une lecture systématique
///
/// Lire le profil coûte un aller-retour à la table, à chaque requête gardée.
/// Un déploiement qui n'accorde ses droits que par identifiant — le cas de
/// tous, sauf si quelqu'un écrit un `@nom` — n'en a jamais besoin : la réponse
/// ne changerait pas d'un octet.
///
/// `designe_par_nom()` est calculé une fois au démarrage, sur une déclaration
/// qui ne bouge plus. La condition ne coûte donc rien à l'exécution.
///
/// ## Et un profil illisible ne refuse pas le droit
///
/// Si la lecture échoue — table indisponible, profil absent — on rend `None`,
/// et seuls les droits accordés par identifiant comptent. L'inverse ferait
/// qu'une panne de stockage **retire** un accès au lieu de le laisser : un
/// compte désigné par son UUID perdrait son droit parce qu'un champ qui ne le
/// concerne pas n'a pas pu être lu.
async fn nom_d_usage_si_utile(
    app: &App,
    registre: &crate::domain::droits::Registre,
    user: &UserId,
) -> Option<String> {
    // Le registre **effectif**, et non le socle : un droit accordé depuis l'app
    // à un `@nom` doit faire lire le profil, même quand `ONT_DROITS` n'en
    // désigne aucun.
    if !registre.designe_par_nom() {
        return None;
    }
    match app.sync.profil(user).await {
        // `nom_dusage` est une `String` et non une option : un profil sans nom
        // porte la chaîne vide. On la filtre ici plutôt que de la laisser
        // descendre — un `@` suivi de rien ne doit jamais rencontrer un compte
        // sans nom, qui n'a rien demandé.
        Ok(profil) => profil
            .map(|p| p.nom_dusage)
            .filter(|n| !n.trim().is_empty()),
        Err(error) => {
            tracing::warn!(
                ?error,
                "profil illisible — seuls les droits par identifiant comptent"
            );
            None
        }
    }
}

/// Le corpus d'atelier — les unités que `dist/` ne porte pas.
///
/// ## L'ordre des trois réponses, qui est le fond de cette route
///
/// ```text
/// jeton absent ou invalide  →  401   « recommence avec un jeton »
/// compte sans le droit      →  403   « ton jeton est bon, et ça ne suffit pas »
/// droit présent, corpus absent → 503 « le droit est bon, le serveur n'a rien »
/// ```
///
/// **Le `503` vient en dernier, et c'est délibéré.** Le rendre avant la garde
/// apprendrait à un inconnu que cette route existe et que seul le corpus manque
/// — un renseignement qu'il n'a pas à obtenir. Une épreuve fixe cet ordre, car
/// rien dans le type de retour ne l'impose : les trois branches compilent dans
/// n'importe quel ordre.
///
/// ## Pourquoi `503` plutôt que `404`
///
/// Le patron est celui de la diffusion, déjà dans `App` : « `None` tant que la
/// clé APNs n'est pas fournie : les routes répondent alors `503`, et le reste du
/// backend fonctionne ». `503` dit « ce déploiement-ci ne sert pas encore ça » ;
/// `404` dirait « cette route n'existe pas », et l'app en conclurait qu'il faut
/// cesser de demander.
///
/// Le corpus d'atelier n'est pas encore porté par le backend — c'est le morceau
/// suivant du chantier. La garde, elle, est complète et éprouvée dès maintenant :
/// aucune donnée d'atelier ne pourra être servie par une route sans droit, parce
/// que la route existe déjà avec sa garde.
///
/// ## Le pointeur, au-delà de 6 Mo — 23 décembre 2026
///
/// Une réponse Lambda plafonne à 6 Mo, et un corps binaire y voyage en base64 :
/// 5,87 Mo gzippés en font ~7,5. Un client qui envoie
/// `Accept: application/vnd.ont.atelier-pointer+json` reçoit donc
/// `{"url", "etag"}` — une URL S3 signée cinq minutes — et télécharge l'objet
/// lui-même. La garde du droit et le `304` restent ceux d'avant, en amont.
///
/// Sans cet en-tête, ou quand le paquet vient du zip de la Lambda (pas
/// d'objet à désigner), le corps part comme avant : les versions d'avant le
/// pointeur ne voient aucune différence.
async fn workshop(State(app): State<App>, headers: HeaderMap) -> Result<Response, ApiError> {
    let Some(served) = workshop_for(&app, &headers).await? else {
        return Ok((
            StatusCode::SERVICE_UNAVAILABLE,
            "le corpus d'atelier n'est pas installé sur ce déploiement",
        )
            .into_response());
    };

    let workshop = &served.package;
    let presente = headers.get("if-none-match").and_then(|v| v.to_str().ok());

    // **`304` plutôt que 2,7 Mo.** L'app demande l'atelier à chaque lancement
    // pour savoir s'il a changé ; sans cette branche, elle retéléchargerait le
    // même corpus chaque fois — sur réseau mobile, pour rien.
    if workshop.deja_vu(presente) {
        return Ok((StatusCode::NOT_MODIFIED, [(header::ETAG, workshop.etag())]).into_response());
    }

    if let Some(pointer_type) = requested_pointer_type(&headers).filter(|_| served.from_store) {
        if let Some(url) = app
            .workshop_download_url(served.channel, WORKSHOP_POINTER_LIFETIME)
            .await
        {
            return Ok((
                StatusCode::OK,
                [
                    (header::CONTENT_TYPE, pointer_type.to_owned()),
                    (header::ETAG, workshop.etag()),
                    // L'adresse expire : la garder en cache, ce serait rendre
                    // plus tard une URL morte.
                    (header::CACHE_CONTROL, "no-store".to_owned()),
                    (header::VARY, "Accept".to_owned()),
                ],
                Json(WorkshopPointer {
                    url,
                    etag: workshop.etag(),
                }),
            )
                .into_response());
        }
    }

    // Les octets partent **tels quels** : ils sont gzippés depuis la
    // construction, et comprimer à chaque requête coûterait du processeur sur
    // une fonction à 256 Mo pour un résultat identique à chaque fois.
    //
    // `Content-Encoding: gzip` avec `Content-Type: application/json` dit ce
    // qu'ils sont : du JSON, transporté comprimé. L'inverse —
    // `Content-Type: application/gzip` — ferait traiter l'archive comme la
    // donnée, et le client devrait savoir de lui-même qu'il y a du JSON dedans.
    Ok((
        StatusCode::OK,
        [
            (header::CONTENT_TYPE, "application/json".to_owned()),
            (header::CONTENT_ENCODING, "gzip".to_owned()),
            (header::ETAG, workshop.etag()),
            // Le corpus ne change qu'au déploiement, mais l'`ETag` suffit à le
            // dire. `no-cache` force la revalidation sans interdire le cache :
            // le client garde ses octets et demande seulement s'ils valent
            // encore.
            (header::CACHE_CONTROL, "no-cache".to_owned()),
            (header::VARY, "Accept".to_owned()),
        ],
        workshop.octets.clone(),
    )
        .into_response())
}

/// Ce nom d'usage est-il libre ?
///
/// ## Pourquoi une route, et pas seulement un refus à l'envoi
///
/// Sans elle, le lecteur choisit un nom, remplit le reste, valide — et apprend
/// alors qu'il faut recommencer. C'est ce qu'Instagram a résolu en vérifiant
/// **pendant** la saisie, et l'auteur a demandé la même chose.
///
/// ## Elle répond par un état, jamais par un propriétaire
///
/// « pris » ne dit pas **par qui**. Une route qui le dirait laisserait
/// énumérer les comptes : on tape des noms, et on apprend lesquels existent.
/// Elle ne rend donc qu'un booléen, et le cas « c'est le vôtre » est distingué
/// séparément — parce que celui-là, le lecteur a le droit de le savoir : sinon
/// son propre nom lui paraîtrait pris.
///
/// ## Authentifiée, bien qu'elle ne révèle presque rien
///
/// Un nom pris est une information publique dès qu'on le mentionne. Mais une
/// route ouverte se balaie : on essaie dix mille noms et on obtient la liste
/// de ceux qui existent. Le jeton ne l'empêche pas — il rend seulement
/// l'énumération traçable, et c'est tout ce qu'on peut demander ici.
async fn nom_disponible(
    State(app): State<App>,
    headers: HeaderMap,
    Path(brut): Path<String>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;

    #[derive(serde::Serialize)]
    struct Corps {
        /// Le nom peut-il être pris par **ce** compte ?
        disponible: bool,
        /// `true` quand il est déjà le sien — un changement de casse.
        le_mien: bool,
        /// La clé du refus de forme, ou `null` si la forme est bonne.
        ///
        /// Une clé et non la phrase : les trois liseuses nomment le même refus,
        /// et chacune l'écrit dans sa langue.
        refuse: Option<&'static str>,
    }

    let nom = match crate::domain::nom_d_usage::NomDUsage::lire(&brut) {
        Ok(nom) => nom,
        Err(refus) => {
            return Ok(Json(Corps {
                disponible: false,
                le_mien: false,
                refuse: Some(refus.cle()),
            })
            .into_response())
        }
    };

    let porteur = app.users.qui_porte_le_nom(nom.cle()).await?;
    let le_mien = porteur.as_ref().is_some_and(|p| p.0 == user.0);

    Ok(Json(Corps {
        // Libre, **ou déjà le sien**. Les séparer ferait voir son propre nom
        // comme indisponible, et personne ne comprendrait pourquoi.
        disponible: porteur.is_none() || le_mien,
        le_mien,
        refuse: None,
    })
    .into_response())
}

/// Ce que le client renvoie d'une cérémonie — la forme JSON de WebAuthn
/// (`PublicKeyCredential.toJSON()`), en base64url. Les champs que le serveur
/// n'emploie pas sont ignorés.
#[derive(Deserialize)]
struct PasskeyResponse {
    #[serde(rename = "clientDataJSON")]
    client_data_json: String,
    #[serde(rename = "attestationObject", default)]
    attestation_object: Option<String>,
    #[serde(rename = "authenticatorData", default)]
    authenticator_data: Option<String>,
    #[serde(default)]
    signature: Option<String>,
    #[serde(rename = "userHandle", default)]
    user_handle: Option<String>,
}

#[derive(Deserialize)]
struct PasskeyCredentialBody {
    #[serde(default)]
    id: String,
    response: PasskeyResponse,
    /// Le nom que le lecteur donne à sa passkey, à la création.
    #[serde(default)]
    name: Option<String>,
}

#[derive(Deserialize, Default)]
struct PasskeyStartBody {
    #[serde(default)]
    display_name: Option<String>,
}

fn bytes_of(field: Option<&str>) -> Result<Vec<u8>, ApiError> {
    let text = field.ok_or(ApiError::Domain(DomainError::PasskeyRefused))?;
    crate::domain::passkey::unb64(text).map_err(|_| ApiError::Domain(DomainError::PasskeyRefused))
}

async fn passkey_register_start(
    State(app): State<App>,
    headers: HeaderMap,
    body: Option<Json<PasskeyStartBody>>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    // L'heure de la dernière vraie connexion, lue dans le jeton même que
    // `authentifier` vient d'accepter.
    let signed_in_at = headers
        .get("authorization")
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
        .and_then(|token| app.tokens.authenticated_at(token).ok())
        .flatten();
    let body = body.map(|Json(b)| b).unwrap_or_default();
    let options = app
        .passkey_register_start(
            &user,
            body.display_name.as_deref().unwrap_or(""),
            signed_in_at,
        )
        .await?;
    Ok(Json(options).into_response())
}

async fn passkey_register_finish(
    State(app): State<App>,
    headers: HeaderMap,
    Json(body): Json<PasskeyCredentialBody>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    let client_data = bytes_of(Some(&body.response.client_data_json))?;
    let attestation = bytes_of(body.response.attestation_object.as_deref())?;
    let stored = app
        .passkey_register_finish(&user, &client_data, &attestation, body.name.as_deref())
        .await?;
    Ok((StatusCode::CREATED, Json(stored)).into_response())
}

async fn passkey_login_start(State(app): State<App>) -> Result<Response, ApiError> {
    Ok(Json(app.passkey_login_start().await?).into_response())
}

async fn passkey_login_finish(
    State(app): State<App>,
    Json(body): Json<PasskeyCredentialBody>,
) -> Result<Response, ApiError> {
    // Un identifiant hors des bornes de WebAuthn ne va pas jusqu'au stockage,
    // qui le refuserait par une erreur de validation — donc un 500.
    let longest = crate::domain::passkey::MAX_CREDENTIAL_ID.div_ceil(3) * 4;
    if body.id.is_empty() || body.id.len() > longest || bytes_of(Some(&body.id)).is_err() {
        return Err(ApiError::Domain(DomainError::PasskeyRefused));
    }
    let client_data = bytes_of(Some(&body.response.client_data_json))?;
    let authenticator = bytes_of(body.response.authenticator_data.as_deref())?;
    let signature = bytes_of(body.response.signature.as_deref())?;
    let handle = match body.response.user_handle.as_deref() {
        Some(h) if !h.is_empty() => Some(bytes_of(Some(h))?),
        _ => None,
    };
    let session = app
        .passkey_login_finish(
            &body.id,
            &client_data,
            &authenticator,
            &signature,
            handle.as_deref(),
        )
        .await?;
    Ok(Json(session).into_response())
}

async fn passkeys(State(app): State<App>, headers: HeaderMap) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    Ok(Json(app.passkeys(&user).await?).into_response())
}

async fn remove_passkey(
    State(app): State<App>,
    headers: HeaderMap,
    Path(id): Path<String>,
) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    app.remove_passkey(&user, &id).await?;
    Ok(StatusCode::NO_CONTENT.into_response())
}

/// Les fournisseurs rattachés à ce compte.
///
/// ## Pourquoi l'app en a besoin
///
/// L'écran des comptes liés montre les trois fournisseurs installés et dit
/// lesquels sont rattachés. Sans cette route il devrait les deviner — et la
/// seule chose qu'il saurait est **par lequel on s'est connecté cette fois**,
/// ce qui ne dit rien des autres.
///
/// ## Elle rend des noms de fournisseur, jamais les sujets
///
/// Le `sub` d'Apple ou de Google n'a aucun usage côté client, et c'est une
/// donnée d'identité : la rendre serait l'exposer à qui lit le trafic d'une
/// app, pour rien. L'app affiche « Apple · lié », pas l'identifiant.
async fn identites(State(app): State<App>, headers: HeaderMap) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;
    let cles = app.users.identities(&user).await?;

    // `IDP#apple#001234.abcd` → `apple`.
    //
    // Le découpage est fait ici plutôt que par le dépôt : la forme de la clé
    // est une affaire de stockage, et la rendre telle quelle au client ferait
    // du schéma DynamoDB un contrat d'API.
    let mut fournisseurs: Vec<&'static str> = cles
        .iter()
        .filter_map(|cle| cle.split('#').nth(1))
        .filter_map(Provider::parse)
        .map(Provider::as_str)
        .collect();
    fournisseurs.sort_unstable();
    fournisseurs.dedup();

    #[derive(serde::Serialize)]
    struct Corps {
        identites: Vec<&'static str>,
    }

    Ok(Json(Corps {
        identites: fournisseurs,
    })
    .into_response())
}

/// Ce que le serveur sait de l'atelier **sans l'envoyer**.
///
/// ## Pourquoi cette route existe à côté de l'autre
///
/// Pour afficher « 225 chapitres · 2026-12-09 » dans l'app, il faut la date et
/// le compte — pas les 2,7 Mo. Et pour décider s'il faut télécharger, il faut
/// l'empreinte. Les trois tiennent en deux cents octets.
///
/// Sans elle, l'app devrait demander le corpus entier pour apprendre qu'il n'a
/// pas changé. L'`ETag` d'`/atelier` le dit aussi, mais seulement à qui accepte
/// de poser la requête complète — et une tâche d'arrière-plan iOS a un budget
/// réseau qu'elle ne veut pas dépenser pour une question.
///
/// C'est le patron de `SourcesUpdater` côté app — un manifeste, puis les
/// fichiers — repris ici pour que les deux chemins se ressemblent.
async fn workshop_manifest(
    State(app): State<App>,
    headers: HeaderMap,
) -> Result<Response, ApiError> {
    let Some(workshop) = workshop_for(&app, &headers).await? else {
        return Ok((
            StatusCode::SERVICE_UNAVAILABLE,
            "le corpus d'atelier n'est pas installé sur ce déploiement",
        )
            .into_response());
    };

    Ok(Json(&workshop.package.manifeste).into_response())
}

/// Ce que **ce compte** a le droit de voir, et l'identifiant qui le désigne.
///
/// Authentifiée, contrairement à `/capacites` : une capacité est une propriété
/// du déploiement, que l'écran de connexion montre déjà ; un droit est une
/// propriété d'un compte, et nul n'a à connaître ceux d'un autre.
///
/// ## Pourquoi elle rend aussi l'identifiant
///
/// Un droit s'accorde par `ONT_DROITS`, qui désigne un compte par son
/// identifiant interne — un UUID engendré par `UserId::new()`, et non le `sub`
/// du fournisseur. **Sans cette route, l'auteur n'aurait aucun moyen de lire le
/// sien**, donc aucun moyen de se l'accorder : le mécanisme existerait sans
/// chemin pour s'en servir.
///
/// Elle ne divulgue rien : un JWT est signé, pas chiffré, et le porteur peut
/// déjà lire son propre `sub` en décodant le jeton qu'il détient.
///
/// ## Et un compte sans aucun droit reçoit `200`, pas `403`
///
/// La question « qu'ai-je le droit de voir » est légitime pour tout lecteur, et
/// sa réponse pour presque tous est « rien ». Une liste vide est cette réponse ;
/// un `403` serait un refus de répondre, et l'app ne saurait pas distinguer
/// « aucun droit » de « serveur trop ancien pour connaître la route ».
async fn droits(State(app): State<App>, headers: HeaderMap) -> Result<Response, ApiError> {
    let user = authentifier(&app, &headers).await?;

    #[derive(serde::Serialize)]
    struct Corps {
        compte: String,
        droits: Vec<&'static str>,
    }

    let registre = app.registre_effectif().await;
    let nom = nom_d_usage_si_utile(&app, &registre, &user).await;
    Ok(Json(Corps {
        droits: registre
            .de(&user, nom.as_deref())
            .iter()
            .map(|d| d.cle())
            .collect(),
        compte: user.0,
    })
    .into_response())
}

/// Le registre **entier**, et si chaque sujet déclaré désigne quelqu'un.
///
/// # Pourquoi `/droits` ne pouvait pas répondre
///
/// `/droits` appelle `app.droits.de(&user, …)` : elle rend les droits **du
/// porteur du jeton**, et c'est voulu — « nul n'a à connaître ceux d'un
/// autre ». La question d'un écran d'administration est l'inverse exact :
/// *qui* porte *quoi*. Aucun aménagement de `/droits` n'y répond sans la
/// transformer en ce qu'elle refuse d'être.
///
/// D'où une route distincte, gardée par un droit distinct — voir
/// [`Droit::LireLAdministration`], qui expose des données d'autres comptes là
/// où [`Droit::ReadWorkshop`] n'expose que le texte de l'auteur.
///
/// # La colonne qui justifie cette route à elle seule
///
/// `designe` dit si le sujet correspond à un compte réel. C'est la seule
/// façon de voir une faute que **rien d'autre ne peut attraper** :
///
/// > `@gloiiire=atelier` n'est pas une anomalie. C'est syntaxiquement
/// > parfait, ça entre dans le registre, et la trace de démarrage dira
/// > `comptes=1, anomalies=0`.
///
/// Le `tracing::warn!` de `Config::lire_les_droits` garde la **forme** d'une
/// déclaration, jamais sa **référence**. Et aucun contrôle de démarrage ne
/// pourrait la garder : le registre est lu avant qu'aucun profil n'existe, et
/// un nom d'usage peut être choisi des mois plus tard. Seule une lecture **à
/// l'exécution** peut répondre, et c'est ce que fait cette route.
///
/// # Trois états, et le troisième n'est pas un détail
///
/// | `designe` | ce que ça veut dire |
/// |---|---|
/// | `true` | un compte porte ce sujet aujourd'hui |
/// | `false` | aucun — faute de frappe, ou nom pas encore choisi |
/// | `null` | **on n'a pas pu vérifier** : la table n'a pas répondu |
///
/// Rendre `false` sur une panne de lecture ferait d'une indisponibilité une
/// accusation : l'écran dirait « ce nom ne désigne personne » là où la vérité
/// est « je ne sais pas ». C'est le même raisonnement que
/// `nom_d_usage_si_utile`, qui refuse qu'une panne de stockage retire un
/// droit.
///
/// # Ce qu'elle ne rend pas, et pourquoi
///
/// L'identifiant du compte qu'un `@nom` désigne **n'est pas rendu** — un
/// booléen seulement. Un `Sujet::Identifiant` est déjà écrit dans
/// `ONT_DROITS` par qui l'a configuré ; résoudre un nom vers l'UUID de son
/// porteur divulguerait en revanche une donnée que le lecteur n'avait pas.
/// Le booléen suffit à l'usage, et il ne coûte rien à personne.
///
/// # `nom_actuel`, et pourquoi il ne défait pas le paragraphe ci-dessus
///
/// Demande de l'auteur, le 10 décembre 2026 : « je veux que le nom soit changé
/// dynamiquement si la personne change de nom ».
///
/// **Son droit, lui, suit déjà la personne** — et c'est le point qu'il faut
/// avoir en tête avant de lire la suite. `Registre::de` fait l'**union** des
/// deux désignations, et sa ligne `Sujet::Identifiant` est résolue par le `sub`
/// du jeton, qui ne bouge jamais. Se renommer ne retire donc aucun droit.
///
/// Ce qui se dégrade au renommage est l'**écran**, pas l'accès :
///
/// | la ligne | après un renommage |
/// |---|---|
/// | `edcd7cb1-…=atelier,administration` | intacte — mais sous un UUID illisible |
/// | `@ancien-nom=atelier,administration` | `designe: false`, sur une ligne qui *était* la sienne |
///
/// D'où ce champ, et **ce qu'il ne fait pas** : il ne résout aucun nom vers un
/// UUID. Il va dans l'autre sens — du sujet déjà écrit dans `ONT_DROITS` vers
/// le nom que son compte porte aujourd'hui. Aucune donnée nouvelle n'apparaît
/// pour une ligne `NomDUsage` : elle rend toujours `null`, parce que la réponse
/// y serait le sujet lui-même.
///
/// > ==Un `null` ici veut dire « rien à montrer », jamais « pas de nom ».== Un
/// > profil illisible rend `null` exactement comme un profil sans nom, pour la
/// > raison qui gouverne tout ce module : une indisponibilité ne doit pas se
/// > présenter comme une affirmation. C'est `designe` qui porte la nuance pour
/// > ce qui en a besoin, avec ses trois états.
///
/// ## Ce qui a été écarté, et pourquoi
///
/// La session du site proposait d'**épingler** la liaison `@nom → compte` à sa
/// première résolution, pour que le droit tienne au renommage. Écarté, pour
/// trois raisons qui valent d'être écrites une fois :
///
/// 1. **inutile** — l'union ci-dessus fait déjà tenir le droit ;
/// 2. **ça fige une erreur transitoire** : une seule requête pendant qu'un nom
///    est porté par le mauvais compte souderait le droit à lui pour toujours,
///    sans que `ONT_DROITS` en montre rien ;
/// 3. **ça ouvre le chemin que [`crate::domain::droits`] ferme en
///    raison** : choisir le *porteur* d'un droit à l'exécution, par une course
///    plutôt que par un déploiement.
async fn administration_droits(
    State(app): State<App>,
    headers: HeaderMap,
) -> Result<Response, ApiError> {
    let _ = autoriser(&app, &headers, Droit::LireLAdministration).await?;

    #[derive(serde::Serialize)]
    struct Ligne {
        sujet: String,
        nature: &'static str,
        droits: Vec<&'static str>,
        designe: Option<bool>,
        /// Le nom d'usage que porte **aujourd'hui** le compte que ce sujet
        /// désigne — voir la raison en tête de route.
        nom_actuel: Option<String>,
        /// Ce que `ONT_DROITS` donne à ce sujet — **intouchable depuis les
        /// apps**. Additif : un client d'avant l'ignore.
        socle: Vec<&'static str>,
        /// Ce qui a été accordé depuis les apps, et peut y être retiré.
        accordes: Vec<&'static str>,
    }

    #[derive(serde::Serialize)]
    struct Corps {
        sujets: Vec<Ligne>,
    }

    let mut sujets = Vec::new();

    let registre = app.registre_effectif().await;
    for (sujet, droits) in registre.sujets() {
        let designe = match sujet {
            // Le nom passe par `NomDUsage::lire` avant d'être cherché : la
            // table est indexée par la **clé** normalisée, pas par l'écriture.
            // Chercher le brut ferait manquer `@Gloiiire_` alors que
            // `reserver_le_nom` l'a bien posé.
            //
            // Et un nom que `lire` refuse ne désigne personne — non par
            // ignorance, mais parce qu'aucun compte **ne peut** le porter : la
            // réservation applique les mêmes règles. `Some(false)` est donc la
            // réponse exacte, pas un pis-aller.
            Sujet::NomDUsage(nom) => match NomDUsage::lire(nom) {
                Ok(nom) => app
                    .users
                    .qui_porte_le_nom(nom.cle())
                    .await
                    .ok()
                    .map(|porteur| porteur.is_some()),
                Err(_) => Some(false),
            },
            Sujet::Identifiant(id) => app.users.exists(&UserId(id.clone())).await.ok(),
        };

        let nom_actuel = match sujet {
            // Tautologique, et donc muet : `qui_porte_le_nom` ne résout que par le
            // nom courant, donc le sujet **est** déjà le nom actuel de son
            // porteur. Le rendre recopierait la colonne d'à côté, et laisserait
            // croire que le droit passe par le nom.
            Sujet::NomDUsage(_) => None,
            // Une lecture de profil par ligne `Identifiant`. Le registre en
            // porte deux aujourd'hui, et cette route n'est ouverte que par
            // `administration` : le coût est connu et borné par la déclaration,
            // pas par le trafic.
            Sujet::Identifiant(id) => app
                .sync
                .profil(&UserId(id.clone()))
                .await
                .ok()
                .flatten()
                .map(|p| p.nom_dusage)
                // Un profil sans nom porte la chaîne vide, pas une option —
                // même filtre que `nom_d_usage_si_utile`, et pour la même
                // raison : rendre `""` ferait afficher un nom vide là où il n'y
                // a pas de nom.
                .filter(|n| !n.trim().is_empty()),
        };

        sujets.push(Ligne {
            sujet: sujet.valeur().to_owned(),
            nature: sujet.nature(),
            droits: droits.iter().map(|d| d.cle()).collect(),
            designe,
            nom_actuel,
            socle: app.droits.du_sujet(sujet).iter().map(|d| d.cle()).collect(),
            accordes: droits
                .difference(&app.droits.du_sujet(sujet))
                .map(|d| d.cle())
                .collect(),
        });
    }

    Ok(Json(Corps { sujets }).into_response())
}

/// Accorder ou retirer des droits à un sujet — `PUT /administration/droits`.
///
/// ```json
/// { "sujet": "@gloiiire_", "droits": ["atelier", "administration"] }
/// ```
///
/// `droits` est **ce que le sujet portera par accord**, pas un ajout : la
/// requête est idempotente, et la rejouer ne change rien. Une liste vide
/// retire tout ce qui a été accordé.
///
/// # Ce que cette route ne peut pas faire
///
/// Retirer un droit du **socle**. Ce qu'`ONT_DROITS` donne reste donné quoi
/// que contienne `droits` : la réponse le dit dans `socle`, pour qu'un écran
/// n'affiche pas comme retiré ce qui ne l'est pas. C'est ce qui rend
/// impossible de s'enfermer dehors depuis un écran.
///
/// # Ce qu'elle refuse
///
/// | cas | statut |
/// |---|---|
/// | sans session | 401 |
/// | sans le droit `administration` | 403 |
/// | sujet mal formé, droit inconnu | 422, et **rien n'est écrit** |
async fn administrer_les_droits(
    State(app): State<App>,
    headers: HeaderMap,
    Json(corps): Json<DemandeDeDroits>,
) -> Result<Response, ApiError> {
    let par = autoriser(&app, &headers, Droit::LireLAdministration).await?;

    let sujet = Sujet::lire_une_saisie(&corps.sujet).map_err(DomainError::SujetRefuse)?;
    // Toutes les clés lues **avant** d'écrire quoi que ce soit : une liste à
    // moitié valide ne pose pas sa moitié valide.
    let mut apres = std::collections::BTreeSet::new();
    for cle in &corps.droits {
        let droit = Droit::depuis_la_cle(cle.trim())
            .ok_or_else(|| DomainError::DroitInconnu(cle.clone()))?;
        apres.insert(droit);
    }

    let changement = app.administrer(&par, sujet, apres).await?;

    #[derive(serde::Serialize)]
    struct Reponse {
        sujet: String,
        nature: &'static str,
        avant: Vec<&'static str>,
        accordes: Vec<&'static str>,
        socle: Vec<&'static str>,
    }
    Ok(Json(Reponse {
        sujet: changement.sujet.valeur().to_owned(),
        nature: changement.sujet.nature(),
        avant: changement.avant.iter().map(|d| d.cle()).collect(),
        accordes: changement.apres.iter().map(|d| d.cle()).collect(),
        socle: app
            .droits
            .du_sujet(&changement.sujet)
            .iter()
            .map(|d| d.cle())
            .collect(),
    })
    .into_response())
}

#[derive(serde::Deserialize)]
struct DemandeDeDroits {
    /// `@nom`, ou l'identifiant complet d'un compte.
    sujet: String,
    /// Les clés de droit que le sujet portera par accord.
    droits: Vec<String>,
}

/// Les derniers changements de droits — `GET /administration/journal`.
///
/// Gardé par le même droit que le registre : le journal dit qui a donné quoi
/// à qui, c'est-à-dire des données d'autres comptes.
async fn journal_des_droits(
    State(app): State<App>,
    headers: HeaderMap,
) -> Result<Response, ApiError> {
    let _ = autoriser(&app, &headers, Droit::LireLAdministration).await?;

    #[derive(serde::Serialize)]
    struct Entree {
        quand: String,
        par: String,
        sujet: String,
        nature: &'static str,
        avant: Vec<&'static str>,
        apres: Vec<&'static str>,
    }
    #[derive(serde::Serialize)]
    struct Corps {
        entrees: Vec<Entree>,
    }

    let entrees = app
        .journal_des_droits(100)
        .await?
        .into_iter()
        .map(|c| Entree {
            quand: c
                .quand
                .format(&time::format_description::well_known::Rfc3339)
                .unwrap_or_default(),
            par: c.par.0,
            sujet: c.sujet.valeur().to_owned(),
            nature: c.sujet.nature(),
            avant: c.avant.iter().map(|d| d.cle()).collect(),
            apres: c.apres.iter().map(|d| d.cle()).collect(),
        })
        .collect();
    Ok(Json(Corps { entrees }).into_response())
}

// ─────────────────────────────────────────────────────────────────────────────

pub enum ApiError {
    Unauthorized,
    /// Authentifié, mais sans le droit demandé.
    ///
    /// **Distinct de `Unauthorized`, et la distinction n'est pas cosmétique.**
    /// `401` dit « recommence avec un jeton » : l'app rafraîchit et réessaie.
    /// `403` dit « ton jeton est bon, et ça ne suffit pas » : réessayer ne
    /// servira à rien, et l'app doit cesser plutôt que boucler.
    ///
    /// Rendre `401` à la place ferait tourner le client indéfiniment sur un
    /// rafraîchissement qui réussit à chaque fois et ne change rien.
    Forbidden,
    UnknownProvider,
    Domain(DomainError),
}

impl From<DomainError> for ApiError {
    fn from(error: DomainError) -> Self {
        Self::Domain(error)
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        // Les messages restent volontairement pauvres côté client : détailler
        // pourquoi une authentification échoue renseigne surtout celui qui
        // cherche à la contourner. Le détail part dans les traces.
        let (status, message) = match self {
            Self::Unauthorized => (StatusCode::UNAUTHORIZED, "authentification requise"),
            Self::Forbidden => (StatusCode::FORBIDDEN, "droit requis"),
            // `409` : le nom est valide, il est simplement déjà porté.
            Self::Domain(DomainError::NomDejaPris) => {
                (StatusCode::CONFLICT, "ce nom d'usage est déjà pris")
            }
            // `422` et non `400` : la requête est bien formée, c'est son
            // contenu qui ne passe pas une règle du domaine. La distinction
            // dit au client que réessayer à l'identique ne servira à rien.
            Self::Domain(DomainError::NomRefuse(refus)) => {
                (StatusCode::UNPROCESSABLE_ENTITY, refus.phrase())
            }
            // 422 comme un nom refusé : la requête est bien formée, son contenu
            // ne passe pas une règle. Le détail reste dans les traces.
            Self::Domain(DomainError::SujetRefuse(_)) => {
                (StatusCode::UNPROCESSABLE_ENTITY, "sujet refusé")
            }
            Self::Domain(DomainError::DroitInconnu(_)) => {
                (StatusCode::UNPROCESSABLE_ENTITY, "droit inconnu")
            }
            Self::Domain(DomainError::IdentiteDejaLiee) => (
                StatusCode::CONFLICT,
                "cette identité est déjà rattachée à un autre compte",
            ),
            Self::UnknownProvider => (StatusCode::BAD_REQUEST, "fournisseur inconnu"),
            Self::Domain(DomainError::ProviderRejected) => {
                (StatusCode::UNAUTHORIZED, "connexion refusée")
            }
            // 503 et non 401 : rien n'a refusé quoi que ce soit. C'est le même
            // aveu que « diffusion non configurée » plus haut, et il vaut pour
            // la même raison — celui qui exploite doit pouvoir distinguer un
            // secret manquant d'un code périmé.
            // 413 et non 500 : c'est la charge du client qui est en cause, et
            // il doit réduire son image plutôt que réessayer.
            Self::Domain(DomainError::PortraitTropGrand) => (
                StatusCode::PAYLOAD_TOO_LARGE,
                "le portrait dépasse la taille admise",
            ),
            Self::Domain(DomainError::ProviderNotConfigured) => {
                (StatusCode::SERVICE_UNAVAILABLE, "fournisseur non configuré")
            }
            Self::Domain(DomainError::SessionInvalid) => {
                (StatusCode::UNAUTHORIZED, "session expirée")
            }
            Self::Domain(DomainError::PasskeyRefused) => {
                (StatusCode::UNAUTHORIZED, "passkey refusée")
            }
            Self::Domain(DomainError::PasskeysUnavailable) => {
                (StatusCode::SERVICE_UNAVAILABLE, "passkeys indisponibles")
            }
            // `403` et non `401` : rafraîchir le jeton ne donnerait pas une
            // connexion récente, et l'app bouclerait. Le client doit refaire
            // une vraie connexion, puis recommencer.
            Self::Domain(DomainError::ReauthenticationRequired) => {
                (StatusCode::FORBIDDEN, "reconnexion requise")
            }
            Self::Domain(DomainError::ProviderUnreachable) => {
                (StatusCode::BAD_GATEWAY, "fournisseur injoignable")
            }
            Self::Domain(error) => {
                tracing::error!(?error, "erreur interne");
                (StatusCode::INTERNAL_SERVER_ERROR, "erreur interne")
            }
        };

        (status, Json(serde_json::json!({ "error": message }))).into_response()
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;

    use axum::body::Body;
    use axum::http::{Request, StatusCode};
    use http_body_util::BodyExt;
    use tower::ServiceExt;

    use super::*;
    use crate::application::tests::app_de_test as app_offrant;
    use crate::domain::capacites::Capacite;

    async fn capacites_annoncees(app: App) -> Vec<String> {
        let reponse = router(app)
            .oneshot(
                Request::builder()
                    .uri("/capacites")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();

        assert_eq!(reponse.status(), StatusCode::OK);

        let corps = reponse.into_body().collect().await.unwrap().to_bytes();
        let valeur: serde_json::Value = serde_json::from_slice(&corps).unwrap();
        valeur["capacites"]
            .as_array()
            .expect("un tableau de clés")
            .iter()
            .map(|c| c.as_str().unwrap().to_string())
            .collect()
    }

    /// Le câblage : ce que l'`App` porte est ce que la route dit.
    #[tokio::test]
    async fn la_route_annonce_ce_que_le_deploiement_offre() {
        let offre = BTreeSet::from([Capacite::Synchronisation, Capacite::AuthGoogle]);
        let annoncees = capacites_annoncees(app_offrant(offre)).await;

        assert_eq!(annoncees, vec!["auth.google", "sync"]);
    }

    /// **Le cas qui compte pour l'app** : une capacité absente n'est pas
    /// annoncée. Sans ça, la liseuse croirait pouvoir se connecter par Apple à
    /// un serveur qui n'en a pas les identifiants.
    #[tokio::test]
    async fn ce_qui_n_est_pas_installe_n_est_pas_annonce() {
        let annoncees =
            capacites_annoncees(app_offrant(BTreeSet::from([Capacite::Synchronisation]))).await;

        assert!(!annoncees.iter().any(|c| c.starts_with("auth.")));
    }

    // ── Les droits ──────────────────────────────────────────────────────────

    /// Un backend dont `ONT_DROITS` porte cette déclaration.
    fn app_avec_droits(declaration: &str) -> App {
        let mut app = app_offrant(BTreeSet::from([Capacite::Synchronisation]));
        let (registre, anomalies) = crate::domain::droits::Registre::lire(declaration);
        assert!(
            anomalies.is_empty(),
            "déclaration de test fautive : {anomalies:?}"
        );
        app.droits = registre;
        app
    }

    /// Un jeton d'accès **pour un compte qui existe**.
    ///
    /// ## Pourquoi la fonction pose aussi le compte
    ///
    /// Elle ne forgeait que le jeton. Les épreuves relevaient donc des routes
    /// avec un jeton valide désignant un compte que le dépôt ne connaît pas —
    /// un état que la vraie vie ne produit jamais, puisqu'un jeton n'est émis
    /// qu'à la connexion, après `create`.
    ///
    /// Tant qu'`exists` relevait « pas effacé », l'écart était invisible. Il a
    /// paru le jour où `exists` a cherché la **ligne de compte** : trois
    /// épreuves d'atelier ont reçu `401` au lieu de `403`, pour une raison qui
    /// n'avait rien à voir avec ce qu'elles mesurent.
    ///
    /// > ==Une épreuve qui part d'un état impossible mesure autre chose que ce
    /// > qu'elle croit.== Ici elle aurait pu masquer durablement l'ordre des
    /// > refus — 401 avant 403 — qui est précisément l'invariant d'`autoriser`.
    async fn jeton_de(app: &App, compte: &str) -> String {
        let user = crate::domain::token::UserId(compte.into());
        app.users
            .reposer_la_ligne_de_compte(&user, &identite_de_test())
            .await
            .expect("la ligne de compte");
        app.tokens
            .issue(&user, time::OffsetDateTime::now_utc())
            .expect("un jeton d'accès")
    }

    /// Une identité de fournisseur quelconque, pour poser un compte.
    ///
    /// Son contenu n'importe pas : `reposer_la_ligne_de_compte` n'en garde que
    /// la clé et le courriel, et aucune épreuve de ce module ne les relève.
    fn identite_de_test() -> crate::domain::ExternalIdentity {
        crate::domain::ExternalIdentity {
            provider: crate::domain::Provider::Apple,
            subject: "sujet-de-test".into(),
            email: None,
            prenom: None,
            nom: None,
            bio: None,
        }
    }

    /// **La vraie barrière** : la route lit `auth_time` dans le jeton présenté.
    /// Sans cette épreuve, un handler qui passerait « maintenant » à la place
    /// laisserait un jeton volé poser une passkey, et rien ne casserait.
    #[tokio::test]
    async fn adding_a_passkey_needs_a_token_from_a_recent_sign_in() {
        let mut app = app_offrant(BTreeSet::new());
        app.passkeys = Some(std::sync::Arc::new(
            crate::application::tests::passkeys::FakePasskeys::default(),
        ));
        let rafraichi = jeton_de(&app, "lecteur").await;
        let user = crate::domain::token::UserId("lecteur".into());
        let maintenant = time::OffsetDateTime::now_utc();
        let ancien = app
            .tokens
            .issue_after_sign_in(&user, maintenant - time::Duration::minutes(11))
            .unwrap();
        let recent = app.tokens.issue_after_sign_in(&user, maintenant).unwrap();

        let demande = |jeton: &str| {
            Request::builder()
                .method("POST")
                .uri("/auth/passkey/register/start")
                .header("authorization", format!("Bearer {jeton}"))
                .header("content-type", "application/json")
                .body(Body::from("{}"))
                .unwrap()
        };
        for (jeton, attendu) in [
            (&rafraichi, StatusCode::FORBIDDEN),
            (&ancien, StatusCode::FORBIDDEN),
            (&recent, StatusCode::OK),
        ] {
            let statut = router(app.clone())
                .oneshot(demande(jeton))
                .await
                .expect("une réponse")
                .status();
            assert_eq!(statut, attendu);
        }
    }

    /// Le statut rendu par une route, avec ou sans jeton.
    async fn statut(app: App, chemin: &str, jeton: Option<&str>) -> StatusCode {
        let mut requete = Request::builder().uri(chemin);
        if let Some(jeton) = jeton {
            requete = requete.header("authorization", format!("Bearer {jeton}"));
        }
        router(app)
            .oneshot(requete.body(Body::empty()).unwrap())
            .await
            .expect("une réponse")
            .status()
    }

    async fn corps(app: App, chemin: &str, jeton: &str) -> serde_json::Value {
        let reponse = router(app)
            .oneshot(
                Request::builder()
                    .uri(chemin)
                    .header("authorization", format!("Bearer {jeton}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .expect("une réponse");
        let octets = axum::body::to_bytes(reponse.into_body(), usize::MAX)
            .await
            .expect("un corps");
        serde_json::from_slice(&octets).expect("du JSON")
    }

    // ── L'administration ────────────────────────────────────────────────────

    /// Sans jeton, le registre ne dit rien.
    #[tokio::test]
    async fn l_administration_refuse_qui_n_est_pas_authentifie() {
        let app = app_avec_droits("u-1=administration");
        assert_eq!(
            statut(app, "/administration/droits", None).await,
            StatusCode::UNAUTHORIZED
        );
    }

    /// **L'épreuve qui compte.** Si elle rougissait, tout lecteur connecté
    /// lirait la liste des comptes qui portent un droit — c'est-à-dire des
    /// données qui ne le concernent pas, dans un `200` que rien ne
    /// distinguerait d'un accès légitime.
    #[tokio::test]
    async fn l_administration_refuse_un_compte_sans_le_droit() {
        let app = app_avec_droits("quelqu-un-d-autre=administration");
        let jeton = jeton_de(&app, "u-1").await;

        let vu = statut(app, "/administration/droits", Some(&jeton)).await;
        assert_eq!(
            vu,
            StatusCode::FORBIDDEN,
            "un compte sans droit a reçu {vu}"
        );
    }

    /// **La raison d'être des deux droits, vue depuis la route.**
    ///
    /// `ReadWorkshop` ouvre le texte de l'auteur ; `LireLAdministration` ouvre
    /// la liste des comptes. Accorder le premier ne doit jamais donner le
    /// second — sans quoi montrer son brouillon à quelqu'un lui montrerait du
    /// même geste qui porte quel droit.
    ///
    /// `droits.rs` tient déjà l'invariant sur le registre. Celle-ci le tient
    /// **sur le câblage** : rien d'autre n'empêcherait de garder cette route
    /// par `Droit::ReadWorkshop` au moment de l'écrire, et ça compilerait.
    #[tokio::test]
    async fn workshop_right_does_not_open_administration() {
        let app = app_avec_droits("u-1=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        // Il a bien son atelier — sans quoi l'épreuve mesurerait un compte
        // sans aucun droit, ce que l'épreuve précédente couvre déjà.
        assert_ne!(
            statut(app_avec_droits("u-1=atelier"), "/atelier", Some(&jeton)).await,
            StatusCode::FORBIDDEN,
            "le compte n'avait pas même le droit d'atelier : l'épreuve ne mesure rien"
        );

        assert_eq!(
            statut(app, "/administration/droits", Some(&jeton)).await,
            StatusCode::FORBIDDEN,
            "le droit d'atelier a ouvert l'administration"
        );
    }

    /// Le registre rendu est **celui de tout le monde**, pas celui du porteur.
    ///
    /// C'est toute la différence avec `/droits`, et elle ne tient à rien
    /// d'autre qu'à cette épreuve : les deux routes compilent aussi bien l'une
    /// que l'autre avec `app.droits.de(&user, …)`.
    #[tokio::test]
    async fn l_administration_rend_le_registre_entier() {
        let app = app_avec_droits("u-1=administration; u-2=atelier; @quelqu-un=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        let corps = corps(app, "/administration/droits", &jeton).await;
        let sujets = corps["sujets"].as_array().expect("un tableau de sujets");

        assert_eq!(
            sujets.len(),
            3,
            "le registre n'a pas été rendu en entier : {sujets:?}"
        );

        let vus: BTreeSet<&str> = sujets
            .iter()
            .map(|l| l["sujet"].as_str().expect("un sujet"))
            .collect();
        assert_eq!(vus, BTreeSet::from(["u-1", "u-2", "quelqu-un"]));

        // L'arobase appartient à l'écriture de la déclaration, pas au nom :
        // c'est `nature` qui porte la distinction.
        let par_nom = sujets
            .iter()
            .find(|l| l["sujet"] == "quelqu-un")
            .expect("le sujet désigné par son nom");
        assert_eq!(par_nom["nature"], "nom");
        assert_eq!(sujets[0]["nature"], "identifiant");
    }

    /// **La colonne qui justifie la route.** Un sujet qui ne désigne personne
    /// se voit, là où aucune trace de démarrage ne peut le dire.
    ///
    /// `@gloiiire` au lieu de `@gloiiire_` est syntaxiquement parfait : il
    /// entre dans le registre, et `lire_les_droits` dira `anomalies=0`. Rien
    /// dans le backend ne peut le relever au démarrage, puisque le registre est
    /// lu avant qu'aucun profil n'existe. Seule une lecture à l'exécution
    /// répond, et c'est celle-ci.
    #[tokio::test]
    async fn un_sujet_qui_ne_designe_personne_se_voit() {
        let app = app_avec_droits("u-1=administration; u-fantome=atelier; @jamais-choisi=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        let corps = corps(app, "/administration/droits", &jeton).await;
        let sujets = corps["sujets"].as_array().expect("un tableau");

        let designe = |nom: &str| {
            sujets
                .iter()
                .find(|l| l["sujet"] == nom)
                .unwrap_or_else(|| panic!("sujet absent : {nom}"))["designe"]
                .clone()
        };

        // Le compte que `jeton_de` a posé existe pour de bon.
        assert_eq!(
            designe("u-1"),
            serde_json::json!(true),
            "un compte réel a été donné pour inexistant"
        );

        // Les deux autres n'ont jamais été créés.
        assert_eq!(designe("u-fantome"), serde_json::json!(false));
        assert_eq!(
            designe("jamais-choisi"),
            serde_json::json!(false),
            "un nom que personne ne porte a été donné pour attribué"
        );
    }

    /// Un profil ne portant qu'un nom d'usage.
    ///
    /// Les huit champs sont nommés : `ProfilLecteur` ne dérive pas `Default`,
    /// et c'est délibéré côté domaine — un profil vide n'est pas une valeur par
    /// défaut, c'est un état qu'on choisit.
    fn profil_nomme(nom: &str) -> crate::domain::sync::ProfilLecteur {
        crate::domain::sync::ProfilLecteur {
            nom_dusage: nom.to_owned(),
            prenom: String::new(),
            nom: String::new(),
            bio: String::new(),
            courriel: String::new(),
            courriels_consentis: None,
            portrait: None,
            updated_at: 0,
        }
    }

    /// **Le scénario que l'auteur a demandé, mesuré de bout en bout.**
    ///
    /// Il porte deux lignes : son identifiant, et son ancien `@nom`. Il se
    /// renomme. L'épreuve fixe les deux moitiés de la réponse :
    ///
    /// | | ce qui doit tenir |
    /// |---|---|
    /// | son droit | **intact** — par la ligne `Identifiant`, que le renommage n'atteint pas |
    /// | l'écran | il lit son **nom du jour** sur cette ligne, et voit l'autre morte |
    ///
    /// ## Pourquoi elle ne mesure pas seulement `nom_actuel`
    ///
    /// Si elle ne relevait que le champ, elle laisserait passer la régression
    /// qui compte : qu'on « répare » un jour le renommage en déplaçant le droit
    /// vers le nom. D'où l'assertion sur `droits`, qui n'a l'air de rien et qui
    /// est la raison d'être de l'épreuve — ==le champ nouveau est la
    /// conséquence, l'union est l'invariant==.
    #[tokio::test]
    async fn un_renommage_ne_retire_pas_le_droit_et_l_ecran_le_montre() {
        // **Tiret bas et non tiret.** `NomDUsage::lire` refuse le tiret
        // (`SigneInterdit`), et `designe` rend `Some(false)` pour un nom
        // *invalide* exactement comme pour un nom *libre*. Avec `@ancien-nom`
        // l'épreuve passait au vert sans rien mesurer — le nom ne pouvait pas
        // être porté, donc l'assertion ne disait plus « il s'est renommé »,
        // elle disait « ce nom n'existe pas ».
        let app = app_avec_droits("u-1=administration; @ancien_nom=administration");
        let jeton = jeton_de(&app, "u-1").await;

        // Il s'est renommé : son profil ne porte plus `ancien-nom`.
        app.sync
            .set_profil(
                &crate::domain::token::UserId("u-1".into()),
                &profil_nomme("nouveau_nom"),
            )
            .await
            .expect("poser le profil");

        let corps = corps(app, "/administration/droits", &jeton).await;
        let sujets = corps["sujets"].as_array().expect("un tableau");
        let ligne = |nom: &str| {
            sujets
                .iter()
                .find(|l| l["sujet"] == nom)
                .unwrap_or_else(|| panic!("sujet absent : {nom}"))
        };

        // L'invariant : la requête a abouti, donc `autoriser` a reconnu le
        // droit par l'identifiant malgré un nom qui ne correspond plus.
        assert_eq!(
            ligne("u-1")["droits"],
            serde_json::json!(["administration"]),
            "le droit ne tient plus par l'identifiant"
        );

        // La conséquence : l'écran peut nommer la ligne au lieu de l'UUID.
        assert_eq!(ligne("u-1")["nom_actuel"], serde_json::json!("nouveau_nom"));
        assert_eq!(ligne("u-1")["designe"], serde_json::json!(true));

        // Et l'ancienne ligne dit vrai : elle ne désigne plus personne.
        assert_eq!(ligne("ancien_nom")["designe"], serde_json::json!(false));
        assert_eq!(
            ligne("ancien_nom")["nom_actuel"],
            serde_json::Value::Null,
            "une ligne @nom a rendu un nom actuel"
        );
    }

    /// **Le contrôle négatif**, et il porte sur les deux façons de rendre `null`
    /// à tort.
    ///
    /// 1. Un compte **sans** nom d'usage doit rendre `null`, pas `""` : une
    ///    chaîne vide ferait afficher un nom vide là où il n'y a pas de nom, et
    ///    l'écran montrerait une colonne qui semble remplie.
    /// 2. Une ligne `NomDUsage` qui désigne **bel et bien** quelqu'un doit
    ///    rendre `null` quand même. Sans cette moitié, l'épreuve passerait aussi
    ///    sur une implémentation qui recopie le sujet dans le champ — et on
    ///    croirait tenir « le nom du jour » là où on tiendrait le sujet.
    #[tokio::test]
    async fn un_nom_actuel_absent_se_distingue_d_un_nom_vide() {
        let app = app_avec_droits("u-1=administration; @porte_par_u2=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        // `u-1` existe et n'a aucun profil. `u-2` porte le nom déclaré.
        let u2 = jeton_de(&app, "u-2").await;
        let _ = u2;
        app.users
            .reserver_le_nom(
                &crate::domain::token::UserId("u-2".into()),
                &NomDUsage::lire("porte_par_u2").expect("un nom valide"),
                // Aucun nom précédent : c'est une première réservation.
                None,
            )
            .await
            .expect("réserver le nom");
        app.sync
            .set_profil(
                &crate::domain::token::UserId("u-2".into()),
                &profil_nomme("porte_par_u2"),
            )
            .await
            .expect("poser le profil");

        let corps = corps(app, "/administration/droits", &jeton).await;
        let sujets = corps["sujets"].as_array().expect("un tableau");
        let ligne = |nom: &str| {
            sujets
                .iter()
                .find(|l| l["sujet"] == nom)
                .unwrap_or_else(|| panic!("sujet absent : {nom}"))
        };

        // (1) Un compte réel, sans nom d'usage.
        assert_eq!(ligne("u-1")["designe"], serde_json::json!(true));
        assert_eq!(
            ligne("u-1")["nom_actuel"],
            serde_json::Value::Null,
            "un profil sans nom a rendu autre chose que null"
        );

        // (2) Une ligne @nom qui désigne vraiment quelqu'un — et qui se tait.
        assert_eq!(
            ligne("porte_par_u2")["designe"],
            serde_json::json!(true),
            "le nom réservé n'a pas été reconnu : l'épreuve mesurerait à côté"
        );
        assert_eq!(
            ligne("porte_par_u2")["nom_actuel"],
            serde_json::Value::Null,
            "le sujet a été recopié dans nom_actuel"
        );
    }

    /// Sans jeton, la route d'atelier ne dit **rien** — pas même qu'elle attend
    /// un droit.
    #[tokio::test]
    async fn workshop_refuses_the_unauthenticated() {
        let app = app_avec_droits("u-1=atelier");
        assert_eq!(
            statut(app, "/atelier", None).await,
            StatusCode::UNAUTHORIZED
        );
    }

    /// **L'épreuve qui compte.** Un compte authentifié, et sans le droit.
    ///
    /// Si elle rougissait, tout lecteur connecté lirait le texte non relu de
    /// l'auteur — et la réponse serait un `200` parfaitement normal, que rien
    /// dans les traces ne distinguerait d'un accès légitime.
    #[tokio::test]
    async fn workshop_refuses_an_account_without_the_right() {
        let app = app_avec_droits("quelqu-un-d-autre=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        let vu = statut(app, "/atelier", Some(&jeton)).await;
        assert_eq!(
            vu,
            StatusCode::FORBIDDEN,
            "un compte sans droit a reçu {vu}"
        );
    }

    /// Un registre vide — l'état de tout déploiement non configuré — ne doit pas
    /// ouvrir l'atelier. C'est l'invariant « le défaut est rien », vu depuis la
    /// route plutôt que depuis le registre.
    #[tokio::test]
    async fn deployment_without_rights_does_not_open_workshop() {
        let app = app_avec_droits("");
        let jeton = jeton_de(&app, "u-1").await;
        assert_eq!(
            statut(app, "/atelier", Some(&jeton)).await,
            StatusCode::FORBIDDEN
        );
    }

    /// ## L'ordre des réponses, qu'aucun type n'impose
    ///
    /// Le `503` dit « le corpus n'est pas installé ». Le rendre avant la garde
    /// apprendrait à un inconnu que la route existe et que seul le corpus manque.
    ///
    /// Les trois branches compilent dans n'importe quel ordre : **rien d'autre
    /// que cette épreuve ne tient celui-ci.**
    #[tokio::test]
    async fn le_corpus_absent_ne_s_annonce_qu_a_qui_a_le_droit() {
        let app = app_avec_droits("u-1=atelier");

        // Sans droit, et sans jeton : jamais le 503.
        let sans_droit = jeton_de(&app, "u-2").await;
        for vu in [
            statut(app.clone(), "/atelier", None).await,
            statut(app.clone(), "/atelier", Some(&sans_droit)).await,
        ] {
            assert_ne!(
                vu,
                StatusCode::SERVICE_UNAVAILABLE,
                "l'absence de corpus s'est annoncée avant la garde"
            );
        }

        // Avec le droit : la garde est passée, et le serveur dit ce qu'il n'a pas.
        let avec_droit = jeton_de(&app, "u-1").await;
        assert_eq!(
            statut(app, "/atelier", Some(&avec_droit)).await,
            StatusCode::SERVICE_UNAVAILABLE,
            "le droit était bon et la garde a refusé"
        );
    }

    /// Un backend qui porte un corpus d'atelier.
    fn app_with_workshop(declaration: &str, octets: &[u8]) -> App {
        let mut app = app_avec_droits(declaration);
        app.workshop = Some(std::sync::Arc::new(test_workshop(octets)));
        app
    }

    /// Un backend qui porte les deux canaux d'atelier.
    fn app_avec_deux_canaux(declaration: &str, publie: &[u8], essai: &[u8]) -> App {
        let mut app = app_with_workshop(declaration, publie);
        app.workshop_preview = Some(std::sync::Arc::new(test_workshop(essai)));
        app
    }

    /// Un stockage qui rend un paquet fixe par canal — ce que S3 rendrait.
    struct StockageFixe(
        std::collections::HashMap<
            WorkshopChannel,
            std::sync::Arc<crate::domain::workshop::Workshop>,
        >,
    );

    #[async_trait::async_trait]
    impl crate::domain::ports::WorkshopStore for StockageFixe {
        async fn package(
            &self,
            channel: WorkshopChannel,
        ) -> Option<std::sync::Arc<crate::domain::workshop::Workshop>> {
            self.0.get(&channel).cloned()
        }

        async fn download_url(
            &self,
            channel: WorkshopChannel,
            valid_for: std::time::Duration,
        ) -> Option<String> {
            // Signe **tout** canal, même absent : c'est la route qui doit
            // refuser de pointer un paquet venu du zip, et l'épreuve
            // `le_zip_sert_le_corps…` mesure sa garde, pas celle du stockage.
            Some(format!(
                "https://bucket.test/{channel:?}?expires={}",
                valid_for.as_secs()
            ))
        }
    }

    /// Un backend dont le canal publié vient du stockage, et l'essai du zip.
    fn app_au_stockage(declaration: &str) -> App {
        let mut app = app_avec_deux_canaux(declaration, b"zip-publie", b"zip-essai");
        app.workshop_store = Some(std::sync::Arc::new(StockageFixe(
            std::collections::HashMap::from([(
                WorkshopChannel::Published,
                std::sync::Arc::new(test_workshop(b"s3-publie")),
            )]),
        )));
        app
    }

    /// `GET /atelier` avec un `Accept` et un `If-None-Match` au choix.
    async fn request_workshop(
        app: App,
        jeton: Option<&str>,
        accept: Option<&str>,
        inm: Option<&str>,
    ) -> Response {
        request_workshop_at(app, "/atelier", jeton, accept, inm).await
    }

    async fn request_workshop_at(
        app: App,
        chemin: &str,
        jeton: Option<&str>,
        accept: Option<&str>,
        inm: Option<&str>,
    ) -> Response {
        let mut requete = Request::builder().uri(chemin);
        if let Some(jeton) = jeton {
            requete = requete.header("authorization", format!("Bearer {jeton}"));
        }
        if let Some(accept) = accept {
            requete = requete.header("accept", accept);
        }
        if let Some(inm) = inm {
            requete = requete.header("if-none-match", inm);
        }
        router(app)
            .oneshot(requete.body(Body::empty()).unwrap())
            .await
            .expect("une réponse")
    }

    /// **Qui demande le pointeur reçoit l'adresse, pas les octets** — au-delà
    /// de 6 Mo, les octets ne tiennent plus dans une réponse Lambda. L'adresse
    /// vaut cinq minutes, et l'`etag` est celui des octets servis.
    #[tokio::test]
    async fn le_pointeur_rend_l_adresse_signee() {
        let app = app_au_stockage("u-1=atelier");
        let jeton = jeton_de(&app, "u-1").await;
        let attendu = test_workshop(b"s3-publie").etag();

        let vue = request_workshop(
            app,
            Some(&jeton),
            Some("application/vnd.ont.atelier-pointer+json, application/json;q=0.5"),
            None,
        )
        .await;
        assert_eq!(vue.status(), StatusCode::OK);
        assert_eq!(
            vue.headers()["content-type"],
            LEGACY_WORKSHOP_POINTER_MEDIA_TYPE,
            "une app d'avant #929 reconnaît la réponse à l'ancien nom"
        );
        assert!(
            !vue.headers().contains_key("content-encoding"),
            "le pointeur n'est pas comprimé"
        );
        assert_eq!(vue.headers()["etag"], attendu.as_str());
        assert_eq!(vue.headers()["cache-control"], "no-store");
        let corps = vue
            .into_body()
            .collect()
            .await
            .expect("un corps")
            .to_bytes();
        let pointeur: serde_json::Value = serde_json::from_slice(&corps).expect("du JSON");
        assert_eq!(pointeur["url"], "https://bucket.test/Published?expires=300");
        assert_eq!(pointeur["etag"], attendu.as_str());
    }

    /// **Le pointeur répond dans le nom qu'on lui a demandé** (#929) : le
    /// neuf au neuf, l'ancien à l'ancien, et le neuf quand les deux sont là.
    /// Une app reconnaît la réponse à son `Content-Type` ; lui en rendre un
    /// autre la ferait lire l'adresse comme le paquet.
    #[tokio::test]
    async fn le_pointeur_repond_dans_le_nom_demande() {
        let app = app_au_stockage("u-1=workshop");
        let jeton = jeton_de(&app, "u-1").await;
        let les_deux =
            format!("{LEGACY_WORKSHOP_POINTER_MEDIA_TYPE}, {WORKSHOP_POINTER_MEDIA_TYPE}");
        for (accept, attendu) in [
            (WORKSHOP_POINTER_MEDIA_TYPE, WORKSHOP_POINTER_MEDIA_TYPE),
            (
                LEGACY_WORKSHOP_POINTER_MEDIA_TYPE,
                LEGACY_WORKSHOP_POINTER_MEDIA_TYPE,
            ),
            (les_deux.as_str(), WORKSHOP_POINTER_MEDIA_TYPE),
        ] {
            for chemin in ["/workshop", "/atelier"] {
                let vue =
                    request_workshop_at(app.clone(), chemin, Some(&jeton), Some(accept), None)
                        .await;
                assert_eq!(vue.status(), StatusCode::OK, "{chemin} {accept}");
                assert_eq!(vue.headers()["content-type"], attendu, "{chemin} {accept}");
            }
        }
    }

    /// **Les deux noms de la route servent le même paquet, sous la même
    /// garde** (#929). `/atelier` reste pour les apps installées avant le
    /// renommage ; `/workshop` est celui des suivantes.
    #[tokio::test]
    async fn les_deux_noms_de_route_servent_le_meme_paquet() {
        let app = app_au_stockage("u-1=atelier; u-3=workshop");
        let ancien = jeton_de(&app, "u-1").await;
        let neuf = jeton_de(&app, "u-3").await;
        let etranger = jeton_de(&app, "u-2").await;

        for chemin in ["/workshop", "/atelier"] {
            for jeton in [&ancien, &neuf] {
                assert_eq!(
                    statut_et_corps(app.clone(), chemin, jeton).await,
                    (StatusCode::OK, b"s3-publie".to_vec()),
                    "{chemin}"
                );
            }
            assert_eq!(
                statut(app.clone(), chemin, Some(&etranger)).await,
                StatusCode::FORBIDDEN,
                "{chemin} s'est ouvert sans le droit"
            );
        }

        let (statut_neuf, manifeste_neuf) =
            statut_et_corps(app.clone(), "/workshop/manifest", &ancien).await;
        let (statut_ancien, manifeste_ancien) =
            statut_et_corps(app.clone(), "/atelier/manifeste", &ancien).await;
        assert_eq!(statut_neuf, StatusCode::OK);
        assert_eq!(statut_ancien, StatusCode::OK);
        assert_eq!(manifeste_neuf, manifeste_ancien);
        assert_eq!(
            statut(app, "/workshop/manifest", Some(&etranger)).await,
            StatusCode::FORBIDDEN
        );
    }

    /// **Sans l'en-tête, rien ne change** : les versions d'avant le pointeur
    /// reçoivent les octets, comme hier.
    #[tokio::test]
    async fn sans_l_en_tete_les_octets_partent_comme_avant() {
        let app = app_au_stockage("u-1=atelier");
        let jeton = jeton_de(&app, "u-1").await;
        for accept in [None, Some("application/json"), Some("*/*")] {
            let vue = request_workshop(app.clone(), Some(&jeton), accept, None).await;
            assert_eq!(vue.status(), StatusCode::OK, "{accept:?}");
            assert_eq!(
                vue.headers()["content-type"],
                "application/json",
                "{accept:?}"
            );
            assert_eq!(vue.headers()["content-encoding"], "gzip", "{accept:?}");
            let corps = vue
                .into_body()
                .collect()
                .await
                .expect("un corps")
                .to_bytes();
            assert_eq!(&corps[..], b"s3-publie", "{accept:?}");
        }
    }

    /// Un paquet venu du zip n'a pas d'objet à désigner : même au client qui
    /// demande le pointeur, le corps part.
    #[tokio::test]
    async fn le_zip_sert_le_corps_meme_a_qui_demande_le_pointeur() {
        let app = app_au_stockage("u-1=atelier-essai");
        let jeton = jeton_de(&app, "u-1").await;
        let vue =
            request_workshop(app, Some(&jeton), Some(WORKSHOP_POINTER_MEDIA_TYPE), None).await;
        assert_eq!(vue.status(), StatusCode::OK);
        assert_eq!(vue.headers()["content-type"], "application/json");
        let corps = vue
            .into_body()
            .collect()
            .await
            .expect("un corps")
            .to_bytes();
        assert_eq!(&corps[..], b"zip-essai");
    }

    /// **La garde et le `304` passent avant le pointeur.** Un compte sans droit
    /// n'obtient pas d'adresse ; un client à jour n'en obtient pas non plus.
    #[tokio::test]
    async fn le_pointeur_garde_le_droit_et_le_304() {
        let app = app_au_stockage("u-1=atelier");
        let avec_droit = jeton_de(&app, "u-1").await;
        let sans_droit = jeton_de(&app, "u-2").await;
        let pointeur = Some(WORKSHOP_POINTER_MEDIA_TYPE);

        assert_eq!(
            request_workshop(app.clone(), None, pointeur, None)
                .await
                .status(),
            StatusCode::UNAUTHORIZED
        );
        assert_eq!(
            request_workshop(app.clone(), Some(&sans_droit), pointeur, None)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        let etag = test_workshop(b"s3-publie").etag();
        assert_eq!(
            request_workshop(app, Some(&avec_droit), pointeur, Some(&etag))
                .await
                .status(),
            StatusCode::NOT_MODIFIED
        );
    }

    /// **Le stockage passe avant le zip, canal par canal** (#605). Le publié
    /// vient de S3 ; l'essai, que S3 n'a pas encore, vient du zip. Et le choix
    /// du canal selon le droit ne change pas.
    #[tokio::test]
    async fn le_stockage_passe_avant_le_zip_canal_par_canal() {
        let mut app = app_avec_deux_canaux(
            "u-1=atelier,atelier-essai; u-2=atelier",
            b"zip-publie",
            b"zip-essai",
        );
        app.workshop_store = Some(std::sync::Arc::new(StockageFixe(
            std::collections::HashMap::from([(
                WorkshopChannel::Published,
                std::sync::Arc::new(test_workshop(b"s3-publie")),
            )]),
        )));
        let auteur = jeton_de(&app, "u-1").await;
        let testeur = jeton_de(&app, "u-2").await;
        assert_eq!(
            statut_et_corps(app.clone(), "/atelier", &testeur).await,
            (StatusCode::OK, b"s3-publie".to_vec()),
            "le publié n'est pas venu du stockage"
        );
        assert_eq!(
            statut_et_corps(app, "/atelier", &auteur).await,
            (StatusCode::OK, b"zip-essai".to_vec()),
            "l'essai absent du stockage n'est pas retombé sur le zip"
        );
    }

    async fn statut_et_corps(app: App, chemin: &str, jeton: &str) -> (StatusCode, Vec<u8>) {
        let vue = reponse(app, chemin, Some(jeton), None).await;
        let statut = vue.status();
        let corps = axum::body::to_bytes(vue.into_body(), usize::MAX)
            .await
            .expect("un corps");
        (statut, corps.to_vec())
    }

    /// **Chaque compte reçoit son canal.** L'essai va à qui porte le droit
    /// d'essai, le publié aux autres. Décision de Gloire, 11 décembre 2026.
    #[tokio::test]
    async fn chaque_compte_recoit_son_canal() {
        let app = app_avec_deux_canaux(
            "u-1=atelier,atelier-essai; u-2=atelier",
            b"publie",
            b"essai",
        );
        let auteur = jeton_de(&app, "u-1").await;
        let testeur = jeton_de(&app, "u-2").await;
        assert_eq!(
            statut_et_corps(app.clone(), "/atelier", &auteur).await,
            (StatusCode::OK, b"essai".to_vec()),
            "l'auteur n'a pas reçu l'essai"
        );
        assert_eq!(
            statut_et_corps(app, "/atelier", &testeur).await,
            (StatusCode::OK, b"publie".to_vec()),
            "un testeur a reçu autre chose que le publié"
        );
    }

    /// Sans essai installé, le droit d'essai reçoit le publié : le porter ne
    /// retire rien.
    #[tokio::test]
    async fn sans_essai_le_droit_d_essai_recoit_le_publie() {
        let app = app_with_workshop("u-1=atelier-essai", b"publie");
        let auteur = jeton_de(&app, "u-1").await;
        assert_eq!(
            statut_et_corps(app, "/atelier", &auteur).await,
            (StatusCode::OK, b"publie".to_vec())
        );
    }

    /// **Le manifeste suit le même canal que les octets.** Sinon l'app
    /// comparerait la génération d'un paquet et en téléchargerait un autre.
    /// `test_workshop` inscrit la taille des octets dans le manifeste : deux
    /// paquets de tailles différentes se reconnaissent à elle.
    #[tokio::test]
    async fn le_manifeste_suit_le_canal() {
        let app = app_avec_deux_canaux(
            "u-1=atelier-essai; u-2=atelier",
            b"publie",
            b"un-essai-plus-long",
        );
        let auteur = jeton_de(&app, "u-1").await;
        let testeur = jeton_de(&app, "u-2").await;
        let taille = |corps: Vec<u8>| -> u64 {
            serde_json::from_slice::<serde_json::Value>(&corps).expect("un manifeste")["octets"]
                .as_u64()
                .expect("une taille")
        };
        let (s1, m1) = statut_et_corps(app.clone(), "/atelier/manifeste", &auteur).await;
        let (s2, m2) = statut_et_corps(app, "/atelier/manifeste", &testeur).await;
        assert_eq!((s1, s2), (StatusCode::OK, StatusCode::OK));
        assert_eq!(
            taille(m1),
            b"un-essai-plus-long".len() as u64,
            "le manifeste de l'essai"
        );
        assert_eq!(taille(m2), b"publie".len() as u64, "le manifeste du publié");
    }

    /// Un `Workshop` monté à la main, sans passer par le disque.
    ///
    /// L'épreuve porte sur **les routes** — l'ordre des réponses, l'`ETag`, les
    /// en-têtes. Faire un vrai dossier à chaque cas mesurerait le chargement,
    /// qui a ses propres épreuves dans `domain/atelier.rs`.
    fn test_workshop(octets: &[u8]) -> crate::domain::workshop::Workshop {
        use sha2::{Digest, Sha256};
        let empreinte = Sha256::new()
            .chain_update(octets)
            .finalize()
            .iter()
            .map(|o| format!("{o:02x}"))
            .collect::<String>();
        crate::domain::workshop::Workshop {
            octets: octets.to_vec(),
            manifeste: crate::domain::workshop::Manifeste {
                genere: "2026-12-09T11:55:00Z".into(),
                unites: 225,
                empreinte,
                octets: octets.len(),
            },
        }
    }

    async fn reponse(app: App, chemin: &str, jeton: Option<&str>, inm: Option<&str>) -> Response {
        let mut requete = Request::builder().uri(chemin);
        if let Some(jeton) = jeton {
            requete = requete.header("authorization", format!("Bearer {jeton}"));
        }
        if let Some(inm) = inm {
            requete = requete.header("if-none-match", inm);
        }
        router(app)
            .oneshot(requete.body(Body::empty()).unwrap())
            .await
            .expect("une réponse")
    }

    /// Avec le droit et un corpus, les octets partent — gzippés et étiquetés.
    #[tokio::test]
    async fn workshop_serves_its_bytes_to_the_right_holder() {
        let app = app_with_workshop("u-1=atelier", b"des-octets-gzippes");
        let jeton = jeton_de(&app, "u-1").await;

        let vue = reponse(app, "/atelier", Some(&jeton), None).await;
        assert_eq!(vue.status(), StatusCode::OK);
        assert_eq!(vue.headers()["content-encoding"], "gzip");
        assert_eq!(vue.headers()["content-type"], "application/json");
        assert!(
            vue.headers().contains_key("etag"),
            "pas d'ETag — pas de 304 possible"
        );

        let corps = axum::body::to_bytes(vue.into_body(), usize::MAX)
            .await
            .expect("un corps");
        assert_eq!(&corps[..], b"des-octets-gzippes");
    }

    /// **Le corpus présent ne change rien pour qui n'a pas le droit.**
    ///
    /// L'épreuve qui compte le plus de ce fichier : la garde de `#411` était
    /// éprouvée sur une route qui n'avait rien à servir. Maintenant qu'elle a
    /// 2,7 Mo derrière elle, il faut remesurer — une garde qui tenait sur le
    /// vide n'a pas prouvé qu'elle tient sur le plein.
    #[tokio::test]
    async fn present_workshop_stays_closed_without_the_right() {
        let app = app_with_workshop("quelqu-un-d-autre=atelier", b"des-octets-gzippes");
        let sans_droit = jeton_de(&app, "u-1").await;

        assert_eq!(
            reponse(app.clone(), "/atelier", Some(&sans_droit), None)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
        assert_eq!(
            reponse(app.clone(), "/atelier", None, None).await.status(),
            StatusCode::UNAUTHORIZED
        );
        assert_eq!(
            reponse(app, "/atelier/manifeste", Some(&sans_droit), None)
                .await
                .status(),
            StatusCode::FORBIDDEN
        );
    }

    /// **`304` plutôt que 2,7 Mo.**
    ///
    /// L'app demande l'atelier à chaque lancement pour savoir s'il a changé.
    /// Sans cette branche, elle retéléchargerait le même corpus chaque fois —
    /// sur réseau mobile, pour rien, et sans que rien ne paraisse cassé.
    #[tokio::test]
    async fn un_etag_connu_rend_304_et_aucun_octet() {
        let app = app_with_workshop("u-1=atelier", b"des-octets-gzippes");
        let jeton = jeton_de(&app, "u-1").await;

        let etag = reponse(app.clone(), "/atelier", Some(&jeton), None)
            .await
            .headers()["etag"]
            .to_str()
            .expect("un ETag lisible")
            .to_owned();

        let vue = reponse(app, "/atelier", Some(&jeton), Some(&etag)).await;
        assert_eq!(vue.status(), StatusCode::NOT_MODIFIED);

        let corps = axum::body::to_bytes(vue.into_body(), usize::MAX)
            .await
            .expect("un corps");
        assert!(
            corps.is_empty(),
            "un 304 a transporté {} octets",
            corps.len()
        );
    }

    /// Et un `ETag` étranger rend bien les octets.
    ///
    /// Sans cette épreuve, un `deja_vu` qui rendrait toujours `true` passerait :
    /// l'app recevrait `304` pour toujours et n'aurait **jamais** le corpus,
    /// sans aucune erreur visible.
    #[tokio::test]
    async fn un_etag_etranger_rend_bien_les_octets() {
        let app = app_with_workshop("u-1=atelier", b"des-octets-gzippes");
        let jeton = jeton_de(&app, "u-1").await;

        let vue = reponse(app, "/atelier", Some(&jeton), Some("\"d-un-autre-corpus\"")).await;
        assert_eq!(vue.status(), StatusCode::OK);
    }

    /// Le manifeste dit ce qu'il faut pour le bandeau, sans les octets.
    #[tokio::test]
    async fn le_manifeste_dit_la_date_et_le_compte() {
        let app = app_with_workshop("u-1=atelier", b"des-octets-gzippes");
        let jeton = jeton_de(&app, "u-1").await;

        let vu = corps(app, "/atelier/manifeste", &jeton).await;
        assert_eq!(vu["unites"], 225);
        assert_eq!(vu["genere"], "2026-12-09T11:55:00Z");
        assert_eq!(vu["octets"], b"des-octets-gzippes".len());
        assert!(
            vu["empreinte"].as_str().is_some_and(|e| e.len() == 64),
            "l'empreinte n'est pas un SHA-256 hexadécimal : {:?}",
            vu["empreinte"]
        );
    }

    /// **Le `503` vient après la garde, même maintenant qu'un corpus existe.**
    ///
    /// Déjà éprouvé dans #411 sur une route vide. Remesuré ici parce que la
    /// route a changé : elle a désormais deux branches d'absence — le droit, et
    /// le corpus — et rien dans le type de retour n'en impose l'ordre.
    #[tokio::test]
    async fn sans_corpus_le_503_reste_derriere_la_garde() {
        let app = app_avec_droits("u-1=atelier"); // sans atelier
        let avec_droit = jeton_de(&app, "u-1").await;
        let sans_droit = jeton_de(&app, "u-2").await;

        for (jeton, attendu) in [
            (None, StatusCode::UNAUTHORIZED),
            (Some(sans_droit.as_str()), StatusCode::FORBIDDEN),
            (Some(avec_droit.as_str()), StatusCode::SERVICE_UNAVAILABLE),
        ] {
            for chemin in ["/atelier", "/atelier/manifeste"] {
                assert_eq!(
                    reponse(app.clone(), chemin, jeton, None).await.status(),
                    attendu,
                    "{chemin} avec jeton {jeton:?}"
                );
            }
        }
    }

    /// Un backend dont les trois fournisseurs rendent trois identités.
    ///
    /// **Nécessaire, et le piège m'a repris une seconde fois.** `app_offrant`
    /// monte `FakeProvider`, qui rend une identité **fixe** quel que soit le
    /// fournisseur demandé : deux liaisons successives portent alors la même
    /// identité, la seconde rend `DejaAuMien`, et la liste n'a qu'un nom.
    ///
    /// `FakeProviders` existe depuis PRO-178 pour exactement cette raison, et
    /// sa documentation le dit. Je l'ai réécrit sans le relire.
    fn app_multi_droits(declaration: &str) -> App {
        let mut app = app_avec_droits(declaration);
        app.identity = std::sync::Arc::new(crate::application::tests::FakeProviders);
        app
    }

    /// Les fournisseurs rattachés, pour l'écran des comptes liés.
    #[tokio::test]
    async fn les_identites_se_listent_par_fournisseur() {
        let app = app_multi_droits("");
        let jeton = jeton_de(&app, "u-1").await;

        // **Un compte porte l'identité par laquelle il s'est inscrit.**
        //
        // Cette ligne relevait une liste **vide**, et c'était l'état réel tant
        // que seul `link_identity` posait un miroir : l'identité d'inscription
        // n'y figurait pas.
        //
        // Mesuré chez l'auteur le 9 décembre 2026 : zéro miroir, et l'écran
        // « Comptes liés » affichant « Lier » devant le fournisseur par lequel
        // il venait d'ouvrir sa session.
        //
        // > ==Une épreuve qui fixe l'état observé fixe aussi le défaut qu'il
        // > contient.== Celle-ci gardait un écran vierge comme s'il était la
        // > réponse juste.
        let vu = corps(app.clone(), "/identites", &jeton).await;
        let liste = vu["identites"].as_array().expect("une liste");
        assert_eq!(
            liste.len(),
            1,
            "l'identité d'inscription manque : {liste:?}"
        );

        // Après deux liaisons, les deux fournisseurs y sont — triés, pour que
        // la réponse soit comparable d'un appel à l'autre.
        for provider in [Provider::Apple, Provider::Google] {
            app.lier_une_identite(
                &crate::domain::token::UserId("u-1".into()),
                provider,
                Origine::App,
                "code",
                "ont://r",
                None,
            )
            .await
            .expect("la liaison");
        }
        let vu = corps(app, "/identites", &jeton).await;
        assert_eq!(vu["identites"], serde_json::json!(["apple", "google"]));
    }

    /// **La liste ne rend jamais les sujets.**
    ///
    /// Le `sub` d'Apple ou de Google n'a aucun usage côté client, et c'est une
    /// donnée d'identité : la rendre l'exposerait à qui lit le trafic d'une
    /// app, pour rien. Et la forme de la clé — `IDP#apple#001234.abcd` — est
    /// une affaire de stockage ; la rendre telle quelle ferait du schéma
    /// DynamoDB un contrat d'API.
    #[tokio::test]
    async fn les_identites_ne_rendent_ni_sujet_ni_cle_de_stockage() {
        let app = app_multi_droits("");
        let jeton = jeton_de(&app, "u-1").await;
        app.lier_une_identite(
            &crate::domain::token::UserId("u-1".into()),
            Provider::Apple,
            Origine::App,
            "code",
            "ont://r",
            None,
        )
        .await
        .expect("la liaison");

        let texte = corps(app, "/identites", &jeton).await.to_string();
        assert!(
            !texte.contains("IDP#"),
            "la clé de stockage a fuité : {texte}"
        );
        assert!(!texte.contains("sujet-chez-"), "le sujet a fuité : {texte}");
        assert!(texte.contains("apple"), "{texte}");
    }

    #[tokio::test]
    async fn les_identites_demandent_un_jeton() {
        let app = app_avec_droits("");
        assert_eq!(
            statut(app, "/identites", None).await,
            StatusCode::UNAUTHORIZED
        );
    }

    #[tokio::test]
    async fn la_liste_des_droits_demande_un_jeton() {
        let app = app_avec_droits("u-1=atelier");
        assert_eq!(statut(app, "/droits", None).await, StatusCode::UNAUTHORIZED);
    }

    /// **Un compte sans droit reçoit `200` et une liste vide**, pas `403`.
    ///
    /// Un `403` serait un refus de répondre, et l'app ne saurait pas distinguer
    /// « aucun droit » de « serveur trop ancien pour connaître la route ».
    #[tokio::test]
    async fn un_compte_sans_droit_recoit_une_liste_vide() {
        let app = app_avec_droits("quelqu-un-d-autre=atelier");
        let jeton = jeton_de(&app, "u-1").await;

        assert_eq!(
            statut(app.clone(), "/droits", Some(&jeton)).await,
            StatusCode::OK
        );
        let vu = corps(app, "/droits", &jeton).await;
        assert_eq!(vu["droits"].as_array().expect("un tableau").len(), 0);
    }

    #[tokio::test]
    async fn la_liste_nomme_le_droit_accorde() {
        let app = app_avec_droits("u-1=atelier");
        let jeton = jeton_de(&app, "u-1").await;
        let vu = corps(app, "/droits", &jeton).await;
        assert_eq!(vu["droits"], serde_json::json!(["atelier"]));
    }

    /// ## Sans ceci, le mécanisme serait inutilisable
    ///
    /// `ONT_DROITS` désigne un compte par son identifiant interne — un UUID
    /// engendré par `UserId::new()`, et non le `sub` du fournisseur. **Rien
    /// d'autre ne le rend lisible à son propriétaire** : l'auteur ne pourrait
    /// pas s'accorder un droit sur un identifiant qu'il n'a aucun moyen de lire.
    #[tokio::test]
    async fn la_liste_rend_l_identifiant_du_compte() {
        let app = app_avec_droits("");
        let jeton = jeton_de(&app, "u-1").await;
        let vu = corps(app, "/droits", &jeton).await;
        assert_eq!(
            vu["compte"], "u-1",
            "le compte ne peut pas lire son propre identifiant"
        );
    }

    /// **Un jeton survit à son compte, et c'est le défaut qu'on ferme.**
    ///
    /// Un JWT ne se révoque pas : signé, il vaut une heure. Le lecteur demande
    /// `DELETE /me`, reçoit `204`, et son jeton continue d'ouvrir `PUT /sync`
    /// pendant cinquante-neuf minutes — il peut donc réécrire ce qu'il vient de
    /// faire effacer.
    ///
    /// Et ce n'est pas un scénario d'attaquant : c'est l'app qui pousse sa file
    /// locale sans savoir que le compte n'est plus.
    #[tokio::test]
    async fn un_jeton_ne_survit_pas_a_l_effacement_de_son_compte() {
        let app = app_offrant(BTreeSet::from([Capacite::Synchronisation]));
        // `jeton_de` pose la ligne de compte avec le jeton : sans elle, la
        // route refuserait **avant** l'effacement, et l'épreuve passerait au
        // vert sur un `401` qui ne dit rien de ce qu'elle mesure.
        let jeton = jeton_de(&app, "u-1").await;

        // Avant l'effacement, la route répond.
        assert_ne!(
            statut_de_sync(app.clone(), &jeton).await,
            StatusCode::UNAUTHORIZED
        );

        app.erase(&crate::domain::token::UserId("u-1".into()))
            .await
            .expect("l'effacement");

        // Après, le **même** jeton — toujours bien signé, toujours dans sa
        // fenêtre d'une heure — n'ouvre plus rien.
        assert_eq!(statut_de_sync(app, &jeton).await, StatusCode::UNAUTHORIZED);
    }

    /// **`DELETE` reste idempotent**, et c'est pour ça que cette route ne
    /// vérifie que la signature. Un second appel n'a rien à effacer et ne doit
    /// pas se plaindre : répondre `401` à une opération qui a réussi serait
    /// mentir sur son résultat.
    #[tokio::test]
    async fn effacer_deux_fois_ne_se_plaint_pas() {
        let app = app_offrant(BTreeSet::from([Capacite::Synchronisation]));
        let jeton = app
            .tokens
            .issue(
                &crate::domain::token::UserId("u-2".into()),
                time::OffsetDateTime::now_utc(),
            )
            .expect("un jeton d'accès");

        for _ in 0..2 {
            let reponse = router(app.clone())
                .oneshot(
                    Request::builder()
                        .method("DELETE")
                        .uri("/me")
                        .header("authorization", format!("Bearer {jeton}"))
                        .body(Body::empty())
                        .unwrap(),
                )
                .await
                .unwrap();
            assert_eq!(reponse.status(), StatusCode::NO_CONTENT);
        }
    }

    async fn statut_de_sync(app: App, jeton: &str) -> StatusCode {
        router(app)
            .oneshot(
                Request::builder()
                    .uri("/sync")
                    .header("authorization", format!("Bearer {jeton}"))
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap()
            .status()
    }

    /// La route ne demande pas de session : l'app doit pouvoir demander
    /// **avant** de savoir si la connexion est possible.
    #[tokio::test]
    async fn la_route_repond_sans_authentification() {
        let reponse = router(app_offrant(BTreeSet::new()))
            .oneshot(
                Request::builder()
                    .uri("/capacites")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();

        assert_eq!(reponse.status(), StatusCode::OK);
    }
    // ─────────────────────────────────────────────────────────────────────────
    // Gérer les droits depuis les apps
    // ─────────────────────────────────────────────────────────────────────────

    mod gerer_les_droits {
        use super::*;
        use crate::application::tests::FakeDroits;
        use std::sync::Arc;

        const ADMIN: &str = "11111111-1111-4111-8111-111111111111";
        const LECTEUR: &str = "22222222-2222-4222-8222-222222222222";

        /// Un backend dont le socle fait d'`ADMIN` l'administrateur, avec un
        /// stockage des accords en mémoire qu'on peut relire après coup.
        fn app_gerante() -> (App, Arc<FakeDroits>) {
            let mut app = app_avec_droits(&format!("{ADMIN}=administration"));
            let droits = Arc::new(FakeDroits::default());
            app.accordes = Some(droits.clone());
            (app, droits)
        }

        async fn mettre(
            app: App,
            jeton: &str,
            json: serde_json::Value,
        ) -> (StatusCode, serde_json::Value) {
            let reponse = router(app)
                .oneshot(
                    Request::builder()
                        .method("PUT")
                        .uri("/administration/droits")
                        .header("authorization", format!("Bearer {jeton}"))
                        .header("content-type", "application/json")
                        .body(Body::from(json.to_string()))
                        .unwrap(),
                )
                .await
                .expect("une réponse");
            let statut = reponse.status();
            let octets = axum::body::to_bytes(reponse.into_body(), usize::MAX)
                .await
                .expect("un corps");
            (
                statut,
                serde_json::from_slice(&octets).unwrap_or(serde_json::Value::Null),
            )
        }

        /// **La garde d'abord** : sans le droit, rien n'est écrit — pas même
        /// une ligne de journal.
        #[tokio::test]
        async fn sans_le_droit_l_ecriture_est_refusee_et_rien_n_est_ecrit() {
            let (app, droits) = app_gerante();
            let jeton = jeton_de(&app, LECTEUR).await;
            let (statut, _) = mettre(
                app,
                &jeton,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["administration"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::FORBIDDEN);
            assert!(droits.lignes.lock().unwrap().is_empty());
            assert!(droits.journal.lock().unwrap().is_empty());
        }

        #[tokio::test]
        async fn un_droit_accorde_se_voit_dans_les_droits_du_sujet() {
            let (app, _) = app_gerante();
            let jeton_admin = jeton_de(&app, ADMIN).await;
            let jeton_lecteur = jeton_de(&app, LECTEUR).await;

            let (statut, corps_rendu) = mettre(
                app.clone(),
                &jeton_admin,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["atelier"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::OK, "{corps_rendu}");
            assert_eq!(corps_rendu["accordes"], serde_json::json!(["atelier"]));

            let vus = corps(app, "/droits", &jeton_lecteur).await;
            assert_eq!(vus["droits"], serde_json::json!(["atelier"]));
        }

        /// **Le nom neuf s'accorde, l'ancien se rend** (#929). Un écran à jour
        /// peut envoyer `workshop` ; ce qui sort reste `atelier`, la clé que
        /// les apps installées savent lire.
        #[tokio::test]
        async fn le_nom_neuf_s_accorde_et_l_ancien_se_rend() {
            let (app, droits) = app_gerante();
            let jeton_admin = jeton_de(&app, ADMIN).await;
            let jeton_lecteur = jeton_de(&app, LECTEUR).await;

            let (statut, corps_rendu) = mettre(
                app.clone(),
                &jeton_admin,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["workshop", "workshop-preview"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::OK, "{corps_rendu}");
            assert_eq!(
                corps_rendu["accordes"],
                serde_json::json!(["atelier", "atelier-essai"])
            );
            assert_eq!(droits.journal.lock().unwrap().len(), 1);

            let vus = corps(app.clone(), "/droits", &jeton_lecteur).await;
            assert_eq!(
                vus["droits"],
                serde_json::json!(["atelier", "atelier-essai"])
            );
            // 503 et non 403 : la garde est passée, seul le paquet manque à ce banc.
            assert_eq!(
                super::statut(app, "/workshop", Some(&jeton_lecteur)).await,
                StatusCode::SERVICE_UNAVAILABLE
            );
        }

        /// Un administrateur **accordé** passe la garde à son tour : la garde
        /// lit le registre effectif, pas le seul socle.
        #[tokio::test]
        async fn un_administrateur_accorde_peut_administrer() {
            let (app, _) = app_gerante();
            let jeton_admin = jeton_de(&app, ADMIN).await;
            let jeton_lecteur = jeton_de(&app, LECTEUR).await;

            let (statut, _) = mettre(
                app.clone(),
                &jeton_admin,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["administration"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::OK);

            let (statut, _) = mettre(
                app,
                &jeton_lecteur,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["administration", "atelier"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::OK);
        }

        /// Une clé inconnue au milieu de clés valides : **rien** n'est posé.
        #[tokio::test]
        async fn un_droit_inconnu_refuse_toute_la_demande() {
            let (app, droits) = app_gerante();
            let jeton = jeton_de(&app, ADMIN).await;
            let (statut, _) = mettre(
                app,
                &jeton,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["atelier", "ateliers"] }),
            )
            .await;
            assert_eq!(statut, StatusCode::UNPROCESSABLE_ENTITY);
            assert!(droits.lignes.lock().unwrap().is_empty());
        }

        #[tokio::test]
        async fn un_sujet_mal_forme_est_refuse() {
            let (app, droits) = app_gerante();
            let jeton = jeton_de(&app, ADMIN).await;
            for sujet in ["gloiiire_", "@g", "edcd7cb1"] {
                let (statut, _) = mettre(
                    app.clone(),
                    &jeton,
                    serde_json::json!({ "sujet": sujet, "droits": ["atelier"] }),
                )
                .await;
                assert_eq!(
                    statut,
                    StatusCode::UNPROCESSABLE_ENTITY,
                    "sujet « {sujet} »"
                );
            }
            assert!(droits.lignes.lock().unwrap().is_empty());
        }

        /// **On ne s'enferme pas dehors** : vider les accords de l'admin du
        /// socle ne lui retire rien, et la réponse le dit.
        #[tokio::test]
        async fn le_socle_survit_a_un_retrait() {
            let (app, _) = app_gerante();
            let jeton = jeton_de(&app, ADMIN).await;
            let (statut, rendu) = mettre(
                app.clone(),
                &jeton,
                serde_json::json!({ "sujet": ADMIN, "droits": [] }),
            )
            .await;
            assert_eq!(statut, StatusCode::OK);
            assert_eq!(rendu["socle"], serde_json::json!(["administration"]));
            // Et il administre toujours.
            assert_eq!(
                statut_de(app, "/administration/droits", &jeton).await,
                StatusCode::OK
            );
        }

        /// Le registre dit **d'où** vient chaque droit — ce qu'un écran peut
        /// retirer, et ce qu'il ne peut pas.
        #[tokio::test]
        async fn le_registre_distingue_socle_et_accords() {
            let (app, _) = app_gerante();
            let jeton = jeton_de(&app, ADMIN).await;
            mettre(
                app.clone(),
                &jeton,
                serde_json::json!({ "sujet": ADMIN, "droits": ["atelier"] }),
            )
            .await;

            let registre = corps(app, "/administration/droits", &jeton).await;
            let ligne = registre["sujets"]
                .as_array()
                .unwrap()
                .iter()
                .find(|l| l["sujet"] == ADMIN)
                .expect("la ligne de l'admin");
            assert_eq!(ligne["socle"], serde_json::json!(["administration"]));
            assert_eq!(ligne["accordes"], serde_json::json!(["atelier"]));
            assert_eq!(
                ligne["droits"],
                serde_json::json!(["atelier", "administration"])
            );
        }

        #[tokio::test]
        async fn le_journal_est_garde_et_retrace() {
            let (app, _) = app_gerante();
            let jeton_admin = jeton_de(&app, ADMIN).await;
            let jeton_lecteur = jeton_de(&app, LECTEUR).await;

            assert_eq!(
                statut_de(app.clone(), "/administration/journal", &jeton_lecteur).await,
                StatusCode::FORBIDDEN
            );

            mettre(
                app.clone(),
                &jeton_admin,
                serde_json::json!({ "sujet": LECTEUR, "droits": ["atelier"] }),
            )
            .await;
            let journal = corps(app, "/administration/journal", &jeton_admin).await;
            let entree = &journal["entrees"][0];
            assert_eq!(entree["sujet"], LECTEUR);
            assert_eq!(entree["par"], ADMIN);
            assert_eq!(entree["avant"], serde_json::json!([]));
            assert_eq!(entree["apres"], serde_json::json!(["atelier"]));
        }

        async fn statut_de(app: App, chemin: &str, jeton: &str) -> StatusCode {
            statut(app, chemin, Some(jeton)).await
        }
    }
}
