//! Les chemins et les quelques noms qui ne se déduisent pas.

use crate::schema::Status;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

/// La racine du vault — le dépôt de la traduction.
///
/// Relatif à ce dépôt : les deux sont côte à côte sous `ONTBible/`.
/// Surchargeable par `ONT_VAULT`, pour bâtir depuis un clone ailleurs — c'est
/// ce dont la CI se sert.
pub fn vault() -> PathBuf {
    match std::env::var("ONT_VAULT") {
        Ok(v) => PathBuf::from(v),
        Err(_) => PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("ONTBibleTranslation"),
    }
}

/// Le dossier qui range les trois arbres du corpus, depuis décembre 2026.
///
/// Demande de l'auteur : qu'une recherche dans le texte ne ramasse plus les
/// outils, les sources et les notes. Seuls `TREES` et `SKELETON` y entrent ;
/// `lexique/`, `CLAUDE.md`, `corpus-order.md` et `sources/` restent à la racine
/// du vault.
pub const CORPUS: &str = "corpus";

/// La racine d'où se lisent `TREES` et `SKELETON` : `corpus/` s'il existe,
/// sinon la racine du vault.
///
/// ## Pourquoi les deux rangements
///
/// Le vault ne peut déménager qu'une fois ce pipeline livré partout : sa CI le
/// juge contre `app-store`, le site se construit contre `dev`, et chaque
/// branche de ce dépôt construit le vault de `main`. Pendant la transition,
/// toutes doivent lire le vault quel que soit son rangement.
///
/// ## Pourquoi une erreur, et non une préférence
///
/// Un arbre resté à la racine à côté de `corpus/` serait **ignoré sans un
/// mot** : une pull request ouverte avant le déménagement, ou une fusion qui
/// n'a pas suivi le renommage, ferait disparaître des unités du corpus. On
/// refuse donc de choisir, et on nomme les fichiers. Seuls les `.md` comptent :
/// un dossier vide ou un `.DS_Store` resté sur un disque n'est pas une unité.
///
/// ## Ce qui ne change pas
///
/// Les chemins émis — le champ `source` d'une unité — restent relatifs à cette
/// racine-ci : `dist/` est identique à l'octet dans les deux rangements.
pub fn corpus_root(vault: &Path) -> Result<PathBuf, String> {
    let nested = vault.join(CORPUS);
    if !nested.is_dir() {
        return Ok(vault.to_path_buf());
    }
    let mut leftovers = Vec::new();
    let anciens = ANCIENS_NOMS.iter().map(|(_, ancien)| *ancien);
    for tree in TREES
        .iter()
        .map(|(_, dossier)| *dossier)
        .chain([SKELETON])
        .chain(anciens)
    {
        collect_markdown(&vault.join(tree), &mut leftovers);
    }
    if leftovers.is_empty() {
        return Ok(nested);
    }
    leftovers.sort();
    let shown: Vec<String> = leftovers
        .iter()
        .take(20)
        .map(|p| format!("  {}", p.strip_prefix(vault).unwrap_or(p).display()))
        .collect();
    let more = if leftovers.len() > shown.len() {
        "\n  …"
    } else {
        ""
    };
    Err(format!(
        "`{CORPUS}/` existe, et {} fichier(s) sont restés dans un ancien arbre \
         à la racine du vault — ils seraient ignorés :\n{}{more}\n\
         Les déplacer au même chemin sous `{CORPUS}/`.",
        leftovers.len(),
        shown.join("\n"),
    ))
}

fn collect_markdown(dir: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        // `file_type` ne suit pas les liens symboliques, quand `Path::is_dir`
        // les suit : un lien qui ramène vers un parent ferait redescendre dans
        // le vault entier, et compter ses unités comme des restes. Relevé par
        // iOS à la relecture de #469.
        let Ok(kind) = entry.file_type() else {
            continue;
        };
        let path = entry.path();
        if kind.is_dir() {
            collect_markdown(&path, out);
        } else if path.extension().is_some_and(|e| e == "md") {
            out.push(path);
        }
    }
}

/// L'estampille du corpus — la date de son **contenu**, pas de sa compilation.
///
/// ## Pourquoi elle vient de l'extérieur
///
/// Le pipeline est une fonction pure de ses entrées, et il le reste : lire
/// `.git` lui-même le rendrait dépendant de la forme du checkout — un export
/// d'archive, un `--depth 1`, un vault copié sans `.git`, et il tombe. C'est
/// l'appelant qui sait trouver la date :
///
/// ```sh
/// ONT_GENERE="$(git -C "$VAULT" log -1 --format=%cI)"
/// ```
///
/// ## Pourquoi la date du contenu et non celle du build
///
/// Deux exécutions sur le même vault doivent produire le même octet — c'est ce
/// qui garantit la même empreinte, donc aucun retéléchargement inutile chez les
/// lecteurs. Un horodatage de compilation romprait cette garantie et republierait
/// tout le corpus à chaque passage de CI.
///
/// La date du dernier commit du vault donne l'ordre qu'il faut **et** reste
/// déterministe : le même vault rend toujours la même date.
///
/// ## Ce qu'elle sert à trancher
///
/// Rien, jusqu'à ce qu'un bundle devienne plus récent que le corpus publié. Une
/// empreinte dit que deux corpus **diffèrent** ; elle ne dit jamais lequel vient
/// après. Sans cet ordre, une app neuve se fait écraser au premier lancement par
/// le corpus publié, et la fonctionnalité qu'elle apporte arrive invisible.
///
/// ## Vide plutôt que fausse
///
/// Sans `ONT_GENERE`, l'estampille reste vide, et les liseuses **refusent** un
/// manifeste qui n'en porte pas. Un corpus figé se voit et se répare ; un corpus
/// silencieusement remplacé par du plus ancien ne se voit pas.
pub fn genere() -> String {
    let brut = std::env::var("ONT_GENERE").unwrap_or_default();
    let candidat = brut.trim();
    if bien_formee(candidat) {
        candidat.to_string()
    } else {
        // Une date mal formée est pire qu'aucune : les liseuses comparent ces
        // chaînes, et une forme voisine s'ordonne n'importe comment. On refuse
        // plutôt que de publier un ordre faux.
        String::new()
    }
}

/// `2026-08-30T22:45:48Z` — vingt signes, UTC, secondes obligatoires.
///
/// ## Pourquoi une seule forme
///
/// Les liseuses comparent ces dates **comme des chaînes**, parce qu'un ordre
/// lexicographique suffit quand la forme est fixe, et qu'aucune ne veut
/// embarquer un analyseur de dates. Deux écritures du même instant s'ordonnent
/// alors à l'envers dès que le fuseau diffère :
///
/// ```text
/// "2026-08-30T00:14:00Z"  <  "2026-08-30T02:14:00+02:00"     → vrai
/// ```
///
/// L'app garderait le plus ancien en croyant garder le plus récent. C'est le
/// défaut qu'on corrige, sous une date bien formée — donc bien plus difficile à
/// voir qu'un champ vide.
///
/// Les millisecondes et les offsets sont refusés, même valides en ISO 8601.
fn bien_formee(s: &str) -> bool {
    let o = s.as_bytes();
    o.len() == 20
        && o[..4].iter().all(u8::is_ascii_digit)
        && o[4] == b'-'
        && o[5..7].iter().all(u8::is_ascii_digit)
        && o[7] == b'-'
        && o[8..10].iter().all(u8::is_ascii_digit)
        && o[10] == b'T'
        && o[11..13].iter().all(u8::is_ascii_digit)
        && o[13] == b':'
        && o[14..16].iter().all(u8::is_ascii_digit)
        && o[16] == b':'
        && o[17..19].iter().all(u8::is_ascii_digit)
        && o[19] == b'Z'
}

#[cfg(test)]
mod tests_estampille {
    use super::bien_formee;

