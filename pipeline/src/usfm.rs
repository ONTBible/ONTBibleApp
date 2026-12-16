//! Le code USFM d'un livre — `GEN`, `PSA`, `1CO` —, pour ouvrir un renvoi
//! dans une Bible externe (YouVersion, Bible Strong).
//!
//! ## Pourquoi un code, et pourquoi celui-là
//!
//! Le corpus ne porte qu'une petite part des passages que ses renvois citent.
//! Demande de Gloire (10 décembre 2026) : un renvoi vers un verset absent doit
//! pouvoir s'ouvrir ailleurs, au choix du lecteur. Les deux Bibles visées
//! désignent un livre par son code **USFM**, la liste qui fait autorité :
//! <https://ubsicap.github.io/usfm/identification/books.html>.
//!
//! ## Pourquoi depuis l'identifiant ONT, et non depuis le nom français
//!
//! Le nom français d'un renvoi est ce que l'auteur a écrit ; l'identifiant est
//! ce que l'`Index` de `renvois` en a déduit, une fois pour toutes. Partir de
//! l'identifiant évite de refaire une seconde jointure par les noms — et ses
//! homonymes (`Amos`, `Ruth`, `Esther`, `Daniel`, voir `build.rs`).
//!
//! ## Ce que la table ne couvre pas, délibérément
//!
//! - **Les livres hors du canon à 66 livres** — Jubilés, Hénoch, 2 Ezra… : la
//!   Louis Segond de YouVersion et de Bible Strong ne les a pas. Un lien vers
//!   eux ouvrirait une page vide.
//! - **Les quatre livres que l'ONT réunit** — `shemuel` (1 et 2 Samuel),
//!   `melakhim` (1 et 2 Rois), `divrei-hayamim` (1 et 2 Chroniques),
//!   `ezra-nehemyah` (Esdras et Néhémie). Leur code dépend du *numéro* du
//!   livre reçu, et ce numéro n'arrive pas jusqu'au renvoi. Mieux vaut aucun
//!   lien qu'un lien vers le mauvais livre.
//!
//! 58 identifiants, donc : les 66 livres du canon, moins les huit que ces
//! quatre réunions portent.

/// Le code USFM d'un livre du corpus, ou rien.
pub fn usfm_code(book_id: &str) -> Option<&'static str> {
    BOOKS
        .iter()
        .find(|(id, _)| *id == book_id)
        .map(|(_, code)| *code)
}

