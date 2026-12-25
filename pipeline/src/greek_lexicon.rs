//! Le lexique grec (#1063) — `lexique/grec/*.md` devient
//! `dist/lexiques/grc/index.json` et ses parts.
//!
//! ## Pourquoi un module, et pas des entrées de glossaire
//!
//! 4 952 fiches, 21 Mo de corps rendus. Dans `glossary.json`, elles auraient
//! fait décoder 23 Mo à chaque ouverture du Lexique — et aux versions de l'app
//! déjà installées, qui lisent le corpus publié sans rien savoir du grec.
//! Elles vivent donc dans leurs fichiers : un index lu tout de suite, des
//! parts lues à l'ouverture d'une fiche. Le schéma est arrêté avec iOS, le site
//! et Android (25 décembre 2026).
//!
//! ## Ce qui arrête la construction, et pourquoi
//!
//! Une clé de table qui ne retombe sur aucune fiche, une nature ou un thème
//! hors liste, une fiche sans forme grecque, deux fiches sur la même clé, une
//! clé hors de `[a-z0-9-]`. Chacun de ces cas produirait un mot qui n'ouvre
//! rien, un filtre de trop, ou une adresse publique qui casse — sans que la
//! liseuse puisse le dire.
//!
//! ## La majuscule ne veut rien dire ici
//!
//! Dans `lexique/`, une majuscule fait d'une fiche un porteur (un Shem). Dans
//! `lexique/grec/`, non : *Khristos*, *Satanas*, *Alfa* sont des mots. La
//! première mesure, faite en versant ces fiches dans `lexique/`, en avait
//! envoyé vingt-sept chez les Shemot.

use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::path::Path;

use unicode_normalization::UnicodeNormalization;

use crate::inline::slugify;
use crate::schema::{Block, LexiconIndexEntry, LexiconIndexFile, LexiconPartFile};

/// Le dossier des fiches, relatif au vault.
pub const VAULT_DIR: &str = "lexique/grec";

/// Les tables mot → fiche, une par témoin et par livre, relatives au vault.
///
/// Seuls les **sous-dossiers** sont des témoins : un fichier posé à la racine
/// (`corrections-macula.tsv`) n'est pas une table.
pub const TABLES_DIR: &str = "sources/fiches-grecques";

/// Le code de langue — le dossier de sortie, et le préfixe des clés.
pub const LANGUAGE: &str = "grc";

/// Ce qu'une table écrit devant une clé de mot : `grec/karpos`.
const TABLE_WORD_PREFIX: &str = "grec/";

/// **Le plafond d'une part, en octets de JSON.**
///
/// Demandé par iOS : une part par lettre aurait pesé plusieurs Mo pour `a`,
/// `e`, `k`, `p`, et l'ouverture d'une fiche aurait relu ce que l'index venait
/// d'éviter. Une part qui ne porte qu'une fiche peut le dépasser — elle ne se
/// coupe pas.
pub const PART_CAP: usize = 200 * 1024;

/// Les dix-sept thèmes, liste fermée du vault (#1064).
pub const THEMES: [&str; 17] = [
    "bêtes et plantes",
    "corps",
    "famille",
    "justice et faute",
    "maison et objets",
    "métiers et commerce",
    "mouvement et geste",
    "nourriture",
    "parole",
    "pensée et désir",
    "petits mots",
    "royauté et guerre",
    "taille et qualité",
    "temps et nombres",
    "Temple et offrande",
    "terre et ciel",
    "vie et mort",
];

/// Une fiche grecque, lue.
#[derive(Debug, Clone, PartialEq)]
pub struct GreekFiche {
    pub key: String,
    pub title: String,
    pub form: String,
    pub strong: Option<String>,
    pub nature: Option<String>,
    pub theme: Option<String>,
    pub forms: Vec<String>,
    pub blocks: Vec<Block>,
}

/// La clé publique d'un nom de fichier : `grc-` et le nom replié.
pub fn key_of(stem: &str) -> String {
    format!("{LANGUAGE}-{}", slugify(stem))
}

/// Une clé publique ne porte que `[a-z0-9-]` : elle devient une adresse.
pub fn is_public_key(key: &str) -> bool {
    !key.is_empty()
        && key
            .chars()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-')
}

