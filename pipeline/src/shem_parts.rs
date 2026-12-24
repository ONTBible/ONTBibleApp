//! Le partage des fiches de Shem en un index et des parts par lettre.
//!
//! ```text
//! dist/shemot.json          toutes les fiches, entières    (site, anciennes apps)
//! dist/shemot/index.json    toutes les fiches, sans corps  (la liste, les repères)
//! dist/shemot/<part>.json   les corps d'une même lettre    (la fiche ouverte)
//! dist/shemot/<langue>/     les mêmes, traduits            (titres et corps seulement)
//! ```
//!
//! ## Le défaut que ce partage répare
//!
//! À ~3 300 fiches, `shemot.json` pèse 16,8 Mo bruts et 2,25 Mo compressés.
//! L'app le retéléchargeait entier à chaque publication — une seule fiche
//! corrigée suffit à changer son empreinte — et le décodait entier au
//! lancement, alors que l'onglet Lexique n'affiche qu'une liste de noms.
//!
//! Partagé, une correction ne retélécharge que l'index et la part de sa
//! lettre, et le lancement ne décode que l'index.
//!
//! ## Pourquoi par lettre
//!
//! Une part par fiche ferait 3 300 entrées de manifeste et autant de requêtes
//! au premier téléchargement ; une seule part, c'est le fichier d'aujourd'hui.
//! La première lettre est une clé que l'auteur peut lire dans un journal, et
//! elle suit l'ordre où la liste est rangée.

use std::collections::BTreeMap;

use unicode_normalization::UnicodeNormalization;

use crate::schema::{
    Block, ShemEntry, ShemIndexEntry, ShemotIndexFile, ShemotPartFile, ShemotTranslationIndexFile,
};

/// Le dossier des parts, relatif à `dist/`.
pub const SHEMOT_DIR: &str = "shemot";

/// Le nom de l'index, dans [`SHEMOT_DIR`].
pub const INDEX_FILE: &str = "index.json";

/// La part de tout lemme dont la lettre de tête n'est pas une latine de base.
pub const OTHER_PART: &str = "_";

/// ʾ (aleph) et ʿ (ayin) **ne sont pas des lettres de tête**.
///
/// Ce sont des consonnes hébraïques, mais la translittération les écrit par un
/// demi-anneau que personne ne cherche : ʾAvraham se range et se cherche à
/// « a », comme la liste le fait déjà. Sans ce saut, près d'un quart des
/// fiches tomberaient dans deux parts géantes.
const SKIPPED_HEADS: [char; 2] = ['\u{02BE}', '\u{02BF}'];

/// La clé de part d'un lemme : sa première lettre latine de base, en minuscule.
///
/// ʾ et ʿ sont sautés, les diacritiques retirés par décomposition canonique
/// (NFD) — `Ḥ` se décompose en `H` suivi d'un point souscrit, et seul le `H`
/// est gardé. Ce qui reste hors de `a`–`z` va dans [`OTHER_PART`].
///
/// ```text
/// ʾavram  → a        Ḥanokh → h        ʿEsaw → e
/// ```
pub fn part_key(lemma: &str) -> String {
    let head = lemma.chars().find(|c| !SKIPPED_HEADS.contains(c));
    let base = head.and_then(|c| c.to_string().nfd().next());
    match base {
        Some(c) if c.is_ascii_alphabetic() => c.to_ascii_lowercase().to_string(),
        _ => OTHER_PART.to_string(),
    }
}

/// L'index et les parts, prêts à écrire.
pub struct ShemotSplit {
    pub index: ShemotIndexFile,
    /// Clé de part → son fichier. Seules les parts habitées existent.
    pub parts: BTreeMap<String, ShemotPartFile>,
}

/// Partage les fiches livrées en un index sans corps et des parts par lettre.
///
/// L'ordre de l'index est celui de `shemot.json` : les deux fichiers décrivent
/// les mêmes fiches, et rien ne doit les faire diverger.
pub fn split(entries: &[ShemEntry]) -> ShemotSplit {
    let mut parts: BTreeMap<String, ShemotPartFile> = BTreeMap::new();
    let mut index = Vec::with_capacity(entries.len());

    for entry in entries {
        let part = part_key(&entry.lemma);
        parts
            .entry(part.clone())
            .or_insert_with(|| ShemotPartFile {
                schema: 1,
                definitions: BTreeMap::new(),
            })
            .definitions
            .insert(entry.lemma.clone(), entry.definition.clone());
        index.push(index_entry(entry, part));
    }

    ShemotSplit {
        index: ShemotIndexFile {
            schema: 1,
            entries: index,
        },
        parts,
    }
}

/// Une fiche de Shem traduite, prête à partager : son titre et son corps.
///
/// Rien d'autre, et c'est le contrat : l'hébreu, le Strong et les formes ne
/// changent pas avec la langue — ils restent ceux de la fiche française.
pub struct TranslatedShem {
    pub lemma: String,
    pub title: String,
    pub definition: Vec<Block>,
}