    #[test]
    fn la_forme_attendue_passe() {
        assert!(bien_formee("2026-08-30T22:45:48Z"));
    }

    #[test]
    fn les_formes_voisines_sont_refusees() {
        // Toutes valides en ISO 8601, toutes inutilisables pour un ordre
        // lexicographique dès qu'elles se mélangent.
        for cas in [
            "2026-08-30T22:45:48+02:00",
            "2026-08-30T22:45:48.123Z",
            "2026-08-30T22:45Z",
            "2026-08-30 22:45:48Z",
            "2026-08-30T22:45:48",
            "26-08-30T22:45:48Z",
            "2026-08-30T22:45:48z",
            "",
        ] {
            assert!(!bien_formee(cas), "aurait dû être refusée : {cas}");
        }
    }
}

/// Où le pipeline dépose ses données.
pub fn out() -> PathBuf {
    match std::env::var("ONT_OUT") {
        Ok(v) => PathBuf::from(v),
        Err(_) => PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("dist"),
    }
}

/// Les deux états du flux de validation (§12).
///
/// `locked/` fait référence, `brouillons/` miroite exactement son arborescence.
///
/// ## Les deux voyagent, et il n'y a qu'une distribution
///
/// Ce commentaire affirmait que `brouillons/` **ne voyage pas** dans la
/// distribution. C'était faux, et il se contredisait dans sa propre phrase :
/// « ne voyage pas — mais le pipeline le lit quand même ». Il n'y a qu'un
/// `dist/`, et ce qu'il porte est ce que la liseuse reçoit.
///
/// Mesuré le 9 septembre 2026 sur un `dist/` bâti à `8d80853` :
///
/// ```text
/// 35 unités  locked
/// 11 unités  brouillon      ← livrées, et lues par l'app
/// ```
///
/// Relevé par Gloire, qui a vu ses parashiot en brouillon **dans l'app**. La
/// distinction visée — une « liseuse d'atelier » qui verrait ce que le public
/// ne voit pas — n'a jamais existé dans le code.
///
/// ## Ce que la validation est donc, et ce qu'elle n'est pas
///
/// **Une déclaration d'état, pas une barrière de publication.** Une unité en
/// brouillon part chez le lecteur, marquée « Brouillon — en attente de
/// validation », et c'est le marquage qui porte l'information. Le passage vers
/// `locked/` dit que le texte fait référence ; il ne décide pas s'il sort.
///
/// La phrase a été répétée comme une garantie — « rien ne partira avant
/// validation » — sur un sujet où c'est le texte de l'auteur qui est en jeu.
/// Un commentaire faux ne se contente pas d'être inexact : il se cite.
///
/// ## `drafts`, et non plus `brouillons`
///
/// Décision de l'auteur du 24 décembre 2026 : un nom de dossier qui n'est pas
/// de l'hébreu s'écrit en anglais. Le dossier change de nom, **le statut émis
/// ne change pas** : `brouillon` dans `dist/` est un contrat avec les apps.
/// L'ancien nom se lit encore, voir [`ANCIENS_NOMS`].
pub const TREES: [(Status, &str); 2] = [(Status::Locked, "locked"), (Status::Brouillon, "drafts")];

/// Les noms qu'un arbre portait avant, et qui se lisent encore.
///
/// Le vault ne déménage qu'une fois ce pipeline passé sur toutes les voies qui
/// le construisent — `webapp` pour le site, `app-store` pour le corpus publié.
/// Pendant ce temps, un même pipeline doit lire le vault d'avant et celui
/// d'après : `(nom, ancien nom)`.
pub const ANCIENS_NOMS: [(&str, &str); 1] = [("drafts", "brouillons")];

/// Le dossier où vit l'arbre `arbre` sous `base` : son nom actuel, ou l'ancien
/// s'il est le seul à porter des unités.
///
/// Un dossier vide ou un `.DS_Store` ne compte pas, comme pour
/// [`corpus_root`] : seul un `.md` fait d'un dossier un arbre habité. Le cas où
/// les deux noms portent des unités est refusé en amont par
/// [`verifier_les_noms_d_arbre`] ; cette fonction ne choisit donc jamais entre
/// deux arbres habités.
pub fn dossier_d_arbre(base: &Path, arbre: &str) -> PathBuf {
    let actuel = base.join(arbre);
    let Some((_, ancien)) = ANCIENS_NOMS.iter().find(|(nom, _)| *nom == arbre) else {
        return actuel;
    };
    let ancien = base.join(ancien);
    if !porte_des_unites(&actuel) && porte_des_unites(&ancien) {
        ancien
    } else {
        actuel
    }
}

/// **Un arbre ne porte qu'un nom à la fois.**
///
/// Si l'ancien et le nouveau nom portent tous deux des unités, le pipeline
/// s'arrête et nomme les deux dossiers. Choisir l'un ferait disparaître les
/// unités de l'autre sans un mot — le cas d'une pull request ouverte avant le
/// renommage, puis fusionnée après.
pub fn verifier_les_noms_d_arbre(base: &Path) -> Result<(), String> {
    for (nom, ancien) in ANCIENS_NOMS {
        let (actuel, vieux) = (base.join(nom), base.join(ancien));
        if porte_des_unites(&actuel) && porte_des_unites(&vieux) {
            return Err(format!(
                "`{}` et `{}` portent tous deux des unités : c'est le même arbre \
                 sous deux noms, et l'un serait ignoré. Déplacer le contenu de \
                 `{ancien}/` dans `{nom}/`.",
                vieux.display(),
                actuel.display(),
            ));
        }
    }
    Ok(())
}

fn porte_des_unites(dossier: &Path) -> bool {
    let mut trouves = Vec::new();
    collect_markdown(dossier, &mut trouves);
    !trouves.is_empty()
}

/// Le troisième arbre — le travail en cours, qui ne sort pas.
///
/// ## Pourquoi il est nommé ici et non dans `TREES`
///
/// `TREES` est **ce qui part dans `dist/`**. Y ajouter `in-writing` publierait
/// 183 unités non relues sur `ontbible.com`, où le corpus est servi en clair,
/// sans jeton — `SourcesUpdater.swift` le tire d'une simple URL.
///
/// Il est donc à côté, et ne s'ajoute que sur demande explicite : voir
/// [`arbres`].
///
/// ## Et le statut est dans la table, non déduit du nom
///
/// Avant, `read_chapters` écrivait :
///
/// ```ignore
/// let status = if etat == "locked" { Status::Locked } else { Status::Brouillon };
/// ```
///
/// Un troisième arbre serait tombé dans le `else` — **marqué brouillon, donc
/// publiable** — sans que rien ne le dise. L'erreur n'aurait pas été de mal
/// écrire la condition : elle aurait été d'écrire une condition là où une table
/// suffit. Porter le statut dans la table rend l'oubli impossible plutôt
/// qu'improbable.
///
/// ## Pourquoi la variante s'appelle encore `Atelier`
///
/// Le code dit « workshop » depuis #929, mais `Status` est un type **partagé** :
/// le site le nomme, `pipeline::Status::Atelier`, dans un `match` de
/// `ONTBibleWebapp/src/infrastructure/corpus.rs`. Renommer la variante ici
/// casserait la compilation du site à la prochaine promotion vers `webapp`. Elle
/// changera de nom quand le site ne la nommera plus. Sa valeur JSON,
/// `"atelier"`, ne change pas : c'est celle que lisent les apps installées.
pub const WORKSHOP: (Status, &str) = (Status::Atelier, SKELETON);

