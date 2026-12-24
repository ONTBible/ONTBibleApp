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
//!   livre reçu : il ne vient pas de l'identifiant, mais du nom que le renvoi
//!   écrit (`RECEIVED_BOOKS`). « Rois » seul ne rend rien — mieux vaut aucun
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

/// Le code USFM d'un **nom reçu**, dans l'une des langues de la table —
/// « 2 Rois » → `2KI`, « Genesis » → `GEN`, « Hechos de los Apóstoles » →
/// `ACT` —, ou rien.
///
/// Les quatre livres réunis (`shemuel`, `melakhim`, `divrei-hayamim`,
/// `ezra-nehemyah`) n'ont pas de code par leur identifiant : il dépend du
/// numéro. Mais quand le renvoi l'écrit — « *1 Rois* 22:34 » —, le nom suffit.
/// Demande de Gloire, 16 décembre 2026.
pub fn usfm_code_for_received_name(name: &str) -> Option<&'static str> {
    RECEIVED_BOOKS
        .iter()
        .find(|book| book.names().any(|n| n == name))
        .map(|book| book.usfm)
}

/// L'identifiant ONT qu'un nom reçu désigne, **pour un livre qui en a un
/// seul** — « Genesis » → `bereshit` —, ou rien.
///
/// Un nom qui ne désigne qu'une moitié d'un livre réuni — « 1 Kings » — ne
/// rend rien : son chapitre 22 n'est pas le chapitre 22 de `melakhim`, et
/// mieux vaut aucun lien qu'un lien vers le mauvais passage.
pub fn book_id_for_received_name(name: &str) -> Option<&'static str> {
    let code = usfm_code_for_received_name(name)?;
    BOOKS.iter().find(|(_, c)| *c == code).map(|(id, _)| *id)
}

/// Les noms reçus d'un livre du canon, une colonne par langue.
///
/// Une colonne porte **une liste** : la fiche écrit parfois l'abrégé —
/// « *Psaume* 23 » à côté de « *Psaumes* 23 », « *Actes* 2:4 » à côté
/// d'« *Actes des Apôtres* 2:4 ».
pub struct ReceivedBook {
    pub usfm: &'static str,
    pub fr: &'static [&'static str],
    pub en: &'static [&'static str],
    pub es: &'static [&'static str],
    pub de: &'static [&'static str],
}

impl ReceivedBook {
    /// Tous ses noms, toutes langues confondues.
    pub fn names(&self) -> impl Iterator<Item = &'static str> {
        [self.fr, self.en, self.es, self.de]
            .into_iter()
            .flatten()
            .copied()
    }
}

