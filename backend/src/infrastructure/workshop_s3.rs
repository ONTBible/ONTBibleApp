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
//!
//! # La minute se compte à l'horloge murale
//!
//! Lambda gèle un environnement entre deux invocations, et rien ne garantit que
//! l'horloge monotone de l'invité — celle d'`Instant` — compte ce temps-là. Si
//! elle ne le comptait pas, la minute se mesurerait en temps d'exécution, et un
//! environnement peu sollicité servirait l'ancien paquet pendant des heures.
//! L'heure murale décide donc ; une heure qui recule fait relire, ce qui coûte
//! au pire une revalidation de plus.
//!
//! # Chaque revalidation se dit
//!
//! Une ligne au journal par revalidation d'un canal : relu, inchangé ou absent,
//! avec l'ETag, l'estampille et les deux écarts depuis la dernière, mural et
//! monotone. Une réponse réussie ne dit pas d'où elle vient — le zip de repli
//! porte les mêmes octets —, et le 11 décembre 2026 on n'a pas pu prouver, après
//! une publication, que la Lambda l'avait lue. Les deux écarts tranchent aussi
//! la question du gel : s'ils divergent, l'horloge monotone ne le compte pas.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime};

use async_trait::async_trait;
use tokio::sync::Mutex;

use crate::domain::ports::WorkshopStore;
use crate::domain::workshop::{Workshop, WorkshopChannel};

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
    /// Une URL `GET` signée pour l'objet, valable `valid_for`.
    ///
    /// Elle force `Content-Encoding: gzip` et `Content-Type: application/json`
    /// sur la réponse de S3 : le client décompresse alors comme il le fait pour
    /// le corps de la Lambda, sans savoir d'où viennent les octets.
    async fn presigned_get(&self, key: &str, valid_for: Duration) -> Result<String, String>;
}

struct Entry {
    package: Option<Arc<Workshop>>,
    etag: Option<String>,
    /// La dernière vérification, à l'heure murale : c'est elle qui décide.
    checked_at: Option<SystemTime>,
    /// La même, à l'horloge monotone : pour le journal seulement.
    checked_monotonic: Option<Instant>,
}

/// L'heure murale, injectée pour que les épreuves fassent passer le temps.
type WallClock = Arc<dyn Fn() -> SystemTime + Send + Sync>;

/// Un paquet par canal, gardé en mémoire et relu quand son objet change.
pub struct CachedWorkshopStore<S> {
    source: S,
    revalidate_after: Duration,
    clock: WallClock,
    entries: Mutex<HashMap<WorkshopChannel, Entry>>,
}

impl<S: ObjectSource> CachedWorkshopStore<S> {
    pub fn new(source: S, revalidate_after: Duration) -> Self {
        Self::with_clock(source, revalidate_after, Arc::new(SystemTime::now))
    }

    fn with_clock(source: S, revalidate_after: Duration, clock: WallClock) -> Self {
        Self {
            source,
            revalidate_after,
            clock,
            entries: Mutex::new(HashMap::new()),
        }
    }
}