/// Les arbres à lire — `TREES`, plus l'atelier quand on le demande.
///
/// ## Le drapeau est une variable d'environnement, et il est explicite
///
/// `ONT_WORKSHOP=1` (ou l'ancien `ONT_ATELIER=1`). Pas un défaut, pas une déduction : bâtir le corpus
/// d'atelier doit être un geste qu'on a voulu, puisque ce qu'il contient ne
/// doit jamais atteindre `dist/`.
///
/// ## Et ce n'est pas la garde
///
/// Cette fonction dit ce qu'on a **demandé**. Elle ne protège rien : un
/// `ONT_ATELIER=1` posé par mégarde avant une publication passerait ici sans
/// rien déclencher.
///
/// La garde est ailleurs, et elle mesure **le JSON produit** : `scripts/corpus.sh`
/// refuse de publier un corpus où figure un statut `atelier`. Un contrôle qui
/// lit l'intention ne dit rien de ce qui est écrit.
pub fn arbres() -> Vec<(Status, &'static str)> {
    arbres_avec(workshop_requested())
}

/// L'atelier est-il demandé ?
///
/// `ONT_WORKSHOP` depuis le renommage atelier → workshop (#929), sinon
/// l'ancien `ONT_ATELIER`, que des scripts et des postes posent encore.
pub fn workshop_requested() -> bool {
    let new = std::env::var("ONT_WORKSHOP").ok();
    let legacy = std::env::var("ONT_ATELIER").ok();
    workshop_requested_from(renamed_flag(new.as_deref(), legacy.as_deref()))
}

/// La valeur d'un drapeau sous son nom neuf, sinon sous l'ancien. Un nom neuf
/// posé **vide** ne masque pas l'ancien : `ONT_WORKSHOP=` hérité d'un shell ne
/// doit pas retirer l'atelier à qui a écrit `ONT_ATELIER=1`.
pub fn renamed_flag<'a>(new: Option<&'a str>, legacy: Option<&'a str>) -> Option<&'a str> {
    new.filter(|v| !v.is_empty()).or(legacy)
}

/// La liste, décidée à partir d'un booléen plutôt que de l'environnement.
///
/// Séparée de [`arbres`] pour être éprouvable : les variables d'environnement
/// sont un état **global au processus**, et les épreuves de Rust tournent en
/// parallèle dans le même. Deux épreuves qui en posent une se piétineraient, et
/// l'échec serait intermittent — le genre qu'on finit par relancer jusqu'à ce
/// qu'il passe.
pub fn arbres_avec(workshop: bool) -> Vec<(Status, &'static str)> {
    let mut arbres = TREES.to_vec();
    if workshop {
        arbres.push(WORKSHOP);
    }
    arbres
}

/// Ce que vaut une valeur de `ONT_ATELIER`.
///
/// Tout ce qui n'est ni absent, ni vide, ni `0` vaut oui. Délibérément
/// permissif : qui écrit `ONT_ATELIER=true` ou `ONT_ATELIER=oui` veut
/// l'atelier, et un refus silencieux le laisserait croire qu'il l'a demandé —
/// puis chercher longtemps pourquoi ses 183 unités manquent.
///
/// Le sens du doute n'est pas symétrique : accorder l'atelier à qui ne l'a pas
/// demandé serait grave, le refuser à qui l'a demandé n'est qu'ennuyeux. Mais
/// `ONT_ATELIER` n'est demandé par personne d'autre que celui qui l'écrit, et
/// la garde de publication est ailleurs.
pub fn workshop_requested_from(valeur: Option<&str>) -> bool {
    matches!(valeur, Some(v) if !v.is_empty() && v != "0")
}

/// Le dossier des chuqqot, dans chacun des deux arbres.
///
/// **À côté du squelette, pas dedans.** Les 70 slots sont les livres du
/// corpus ; une chuqqah n'est pas un livre et n'a pas de numéro. Elle énonce
/// une règle du fonctionnement, et se lit d'un bout à l'autre.
pub const CHUQQOT: &str = "chuqqot";

/// Le dossier des ḥuqqot, à la racine du vault, à côté de `corpus/` — avec ses
/// trois arbres, comme lui. En ASCII, selon la règle des identifiants (ḥ → h).
pub const HUQQOT: &str = "huqqot";

/// L'arborescence vide des 70 slots — elle définit le squelette du corpus.
pub const SKELETON: &str = "in-writing";

/// Le document de référence : conventions, glossaire, répertoires de noms.
pub const REFERENCE: &str = "CLAUDE.md";

/// L'ordre du corpus : sections déclarées, titres et noms courts des livres.
///
/// **Une constante de chemin, et ici** (16/12/26) : le contrôle du vault « le
/// pipeline lit des chemins que la propagation ne surveille pas » ne voit que
/// les `pub const …: &str` de ce fichier. Écrit en dur, ce chemin lui
/// échappait, et une correction de titre attendait la fusion suivante pour
/// paraître (relevé par le Vault).
pub const CORPUS_ORDER: &str = "corpus-order.md";

/// Le dossier des sources dans le vault — les témoins. Ici pour la même
/// raison. `sources::SOURCES` le redit, parce que `sources` se compile sans
/// les analyseurs ; `the_two_sources_paths_agree` les garde égaux.
pub const SOURCES: &str = "sources";

/// Les fiches de lexique — un fichier par terme, `lexique/chesed.md`.
///
/// ## Pourquoi elles ne sont pas dans `CLAUDE.md`
///
/// Le document de référence est écrit **pour le traducteur** : ses entrées
/// consignent un arbitrage — pourquoi *Elohim* reste en hébreu. Le lecteur du
/// 21ᵉ siècle qui touche le mot d'or n'a pas cette question ; il en a une
/// autre, à laquelle rien ne répondait — ce que le mot voulait dire pour qui
/// l'écrivait.
///
/// Une seule source par *fait*, et non une source par champ : `CLAUDE.md`
/// garde l'hébreu, les formes, le rendu et la règle de balisage ; `lexique/`
/// ne porte que l'explication au lecteur, et remplace la définition quand elle
/// existe.
pub const LEXIQUE: &str = "lexique";

/// Les fiches traduites — `traductions/<langue>/lexique/<clé>.md`, une clé
/// par fiche, la même que dans `lexique/`.
///
/// Facultatif : un vault sans ce dossier construit comme avant, en français.
pub const TRANSLATIONS: &str = "traductions";

/// Les titres d'affichage des corpus et des modes.
///
/// Les dossiers portent des identifiants sans apostrophe ni majuscule —
/// `neviim`, `berit-hadashah` — parce qu'un nom de fichier doit rester sobre.
/// Ces quelques formes-là ne se déduisent pas mécaniquement de l'identifiant :
/// elles sont donc énoncées ici, et nulle part ailleurs.
const DISPLAY_NAMES: [(&str, &str); 12] = [
    ("kenesset", "Kənèsèth"),
    ("berit-hadashah", "Bəřīth Ḥădāshāh"),
    ("torah", "Tōřāh"),
    ("neviim", "Nəvīʾīm"),
    ("ketouvim", "Kəthūvīm"),
    ("nistarot", "Nistāřōth"),
    ("besorot", "Bəsōřōth"),
    ("eduyot", "ʿÉduyyōth"),
    ("trei-asar", "Təřé ʿĀsāř"),
    ("igerot", "ʾIggəřōth"),
    ("igerot-lifnei-ha-hurban", "ʾIggəřōth lifné ha-Ḥuřbān"),
    ("igerot-aharei-ha-hurban", "ʾIggəřōth ʾaḥăřé ha-Ḥuřbān"),
];

