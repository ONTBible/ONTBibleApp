//! Les paquets de l'atelier, lus dans S3 (#605).
//!
//! # Une clé par canal, du nom de sa branche
//!
//! ```text
//! lambda-atelier/atelier.json.gz          le canal publié — les testeurs
//! lambda-atelier-essai/atelier.json.gz    le canal essai — l'auteur
//! ```
//!
//! Le préfixe est le nom de la branche du dépôt privé dont le paquet est tiré.
//! Ce qu'un canal sert est la pointe d'une branche, et la clé le dit.
//!
//! # Les octets et leur manifeste voyagent ensemble
//!
//! `genere` et `unites` sont des **métadonnées de l'objet** (`x-amz-meta-…`),
//! et non un second objet. Une seule lecture rend donc les octets et ce qui les
//! décrit, dans la même version. Deux objets publiés l'un après l'autre
//! laisseraient une fenêtre où l'on servirait les octets neufs sous l'ancien
//! manifeste.
//!
//! # Relire sans retélécharger
//!
//! Chaque canal est gardé en mémoire avec l'ETag de son objet. Au plus une fois
//! par [`REVALIDATE_AFTER`], un `HeadObject` demande si l'objet a changé ; s'il a
//! changé, un `GetObject` le recharge. **Une erreur de S3 garde le paquet déjà
//! servi** : une panne passagère ne retire rien à personne.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::{Duration, Instant};

use async_trait::async_trait;
use tokio::sync::Mutex;

use crate::domain::atelier::{Atelier, WorkshopChannel};
use crate::domain::ports::WorkshopStore;

/// Combien de temps un canal est servi sans demander à S3 s'il a changé.
///
/// Une minute : une publication atteint toutes les instances en moins de temps
/// qu'il n'en faut pour rouvrir l'app, et un `HeadObject` par minute et par
/// instance ne coûte rien.
pub const REVALIDATE_AFTER: Duration = Duration::from_secs(60);

/// Combien de temps on attend S3 avant de servir le paquet qu'on a déjà.
///
/// La relecture d'un canal tient son verrou pendant l'appel : sans délai, un S3
/// lent **mais pas en erreur** ferait attendre les requêtes jusqu'à la coupure
/// de la Lambda, à 15 s — des `502` au lieu du cache. Deux secondes pour savoir
/// si l'objet a changé ; trois pour le télécharger (2,7 Mo depuis la même
/// région prennent quelques centaines de millisecondes).
///
/// Le pire cas tient sous la coupure : l'essai (2 + 3 s), puis le repli sur le
/// publié (2 + 3 s), soit 10 s, avec la marge du registre des droits.
pub const HEAD_TIMEOUT: Duration = Duration::from_secs(2);
pub const GET_TIMEOUT: Duration = Duration::from_secs(3);

/// La clé de l'objet d'un canal, préfixée du nom de sa branche.
pub fn object_key(channel: WorkshopChannel) -> &'static str {
    match channel {
        WorkshopChannel::Published => "lambda-atelier/atelier.json.gz",
        WorkshopChannel::Preview => "lambda-atelier-essai/atelier.json.gz",
    }
}

/// Un objet lu : ses octets, son ETag et ses métadonnées.
#[derive(Clone)]
pub struct StoredObject {
    pub bytes: Vec<u8>,
    pub etag: String,
    pub metadata: HashMap<String, String>,
}

/// Ce qu'on demande à S3, et rien d'autre — de quoi éprouver le cache sans
/// réseau.
#[async_trait]
pub trait ObjectSource: Send + Sync {
    /// L'ETag de l'objet, ou `None` s'il n'existe pas.
    async fn etag(&self, key: &str) -> Result<Option<String>, String>;
    /// L'objet entier, ou `None` s'il n'existe pas.
    async fn get(&self, key: &str) -> Result<Option<StoredObject>, String>;
}

struct Entry {
    package: Option<Arc<Atelier>>,
    etag: Option<String>,
    checked_at: Option<Instant>,
}

