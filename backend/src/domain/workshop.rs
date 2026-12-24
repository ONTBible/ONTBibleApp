//! Le corpus d'atelier — servi déjà compressé, et à qui en a le droit.
//!
//! # Pourquoi il tient dans une réponse, alors qu'il pèse 13 Mo
//!
//! Mesuré le 9 décembre 2026 sur `ouvrir-aharit-ha-yamim` :
//!
//! ```text
//! 225 chapitres + 4 intros, 5 873 versets
//!   non compressé   13,0 Mo
//!   gzip             2,7 Mo      ← ratio ~5:1
//! ```
//!
//! Une Lambda synchrone plafonne sa réponse à **6 Mo** : elle la met entière en
//! mémoire avant de l'envoyer, et la limite est celle du tampon, non du réseau.
//! `2,7 Mo` passe. `13 Mo` ne passerait pas.
//!
//! Le JSON du corpus comprime si bien parce qu'il répète ses clés des milliers
//! de fois — `"status"`, `"verse"`, `"nodes"` — et que le français y revient sur
//! lui-même. `gzip` est un dictionnaire glissant : plus ça se répète, plus il
//! gagne.
//!
//! # Il est stocké **déjà compressé**
//!
//! Comprimer à chaque requête coûterait du processeur et de la mémoire sur une
//! fonction à 256 Mo, pour un résultat identique à chaque fois. Les octets sont
//! donc gzippés une fois, à la construction, et la route les rend tels quels.
//!
//! Conséquence utile : servir l'atelier ne demande **aucun travail** au
//! serveur — ni parcours, ni sérialisation, ni allocation. Il recopie.
//!
//! # L'absence est un état valide
//!
//! Un déploiement sans corpus d'atelier doit démarrer et servir tout le reste —
//! c'est le patron déjà écrit pour la diffusion : « `None` tant que la clé APNs
//! n'est pas fournie : les routes répondent alors `503`, et le reste du backend
//! fonctionne ». Lire ne dépend pas de savoir servir l'atelier.

use std::path::Path;

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

/// Ce que le serveur sait du corpus d'atelier **sans l'envoyer**.
///
/// ## Pourquoi un manifeste séparé
///
/// Sans lui, savoir si l'atelier a changé demanderait de télécharger 2,7 Mo
/// pour les jeter. Le manifeste tient en deux cents octets et répond à la seule
/// question qu'on pose à chaque lancement : « est-ce le même qu'hier ? »
///
/// C'est le patron de `SourcesUpdater` côté app — un manifeste, puis les
/// fichiers — et il est repris ici pour que les deux chemins se ressemblent.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Manifeste {
    /// La date du dernier commit du vault, telle que le pipeline l'a posée.
    ///
    /// **Pas un `now()`**, et c'est la règle du corpus public reprise
    /// mot pour mot : un horodatage de construction republierait tout à des
    /// lecteurs dont rien n'a changé. Vide quand le vault n'est pas un dépôt
    /// git — « vide plutôt que fausse ».
    pub genere: String,
    /// Combien d'unités l'atelier porte. Pour que le bandeau de l'app dise
    /// quelque chose de vérifiable, et non « prêt ».
    pub unites: usize,
    /// L'empreinte des octets **servis**, qui sert d'`ETag`.
    ///
    /// Sur les octets compressés, non sur le JSON d'origine : c'est ce que le
    /// client reçoit, donc ce qu'il peut vérifier. Une empreinte calculée sur
    /// autre chose que ce qui voyage ne prouve rien du voyage.
    pub empreinte: String,
    /// Le poids des octets servis, pour que le client sache à quoi s'attendre.
    pub octets: usize,
}

/// Les deux canaux de l'atelier, depuis #601 : ce que lit chaque droit.
///
/// Un canal n'est pas un lieu de stockage. C'est ce qu'un droit **reçoit** ;
/// d'où viennent les octets — le zip de la Lambda ou S3 — est l'affaire de
/// [`crate::domain::ports::WorkshopStore`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum WorkshopChannel {
    /// Le canal publié, lu par le droit `atelier` : les testeurs.
    Published,
    /// Le canal essai, lu par le droit `atelier-essai` : l'auteur.
    Preview,
}