/// Le titre d'affichage d'un identifiant, à défaut une mise en capitales.
pub fn display_name(id: &str) -> String {
    if let Some((_, nom)) = DISPLAY_NAMES.iter().find(|(k, _)| *k == id) {
        return nom.to_string();
    }
    id.split('-')
        .map(|mot| {
            let mut chars = mot.chars();
            match chars.next() {
                // `to_uppercase` rend un itérateur : une lettre peut en donner
                // plusieurs — « ß » devient « SS ». Ici ce sont des latins
                // simples, mais on ne suppose pas.
                Some(premiere) => premiere.to_uppercase().collect::<String>() + chars.as_str(),
                None => String::new(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Les conteneurs intermédiaires, avec ce qu'ils disent au lecteur.
///
/// `(identifiant, français, glose, rupture)`. La glose n'est posée que
/// lorsqu'elle ajoute quelque chose au pont ; la rupture, que lorsque la
/// coupure en est une.
///
/// **Le Ḥurban est le seul à en porter une.** `corpus-order.md` le nomme
/// *pivot herméneutique* : d'un côté le monde du *Bayit* vivant, de l'autre
/// le monde d'après sa destruction. La ligne ne dit donc pas seulement la
/// date — elle dit ce que ça change pour lire : au-dessus, le Temple
/// fonctionne encore dans le texte.
///
/// *Ḥurban* et *Bayit* s'écrivent **en clair, sans or**. Ni l'un ni l'autre
/// n'a de fiche, et le §2.5 est net : l'or promet une explication et la tient.
/// Un mot doré sur du vide est le défaut que `==` a été créé pour supprimer.
pub const GROUPES: [(&str, &str, Option<&str>, Option<&str>); 4] = [
    (
        "eduyot",
        "les trois témoins",
        Some("les eduyot — trois témoins au sens de Devarim 19:15"),
        None,
    ),
    ("trei-asar", "les Douze", None, None),
    (
        "igerot-lifnei-ha-hurban",
        "Lettres d'avant la destruction",
        Some("les igerot d'avant le Ḥurban — le monde du Bayit vivant"),
        None,
    ),
    (
        "igerot-aharei-ha-hurban",
        "Lettres d'après la destruction",
        Some("les igerot d'après le Ḥurban — le monde d'après le Bayit"),
        Some("Le Second Temple est détruit en 70. Ce qui précède en parle au présent."),
    ),
];

/// Le conteneur nommé, s'il est déclaré.
pub fn groupe(id: &str) -> Option<(&'static str, Option<&'static str>, Option<&'static str>)> {
    GROUPES
        .iter()
        .find(|(k, ..)| *k == id)
        .map(|(_, fr, glose, rupture)| (*fr, *glose, *rupture))
}

/// Ce qu'une section dit au lecteur, dans les deux registres.
///
/// `(identifiant, français, glose)`.
///
/// ## Pourquoi deux colonnes et non une
///
/// Le français d'un livre est un **pont de navigation** : *Bereshit* est
/// ponté vers « Genèse », que personne ne tient pour une traduction. Le champ
/// sert d'ailleurs à la recherche — on tape le mot qu'on connaît.
///
/// Mais un pont dit où l'on est, pas ce que le nom veut dire. *Torah* se
/// pontait vers « la Loi » parce que c'est ainsi qu'on la nommait en français ;
/// c'est pourtant exactement la dégradation que l'ONT décrit — *torah*,
/// l'instruction qui vise, devenue *nomos*, le code qui contraint. Son pont est
/// désormais « Torah » : le mot est reçu en français tel quel.
///
/// D'où la seconde colonne. **La règle qui les sépare est nette : en français
/// les intraduisibles sont rendus, en glose ils restent en hébreu.** L'écart
/// entre les deux est précisément ce que le projet cherche à faire voir.
///
/// La glose est absente quand elle redirait le français — *Ketouvim* est
/// « les Écrits » dans les deux registres, et une glose qui répète n'apprend rien.
///
/// ## Pourquoi ce n'est pas déduit des dossiers du vault
///
/// Les noms de dossiers portent bien un libellé — `1. torah (la Fondation)` —
/// mais leur registre est **incohérent** : « la Fondation » et « les Réalités
/// voilées » sont des gloses ONT, « Prophètes » et « Écrits » du français
/// reçu. Les prendre tels quels mélangerait les deux colonnes. Ils restent
/// utiles pour les livres, où le libellé est bien un pont.
pub const SECTIONS: [(&str, &str, Option<&str>); 7] = [
    // **Les ponts sont ceux de Gloire**, donnés le 10 décembre 2026 quand le
    // français reçu est passé en titre : « kenesset -> l'Ancienne Alliance »,
    // « berit hadashah => la Nouvelle Alliance », « Torah reste Torah »…
    // « le Rassemblement », pont jusque-là, est ce que *Kenesset* veut dire :
    // il passe dans la colonne des gloses, et le registre ONT n'en voit rien.
    ("kenesset", "l'Ancienne Alliance", Some("le Rassemblement")),
    // « la Torah, comme les Évangiles » (Gloire, 16 décembre 2026) : le mot
    // reste reçu tel quel, avec son article.
    ("torah", "la Torah", Some("la Fondation")),
    ("neviim", "les Prophètes", Some("ceux qui portent le dāvār")),
    ("ketouvim", "les Écrits", None),
    (
        "nistarot",
        "les Écrits Apocalyptiques",
        Some("les Réalités voilées"),
    ),
    (
        "berit-hadashah",
        "la Nouvelle Alliance",
        Some("la bəřīth renouvelée"),
    ),
    (
        "besorot",
        "les Évangiles",
        // **Un nom, pas une définition.** Celle d'avant — « les besorot —
        // annonce royale d'un acte accompli » — faisait cinquante-neuf signes
        // et portait un tiret cadratin : écrite pour être lue seule, elle ne
        // pouvait pas s'accoler à son pont. Décision de l'auteur, 28 novembre
        // 2026, pour que la vitrine puisse rendre les deux registres.
        //
        // Le critère que les six autres suivaient sans qu'on l'eût écrit :
        // **chaque glose répare exactement ce que le pont français rate.**
        // « Loi » rate que la Torah institue ; « Prophète » dit un devin ;
        // « apocalyptique » dit la catastrophe.
        //
        // « Évangiles » en rate deux : le registre du **héraut**, et surtout
        // le **temps** — en français « bonne nouvelle » annonce couramment ce
        // qui va venir, alors qu'une *besorah* apporte ce qui a **déjà eu
        // lieu**. « l'annonce de l'accompli » répare la seconde ; celle-ci
        // répare les deux, et la place existait.
        //
        // ⚠︎ Le §1 du `CLAUDE.md` du vault glose *Besorot* par « la
        // Fondation ». C'est juste, et **inemployable ici** : la Torah occupe
        // déjà ce mot sur le même écran. Qui le proposera aura raison sur le
        // texte et tort sur l'écran.
        Some("l'annonce royale de l'accompli"),
    ),
];

/// La glose d'une section, si elle en a une.
pub fn section(id: &str) -> Option<(&'static str, Option<&'static str>)> {
    SECTIONS
        .iter()
        .find(|(k, ..)| *k == id)
        .map(|(_, fr, glose)| (*fr, *glose))
}

/// Une section que le vault lu déclare dans son `corpus-order.md`.
///
/// La table `SECTIONS` est **publique** : elle est dans ce dépôt. Une section
/// que le public ne connaît pas — celles de l'atelier, construit depuis le
/// dépôt privé du vault — tire donc ses libellés du vault lui-même, au moment
/// où on le lit : ils voyagent avec leur contenu, et aucun n'est écrit ici.
/// Décidé par Gloire le 10 décembre 2026.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeclaredSection {
    pub title: String,
    pub bridge: Option<String>,
}

/// Les libellés qu'un corpus affiche.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CorpusLabels {
    pub title: String,
    pub french: Option<String>,
    pub glose: Option<String>,
}

/// Les sections que `corpus-order.md` déclare, par l'identifiant de leur
/// conteneur. Une section s'y déclare ainsi :
///
/// ```text
/// ## Titre tel qu'il s'écrit — ce qu'elle contient (numéros)
/// Conteneur : `4. identifiant`
/// Pont français : **le pont** — commentaire libre
/// ```
///
/// Seul un titre qui nomme son conteneur déclare une section : les autres
/// titres du fichier sont de la prose.
pub fn declared_sections(text: &str) -> BTreeMap<String, DeclaredSection> {
    let mut declared = BTreeMap::new();
    let mut current: Option<PendingSection> = None;
    for line in text.lines() {
        if let Some(heading) = line.strip_prefix("## ") {
            store(&mut declared, current.take());
            let title = heading.split(" — ").next().unwrap_or(heading).trim();
            current = (!title.is_empty()).then(|| PendingSection {
                title: title.to_string(),
                container: None,
                bridge: None,
            });
            continue;
        }
        let Some(section) = current.as_mut() else {
            continue;
        };
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("Conteneur :") {
            section.container = between(rest, "`", "`").map(without_number_prefix);
        } else if let Some(rest) = line.strip_prefix("Pont français :") {
            section.bridge = between(rest, "**", "**").map(str::to_string);
        }
    }
    store(&mut declared, current);
    declared
}

/// Les sections déclarées par le vault qu'on construit. Un vault sans
/// `corpus-order.md` n'en déclare aucune : ce n'est pas une erreur.
/// **Les noms courts des livres** — décision de Gloire, 11 décembre 2026 : la
/// pastille de lecture dit « Divrei » plutôt que « Divrei Hayamim »
/// quand le pont est éteint.
///
/// Ils vivent dans la colonne `Court` des tables de `corpus-order.md` : c'est
/// le seul registre par livre des deux côtés du vault, et le privé a le droit
/// de le faire diverger — le chemin des sections (`read_declared_sections`).
/// **Le livre est d'abord son numéro**, la colonne `#` (16/12/26). La cellule
/// `Livre` porte le pont entre parenthèses — « *Shemot* (Exode) » — et le nom
/// dans la graphie réformée (*Ḥawwah*), quand l'identifiant du dossier garde
/// l'ancienne (`chavah`) jusqu'à l'étape 5 : relier par le nom n'en trouvait
/// que 9 sur 70. Le numéro ne bouge pas. À défaut de colonne `#`, la cellule
/// `Livre`, italique et pont retirés, ramenée à l'identifiant par
/// `inline::book_id_slug`. **Une cellule vide n'est pas un nom** : le titre
/// ONT reste.
pub fn read_short_names(root: &Path) -> ShortNames {
    std::fs::read_to_string(root.join(CORPUS_ORDER))
        .map(|text| short_names(&text))
        .unwrap_or_default()
}

/// Les noms courts déclarés, par numéro de livre et, à défaut, par
/// identifiant — et le titre complet, par numéro.
///
/// **Le titre vient du même endroit que le nom court** (16/12/26). Les titres
/// émis venaient de la §2.6 du `CLAUDE.md` du vault, restée en arrière
/// (*Chanokh*, *Machazeh Yohanan*), quand la table déclare déjà *Ḥanokh*,
/// *Maḥazeh Yohanan* : « Noms complets » aurait montré deux graphies à côté
/// des noms courts. Une seule source, et l'écart ne peut plus revenir. La
/// §2.6 garde son rôle pour reconnaître les renvois dans le texte.
#[derive(Debug, Default, Clone)]
pub struct ShortNames {
    pub by_slot: BTreeMap<u32, String>,
    pub by_id: BTreeMap<String, String>,
    pub title_by_slot: BTreeMap<u32, String>,
}

impl ShortNames {
    /// Le nom court d'un livre : par son numéro d'abord, son identifiant
    /// ensuite.
    pub fn get(&self, slot: u32, id: &str) -> Option<&String> {
        self.by_slot.get(&slot).or_else(|| self.by_id.get(id))
    }

    /// Le titre complet que la table déclare pour ce numéro.
    pub fn title(&self, slot: u32) -> Option<&String> {
        self.title_by_slot.get(&slot)
    }
}

/// Le titre d'une cellule `Livre` : la partie en italique, sans le pont entre
/// parenthèses — « *Shemot* (Exode) » → « Shemot ».
fn title_of_cell(cell: &str) -> Option<String> {
    let title = match cell.strip_prefix('*').and_then(|rest| rest.split_once('*')) {
        Some((italic, _)) => italic,
        None => cell.split(" (").next().unwrap_or(cell),
    }
    .trim();
    (!title.is_empty()).then(|| title.to_string())
}

/// Où en est la lecture d'une table de `corpus-order.md`.
enum TableState {
    /// Hors d'une table.
    Outside,
    /// Une table sans colonne `Court` : elle ne déclare rien.
    Ignored,
    /// Une table qui déclare des noms courts — les colonnes `Livre` et `Court`.
    Reading {
        slot: Option<usize>,
        book: usize,
        short: usize,
    },
}

pub fn short_names(text: &str) -> ShortNames {
    let mut names = ShortNames::default();
    let mut state = TableState::Outside;
    for line in text.lines() {
        let line = line.trim();
        if !line.starts_with('|') {
            state = TableState::Outside;
            continue;
        }
        let cells: Vec<&str> = line.trim_matches('|').split('|').map(str::trim).collect();
        match state {
            TableState::Outside => {
                let slot = cells.iter().position(|c| *c == "#");
                let book = cells.iter().position(|c| *c == "Livre");
                let short = cells.iter().position(|c| *c == "Court");
                state = match (book, short) {
                    (Some(book), Some(short)) => TableState::Reading { slot, book, short },
                    _ => TableState::Ignored,
                };
            }
            TableState::Ignored => {}
            TableState::Reading { slot, book, short } => {
                let separator = cells
                    .iter()
                    .all(|c| !c.is_empty() && c.chars().all(|ch| ch == '-' || ch == ':'));
                if separator {
                    continue;
                }
                let (Some(name), Some(value)) = (cells.get(book), cells.get(short)) else {
                    continue;
                };
                let number = slot
                    .and_then(|i| cells.get(i))
                    .and_then(|c| c.parse::<u32>().ok());
                if let (Some(n), Some(title)) = (number, title_of_cell(name)) {
                    names.title_by_slot.insert(n, title);
                }
                if value.is_empty() {
                    continue;
                }
                if let Some(n) = number {
                    names.by_slot.insert(n, (*value).to_string());
                    continue;
                }
                let without_bridge = name.split(" (").next().unwrap_or(name);
                let id =
                    crate::inline::book_id_slug(without_bridge.trim().trim_matches('*').trim());
                if !id.is_empty() {
                    names.by_id.insert(id, (*value).to_string());
                }
            }
        }
    }
    names
}

pub fn read_declared_sections(root: &Path) -> BTreeMap<String, DeclaredSection> {
    std::fs::read_to_string(root.join(CORPUS_ORDER))
        .map(|text| declared_sections(&text))
        .unwrap_or_default()
}

/// Le titre, le pont et la glose d'un corpus.
///
/// **Une déclaration ne réécrit jamais un libellé public** : les tables de ce
/// dépôt d'abord, ce que le vault déclare ensuite, le slug à défaut.
pub fn corpus_labels(id: &str, declared: &BTreeMap<String, DeclaredSection>) -> CorpusLabels {
    let declaration = declared.get(id);
    let title = DISPLAY_NAMES
        .iter()
        .find(|(k, _)| *k == id)
        .map(|(_, name)| (*name).to_string())
        .or_else(|| declaration.map(|d| d.title.clone()))
        .unwrap_or_else(|| display_name(id));
    let (french, glose) = match section(id) {
        Some((french, glose)) => (
            (!french.is_empty()).then(|| french.to_string()),
            glose.map(str::to_string),
        ),
        None => (declaration.and_then(|d| d.bridge.clone()), None),
    };
    CorpusLabels {
        title,
        french,
        glose,
    }
}

struct PendingSection {
    title: String,
    container: Option<String>,
    bridge: Option<String>,
}

fn store(declared: &mut BTreeMap<String, DeclaredSection>, section: Option<PendingSection>) {
    if let Some(PendingSection {
        title,
        container: Some(container),
        bridge,
    }) = section
    {
        declared.insert(container, DeclaredSection { title, bridge });
    }
}

/// Le texte entre deux balises, s'il n'est pas vide.
fn between<'a>(text: &'a str, open: &str, close: &str) -> Option<&'a str> {
    let start = text.find(open)? + open.len();
    let end = text[start..].find(close)? + start;
    let inside = text[start..end].trim();
    (!inside.is_empty()).then_some(inside)
}

/// `4. sefer-ha-dugma` → `sefer-ha-dugma`.
fn without_number_prefix(container: &str) -> String {
    container
        .trim_start_matches(|c: char| c.is_ascii_digit())
        .trim_start_matches('.')
        .trim()
        .to_string()
}

/// Ce que le nom ONT d'un livre veut dire.
///
/// Seuls les livres dont le nom **dit quelque chose** en ont une. *Marqus* n'a
/// pas de sens à rendre — c'est un nom d'homme, et son pont vers « Marc »
/// suffit. *Machazeh Yohanan*, lui, nomme une modalité de vision que le mot
/// « Apocalypse » ne porte pas.
pub const GLOSES: [(&str, &str); 24] = [
    ("bereshit-ha-yohanan", "le Bereshit de Yohanan"),
    ("gevurot-ha-neviim", "les gevurot de YHWH par ses neviim"),
    ("el-ha-romiyim", "aux Romiyim"),
    ("el-ha-qorintiyim-alef", "aux Qorintiyim, première"),
    ("el-ha-qorintiyim-bet", "aux Qorintiyim, seconde"),
    ("el-ha-galatiyim", "aux Galatiyim"),
    ("el-ha-efesiyim", "aux Efesiyim"),
    ("el-ha-filipiyim", "aux Filipiyim"),
    ("el-ha-qolossiyim", "aux Qolossiyim"),
    ("el-ha-tessaloniqiyim-alef", "aux Tessaloniqiyim, première"),
    ("el-ha-tessaloniqiyim-bet", "aux Tessaloniqiyim, seconde"),
    ("el-filemon", "à Filemon"),
    ("igeret-yaaqov", "igeret de Ya'aqov"),
    ("igeret-kefa-alef", "première igeret de Kefa"),
    ("igeret-kefa-bet", "seconde igeret de Kefa"),
    ("igeret-ha-ivrim", "igeret aux Ivrim"),
    ("el-timotiyos-alef", "à Timotiyos, première"),
    ("el-timotiyos-bet", "à Timotiyos, seconde"),
    ("el-titos", "à Titos"),
    ("igeret-yohanan-alef", "première igeret de Yohanan"),
    ("igeret-yohanan-bet", "deuxième igeret de Yohanan"),
    ("igeret-yohanan-gimel", "troisième igeret de Yohanan"),
    ("igeret-yehudah", "igeret de Yehudah"),
    // Celui qui porte le plus. « Apocalypse » est le pont — c'est le mot que
    // le lecteur cherche — mais il traduit *apokalypsis*, que le §2 écarte
    // explicitement : « ne pas utiliser *giluy*, calque du grec ». Le nom ONT
    // dit autre chose, et la glose est le seul endroit où il peut le dire.
    (
        "machazeh-yohanan",
        "le machazeh de Yohanan — la vision intérieure",
    ),
];

/// La glose d'un livre, s'il en a une.
pub fn glose(id: &str) -> Option<&'static str> {
    GLOSES.iter().find(|(k, _)| *k == id).map(|(_, g)| *g)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Une section **fictive** : rien de l'atelier réel n'entre dans ce dépôt
    /// public, pas même dans ses épreuves.
    const DECLARATIONS: &str = "\
# Ordre canonique

## Kenesset — Torah (01-06)

| 01 | *Bereshit* |

## Sefer ha-Dugma — Exemples (90 et au-delà)

Conteneur : `4. sefer-ha-dugma`

Pont français : **le Livre d'exemple** — un commentaire libre.

### Une sous-section de prose

## Les livres sans texte
";

    #[test]
    fn a_declared_section_carries_its_title_and_bridge() {
        let declared = declared_sections(DECLARATIONS);
        assert_eq!(
            declared.get("sefer-ha-dugma"),
            Some(&DeclaredSection {
                title: "Sefer ha-Dugma".to_string(),
                bridge: Some("le Livre d'exemple".to_string()),
            })
        );
    }

    /// Une table **fictive** — aucun nom court réel n'entre dans ce dépôt.
    const SHORT_NAMES: &str = "\
# Ordre canonique

| # | Livre | Hébreu | Court |
|---|---|---|---|
| 35 | *Divrei Hayamim* | דִּבְרֵי הַיָּמִים | Divrei |
| 36 | *Sefer ha-Dugma* | | |
| 37 | *Sefer ha-ʿEdut* | | ʿEdut |
| 38 | *Sefer ha-ʾOt* | | ʾOt |
| 39 | *Sefer ha-Ruaḥ* | | Ruaḥ |

| # | Livre | Court |
|---|---|---|
";

    /// La même table **sans** colonne `#` : le livre n'a que son nom.
    const SHORT_NAMES_BY_NAME: &str = "\
| Livre | Court |
|---|---|
| *Divrei Hayamim* (Chroniques) | Divrei |
| *Sefer ha-ʿEdut* | ʿEdut |
| *Sefer ha-ʾOt* | ʾOt |
| *Sefer ha-Ruaḥ* | Ruaḥ |
";

    #[test]
    fn the_two_sources_paths_agree() {
        assert_eq!(SOURCES, crate::sources::SOURCES);
    }

    #[test]
    fn a_short_name_comes_from_the_court_column() {
        let names = short_names(SHORT_NAMES);
        assert_eq!(
            names.get(35, "divrei-hayamim").map(String::as_str),
            Some("Divrei")
        );
    }

    /// **Le numéro relie, pas le nom** (16/12/26). La cellule porte le pont
    /// entre parenthèses et le nom dans la graphie réformée, quand
    /// l'identifiant garde l'ancienne : par le nom, 9 livres sur 70
    /// trouvaient le leur. Par le numéro, tous.
    #[test]
    fn the_slot_links_a_row_whatever_its_name_says() {
        let text = "| # | Livre | Court |\n|---|---|---|\n| 36 | *Sefer ha-Ḥawwah* (Livre d'exemple) | Ḥawwah |\n";
        let names = short_names(text);
        assert_eq!(
            names.get(36, "sefer-ha-chavah").map(String::as_str),
            Some("Ḥawwah")
        );
    }

    /// Les identifiants de livre sont de l'ASCII : ni demi-anneau ni lettre
    /// savante. La clé non plus, sinon un titre à ayin, à alef ou à het
    /// n'atteint jamais son livre.
    #[test]
    fn a_short_name_key_has_the_form_of_a_book_id() {
        let names = short_names(SHORT_NAMES_BY_NAME);
        assert_eq!(
            names.get(0, "sefer-ha-edut").map(String::as_str),
            Some("ʿEdut")
        );
        assert_eq!(names.get(0, "sefer-ha-ot").map(String::as_str), Some("ʾOt"));
        assert_eq!(
            names.get(0, "sefer-ha-ruah").map(String::as_str),
            Some("Ruaḥ")
        );
        assert!(names.by_id.keys().all(|k| k.is_ascii()), "{names:?}");
    }

    /// Sans colonne `#`, le pont entre parenthèses ne fait pas partie du nom.
    #[test]
    fn the_bridge_in_parentheses_is_not_part_of_the_name() {
        let names = short_names(SHORT_NAMES_BY_NAME);
        assert_eq!(
            names.get(0, "divrei-hayamim").map(String::as_str),
            Some("Divrei")
        );
    }

    /// Le titre est la partie en italique, sans le pont, et il est lu même
    /// quand la cellule `Court` est vide.
    #[test]
    fn the_title_is_the_italic_part_of_the_cell() {
        let names = short_names(SHORT_NAMES);
        assert_eq!(names.title(35).map(String::as_str), Some("Divrei Hayamim"));
        assert_eq!(names.title(36).map(String::as_str), Some("Sefer ha-Dugma"));
        let text = "| # | Livre | Court |\n|---|---|---|\n| 36 | *Sefer ha-Ḥawwah* (Livre d'exemple) | Ḥawwah |\n";
        assert_eq!(
            short_names(text).title(36).map(String::as_str),
            Some("Sefer ha-Ḥawwah")
        );
    }

    #[test]
    fn an_empty_cell_is_not_a_name() {
        assert!(short_names(SHORT_NAMES).get(36, "sefer-ha-dugma").is_none());
    }

    #[test]
    fn a_table_without_a_court_column_declares_nothing() {
        let text = "| # | Livre | Hébreu |\n|---|---|---|\n| 01 | *Bereshit* | בְּרֵאשִׁית |\n";
        let names = short_names(text);
        assert!(names.by_slot.is_empty() && names.by_id.is_empty());
    }

    #[test]
    fn a_heading_without_container_declares_nothing() {
        let declared = declared_sections(DECLARATIONS);
        assert_eq!(declared.len(), 1, "{declared:?}");
        assert!(!declared.contains_key("kenesset"));
    }

    #[test]
    fn an_unknown_section_takes_its_declaration() {
        let labels = corpus_labels("sefer-ha-dugma", &declared_sections(DECLARATIONS));
        assert_eq!(labels.title, "Sefer ha-Dugma");
        assert_eq!(labels.french.as_deref(), Some("le Livre d'exemple"));
        assert_eq!(labels.glose, None);
    }

    #[test]
    fn a_declaration_never_rewrites_a_public_label() {
        let mut declared = declared_sections(DECLARATIONS);
        declared.insert(
            "berit-hadashah".to_string(),
            DeclaredSection {
                title: "Autre titre".to_string(),
                bridge: Some("autre pont".to_string()),
            },
        );
        let labels = corpus_labels("berit-hadashah", &declared);
        assert_eq!(labels.title, "Bəřīth Ḥădāshāh");
        assert_eq!(labels.french.as_deref(), Some("la Nouvelle Alliance"));
        assert_eq!(labels.glose.as_deref(), Some("la bəřīth renouvelée"));
    }

    #[test]
    fn without_declaration_the_slug_and_nothing_else() {
        let labels = corpus_labels("sefer-ha-dugma", &BTreeMap::new());
        assert_eq!(labels.title, "Sefer Ha Dugma");
        assert_eq!(labels.french, None);
    }

    #[test]
    fn les_noms_declares_l_emportent() {
        assert_eq!(display_name("neviim"), "Nəvīʾīm");
        assert_eq!(display_name("trei-asar"), "Təřé ʿĀsāř");
    }

    #[test]
    fn le_reste_se_met_en_capitales() {
        assert_eq!(display_name("bereshit"), "Bereshit");
        assert_eq!(display_name("sefar-gibbaraya"), "Sefar Gibbaraya");
    }

    /// **Une glose est un nom, pas une définition.**
    ///
    /// Le 28 novembre 2026, `besorot` portait « les besorot — annonce royale
    /// d'un acte accompli » : cinquante-neuf signes et un tiret cadratin. Juste
    /// comme définition, inutilisable dès qu'on a voulu l'accoler à son pont
    /// pour la vitrine — « glose (français) » dépassait la largeur d'un iPhone.
    ///
    /// Le défaut ne se voyait nulle part tant que les deux registres
    /// s'excluaient : chacun tenait seul. ==C'est l'arrivée d'un troisième
    /// usage qui a rendu visible ce qu'une colonne portait depuis le début.==
    ///
    /// Le seuil vient de la mesure et non d'un chiffre rond : la plus longue
    /// paire qui tient à l'écran est « les Réalités voilées (Écrits
    /// apocatalyptiques) », 44 signes, dont 20 de glose. On laisse de la marge
    /// à 32 — assez pour un nom, trop peu pour une phrase.
    #[test]
    fn une_glose_est_un_nom_et_non_une_definition() {
        const MAX: usize = 32;
        for (id, francais, glose) in SECTIONS {
            let Some(glose) = glose else { continue };
            assert!(
                glose.chars().count() <= MAX,
                "la glose de `{id}` fait {} signes (max {MAX}) : « {glose} ». \
                 Accolée à « {francais} », elle ne tiendra pas sur la vitrine.",
                glose.chars().count()
            );
            assert!(
                !glose.contains('—'),
                "la glose de `{id}` porte un tiret cadratin : « {glose} ». \
                 C'est la marque d'une définition, pas d'un nom."
            );
        }
    }

    /// La glose ne redit pas le pont — sinon la vitrine afficherait
    /// « Écrits (Écrits) ». La garde existe aussi côté app, dans `Registre` ;
    /// celle-ci refuse la donnée en amont, pour que le cas ne se pose pas.
    #[test]
    fn aucune_glose_ne_redit_son_pont() {
        for (id, francais, glose) in SECTIONS {
            let Some(glose) = glose else { continue };
            assert!(
                !glose.eq_ignore_ascii_case(francais),
                "la glose de `{id}` redit son pont : « {glose} »"
            );
        }
    }
}