fn is_greek(c: char) -> bool {
    matches!(c, '\u{0370}'..='\u{03FF}' | '\u{1F00}'..='\u{1FFF}')
}

/// `G1085 · γένος` → `(Some("G1085"), "γένος")` ; `— · γένημα` → `(None, …)`.
///
/// `None` quand la ligne n'a pas cette forme : un numéro mal lu vaut moins
/// que pas de numéro, et une forme absente arrête la construction plus haut.
fn greek_source(texte: &str) -> Option<(Option<String>, String)> {
    let mut dedans = false;
    for ligne in texte.lines() {
        let t = ligne.trim();
        if let Some(titre) = t.strip_prefix("## ") {
            dedans = titre.trim().eq_ignore_ascii_case("source");
            continue;
        }
        if !dedans || t.is_empty() {
            continue;
        }
        let (numero, forme) = t.split_once('·')?;
        let (numero, forme) = (numero.trim(), forme.trim());
        if !forme.chars().any(is_greek) {
            return None;
        }
        let strong = match numero {
            "—" => None,
            n if n.starts_with('G') && n[1..].starts_with(|c: char| c.is_ascii_digit()) => {
                Some(n.to_string())
            }
            _ => return None,
        };
        return Some((strong, forme.nfc().collect()));
    }
    None
}

/// Une fiche, de son texte. `Err` nomme la fiche et ce qui manque.
pub fn read_fiche(stem: &str, texte: &str) -> Result<GreekFiche, String> {
    let key = key_of(stem);
    if !is_public_key(&key) {
        return Err(format!(
            "`{VAULT_DIR}/{stem}.md` : la clé `{key}` sort de [a-z0-9-] — elle devient une adresse publique"
        ));
    }
    let (strong, form) = greek_source(texte).ok_or_else(|| {
        format!("`{VAULT_DIR}/{stem}.md` : `## Source` ne porte pas « G… · forme grecque » ni « — · forme grecque »")
    })?;
    let nature = crate::reference::declared_nature(texte, stem)?;
    let theme = crate::reference::source_field(texte, "Thème");
    if let Some(t) = &theme {
        if !THEMES.contains(&t.as_str()) {
            return Err(format!(
                "`{VAULT_DIR}/{stem}.md` déclare « Thème : {t} », hors de la liste fermée des dix-sept"
            ));
        }
    }
    let (forms, _refus) = crate::reference::formes_et_refus(texte);
    let blocks =
        crate::reference::blocs_de_prose(&crate::reference::without_machine_sections(texte));
    Ok(GreekFiche {
        key,
        title: crate::reference::titre_de_fiche(texte).unwrap_or_else(|| stem.to_string()),
        form,
        strong,
        nature,
        theme,
        forms,
        blocks,
    })
}

/// Toutes les fiches de `lexique/grec/`, triées par clé. Un dossier absent
/// n'en porte aucune — le vault d'avant le grec construit comme avant.
pub fn read_fiches(racine: &Path) -> Result<Vec<GreekFiche>, String> {
    let chemins = crate::reference::fiche_files(&racine.join(VAULT_DIR))?;
    let mut fiches = Vec::with_capacity(chemins.len());
    let mut erreurs = Vec::new();
    for chemin in chemins {
        let stem = chemin
            .file_stem()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default();
        let texte = std::fs::read_to_string(&chemin)
            .map_err(|e| format!("{} : illisible — {e}", chemin.display()))?;
        match read_fiche(&stem, &texte) {
            Ok(f) => fiches.push(f),
            Err(e) => erreurs.push(e),
        }
    }
    if !erreurs.is_empty() {
        return Err(format!(
            "lexique grec : {} fiche(s) refusée(s)\n  {}",
            erreurs.len(),
            erreurs.join("\n  ")
        ));
    }
    fiches.sort_by(|a, b| a.key.cmp(&b.key));
    Ok(fiches)
}