/// Le corpus d'atelier chargé en mémoire, prêt à être recopié.
#[derive(Debug, Clone)]
pub struct Workshop {
    /// Les octets gzippés, servis tels quels.
    pub octets: Vec<u8>,
    pub manifeste: Manifeste,
}

/// Les deux fichiers d'un paquet dans un dossier — les octets servis et leur
/// manifeste —, sous le nom neuf d'abord, puis sous celui d'avant le
/// renommage (#929).
///
/// Une paire est prise **entière** : des octets d'un nom et le manifeste de
/// l'autre décriraient deux paquets différents.
const PACKAGE_FILES: [(&str, &str); 2] = [
    ("workshop.json.gz", "workshop-manifest.json"),
    ("atelier.json.gz", "atelier-manifeste.json"),
];

impl Workshop {
    /// Charge le corpus depuis un dossier, ou rend `None` s'il n'y est pas.
    ///
    /// Attend deux fichiers, sous l'un des noms de [`PACKAGE_FILES`] :
    ///
    /// ```text
    /// workshop.json.gz         les octets servis
    /// workshop-manifest.json   genere, unites
    /// ```
    ///
    /// ## L'empreinte est recalculée ici, et jamais lue du manifeste
    ///
    /// La prendre du fichier reviendrait à faire confiance à ce que le
    /// constructeur a écrit **sur** les octets, au lieu de mesurer les octets.
    /// Un `.gz` remplacé sans son manifeste donnerait alors un `ETag` qui
    /// désigne un corpus que le client ne recevra pas — et le client, voyant
    /// l'`ETag` inchangé, garderait l'ancien pour toujours.
    ///
    /// Elle est donc **mesurée sur ce qui part**. Le champ du fichier, s'il
    /// existe, n'est pas lu.
    pub fn charger(dossier: &Path) -> Option<Self> {
        let (paquet, manifeste) = PACKAGE_FILES
            .into_iter()
            .find(|(paquet, _)| dossier.join(paquet).exists())
            .unwrap_or(PACKAGE_FILES[0]);
        let chemin = dossier.join(paquet);
        let octets = std::fs::read(&chemin)
            .map_err(|error| {
                tracing::info!(?error, chemin = %chemin.display(), "pas de corpus d'atelier");
            })
            .ok()?;

        if octets.is_empty() {
            tracing::error!(chemin = %chemin.display(), "corpus d'atelier vide — ignoré");
            return None;
        }

        let brut = std::fs::read_to_string(dossier.join(manifeste))
            .map_err(|error| {
                tracing::error!(?error, "corpus d'atelier sans manifeste — ignoré");
            })
            .ok()?;
        let annonce: ManifesteAnnonce = serde_json::from_str(&brut)
            .map_err(|error| {
                tracing::error!(?error, "manifeste d'atelier illisible — ignoré");
            })
            .ok()?;

        Self::from_parts(octets, annonce.genere, annonce.unites)
    }

    /// Assemble un paquet à partir de ses octets et de ce que son manifeste
    /// annonce.
    ///
    /// C'est le passage obligé des deux sources — le dossier du zip et S3
    /// (#605) —, pour que l'empreinte reste **mesurée sur les octets**, quelle
    /// que soit leur provenance. Des octets vides ne font pas un paquet.
    pub fn from_parts(octets: Vec<u8>, genere: String, unites: usize) -> Option<Self> {
        if octets.is_empty() {
            tracing::error!("corpus d'atelier vide — ignoré");
            return None;
        }

        let empreinte = empreinte_de(&octets);
        tracing::info!(
            unites,
            genere = %genere,
            octets = octets.len(),
            %empreinte,
            "corpus d'atelier chargé"
        );

        let manifeste = Manifeste {
            genere,
            unites,
            octets: octets.len(),
            empreinte,
        };
        Some(Self { octets, manifeste })
    }