#[cfg(test)]
mod workshop_tests {
    use super::*;

    /// **L'invariant qui protège le texte non relu.**
    ///
    /// Sans demande explicite, les arbres sont ceux qui se publient — et l'atelier
    /// n'y est pas. Si cette épreuve rougissait, le prochain `corpus.sh` pousserait
    /// 183 unités non relues sur `ontbible.com`, servies en clair.
    #[test]
    fn unrequested_workshop_is_not_in_the_list() {
        let liste = arbres_avec(false);
        assert_eq!(liste.len(), TREES.len());
        assert!(
            !liste.iter().any(|(s, _)| *s == Status::Atelier),
            "l'atelier est dans la liste sans avoir été demandé : {liste:?}"
        );
        assert!(!liste.iter().any(|(_, d)| *d == SKELETON));
    }

    /// Et l'épreuve qui rend la précédente utile : demandé, il y est.
    ///
    /// Sans celle-ci, une `arbres_avec` qui ne rendrait **jamais** l'atelier
    /// passerait aussi — et le corpus d'atelier serait identique au public, sans
    /// que rien ne le dise.
    #[test]
    fn requested_workshop_is_in_the_list() {
        let liste = arbres_avec(true);
        assert_eq!(liste.len(), TREES.len() + 1);
        assert_eq!(liste.last(), Some(&WORKSHOP));
        assert_eq!(WORKSHOP.1, SKELETON);
    }