/// Ce que les tables des témoins disent des fiches.
#[derive(Debug, Default)]
pub struct TableReading {
    /// Clé de fiche → les formes du texte qui l'atteignent, dans leur
    /// écriture, en minuscules, sans ponctuation.
    pub forms: BTreeMap<String, BTreeSet<String>>,
    /// Les mots qu'aucune clé ne nomme, par témoin.
    pub without_key: BTreeMap<String, usize>,
}

/// La ponctuation qui colle aux formes du texte : `καρπὸν,`.
fn bare_form(forme: &str) -> String {
    forme
        .trim_matches(|c: char| c.is_ascii_punctuation() || "·;··’ʼ‘—–".contains(c))
        .nfc()
        .collect::<String>()
        .to_lowercase()
}

/// Lit les tables `sources/fiches-grecques/<témoin>/<Livre>.tsv`.
///
/// `words` : les clés des fiches grecques ; `names` : celles des fiches de
/// `lexique/` (les noms). **Une clé qui ne retombe sur aucune fiche arrête la
/// construction** : le mot du texte ouvrirait une feuille vide.
pub fn read_tables(
    racine: &Path,
    words: &HashSet<String>,
    names: &HashSet<String>,
) -> Result<TableReading, String> {
    let dossier = racine.join(TABLES_DIR);
    let Ok(temoins) = std::fs::read_dir(&dossier) else {
        return Ok(TableReading::default());
    };
    let mut temoins: Vec<_> = temoins
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.is_dir())
        .collect();
    temoins.sort();
    let mut lecture = TableReading::default();
    let mut orphelines: BTreeSet<String> = BTreeSet::new();
    for temoin in temoins {
        let nom = temoin
            .file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .unwrap_or_default();
        let Ok(livres) = std::fs::read_dir(&temoin) else {
            continue;
        };
        let mut livres: Vec<_> = livres
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|x| x == "tsv"))
            .collect();
        livres.sort();
        for livre in livres {
            let texte = std::fs::read_to_string(&livre)
                .map_err(|e| format!("{} : illisible — {e}", livre.display()))?;
            for ligne in texte.lines() {
                if ligne.starts_with('#') || ligne.trim().is_empty() {
                    continue;
                }
                let colonnes: Vec<&str> = ligne.split('\t').collect();
                let (Some(cle), Some(forme)) = (
                    colonnes.last(),
                    colonnes.len().checked_sub(2).and_then(|i| colonnes.get(i)),
                ) else {
                    continue;
                };
                let cle = cle.trim();
                if cle.is_empty() {
                    *lecture.without_key.entry(nom.clone()).or_default() += 1;
                    continue;
                }
                if let Some(mot) = cle.strip_prefix(TABLE_WORD_PREFIX) {
                    let key = key_of(mot);
                    if !words.contains(&key) {
                        orphelines.insert(cle.to_string());
                        continue;
                    }
                    lecture
                        .forms
                        .entry(key)
                        .or_default()
                        .insert(bare_form(forme));
                } else if !names.contains(&slugify(cle)) {
                    orphelines.insert(cle.to_string());
                }
            }
        }
    }
    if !orphelines.is_empty() {
        let n = orphelines.len();
        let liste: Vec<String> = orphelines.into_iter().take(20).collect();
        return Err(format!(
            "tables mot → fiche : {n} clé(s) ne retombent sur aucune fiche — le mot ouvrirait une feuille vide\n  {}",
            liste.join("\n  ")
        ));
    }
    Ok(lecture)
}

/// L'index et les parts, prêts à écrire.
pub struct LexiconSplit {
    pub index: LexiconIndexFile,
    pub parts: BTreeMap<String, LexiconPartFile>,
}

fn weight(fiche: &GreekFiche) -> usize {
    serde_json::to_vec(&fiche.blocks).map_or(0, |v| v.len()) + fiche.key.len() + 6
}