/// Les fiches livrées qu'une langue traduit, dans l'ordre des fiches
/// françaises.
///
/// **Le repli se décide ici, fiche par fiche** : une fiche sans traduction
/// n'entre pas, et la liseuse affichera la française. Une traduction dont la
/// fiche française n'est pas livrée n'entre pas non plus — personne ne
/// l'ouvrirait. Le titre traduit manque-t-il, la fiche garde le titre
/// français plutôt qu'un nom de fichier.
pub fn translated(
    french: &[ShemEntry],
    by_key: &std::collections::HashMap<String, crate::reference::TranslatedFiche>,
) -> Vec<TranslatedShem> {
    french
        .iter()
        .filter_map(|entry| {
            let fiche = by_key.get(&entry.lemma)?;
            Some(TranslatedShem {
                lemma: entry.lemma.clone(),
                title: fiche.title.clone().unwrap_or_else(|| entry.title.clone()),
                definition: fiche.blocks.clone(),
            })
        })
        .collect()
}

/// Les fiches d'une langue, partagées comme le français.
pub struct TranslationSplit {
    pub index: ShemotTranslationIndexFile,
    /// Même clé de part que le français : `shemot/en/a.json` porte les corps
    /// des lemmes que `shemot/index.json` range sous `a`.
    pub parts: BTreeMap<String, ShemotPartFile>,
}

/// Partage les fiches traduites d'une langue en titres et parts par initiale.
///
/// Une fiche absente de `entries` n'est ni dans l'index ni dans une part :
/// c'est le repli au français, fiche par fiche.
pub fn split_translation(entries: &[TranslatedShem]) -> TranslationSplit {
    let mut titles = BTreeMap::new();
    let mut parts: BTreeMap<String, ShemotPartFile> = BTreeMap::new();
    for entry in entries {
        titles.insert(entry.lemma.clone(), entry.title.clone());
        parts
            .entry(part_key(&entry.lemma))
            .or_insert_with(|| ShemotPartFile {
                schema: 1,
                definitions: BTreeMap::new(),
            })
            .definitions
            .insert(entry.lemma.clone(), entry.definition.clone());
    }
    TranslationSplit {
        index: ShemotTranslationIndexFile { schema: 1, titles },
        parts,
    }
}