    /// L'atelier vient **après** les deux autres, et l'ordre n'est pas cosmétique.
    ///
    /// `read_chapters` garde la première unité rencontrée pour une clé donnée, sauf
    /// à remplacer un `Locked` par un `Brouillon`. Mettre l'atelier en tête lui
    /// ferait masquer une unité validée portant le même identifiant — on lirait la
    /// version d'atelier d'un texte déjà verrouillé, sans le savoir.
    #[test]
    fn workshop_comes_after_the_published() {
        let liste = arbres_avec(true);
        let position = |s: Status| liste.iter().position(|(st, _)| *st == s);
        assert!(position(Status::Atelier) > position(Status::Locked));
        assert!(position(Status::Atelier) > position(Status::Brouillon));
    }

    #[test]
    fn what_ont_workshop_means() {
        for refuse in [None, Some(""), Some("0")] {
            assert!(
                !workshop_requested_from(refuse),
                "{refuse:?} a demandé l'atelier"
            );
        }
        for accepte in ["1", "true", "oui", "yes", "atelier"] {
            assert!(
                workshop_requested_from(Some(accepte)),
                "{accepte:?} n'a pas demandé l'atelier"
            );
        }
    }

    /// Le nom neuf l'emporte, l'ancien sert de repli, et un nom neuf vide ne
    /// masque pas l'ancien (#929).
    #[test]
    fn le_drapeau_se_lit_sous_ses_deux_noms() {
        assert_eq!(renamed_flag(Some("1"), Some("0")), Some("1"));
        assert_eq!(renamed_flag(None, Some("1")), Some("1"));
        assert_eq!(renamed_flag(Some(""), Some("1")), Some("1"));
        assert_eq!(renamed_flag(Some("0"), Some("1")), Some("0"));
        assert_eq!(renamed_flag(None, None), None);
        assert!(workshop_requested_from(renamed_flag(None, Some("1"))));
    }