/// **La découpe en parts de moins de [`PART_CAP`].**
///
/// 1. On regroupe par première lettre de la clé (après `grc-`).
/// 2. Un groupe trop lourd se redivise sur une lettre de plus, et ainsi de
///    suite.
/// 3. Les groupes voisins d'un même préfixe se rassemblent tant qu'ils restent
///    sous le plafond.
///
/// Le nom est le préfixe, ou la plage `premier_dernier`. Ajouter une fiche ne
/// change que les parts de son préfixe. Mesuré sur 4 952 fiches : 169 parts,
/// la plus grosse à 194 Ko.
pub fn split(fiches: &[GreekFiche], table: &TableReading) -> LexiconSplit {
    let prefix_len = LANGUAGE.len() + 1;
    let tail = |f: &GreekFiche| f.key[prefix_len..].to_string();
    let weights: BTreeMap<String, usize> = fiches.iter().map(|f| (tail(f), weight(f))).collect();

    fn leaves(
        keys: Vec<String>,
        depth: usize,
        weights: &BTreeMap<String, usize>,
        out: &mut Vec<(String, Vec<String>)>,
    ) {
        let mut groups: BTreeMap<String, Vec<String>> = BTreeMap::new();
        for k in keys {
            let p: String = k.chars().take(depth).collect();
            groups.entry(p).or_default().push(k);
        }
        for (p, ks) in groups {
            let poids: usize = ks.iter().map(|k| weights[k]).sum();
            let divisible = ks.len() > 1 && ks.iter().any(|k| k.chars().count() > depth);
            if poids > PART_CAP && divisible {
                leaves(ks, depth + 1, weights, out);
            } else {
                out.push((p, ks));
            }
        }
    }
    let mut feuilles = Vec::new();
    leaves(
        weights.keys().cloned().collect(),
        1,
        &weights,
        &mut feuilles,
    );

    // Rassembler les voisines d'un même parent.
    let mut part_of: BTreeMap<String, String> = BTreeMap::new();
    let mut courant: Option<(String, String, String, usize, Vec<String>)> = None; // parent, premier, dernier, poids, clés
    let fermer = |c: (String, String, String, usize, Vec<String>),
                  part_of: &mut BTreeMap<String, String>| {
        let (_, premier, dernier, _, ks) = c;
        let nom = if premier == dernier {
            premier
        } else {
            format!("{premier}_{dernier}")
        };
        for k in ks {
            part_of.insert(k, nom.clone());
        }
    };
    for (p, ks) in feuilles {
        let poids: usize = ks.iter().map(|k| weights[k]).sum();
        let parent: String = p
            .chars()
            .take(p.chars().count().saturating_sub(1))
            .collect();
        match courant.take() {
            Some(mut c) if c.0 == parent && c.3 + poids <= PART_CAP => {
                c.2 = p;
                c.3 += poids;
                c.4.extend(ks);
                courant = Some(c);
            }
            autre => {
                if let Some(c) = autre {
                    fermer(c, &mut part_of);
                }
                courant = Some((parent, p.clone(), p, poids, ks));
            }
        }
    }
    if let Some(c) = courant {
        fermer(c, &mut part_of);
    }

    let mut parts: BTreeMap<String, LexiconPartFile> = BTreeMap::new();
    let mut entries = Vec::with_capacity(fiches.len());
    for f in fiches {
        let part = part_of
            .get(&tail(f))
            .cloned()
            .unwrap_or_else(|| "_".to_string());
        parts
            .entry(part.clone())
            .or_insert_with(|| LexiconPartFile {
                schema: 1,
                definitions: BTreeMap::new(),
            })
            .definitions
            .insert(f.key.clone(), f.blocks.clone());
        entries.push(LexiconIndexEntry {
            key: f.key.clone(),
            title: f.title.clone(),
            greek: f.form.clone(),
            language: LANGUAGE.to_string(),
            nature: f.nature.clone(),
            strong: f.strong.clone(),
            theme: f.theme.clone(),
            forms: f.forms.clone(),
            greek_forms: table
                .forms
                .get(&f.key)
                .map(|s| s.iter().cloned().collect())
                .unwrap_or_default(),
            part,
        });
    }
    LexiconSplit {
        index: LexiconIndexFile { schema: 1, entries },
        parts,
    }
}

/// Les fiches qu'aucun mot d'aucune table n'atteint — pour le rapport.
pub fn unreached<'a>(fiches: &'a [GreekFiche], table: &TableReading) -> Vec<&'a str> {
    fiches
        .iter()
        .filter(|f| !table.forms.contains_key(&f.key))
        .map(|f| f.key.as_str())
        .collect()
}