/// **Les noms reçus des 66 livres du canon, par code USFM** — la seule table
/// des noms de livres que le pipeline écrive en dur.
///
/// ## Pourquoi plusieurs langues
///
/// Les fiches du lexique sont traduites (24 décembre 2026), et le script de
/// traduction met le nom du livre dans la langue de la fiche : « *Genèse*
/// 12:3 » devient « *Genesis* 12:3 », « *Génesis* 12:3 ». Sans ces noms, la
/// détection ne reconnaît plus le renvoi, et la fiche traduite perd ses liens.
///
/// ## D'où viennent les noms
///
/// Des noms de livres de l'app, `app/Resources/Ponts.xcstrings`, et des
/// `livres.json` du vault (`traductions/outils/<langue>/`) pour les livres
/// que l'app ne nomme pas un par un — les huit moitiés des livres réunis et
/// les abrégés. Ce sont les deux tables que le script de traduction a lues :
/// la fiche écrit exactement ces chaînes.
///
/// ## Ce qu'elle ne porte pas, délibérément
///
/// - **L'hébreu, le japonais et le chinois.** L'app les nomme, mais la
///   détection exige une capitale en tête du nom (`\p{Lu}`) : ces écritures
///   n'en ont pas, et leurs noms ne serviraient à rien ici.
/// - **Les livres hors du canon** — Jubilés, Hénoch, Siracide : sans code
///   USFM, voir l'en-tête du module. Leurs noms français viennent du §2.6 du
///   vault, comme ceux de tous les livres du corpus.
///
/// ## Et le français ?
///
/// Le §2.6 du vault reste la source des noms français des livres du corpus ;
/// la colonne française ne fait que lui ajouter les moitiés des livres réunis
/// et les abrégés, que le §2.6 n'a pas à porter.
pub const RECEIVED_BOOKS: &[ReceivedBook] = &[
    book("GEN", &["Genèse"], &["Genesis"], &["Génesis"], &["Genesis"]),
    book("EXO", &["Exode"], &["Exodus"], &["Éxodo"], &["Exodus"]),
    book(
        "LEV",
        &["Lévitique"],
        &["Leviticus"],
        &["Levítico"],
        &["Levitikus"],
    ),
    book("NUM", &["Nombres"], &["Numbers"], &["Números"], &["Numeri"]),
    book(
        "DEU",
        &["Deutéronome"],
        &["Deuteronomy"],
        &["Deuteronomio"],
        &["Deuteronomium"],
    ),
    book("JOS", &["Josué"], &["Joshua"], &["Josué"], &["Josua"]),
    book("JDG", &["Juges"], &["Judges"], &["Jueces"], &["Richter"]),
    book("RUT", &["Ruth"], &["Ruth"], &["Rut"], &["Rut"]),
    book(
        "1SA",
        &["1 Samuel"],
        &["1 Samuel"],
        &["1 Samuel"],
        &["1. Samuel"],
    ),
    book(
        "2SA",
        &["2 Samuel"],
        &["2 Samuel"],
        &["2 Samuel"],
        &["2. Samuel"],
    ),
    book(
        "1KI",
        &["1 Rois"],
        &["1 Kings"],
        &["1 Reyes"],
        &["1. Könige"],
    ),
    book(
        "2KI",
        &["2 Rois"],
        &["2 Kings"],
        &["2 Reyes"],
        &["2. Könige"],
    ),
    book(
        "1CH",
        &["1 Chroniques"],
        &["1 Chronicles"],
        &["1 Crónicas"],
        &["1. Chronik"],
    ),
    book(
        "2CH",
        &["2 Chroniques"],
        &["2 Chronicles"],
        &["2 Crónicas"],
        &["2. Chronik"],
    ),
    book("EZR", &["Esdras"], &["Ezra"], &["Esdras"], &["Esra"]),
    book(
        "NEH",
        &["Néhémie"],
        &["Nehemiah"],
        &["Nehemías"],
        &["Nehemia"],
    ),
    book("EST", &["Esther"], &["Esther"], &["Ester"], &["Ester"]),
    book("JOB", &["Job"], &["Job"], &["Job"], &["Ijob"]),
    book(
        "PSA",
        &["Psaumes", "Psaume"],
        &["Psalms", "Psalm"],
        &["Salmos", "Salmo"],
        &["Psalmen", "Psalm"],
    ),
    book(
        "PRO",
        &["Proverbes"],
        &["Proverbs"],
        &["Proverbios"],
        &["Sprichwörter"],
    ),
    book(
        "ECC",
        &["Ecclésiaste"],
        &["Ecclesiastes"],
        &["Eclesiastés"],
        &["Kohelet"],
    ),
    book(
        "SNG",
        &["Cantique des Cantiques", "Cantique"],
        &["Song of Songs"],
        &["Cantar de los Cantares"],
        &["Hoheslied"],
    ),
    book("ISA", &["Ésaïe"], &["Isaiah"], &["Isaías"], &["Jesaja"]),
    book(
        "JER",
        &["Jérémie"],
        &["Jeremiah"],
        &["Jeremías"],
        &["Jeremia"],
    ),
    book(
        "LAM",
        &["Lamentations"],
        &["Lamentations"],
        &["Lamentaciones"],
        &["Klagelieder"],
    ),
    book(
        "EZK",
        &["Ézéchiel"],
        &["Ezekiel"],
        &["Ezequiel"],
        &["Ezechiel"],
    ),
    book("DAN", &["Daniel"], &["Daniel"], &["Daniel"], &["Daniel"]),
    book("HOS", &["Osée"], &["Hosea"], &["Oseas"], &["Hosea"]),
    book("JOL", &["Joël"], &["Joel"], &["Joel"], &["Joel"]),
    book("AMO", &["Amos"], &["Amos"], &["Amós"], &["Amos"]),
    book("OBA", &["Abdias"], &["Obadiah"], &["Abdías"], &["Obadja"]),
    book("JON", &["Jonas"], &["Jonah"], &["Jonás"], &["Jona"]),
    book("MIC", &["Michée"], &["Micah"], &["Miqueas"], &["Micha"]),
    book("NAM", &["Nahoum"], &["Nahum"], &["Nahúm"], &["Nahum"]),
    book(
        "HAB",
        &["Habacuc"],
        &["Habakkuk"],
        &["Habacuc"],
        &["Habakuk"],
    ),
    book(
        "ZEP",
        &["Sophonie"],
        &["Zephaniah"],
        &["Sofonías"],
        &["Zefanja"],
    ),
    book("HAG", &["Aggée"], &["Haggai"], &["Ageo"], &["Haggai"]),
    book(
        "ZEC",
        &["Zacharie"],
        &["Zechariah"],
        &["Zacarías"],
        &["Sacharja"],
    ),
    book(
        "MAL",
        &["Malachie"],
        &["Malachi"],
        &["Malaquías"],
        &["Maleachi"],
    ),
    book(
        "MAT",
        &["Matthieu"],
        &["Matthew"],
        &["Mateo"],
        &["Matthäus"],
    ),
    book("MRK", &["Marc"], &["Mark"], &["Marcos"], &["Markus"]),
    book("LUK", &["Luc"], &["Luke"], &["Lucas"], &["Lukas"]),
    book("JHN", &["Jean"], &["John"], &["Juan"], &["Johannes"]),
    book(
        "ACT",
        &["Actes des Apôtres", "Actes"],
        &["Acts of the Apostles"],
        &["Hechos de los Apóstoles"],
        &["Apostelgeschichte"],
    ),
    book("ROM", &["Romains"], &["Romans"], &["Romanos"], &["Römer"]),
    book(
        "1CO",
        &["1 Corinthiens"],
        &["1 Corinthians"],
        &["1 Corintios"],
        &["1. Korinther"],
    ),
    book(
        "2CO",
        &["2 Corinthiens"],
        &["2 Corinthians"],
        &["2 Corintios"],
        &["2. Korinther"],
    ),
    book(
        "GAL",
        &["Galates"],
        &["Galatians"],
        &["Gálatas"],
        &["Galater"],
    ),
    book(
        "EPH",
        &["Éphésiens"],
        &["Ephesians"],
        &["Efesios"],
        &["Epheser"],
    ),
    book(
        "PHP",
        &["Philippiens"],
        &["Philippians"],
        &["Filipenses"],
        &["Philipper"],
    ),
    book(
        "COL",
        &["Colossiens"],
        &["Colossians"],
        &["Colosenses"],
        &["Kolosser"],
    ),
    book(
        "1TH",
        &["1 Thessaloniciens"],
        &["1 Thessalonians"],
        &["1 Tesalonicenses"],
        &["1. Thessalonicher"],
    ),
    book(
        "2TH",
        &["2 Thessaloniciens"],
        &["2 Thessalonians"],
        &["2 Tesalonicenses"],
        &["2. Thessalonicher"],
    ),
    book(
        "1TI",
        &["1 Timothée"],
        &["1 Timothy"],
        &["1 Timoteo"],
        &["1. Timotheus"],
    ),
    book(
        "2TI",
        &["2 Timothée"],
        &["2 Timothy"],
        &["2 Timoteo"],
        &["2. Timotheus"],
    ),
    book("TIT", &["Tite"], &["Titus"], &["Tito"], &["Titus"]),
    book(
        "PHM",
        &["Philémon"],
        &["Philemon"],
        &["Filemón"],
        &["Philemon"],
    ),
    book(
        "HEB",
        &["Hébreux"],
        &["Hebrews"],
        &["Hebreos"],
        &["Hebräer"],
    ),
    book("JAS", &["Jacques"], &["James"], &["Santiago"], &["Jakobus"]),
    book(
        "1PE",
        &["1 Pierre"],
        &["1 Peter"],
        &["1 Pedro"],
        &["1. Petrus"],
    ),
    book(
        "2PE",
        &["2 Pierre"],
        &["2 Peter"],
        &["2 Pedro"],
        &["2. Petrus"],
    ),
    book(
        "1JN",
        &["1 Jean"],
        &["1 John"],
        &["1 Juan"],
        &["1. Johannes"],
    ),
    book(
        "2JN",
        &["2 Jean"],
        &["2 John"],
        &["2 Juan"],
        &["2. Johannes"],
    ),
    book(
        "3JN",
        &["3 Jean"],
        &["3 John"],
        &["3 Juan"],
        &["3. Johannes"],
    ),
    book("JUD", &["Jude"], &["Jude"], &["Judas"], &["Judas"]),
    book(
        "REV",
        &["Apocalypse"],
        &["Revelation"],
        &["Apocalipsis"],
        &["Offenbarung"],
    ),
];