/// Un paquet par canal, gardé en mémoire et relu quand son objet change.
pub struct CachedWorkshopStore<S> {
    source: S,
    revalidate_after: Duration,
    entries: Mutex<HashMap<WorkshopChannel, Entry>>,
}

impl<S: ObjectSource> CachedWorkshopStore<S> {
    pub fn new(source: S, revalidate_after: Duration) -> Self {
        Self {
            source,
            revalidate_after,
            entries: Mutex::new(HashMap::new()),
        }
    }
}

#[async_trait]
impl<S: ObjectSource> WorkshopStore for CachedWorkshopStore<S> {
    async fn package(&self, channel: WorkshopChannel) -> Option<Arc<Atelier>> {
        let key = object_key(channel);
        let mut entries = self.entries.lock().await;
        let entry = entries.entry(channel).or_insert(Entry {
            package: None,
            etag: None,
            checked_at: None,
        });

        if let Some(checked_at) = entry.checked_at {
            if checked_at.elapsed() < self.revalidate_after {
                return entry.package.clone();
            }
        }
        entry.checked_at = Some(Instant::now());

        match self.source.etag(key).await {
            Ok(None) => {
                entry.package = None;
                entry.etag = None;
            }
            Ok(Some(etag)) if entry.etag.as_deref() == Some(etag.as_str()) => {}
            Ok(Some(_)) => match self.source.get(key).await {
                Ok(Some(object)) => match package_from(object.bytes, &object.metadata) {
                    Some(atelier) => {
                        entry.package = Some(Arc::new(atelier));
                        entry.etag = Some(object.etag);
                    }
                    None => {
                        // Son ETag est retenu, pour ne pas le retélécharger
                        // chaque minute : il ne redeviendra lisible qu'en
                        // changeant.
                        entry.etag = Some(object.etag);
                        tracing::error!(
                            key,
                            "paquet d'atelier illisible dans S3 — le précédent reste servi"
                        );
                    }
                },
                Ok(None) => {
                    entry.package = None;
                    entry.etag = None;
                }
                Err(error) => tracing::error!(
                    key,
                    %error,
                    "lecture S3 de l'atelier en échec — le précédent reste servi"
                ),
            },
            Err(error) => tracing::error!(
                key,
                %error,
                "S3 injoignable pour l'atelier — le précédent reste servi"
            ),
        }
        entry.package.clone()
    }
}

/// Un paquet à partir d'un objet : `unites` est exigé, `genere` peut être vide
/// — « vide plutôt que fausse », la règle du manifeste.
fn package_from(bytes: Vec<u8>, metadata: &HashMap<String, String>) -> Option<Atelier> {
    let unites = metadata.get("unites")?.trim().parse().ok()?;
    let genere = metadata.get("genere").cloned().unwrap_or_default();
    Atelier::from_parts(bytes, genere, unites)
}

/// L'implémentation réelle : un bucket S3.
pub struct S3Objects {
    client: aws_sdk_s3::Client,
    bucket: String,
}

impl S3Objects {
    pub fn new(client: aws_sdk_s3::Client, bucket: String) -> Self {
        Self { client, bucket }
    }
}

#[async_trait]
impl ObjectSource for S3Objects {
    async fn etag(&self, key: &str) -> Result<Option<String>, String> {
        let head = self
            .client
            .head_object()
            .bucket(&self.bucket)
            .key(key)
            .send();
        let Ok(head) = tokio::time::timeout(HEAD_TIMEOUT, head).await else {
            return Err(format!("pas de réponse de S3 en {HEAD_TIMEOUT:?}"));
        };
        match head {
            Ok(head) => Ok(head.e_tag().map(str::to_owned)),
            Err(error) => {
                if error.as_service_error().is_some_and(|e| e.is_not_found()) {
                    return Ok(None);
                }
                Err(aws_sdk_s3::error::DisplayErrorContext(&error).to_string())
            }
        }
    }