/// Les dossiers de `lexique/` que le pipeline ne lit pas — pour le rapport.
///
/// `lexique/grec/` a été ignoré en silence jusqu'à #1063 : un dossier de
/// fiches neuf doit se voir avant qu'on se demande pourquoi rien ne sort.
pub fn unknown_fiche_folders(racine: &Path) -> Vec<String> {
    let Ok(entrees) = std::fs::read_dir(racine.join(crate::config::LEXIQUE)) else {
        return Vec::new();
    };
    let connus = ["grec"];
    let mut inconnus: Vec<String> = entrees
        .flatten()
        .filter(|e| e.path().is_dir())
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .filter(|n| !n.starts_with('.') && !connus.contains(&n.as_str()))
        .collect();
    inconnus.sort();
    inconnus
}

/// La section du rapport : ce qui est sorti, ce qu'aucun mot n'atteint, ce
/// que les tables laissent sans clé, et les dossiers de fiches inconnus.
pub fn report_lines(racine: &Path, fiches: &[GreekFiche], table: &TableReading) -> Vec<String> {
    let mut l = Vec::new();
    let inconnus = unknown_fiche_folders(racine);
    if !inconnus.is_empty() {
        l.extend([
            String::new(),
            "## Dossiers de fiches que le pipeline ne lit pas".into(),
            String::new(),
            "Leurs fiches n'atteignent aucun lecteur. Un dossier neuf se déclare".into(),
            "dans `greek_lexicon::unknown_fiche_folders`, avec son lecteur.".into(),
            String::new(),
        ]);
        l.extend(inconnus.iter().map(|d| format!("- `lexique/{d}/`")));
    }
    if fiches.is_empty() {
        return l;
    }
    let verbes = fiches.iter().filter(|f| f.nature.is_some()).count();
    l.extend([
        String::new(),
        "## Lexique grec".into(),
        String::new(),
        format!(
            "- **{}** fiches, dont {verbes} verbes — `dist/{}/{LANGUAGE}/`",
            fiches.len(),
            crate::schema::LEXIQUES_DIR
        ),
    ]);
    for (temoin, n) in &table.without_key {
        l.push(format!("- {temoin} : {n} mot(s) sans clé"));
    }
    let seules = unreached(fiches, table);
    if !seules.is_empty() {
        l.extend([
            String::new(),
            format!(
                "{} fiche(s) qu'aucun mot d'aucune table n'atteint — lisibles depuis le Lexique, jamais depuis un verset :",
                seules.len()
            ),
            String::new(),
        ]);
        l.extend(seules.iter().take(50).map(|k| format!("- `{k}`")));
        if seules.len() > 50 {
            l.push(format!("- …et {} autres", seules.len() - 50));
        }
    }
    l
}

#[cfg(test)]
mod tests {
    use super::*;

    const GENOS: &str = "# genos\n\n## Ce que le mot dit\n\nLe (*genos* / γένος) est ce à quoi l'on appartient.\n\n## Formes\n\ngenos · genous · genei · genē\n\n## Source\n\nG1085 · γένος\nThème : famille\n";

    #[test]
    fn une_fiche_se_lit_avec_sa_source_son_theme_et_ses_formes() {
        let f = read_fiche("genos", GENOS).expect("fiche valide");
        assert_eq!(f.key, "grc-genos");
        assert_eq!(f.title, "genos");
        assert_eq!(f.form, "γένος");
        assert_eq!(f.strong.as_deref(), Some("G1085"));
        assert_eq!(f.theme.as_deref(), Some("famille"));
        assert_eq!(f.nature, None, "sans ligne Nature : un mot");
        assert_eq!(f.forms, ["genos", "genous", "genei", "genē"]);
        let prose = format!("{:?}", f.blocks);
        assert!(
            !prose.contains("G1085"),
            "`## Source` ne passe pas dans le corps"
        );
        assert!(!prose.contains("Thème"), "la ligne Thème non plus");
    }

    #[test]
    fn sans_numero_la_forme_suffit() {
        let texte = GENOS.replace("G1085 · γένος", "— · γένημα");
        let f = read_fiche("genema", &texte).expect("fiche valide");
        assert_eq!(f.strong, None);
        assert_eq!(f.form, "γένημα");
    }