/// Une fiche sans son corps.
///
/// Déstructurée champ par champ, sans `..` : un champ ajouté à [`ShemEntry`]
/// casse ici la compilation, au lieu de manquer en silence à l'index.
fn index_entry(entry: &ShemEntry, part: String) -> ShemIndexEntry {
    let ShemEntry {
        lemma,
        title,
        definition: _,
        strong,
        hebrew,
        forms,
        body_count,
        gloss_count,
    } = entry;
    ShemIndexEntry {
        lemma: lemma.clone(),
        title: title.clone(),
        part,
        strong: strong.clone(),
        hebrew: hebrew.clone(),
        forms: forms.clone(),
        body_count: *body_count,
        gloss_count: *gloss_count,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schema::{Block, Inline};

    fn shem(lemma: &str, corps: &str) -> ShemEntry {
        ShemEntry {
            lemma: lemma.into(),
            title: lemma.into(),
            definition: vec![Block::Para {
                nodes: vec![Inline::Text { v: corps.into() }],
            }],
            strong: Some("H85".into()),
            hebrew: Some("אַבְרָם".into()),
            forms: vec!["ʾAvram".into()],
            body_count: Some(3),
            gloss_count: Some(1),
        }
    }

    #[test]
    fn la_cle_saute_les_demi_anneaux_et_les_diacritiques() {
        assert_eq!(part_key("ʾavram"), "a");
        assert_eq!(part_key("Ḥanokh"), "h");
        assert_eq!(part_key("ḥanokh"), "h");
        assert_eq!(part_key("ʿEsaw"), "e");
        assert_eq!(part_key("ʿesaw"), "e");
        assert_eq!(part_key("yaʿaqov"), "y");
        assert_eq!(part_key("Šeth"), "s");
    }

    #[test]
    fn ce_qui_n_est_pas_latin_va_dans_la_part_commune() {
        assert_eq!(part_key("אברם"), "_");
        assert_eq!(part_key("'adam"), "_");
        assert_eq!(part_key("1-qayin"), "_");
        assert_eq!(part_key(""), "_");
        assert_eq!(part_key("ʾʿ"), "_");
    }

    #[test]
    fn l_index_ne_porte_aucune_definition() {
        let decoupe = split(&[shem("ʾavram", "père élevé"), shem("ḥanokh", "dédié")]);
        let json = serde_json::to_string(&decoupe.index).expect("sérialisation");
        assert!(!json.contains("definition"), "{json}");
        assert!(!json.contains("père élevé"), "{json}");
        // Et il porte tout le reste.
        let avram = &decoupe.index.entries[0];
        assert_eq!(avram.lemma, "ʾavram");
        assert_eq!(avram.part, "a");
        assert_eq!(avram.strong.as_deref(), Some("H85"));
        assert_eq!(avram.forms, vec!["ʾAvram".to_string()]);
        assert_eq!((avram.body_count, avram.gloss_count), (Some(3), Some(1)));
    }

    #[test]
    fn chaque_corps_est_dans_la_part_que_l_index_nomme() {
        let fiches = [
            shem("ʾavram", "père élevé"),
            shem("ʿesaw", "velu"),
            shem("ḥanokh", "dédié"),
            shem("hevel", "souffle"),
        ];
        let decoupe = split(&fiches);
        assert_eq!(
            decoupe.parts.keys().collect::<Vec<_>>(),
            vec!["a", "e", "h"]
        );
        assert_eq!(decoupe.parts["h"].definitions.len(), 2);
        for (entree, fiche) in decoupe.index.entries.iter().zip(&fiches) {
            assert_eq!(
                decoupe.parts[&entree.part].definitions.get(&entree.lemma),
                Some(&fiche.definition)
            );
        }
    }

    fn traduite(lemma: &str, corps: &str) -> TranslatedShem {
        TranslatedShem {
            lemma: lemma.into(),
            title: format!("{lemma} (en)"),
            definition: vec![Block::Para {
                nodes: vec![Inline::Text { v: corps.into() }],
            }],
        }
    }

    /// **Le repli se décide fiche par fiche** : seule la fiche traduite
    /// entre dans la langue, et une traduction sans fiche livrée n'entre pas.
    #[test]
    fn seules_les_fiches_traduites_et_livrees_entrent_dans_la_langue() {
        use crate::reference::TranslatedFiche;
        let francaises = [shem("ʾavram", "père élevé"), shem("ḥanokh", "dédié")];
        let corps = |v: &str| {
            vec![Block::Para {
                nodes: vec![Inline::Text { v: v.into() }],
            }]
        };
        let traductions = std::collections::HashMap::from([
            (
                "ʾavram".to_string(),
                TranslatedFiche {
                    title: Some("ʾAvram (en)".into()),
                    blocks: corps("high father"),
                },
            ),
            (
                "orpheline".to_string(),
                TranslatedFiche {
                    title: None,
                    blocks: corps("nobody opens me"),
                },
            ),
        ]);
        let anglaises = translated(&francaises, &traductions);
        assert_eq!(
            anglaises
                .iter()
                .map(|e| e.lemma.as_str())
                .collect::<Vec<_>>(),
            vec!["ʾavram"]
        );
        assert_eq!(anglaises[0].title, "ʾAvram (en)");
        assert_eq!(anglaises[0].definition, corps("high father"));
        let index = split_translation(&anglaises).index;
        assert!(!index.titles.contains_key("ḥanokh"));
    }

    /// **Le repli au français, fiche par fiche** : une clé non traduite
    /// n'est ni dans l'index de la langue ni dans ses parts.
    #[test]
    fn une_cle_non_traduite_est_absente_de_la_langue() {
        let francaises = [shem("ʾavram", "père élevé"), shem("ḥanokh", "dédié")];
        let traduites = [traduite("ʾavram", "high father")];
        let decoupe = split_translation(&traduites);
        assert_eq!(
            decoupe.index.titles.keys().collect::<Vec<_>>(),
            vec!["ʾavram"]
        );
        assert!(!decoupe.index.titles.contains_key("ḥanokh"));
        assert_eq!(decoupe.parts.keys().collect::<Vec<_>>(), vec!["a"]);
        assert!(decoupe
            .parts
            .values()
            .all(|p| !p.definitions.contains_key("ḥanokh")));
        // La part traduite porte le nom de la part française du même lemme.
        let fr = split(&francaises);
        let avram = fr.index.entries.iter().find(|e| e.lemma == "ʾavram");
        assert_eq!(avram.map(|e| e.part.as_str()), Some("a"));
        // Et l'index de la langue ne porte que des titres.
        let json = serde_json::to_string(&decoupe.index).expect("sérialisation");
        assert_eq!(json, r#"{"schema":1,"titles":{"ʾavram":"ʾavram (en)"}}"#);
    }

    /// Une fiche pas encore écrite a sa place dans sa part, corps vide : la
    /// liseuse distingue ainsi « pas écrite » de « absente de la part ».
    #[test]
    fn une_fiche_sans_corps_figure_dans_sa_part() {
        let mut vide = shem("gavriel", "");
        vide.definition.clear();
        let decoupe = split(&[vide]);
        assert_eq!(decoupe.parts["g"].definitions.get("gavriel"), Some(&vec![]));
    }
}