    async fn get(&self, key: &str) -> Result<Option<StoredObject>, String> {
        // Le délai couvre la réponse **et** le corps : un en-tête reçu à temps
        // suivi d'un corps qui traîne ferait attendre tout autant.
        let read = async {
            let object = self
                .client
                .get_object()
                .bucket(&self.bucket)
                .key(key)
                .send()
                .await;
            match object {
                Ok(object) => {
                    let etag = object.e_tag().unwrap_or_default().to_owned();
                    let metadata = object.metadata().cloned().unwrap_or_default();
                    let bytes = object
                        .body
                        .collect()
                        .await
                        .map_err(|error| error.to_string())?
                        .into_bytes();
                    Ok(Some(StoredObject {
                        bytes: Vec::from(bytes),
                        etag,
                        metadata,
                    }))
                }
                Err(error) => {
                    if error.as_service_error().is_some_and(|e| e.is_no_such_key()) {
                        return Ok(None);
                    }
                    Err(aws_sdk_s3::error::DisplayErrorContext(&error).to_string())
                }
            }
        };
        tokio::time::timeout(GET_TIMEOUT, read)
            .await
            .unwrap_or_else(|_| Err(format!("objet non reçu de S3 en {GET_TIMEOUT:?}")))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Mutex as StdMutex;

    /// Un bucket en mémoire, qui compte ce qu'on lui demande.
    #[derive(Default)]
    struct FakeBucket {
        objects: StdMutex<HashMap<String, StoredObject>>,
        failing: StdMutex<bool>,
        heads: AtomicUsize,
        gets: AtomicUsize,
    }

    impl FakeBucket {
        fn put(&self, key: &str, bytes: &[u8], etag: &str, unites: Option<&str>) {
            let mut metadata = HashMap::new();
            if let Some(unites) = unites {
                metadata.insert("unites".to_owned(), unites.to_owned());
            }
            metadata.insert("genere".to_owned(), "2026-12-11T03:00:00Z".to_owned());
            self.objects.lock().expect("verrou").insert(
                key.to_owned(),
                StoredObject {
                    bytes: bytes.to_vec(),
                    etag: etag.to_owned(),
                    metadata,
                },
            );
        }

        fn remove(&self, key: &str) {
            self.objects.lock().expect("verrou").remove(key);
        }

        fn fail(&self, failing: bool) {
            *self.failing.lock().expect("verrou") = failing;
        }
    }

    #[async_trait]
    impl ObjectSource for Arc<FakeBucket> {
        async fn etag(&self, key: &str) -> Result<Option<String>, String> {
            self.heads.fetch_add(1, Ordering::SeqCst);
            if *self.failing.lock().expect("verrou") {
                return Err("panne simulée".to_owned());
            }
            Ok(self
                .objects
                .lock()
                .expect("verrou")
                .get(key)
                .map(|object| object.etag.clone()))
        }

        async fn get(&self, key: &str) -> Result<Option<StoredObject>, String> {
            self.gets.fetch_add(1, Ordering::SeqCst);
            if *self.failing.lock().expect("verrou") {
                return Err("panne simulée".to_owned());
            }
            Ok(self.objects.lock().expect("verrou").get(key).cloned())
        }
    }

    fn store(
        bucket: &Arc<FakeBucket>,
        revalidate_after: Duration,
    ) -> CachedWorkshopStore<Arc<FakeBucket>> {
        CachedWorkshopStore::new(bucket.clone(), revalidate_after)
    }

    const PUBLISHED: &str = "lambda-atelier/atelier.json.gz";

    /// **Les clés portent le nom des branches.** C'est le contrat avec le dépôt
    /// privé et avec le script de publication : le changer ici seul ferait lire
    /// un préfixe où personne ne publie.
    #[test]
    fn chaque_canal_a_la_cle_de_sa_branche() {
        assert_eq!(
            object_key(WorkshopChannel::Published),
            "lambda-atelier/atelier.json.gz"
        );
        assert_eq!(
            object_key(WorkshopChannel::Preview),
            "lambda-atelier-essai/atelier.json.gz"
        );
    }

    #[tokio::test]
    async fn un_objet_devient_le_paquet_de_son_canal() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let paquet = store(&bucket, REVALIDATE_AFTER)
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(paquet.octets, b"publie");
        assert_eq!(paquet.manifeste.unites, 225);
        assert_eq!(paquet.manifeste.genere, "2026-12-11T03:00:00Z");
    }