#[async_trait]
impl<S: ObjectSource> WorkshopStore for CachedWorkshopStore<S> {
    async fn package(&self, channel: WorkshopChannel) -> Option<Arc<Workshop>> {
        let key = object_key(channel);
        let mut entries = self.entries.lock().await;
        let entry = entries.entry(channel).or_insert(Entry {
            package: None,
            etag: None,
            checked_at: None,
            checked_monotonic: None,
        });

        // Aucun écart lisible — première fois, ou heure qui recule — fait relire.
        let now = (self.clock)();
        let since_wall = entry
            .checked_at
            .and_then(|checked_at| now.duration_since(checked_at).ok());
        if since_wall.is_some_and(|elapsed| elapsed < self.revalidate_after) {
            return entry.package.clone();
        }
        let mural_s = since_wall.map(|elapsed| elapsed.as_secs());
        let monotone_s = entry
            .checked_monotonic
            .map(|checked| checked.elapsed().as_secs());
        entry.checked_at = Some(now);
        entry.checked_monotonic = Some(Instant::now());

        match self.source.etag(key).await {
            Ok(None) => {
                entry.package = None;
                entry.etag = None;
                tracing::info!(
                    key,
                    ?mural_s,
                    ?monotone_s,
                    "atelier : aucun objet dans S3 — le zip de la Lambda sert ce canal"
                );
            }
            Ok(Some(etag)) if entry.etag.as_deref() == Some(etag.as_str()) => {
                tracing::info!(
                    key,
                    %etag,
                    genere = ?entry.package.as_ref().map(|workshop| workshop.manifeste.genere.as_str()),
                    ?mural_s,
                    ?monotone_s,
                    "atelier : S3 inchangé"
                );
            }
            Ok(Some(_)) => match self.source.get(key).await {
                Ok(Some(object)) => match package_from(object.bytes, &object.metadata) {
                    Some(workshop) => {
                        tracing::info!(
                            key,
                            etag = %object.etag,
                            genere = %workshop.manifeste.genere,
                            unites = workshop.manifeste.unites,
                            ?mural_s,
                            ?monotone_s,
                            "atelier : relu dans S3"
                        );
                        entry.package = Some(Arc::new(workshop));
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
                    tracing::info!(
                        key,
                        "atelier : objet disparu entre HEAD et GET — le zip de la Lambda sert ce canal"
                    );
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

    /// Signée seulement pour un canal dont le paquet servi **vient de S3** :
    /// un canal vide ou illisible n'a pas d'objet que le client pourrait lire,
    /// et la route retombe alors sur le corps.
    async fn download_url(&self, channel: WorkshopChannel, valid_for: Duration) -> Option<String> {
        let served_from_s3 = self
            .entries
            .lock()
            .await
            .get(&channel)
            .is_some_and(|entry| entry.package.is_some());
        if !served_from_s3 {
            return None;
        }
        let key = object_key(channel);
        match self.source.presigned_get(key, valid_for).await {
            Ok(url) => Some(url),
            Err(error) => {
                tracing::error!(key, %error, "signature de l'URL d'atelier en échec — le corps est servi");
                None
            }
        }
    }
}

/// Un paquet à partir d'un objet : `unites` est exigé, `genere` peut être vide
/// — « vide plutôt que fausse », la règle du manifeste.
fn package_from(bytes: Vec<u8>, metadata: &HashMap<String, String>) -> Option<Workshop> {
    let unites = metadata.get("unites")?.trim().parse().ok()?;
    let genere = metadata.get("genere").cloned().unwrap_or_default();
    Workshop::from_parts(bytes, genere, unites)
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

    async fn presigned_get(&self, key: &str, valid_for: Duration) -> Result<String, String> {
        let config = aws_sdk_s3::presigning::PresigningConfig::expires_in(valid_for)
            .map_err(|error| error.to_string())?;
        let presigned = self
            .client
            .get_object()
            .bucket(&self.bucket)
            .key(key)
            .response_content_encoding("gzip")
            .response_content_type("application/json")
            .presigned(config)
            .await
            .map_err(|error| aws_sdk_s3::error::DisplayErrorContext(&error).to_string())?;
        Ok(presigned.uri().to_owned())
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

        async fn presigned_get(&self, key: &str, valid_for: Duration) -> Result<String, String> {
            if *self.failing.lock().expect("verrou") {
                return Err("panne simulée".to_owned());
            }
            Ok(format!(
                "https://bucket.test/{key}?expires={}",
                valid_for.as_secs()
            ))
        }
    }

    fn store(
        bucket: &Arc<FakeBucket>,
        revalidate_after: Duration,
    ) -> CachedWorkshopStore<Arc<FakeBucket>> {
        CachedWorkshopStore::new(bucket.clone(), revalidate_after)
    }

    const PUBLISHED: &str = "lambda-atelier/atelier.json.gz";

    /// Une heure murale qu'on déplace à la main.
    fn fake_clock() -> (Arc<StdMutex<SystemTime>>, WallClock) {
        let now = Arc::new(StdMutex::new(
            SystemTime::UNIX_EPOCH + Duration::from_secs(1_765_400_000),
        ));
        let read = now.clone();
        (now, Arc::new(move || *read.lock().expect("verrou")))
    }

    fn advance(now: &StdMutex<SystemTime>, by: Duration) {
        *now.lock().expect("verrou") += by;
    }

    fn rewind(now: &StdMutex<SystemTime>, by: Duration) {
        *now.lock().expect("verrou") -= by;
    }

    /// **La minute se compte à l'heure murale, pas en temps d'exécution.** Un
    /// environnement Lambda gelé entre deux requêtes ne doit pas servir l'ancien
    /// paquet au-delà, que son horloge monotone ait compté le gel ou non.
    #[tokio::test]
    async fn l_heure_murale_decide_de_la_relecture() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"avant", "\"e1\"", Some("225"));
        let (now, clock) = fake_clock();
        let store = CachedWorkshopStore::with_clock(bucket.clone(), REVALIDATE_AFTER, clock);
        let avant = store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(avant.octets, b"avant");

        bucket.put(PUBLISHED, b"apres", "\"e2\"", Some("225"));
        advance(&now, Duration::from_secs(59));
        let encore = store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(
            encore.octets, b"avant",
            "dans la minute, rien n'est redemandé"
        );
        assert_eq!(bucket.heads.load(Ordering::SeqCst), 1);

        advance(&now, Duration::from_secs(2));
        let apres = store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(
            apres.octets, b"apres",
            "passé la minute, la publication est servie"
        );
        assert_eq!(bucket.heads.load(Ordering::SeqCst), 2);
    }

    /// Une heure murale qui recule fait relire : au pire une revalidation de
    /// plus, jamais un paquet figé.
    #[tokio::test]
    async fn une_heure_qui_recule_fait_relire() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"avant", "\"e1\"", Some("225"));
        let (now, clock) = fake_clock();
        let store = CachedWorkshopStore::with_clock(bucket.clone(), REVALIDATE_AFTER, clock);
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");

        bucket.put(PUBLISHED, b"apres", "\"e2\"", Some("225"));
        rewind(&now, Duration::from_secs(3600));
        let apres = store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(apres.octets, b"apres");
    }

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

    /// **L'adresse ne se signe que pour un paquet venu de S3.** Un canal vide
    /// n'a pas d'objet : signer quand même enverrait le client sur un `404`
    /// alors que la Lambda aurait pu lui servir le zip.
    #[tokio::test]
    async fn l_adresse_ne_se_signe_que_pour_un_objet_servi() {
        let bucket = Arc::new(FakeBucket::default());
        bucket.put(PUBLISHED, b"publie", "\"e1\"", Some("225"));
        let store = store(&bucket, REVALIDATE_AFTER);
        let five_minutes = Duration::from_secs(300);

        assert!(
            store
                .download_url(WorkshopChannel::Published, five_minutes)
                .await
                .is_none(),
            "signée avant que le canal ait été lu"
        );
        store
            .package(WorkshopChannel::Published)
            .await
            .expect("un paquet");
        assert_eq!(
            store
                .download_url(WorkshopChannel::Published, five_minutes)
                .await
                .as_deref(),
            Some("https://bucket.test/lambda-atelier/atelier.json.gz?expires=300")
        );

        assert!(store.package(WorkshopChannel::Preview).await.is_none());
        assert!(
            store
                .download_url(WorkshopChannel::Preview, five_minutes)
                .await
                .is_none(),
            "signée pour un canal que S3 n'a pas"
        );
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