/// Identifiant ONT → code USFM, dans l'ordre du corpus.
pub(crate) const BOOKS: &[(&str, &str)] = &[
    ("bereshit", "GEN"),
    ("shemot", "EXO"),
    ("vayiqra", "LEV"),
    ("bemidbar", "NUM"),
    ("devarim", "DEU"),
    ("yehoshua", "JOS"),
    ("shoftim", "JDG"),
    ("yirmeyahu", "JER"),
    ("ekha", "LAM"),
    ("yehezqel", "EZK"),
    ("yeshayahu", "ISA"),
    ("hoshea", "HOS"),
    ("yoel", "JOL"),
    ("amos", "AMO"),
    ("ovadyah", "OBA"),
    ("yonah", "JON"),
    ("mikhah", "MIC"),
    ("nahum", "NAM"),
    ("havaquq", "HAB"),
    ("tsefanyah", "ZEP"),
    ("haggai", "HAG"),
    ("zekharyah", "ZEC"),
    ("malakhi", "MAL"),
    ("tehilim", "PSA"),
    ("mishlei", "PRO"),
    ("iyov", "JOB"),
    ("shir-hashirim", "SNG"),
    ("ruth", "RUT"),
    ("qohelet", "ECC"),
    ("esther", "EST"),
    ("daniel", "DAN"),
    ("marqus", "MRK"),
    ("matityahu", "MAT"),
    ("luqas", "LUK"),
    ("bereshit-ha-yohanan", "JHN"),
    ("gevurot-ha-neviim", "ACT"),
    ("el-ha-romiyim", "ROM"),
    ("el-ha-qorintiyim-alef", "1CO"),
    ("el-ha-qorintiyim-bet", "2CO"),
    ("el-ha-galatiyim", "GAL"),
    ("el-ha-efesiyim", "EPH"),
    ("el-ha-filipiyim", "PHP"),
    ("el-ha-qolossiyim", "COL"),
    ("el-ha-tessaloniqiyim-alef", "1TH"),
    ("el-ha-tessaloniqiyim-bet", "2TH"),
    ("el-filemon", "PHM"),
    ("igeret-yaaqov", "JAS"),
    ("igeret-kefa-alef", "1PE"),
    ("igeret-ha-ivrim", "HEB"),
    ("el-timotiyos-alef", "1TI"),
    ("el-timotiyos-bet", "2TI"),
    ("el-titos", "TIT"),
    ("igeret-yohanan-alef", "1JN"),
    ("igeret-yohanan-bet", "2JN"),
    ("igeret-yohanan-gimel", "3JN"),
    ("igeret-kefa-bet", "2PE"),
    ("igeret-yehudah", "JUD"),
    ("machazeh-yohanan", "REV"),
];

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    /// Les 66 codes du canon, recopiés de la liste USFM — la source, pas la
    /// table qu'on éprouve.
    const CANON: [&str; 66] = [
        "GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA", "1KI", "2KI", "1CH",
        "2CH", "EZR", "NEH", "EST", "JOB", "PSA", "PRO", "ECC", "SNG", "ISA", "JER", "LAM", "EZK",
        "DAN", "HOS", "JOL", "AMO", "OBA", "JON", "MIC", "NAM", "HAB", "ZEP", "HAG", "ZEC", "MAL",
        "MAT", "MRK", "LUK", "JHN", "ACT", "ROM", "1CO", "2CO", "GAL", "EPH", "PHP", "COL", "1TH",
        "2TH", "1TI", "2TI", "TIT", "PHM", "HEB", "JAS", "1PE", "2PE", "1JN", "2JN", "3JN", "JUD",
        "REV",
    ];

    /// Les codes que portent les quatre livres réunis, et qu'aucun identifiant
    /// ne peut donc rendre seul.
    const MERGED: [&str; 8] = ["1SA", "2SA", "1KI", "2KI", "1CH", "2CH", "EZR", "NEH"];

    #[test]
    fn la_table_couvre_le_canon_moins_les_livres_reunis() {
        let codes: HashSet<&str> = BOOKS.iter().map(|(_, c)| *c).collect();
        let ids: HashSet<&str> = BOOKS.iter().map(|(i, _)| *i).collect();
        assert_eq!(BOOKS.len(), 58, "58 identifiants attendus");
        assert_eq!(codes.len(), 58, "un code ne sert qu'une fois");
        assert_eq!(ids.len(), 58, "un identifiant ne paraît qu'une fois");
        for code in &codes {
            assert!(
                CANON.contains(code),
                "{code} n'est pas un code USFM du canon"
            );
            assert!(!MERGED.contains(code), "{code} appartient à un livre réuni");
        }
        let attendus: HashSet<&str> = CANON
            .iter()
            .filter(|c| !MERGED.contains(c))
            .copied()
            .collect();
        assert_eq!(codes, attendus, "il manque des livres du canon");
    }

    #[test]
    fn un_livre_du_canon_rend_son_code() {
        assert_eq!(usfm_code("tehilim"), Some("PSA"));
        assert_eq!(usfm_code("el-ha-qorintiyim-alef"), Some("1CO"));
        assert_eq!(usfm_code("machazeh-yohanan"), Some("REV"));
    }

    #[test]
    fn un_livre_hors_canon_ou_reuni_ne_rend_rien() {
        for id in [
            "yovelim",
            "chanokh",
            "chazon-ezra",
            "toledot-adam-ve-chavah",
        ] {
            assert_eq!(usfm_code(id), None, "{id} est hors du canon");
        }
        for id in ["shemuel", "melakhim", "divrei-hayamim", "ezra-nehemyah"] {
            assert_eq!(usfm_code(id), None, "{id} réunit deux livres");
        }
    }
}