    /// Le client a-t-il déjà ces octets ?
    ///
    /// Compare un `If-None-Match` à l'empreinte. Tolère les guillemets que HTTP
    /// impose autour d'un `ETag`, et le préfixe `W/` d'un `ETag` faible : un
    /// client qui les envoie dit la même chose, et répondre `200` à cause d'un
    /// guillemet ferait retélécharger 2,7 Mo à chaque lancement.
    pub fn deja_vu(&self, if_none_match: Option<&str>) -> bool {
        let Some(presente) = if_none_match else {
            return false;
        };
        presente
            .split(',')
            .map(str::trim)
            .map(|v| v.trim_start_matches("W/").trim_matches('"'))
            .any(|v| v == self.manifeste.empreinte || v == "*")
    }

    /// L'`ETag` à poser dans la réponse, guillemets compris.
    pub fn etag(&self) -> String {
        format!("\"{}\"", self.manifeste.empreinte)
    }
}

/// Ce que le fichier de manifeste annonce — sans l'empreinte, qui se mesure.
#[derive(Debug, Deserialize)]
struct ManifesteAnnonce {
    genere: String,
    unites: usize,
}

/// L'empreinte hexadécimale des octets.
fn empreinte_de(octets: &[u8]) -> String {
    let mut hacheur = Sha256::new();
    hacheur.update(octets);
    hacheur
        .finalize()
        .iter()
        .fold(String::with_capacity(64), |mut s, o| {
            use std::fmt::Write;
            let _ = write!(s, "{o:02x}");
            s
        })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Un dossier temporaire qui se nettoie en sortant.
    ///
    /// Écrit ici plutôt que par `tempfile` : le dépôt n'emploie pas cette
    /// dépendance — le pipeline a son propre `Dossier::neuf()` — et ajouter une
    /// caisse pour quinze lignes irait contre sa convention.
    struct Dossier(std::path::PathBuf);

    impl Dossier {
        fn neuf() -> Self {
            // Le compteur, pour que deux épreuves parallèles ne partagent pas
            // un dossier. L'horloge seule ne suffit pas : deux appels dans la
            // même milliseconde rendraient le même nom.
            use std::sync::atomic::{AtomicU32, Ordering};
            static N: AtomicU32 = AtomicU32::new(0);
            let chemin = std::env::temp_dir().join(format!(
                "ont-atelier-{}-{}",
                std::process::id(),
                N.fetch_add(1, Ordering::Relaxed)
            ));
            let _ = std::fs::remove_dir_all(&chemin);
            std::fs::create_dir_all(&chemin).expect("le dossier");
            Self(chemin)
        }

        fn path(&self) -> &std::path::Path {
            &self.0
        }
    }

    impl Drop for Dossier {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    /// Un dossier d'atelier de papier.
    fn poser(octets: &[u8], manifeste: &str) -> Dossier {
        let d = Dossier::neuf();
        std::fs::write(d.path().join("atelier.json.gz"), octets).expect("les octets");
        std::fs::write(d.path().join("atelier-manifeste.json"), manifeste).expect("le manifeste");
        d
    }

    const MANIFESTE: &str = r#"{"genere":"2026-12-09T11:55:00Z","unites":225}"#;

    /// Le paquet se lit sous son nom neuf (#929), et le neuf l'emporte quand
    /// un dossier porte les deux — sans mêler les octets de l'un au manifeste
    /// de l'autre.
    #[test]
    fn le_paquet_se_lit_sous_son_nom_neuf_d_abord() {
        let neuf = Dossier::neuf();
        std::fs::write(neuf.path().join("workshop.json.gz"), b"neuf").expect("les octets");
        std::fs::write(neuf.path().join("workshop-manifest.json"), MANIFESTE)
            .expect("le manifeste");
        let lu = Workshop::charger(neuf.path()).expect("le paquet au nom neuf");
        assert_eq!(lu.octets, b"neuf");

        std::fs::write(neuf.path().join("atelier.json.gz"), b"ancien").expect("les octets");
        std::fs::write(
            neuf.path().join("atelier-manifeste.json"),
            r#"{"genere":"x","unites":1}"#,
        )
        .expect("le manifeste");
        let lu = Workshop::charger(neuf.path()).expect("le paquet");
        assert_eq!(lu.octets, b"neuf");
        assert_eq!(
            lu.manifeste.unites, 225,
            "le manifeste de l'autre paire a été lu"
        );
    }

    #[test]
    fn complete_workshop_loads() {
        let d = poser(b"des-octets-gzippes", MANIFESTE);
        let a = Workshop::charger(d.path()).expect("l'atelier");

        assert_eq!(a.manifeste.unites, 225);
        assert_eq!(a.manifeste.genere, "2026-12-09T11:55:00Z");
        assert_eq!(a.manifeste.octets, b"des-octets-gzippes".len());
        assert_eq!(a.octets, b"des-octets-gzippes");
    }

    /// **L'absence est un état valide**, non une panne.
    ///
    /// Un déploiement sans corpus d'atelier doit démarrer et servir tout le
    /// reste — le patron de la diffusion, et pour la même raison : lire ne
    /// dépend pas de savoir servir l'atelier.
    #[test]
    fn un_dossier_vide_ne_rend_rien_sans_se_plaindre() {
        let d = Dossier::neuf();
        assert!(Workshop::charger(d.path()).is_none());
    }

    /// Des octets sans manifeste ne se chargent pas.
    ///
    /// Les servir serait possible — mais l'app ne pourrait rien en dire : ni la
    /// date, ni le compte d'unités. Un bandeau qui annonce « prêt » sans
    /// pouvoir nommer **quoi** ne vaut pas mieux que pas de bandeau.
    #[test]
    fn des_octets_sans_manifeste_ne_se_chargent_pas() {
        let d = Dossier::neuf();
        std::fs::write(d.path().join("atelier.json.gz"), b"xyz").expect("les octets");
        assert!(Workshop::charger(d.path()).is_none());
    }

    /// Un fichier vide est refusé plutôt que servi.
    ///
    /// Zéro octet se télécharge très bien et se décompresse en rien. L'app
    /// basculerait sur un corpus vide, et le lecteur verrait son atelier
    /// **disparaître** — avec un bandeau annonçant une mise à jour réussie.
    #[test]
    fn un_fichier_vide_est_refuse() {
        let d = poser(b"", MANIFESTE);
        assert!(Workshop::charger(d.path()).is_none());
    }

    #[test]
    fn un_manifeste_illisible_est_refuse() {
        let d = poser(b"xyz", "{ ceci n'est pas du json");
        assert!(Workshop::charger(d.path()).is_none());
    }

    /// **L'empreinte est mesurée sur les octets, jamais lue du manifeste.**
    ///
    /// La lire reviendrait à croire ce que le constructeur a écrit *sur* les
    /// octets au lieu de mesurer les octets. Un `.gz` remplacé sans son
    /// manifeste donnerait alors un `ETag` désignant un corpus que le client ne
    /// recevra pas — et le client, voyant l'`ETag` inchangé, garderait l'ancien
    /// pour toujours.
    #[test]
    fn l_empreinte_vient_des_octets_et_non_du_manifeste() {
        let menteur = r#"{"genere":"2026-12-09T11:55:00Z","unites":225,
                          "empreinte":"0000000000000000000000000000000000000000000000000000000000000000"}"#;
        let d = poser(b"des-octets", menteur);
        let a = Workshop::charger(d.path()).expect("l'atelier");

        assert_ne!(
            a.manifeste.empreinte,
            "0".repeat(64),
            "l'empreinte annoncée a été crue au lieu d'être mesurée"
        );
        assert_eq!(a.manifeste.empreinte, empreinte_de(b"des-octets"));
    }

    /// Deux corpus différents ont deux empreintes différentes — sans quoi
    /// l'`ETag` ne pourrait pas dire qu'un corpus a changé.
    #[test]
    fn deux_corpus_distincts_ont_deux_empreintes() {
        let a = poser(b"corpus-un", MANIFESTE);
        let b = poser(b"corpus-deux", MANIFESTE);
        assert_ne!(
            Workshop::charger(a.path()).expect("a").manifeste.empreinte,
            Workshop::charger(b.path()).expect("b").manifeste.empreinte
        );
    }

    /// Le même corpus donne la même empreinte, d'un chargement à l'autre.
    #[test]
    fn la_meme_empreinte_pour_les_memes_octets() {
        let d = poser(b"corpus", MANIFESTE);
        let un = Workshop::charger(d.path()).expect("un");
        let deux = Workshop::charger(d.path()).expect("deux");
        assert_eq!(un.manifeste.empreinte, deux.manifeste.empreinte);
    }

    /// ## Les formes d'`If-None-Match` qu'un client envoie vraiment
    ///
    /// HTTP impose les guillemets autour d'un `ETag`, et autorise le préfixe
    /// `W/` pour un `ETag` faible. Un client qui les envoie dit la même chose —
    /// et répondre `200` à cause d'un guillemet ferait **retélécharger 2,7 Mo à
    /// chaque lancement**, sans que rien ne paraisse cassé.
    #[test]
    fn les_formes_d_if_none_match_sont_toutes_reconnues() {
        let d = poser(b"corpus", MANIFESTE);
        let a = Workshop::charger(d.path()).expect("l'atelier");
        let e = &a.manifeste.empreinte;

        for forme in [
            format!("\"{e}\""),
            e.clone(),
            format!("W/\"{e}\""),
            format!("\"autre-chose\", \"{e}\""),
            "*".to_owned(),
        ] {
            assert!(a.deja_vu(Some(&forme)), "non reconnu : {forme}");
        }
    }

    /// Et ce qui ne doit **pas** valoir « déjà vu ».
    ///
    /// L'épreuve qui rend la précédente utile : un `deja_vu` qui rendrait
    /// toujours `true` la ferait passer, et l'app ne recevrait **jamais** le
    /// corpus — avec un `304` à chaque fois, donc sans erreur visible.
    #[test]
    fn un_etag_etranger_ne_vaut_pas_deja_vu() {
        let d = poser(b"corpus", MANIFESTE);
        let a = Workshop::charger(d.path()).expect("l'atelier");

        assert!(!a.deja_vu(None), "l'absence d'en-tête vaut « déjà vu »");
        for forme in ["\"autre\"", "", "\"\"", &"0".repeat(64)] {
            assert!(!a.deja_vu(Some(forme)), "faussement reconnu : {forme:?}");
        }
    }

    /// L'`ETag` servi porte ses guillemets, comme HTTP l'exige.
    #[test]
    fn l_etag_porte_ses_guillemets() {
        let d = poser(b"corpus", MANIFESTE);
        let a = Workshop::charger(d.path()).expect("l'atelier");

        assert_eq!(a.etag(), format!("\"{}\"", a.manifeste.empreinte));
        assert!(
            a.deja_vu(Some(&a.etag())),
            "notre propre ETag n'est pas reconnu"
        );
    }

    /// **Les deux sources passent par le même calcul.** Un paquet venu de S3
    /// et le même venu du zip ont la même empreinte : c'est elle que le client
    /// compare, et un changement de source ne doit pas lui faire tout
    /// retélécharger.
    #[test]
    fn from_parts_mesure_l_empreinte_comme_le_dossier() {
        let dossier = poser(b"octets", MANIFESTE);
        let depuis_le_dossier = Workshop::charger(dossier.path()).expect("un atelier");
        let assemble = Workshop::from_parts(b"octets".to_vec(), "2026-12-09T11:55:00Z".into(), 225)
            .expect("un atelier");
        assert_eq!(depuis_le_dossier.manifeste, assemble.manifeste);
    }

    #[test]
    fn from_parts_refuse_des_octets_vides() {
        assert!(Workshop::from_parts(Vec::new(), String::new(), 225).is_none());
    }
}