    /// Chaque arbre a son statut, et deux arbres ne partagent pas le même.
    ///
    /// C'est ce qui remplace le `if etat == "locked" { … } else { … }` : la table
    /// est la source, et une table où deux dossiers porteraient le même statut
    /// rendrait l'un des deux indistinguable de l'autre dans le corpus produit.
    #[test]
    fn chaque_arbre_a_son_propre_statut() {
        let liste = arbres_avec(true);
        let mut statuts: Vec<Status> = liste.iter().map(|(s, _)| *s).collect();
        let avant = statuts.len();
        statuts.dedup();
        assert_eq!(statuts.len(), avant, "deux arbres partagent un statut");

        let mut dossiers: Vec<&str> = liste.iter().map(|(_, d)| *d).collect();
        dossiers.sort_unstable();
        let avant = dossiers.len();
        dossiers.dedup();
        assert_eq!(dossiers.len(), avant, "deux statuts partagent un dossier");
    }
}

#[cfg(test)]
mod tests_du_rangement {
    use super::*;

    /// Un vault de papier, effacé en sortant.
    struct Scratch(PathBuf);

    impl Scratch {
        fn new() -> Self {
            use std::sync::atomic::{AtomicU32, Ordering};
            static NEXT: AtomicU32 = AtomicU32::new(0);
            let path = std::env::temp_dir().join(format!(
                "ont-corpus-{}-{}",
                std::process::id(),
                NEXT.fetch_add(1, Ordering::Relaxed)
            ));
            let _ = std::fs::remove_dir_all(&path);
            std::fs::create_dir_all(&path).expect("le dossier temporaire");
            Self(path)
        }