    /// Dans la minute, on ne redemande rien à S3.
    #[tokio::test]
    async fn dans_la_minute_on_ne_redemande_rien() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let store = store(&bucket, REVALIDATE_AFTER);
        for _ in 0..5 {
            store
                .package(WorkshopChannel::Published)
                .await
                .expect("un paquet");
        }
        assert_eq!(bucket.heads.load(Ordering::SeqCst), 1);
        assert_eq!(bucket.gets.load(Ordering::SeqCst), 1);
    }

    /// Un ETag inchangé ne retélécharge pas ; un ETag neuf recharge.
    #[tokio::test]
    async fn on_ne_recharge_que_ce_qui_a_change() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"v1", "\"e1\"", Some("225"));
        let store = store(&bucket, Duration::ZERO);
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(
            bucket.gets.load(Ordering::SeqCst),
            1,
            "un ETag inchangé a retéléchargé"
        );

        bucket.put(PUBLISHED, b"v2", "\"e2\"", Some("226"));
        let paquet = store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(paquet.octets, b"v2", "le paquet neuf n'a pas été servi");
        assert_eq!(bucket.gets.load(Ordering::SeqCst), 2);
    }

    /// **Une panne ne retire rien** : le paquet déjà servi le reste.
    #[tokio::test]
    async fn une_panne_garde_le_paquet_servi() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let store = store(&bucket, Duration::ZERO);
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");

        bucket.fail(true);
        let pendant = store.package(WorkshopChannel::Published).await;
        assert_eq!(pendant.map(|p| p.octets.clone()), Some(b"publie".to_vec()));
    }

    /// Un objet sans `unites` n'est pas un paquet : on ne sert pas un
    /// manifeste deviné, et le précédent reste.
    #[tokio::test]
    async fn un_objet_sans_unites_est_refuse() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"v1", "\"e1\"", Some("225"));
        let store = store(&bucket, Duration::ZERO);
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");

        bucket.put(PUBLISHED, b"v2", "\"e2\"", None);
        let paquet = store
            .package(WorkshopChannel::Published)
            .await
            .expect("le précédent");
        assert_eq!(paquet.octets, b"v1");
    }

    /// Un objet illisible n'est téléchargé qu'une fois : son ETag est retenu,
    /// et il ne sera relu qu'en changeant.
    #[tokio::test]
    async fn un_objet_illisible_n_est_telecharge_qu_une_fois() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"v1", "\"e1\"", None);
        let store = store(&bucket, Duration::ZERO);
        for _ in 0..3 {
            assert!(store.package(WorkshopChannel::Published).await.is_none());
        }
        assert_eq!(bucket.gets.load(Ordering::SeqCst), 1);
    }

    /// Un objet retiré rend `None` : l'appelant retombe sur le zip.
    #[tokio::test]
    async fn un_objet_retire_rend_la_main_au_zip() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let store = store(&bucket, Duration::ZERO);
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");

        bucket.remove(PUBLISHED);
        assert!(store.package(WorkshopChannel::Published).await.is_none());
    }

    /// Les deux canaux sont indépendants : l'essai absent ne touche pas le
    /// publié.
    #[tokio::test]
    async fn les_canaux_ne_se_melent_pas() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let store = store(&bucket, REVALIDATE_AFTER);
        assert!(store.package(WorkshopChannel::Preview).await.is_none());
        assert!(store.package(WorkshopChannel::Published).await.is_some());
    }
}