    #[test]
    fn une_fiche_sans_forme_grecque_est_refusee() {
        let texte = GENOS.replace("G1085 · γένος", "G1085 · genos");
        assert!(read_fiche("genos", &texte).is_err());
    }

    #[test]
    fn un_theme_hors_liste_est_refuse() {
        let texte = GENOS.replace("Thème : famille", "Thème : familles");
        let e = read_fiche("genos", &texte).expect_err("thème inconnu");
        assert!(e.contains("familles"));
    }

    #[test]
    fn une_nature_hors_liste_est_refusee() {
        let texte = GENOS.replace("Thème : famille", "Thème : famille\nNature : verbes");
        assert!(read_fiche("genos", &texte).is_err());
        let texte = GENOS.replace("Thème : famille", "Thème : famille\nNature : verbe");
        let f = read_fiche("genos", &texte).expect("verbe est dans la liste");
        assert_eq!(f.nature.as_deref(), Some("verbe"));
    }

    /// La majuscule ne fait pas un Shem ici, et la clé reste une adresse.
    #[test]
    fn les_cles_sont_des_adresses_publiques() {
        for (stem, key) in [
            ("Khristos", "grc-khristos"),
            ("mēn-certes", "grc-men-certes"),
            ("mēn-mois", "grc-men-mois"),
            ("Ō-omega", "grc-o-omega"),
            ("adikōs-adverbe", "grc-adikos-adverbe"),
        ] {
            assert_eq!(key_of(stem), key);
            assert!(is_public_key(key), "{key}");
        }
        assert!(!is_public_key("grc-ʾadam"));
        assert!(!is_public_key("grc-Genos"));
    }

    fn fiche(key: &str, octets: usize) -> GreekFiche {
        GreekFiche {
            key: format!("grc-{key}"),
            title: key.to_string(),
            form: "λ".into(),
            strong: None,
            nature: None,
            theme: None,
            forms: vec![],
            blocks: vec![Block::Para {
                nodes: vec![crate::schema::Inline::Text {
                    v: "x".repeat(octets),
                }],
            }],
        }
    }

    /// Le plafond d'iOS : aucune part de plusieurs fiches au-dessus de
    /// 200 Ko, et des noms que les trois clients acceptent.
    #[test]
    fn aucune_part_ne_depasse_le_plafond() {
        let mut fiches = Vec::new();
        for (i, p) in ["ka", "kb", "kc", "la", "ma"].iter().enumerate() {
            for j in 0..30 {
                fiches.push(fiche(&format!("{p}{j:02}"), 9_000 + i * 100));
            }
        }
        fiches.push(fiche("z", 300_000));
        fiches.sort_by(|a, b| a.key.cmp(&b.key));
        let s = split(&fiches, &TableReading::default());
        for (nom, part) in &s.parts {
            let poids = serde_json::to_vec(&part.definitions).map_or(0, |v| v.len());
            assert!(
                poids <= PART_CAP || part.definitions.len() == 1,
                "la part `{nom}` pèse {poids} octets"
            );
            assert!(
                nom.chars()
                    .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_' || c == '-'),
                "nom de part `{nom}`"
            );
        }
        // Chaque fiche est dans la part que l'index lui donne.
        for e in &s.index.entries {
            assert!(
                s.parts[&e.part].definitions.contains_key(&e.key),
                "{}",
                e.key
            );
        }
        assert!(
            s.parts.len() > 3,
            "la découpe a bien coupé : {:?}",
            s.parts.keys()
        );
    }

    #[test]
    fn la_decoupe_est_deterministe() {
        let fiches: Vec<_> = (0..50)
            .map(|i| fiche(&format!("a{i:02}"), 10_000))
            .collect();
        let a = split(&fiches, &TableReading::default());
        let b = split(&fiches, &TableReading::default());
        assert_eq!(a.index, b.index);
    }

    #[test]
    fn la_ponctuation_tombe_des_formes_du_texte() {
        assert_eq!(bare_form("καρπὸν,"), "καρπὸν");
        assert_eq!(bare_form("Γένους·"), "γένους");
    }
}