        fn write(&self, relative: &str) {
            let path = self.0.join(relative);
            std::fs::create_dir_all(path.parent().expect("un parent")).expect("le dossier");
            std::fs::write(path, "# Unité\n").expect("le fichier");
        }
    }

    impl Drop for Scratch {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    /// L'ancien rangement se lit toujours depuis la racine.
    #[test]
    fn sans_corpus_les_arbres_se_lisent_a_la_racine() {
        let v = Scratch::new();
        v.write("locked/livre/unite-1.md");
        assert_eq!(corpus_root(&v.0), Ok(v.0.clone()));
    }

    /// Le nouveau rangement se lit depuis `corpus/`.
    #[test]
    fn avec_corpus_les_arbres_se_lisent_dessous() {
        let v = Scratch::new();
        v.write("corpus/locked/livre/unite-1.md");
        assert_eq!(corpus_root(&v.0), Ok(v.0.join(CORPUS)));
    }

    /// Un dossier vide laissé par le déménagement n'est pas une unité.
    #[test]
    fn un_ancien_arbre_vide_ne_bloque_pas() {
        let v = Scratch::new();
        v.write("corpus/locked/livre/unite-1.md");
        std::fs::create_dir_all(v.0.join("in-writing/livre")).expect("le dossier");
        std::fs::write(v.0.join("in-writing/.DS_Store"), "").expect("le fichier");
        assert_eq!(corpus_root(&v.0), Ok(v.0.join(CORPUS)));
    }

    /// **Un lien symbolique ne se descend pas.** Un lien vers la racine du
    /// vault, laissé dans un ancien arbre, ferait relire tout `corpus/` à
    /// travers lui, et la garde prendrait ces unités pour des restes.
    #[cfg(unix)]
    #[test]
    fn un_lien_vers_un_parent_ne_se_descend_pas() {
        let v = Scratch::new();
        v.write("corpus/locked/livre/unite-1.md");
        std::fs::create_dir_all(v.0.join("locked")).expect("le dossier");
        std::os::unix::fs::symlink(&v.0, v.0.join("locked/boucle")).expect("le lien");
        assert_eq!(corpus_root(&v.0), Ok(v.0.join(CORPUS)));
    }

    /// L'arbre se lit sous son nouveau nom.
    #[test]
    fn drafts_se_lit() {
        let v = Scratch::new();
        v.write("drafts/livre/unite-1.md");
        assert_eq!(dossier_d_arbre(&v.0, "drafts"), v.0.join("drafts"));
        assert_eq!(verifier_les_noms_d_arbre(&v.0), Ok(()));
    }

    /// **Pendant la transition, l'ancien nom se lit encore.**
    #[test]
    fn brouillons_se_lit_encore() {
        let v = Scratch::new();
        v.write("brouillons/livre/unite-1.md");
        assert_eq!(dossier_d_arbre(&v.0, "drafts"), v.0.join("brouillons"));
        assert_eq!(verifier_les_noms_d_arbre(&v.0), Ok(()));
    }

    /// Un nouveau dossier vide laissé à côté de l'ancien ne le masque pas.
    #[test]
    fn un_drafts_vide_ne_masque_pas_brouillons() {
        let v = Scratch::new();
        v.write("brouillons/livre/unite-1.md");
        std::fs::create_dir_all(v.0.join("drafts/livre")).expect("le dossier");
        std::fs::write(v.0.join("drafts/.DS_Store"), "").expect("le fichier");
        assert_eq!(dossier_d_arbre(&v.0, "drafts"), v.0.join("brouillons"));
        assert_eq!(verifier_les_noms_d_arbre(&v.0), Ok(()));
    }

    /// **Les deux noms habités arrêtent tout, et les deux sont nommés.**
    #[test]
    fn les_deux_noms_habites_rougissent() {
        let v = Scratch::new();
        v.write("drafts/livre/unite-1.md");
        v.write("brouillons/livre/unite-2.md");
        let erreur = verifier_les_noms_d_arbre(&v.0).expect_err("deux noms habités");
        assert!(erreur.contains("brouillons"), "{erreur}");
        assert!(erreur.contains("drafts"), "{erreur}");
    }

    /// Un arbre sans ancien nom se lit tel quel.
    #[test]
    fn un_arbre_sans_ancien_nom_ne_change_pas() {
        let v = Scratch::new();
        v.write("brouillons/livre/unite-1.md");
        assert_eq!(dossier_d_arbre(&v.0, "locked"), v.0.join("locked"));
    }

    /// Un `drafts/` resté à côté de `corpus/` arrête tout, comme `brouillons/`.
    #[test]
    fn un_drafts_reste_a_cote_de_corpus_rougit() {
        let v = Scratch::new();
        v.write("corpus/locked/livre/unite-1.md");
        v.write("drafts/livre/unite-2.md");
        let erreur = corpus_root(&v.0).expect_err("deux rangements à la fois");
        assert!(erreur.contains("drafts/livre/unite-2.md"), "{erreur}");
    }

    /// **Une unité restée à côté de `corpus/` arrête tout, et elle est nommée.**
    ///
    /// Sans cette garde, elle serait ignorée : le corpus perdrait une unité sans
    /// qu'aucun message ne le dise.
    #[test]
    fn une_unite_restee_a_cote_de_corpus_rougit_et_se_nomme() {
        let v = Scratch::new();
        v.write("corpus/locked/livre/unite-1.md");
        v.write("brouillons/livre/unite-2.md");
        let erreur = corpus_root(&v.0).expect_err("deux rangements à la fois");
        assert!(erreur.contains("brouillons/livre/unite-2.md"), "{erreur}");
        assert!(erreur.contains("1 fichier(s)"), "{erreur}");
    }
}