const fn book(
    usfm: &'static str,
    fr: &'static [&'static str],
    en: &'static [&'static str],
    es: &'static [&'static str],
    de: &'static [&'static str],
) -> ReceivedBook {
    ReceivedBook {
        usfm,
        fr,
        en,
        es,
        de,
    }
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
    fn la_table_des_noms_couvre_le_canon_une_fois() {
        let codes: Vec<&str> = RECEIVED_BOOKS.iter().map(|b| b.usfm).collect();
        let uniques: HashSet<&str> = codes.iter().copied().collect();
        assert_eq!(codes.len(), 66, "un livre par ligne, et 66 lignes");
        assert_eq!(uniques, CANON.iter().copied().collect::<HashSet<_>>());
        for b in RECEIVED_BOOKS {
            for (langue, noms) in [("fr", b.fr), ("en", b.en), ("es", b.es), ("de", b.de)] {
                assert!(!noms.is_empty(), "{} n'a pas de nom en {langue}", b.usfm);
            }
        }
    }

    /// Un nom qui désignerait deux livres rendrait le premier rencontré : le
    /// renvoi ouvrirait le mauvais livre, sans rien qui le dise.
    #[test]
    fn un_nom_ne_designe_qu_un_livre() {
        let mut vus: std::collections::HashMap<&str, &str> = std::collections::HashMap::new();
        for b in RECEIVED_BOOKS {
            for nom in b.names() {
                if let Some(autre) = vus.insert(nom, b.usfm) {
                    assert_eq!(autre, b.usfm, "« {nom} » désigne {autre} et {}", b.usfm);
                }
            }
        }
    }

    #[test]
    fn les_noms_recus_couvrent_les_huit_codes_des_livres_reunis() {
        // Chaque moitié de livre réuni a son code par le nom, jamais par
        // l'identifiant : le même passage aurait deux codes.
        for code in MERGED {
            let book = RECEIVED_BOOKS
                .iter()
                .find(|b| b.usfm == code)
                .expect("chaque moitié a sa ligne");
            for nom in book.names() {
                assert_eq!(usfm_code_for_received_name(nom), Some(code), "{nom}");
                assert_eq!(book_id_for_received_name(nom), None, "{nom}");
            }
        }
        assert_eq!(usfm_code_for_received_name("2 Rois"), Some("2KI"));
        assert_eq!(usfm_code_for_received_name("Néhémie"), Some("NEH"));
        assert_eq!(usfm_code_for_received_name("Rois"), None);
    }

    #[test]
    fn un_nom_traduit_rend_le_code_et_le_livre_de_son_nom_francais() {
        assert_eq!(usfm_code_for_received_name("Genesis"), Some("GEN"));
        assert_eq!(usfm_code_for_received_name("Génesis"), Some("GEN"));
        assert_eq!(
            usfm_code_for_received_name("Acts of the Apostles"),
            Some("ACT")
        );
        assert_eq!(
            usfm_code_for_received_name("Hechos de los Apóstoles"),
            Some("ACT")
        );
        assert_eq!(usfm_code_for_received_name("1. Könige"), Some("1KI"));
        assert_eq!(book_id_for_received_name("Genesis"), Some("bereshit"));
        assert_eq!(book_id_for_received_name("Genèse"), Some("bereshit"));
        assert_eq!(book_id_for_received_name("Psalm"), Some("tehilim"));
        assert_eq!(book_id_for_received_name("1 Kings"), None);
        assert_eq!(book_id_for_received_name("Jubilees"), None);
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
