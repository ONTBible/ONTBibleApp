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
    pub he: &'static [&'static str],
    pub ja: &'static [&'static str],
    pub zh_hans: &'static [&'static str],
}

impl ReceivedBook {
    /// Ajoute les noms des écritures sans capitale : hébreu, japonais,
    /// chinois simplifié.
    const fn uncased(
        self,
        he: &'static [&'static str],
        ja: &'static [&'static str],
        zh_hans: &'static [&'static str],
    ) -> Self {
        ReceivedBook {
            usfm: self.usfm,
            fr: self.fr,
            en: self.en,
            es: self.es,
            de: self.de,
            he,
            ja,
            zh_hans,
        }
    }

    /// Tous ses noms, toutes langues confondues.
    pub fn names(&self) -> impl Iterator<Item = &'static str> {
        [
            self.fr,
            self.en,
            self.es,
            self.de,
            self.he,
            self.ja,
            self.zh_hans,
        ]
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
/// ## L'hébreu, le japonais et le chinois
///
/// Ces écritures n'ont pas de capitale, et la détection en exigeait une en
/// tête du nom : leurs fiches sortaient sans un seul lien. Leurs noms sont ici
/// depuis le 24 décembre 2026, et `inline::REFERENCE` les lit par l'écriture
/// plutôt que par la casse. Même origine que les autres colonnes.
///
/// ## Ce qu'elle ne porte pas, délibérément
///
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
    book("GEN", &["Genèse"], &["Genesis"], &["Génesis"], &["Genesis"]).uncased(
        &["בראשית"],
        &["創世記"],
        &["创世记"],
    ),
    book("EXO", &["Exode"], &["Exodus"], &["Éxodo"], &["Exodus"]).uncased(
        &["שמות"],
        &["出エジプト記"],
        &["出埃及记"],
    ),
    book(
        "LEV",
        &["Lévitique"],
        &["Leviticus"],
        &["Levítico"],
        &["Levitikus"],
    )
    .uncased(&["ויקרא"], &["レビ記"], &["利未记"]),
    book("NUM", &["Nombres"], &["Numbers"], &["Números"], &["Numeri"]).uncased(
        &["במדבר"],
        &["民数記"],
        &["民数记"],
    ),
    book(
        "DEU",
        &["Deutéronome"],
        &["Deuteronomy"],
        &["Deuteronomio"],
        &["Deuteronomium"],
    )
    .uncased(&["דברים"], &["申命記"], &["申命记"]),
    book("JOS", &["Josué"], &["Joshua"], &["Josué"], &["Josua"]).uncased(
        &["יהושע"],
        &["ヨシュア記"],
        &["约书亚记"],
    ),
    book("JDG", &["Juges"], &["Judges"], &["Jueces"], &["Richter"]).uncased(
        &["שפטים"],
        &["士師記"],
        &["士师记"],
    ),
    book("RUT", &["Ruth"], &["Ruth"], &["Rut"], &["Rut"]).uncased(
        &["רות"],
        &["ルツ記"],
        &["路得记"],
    ),
    book(
        "1SA",
        &["1 Samuel"],
        &["1 Samuel"],
        &["1 Samuel"],
        &["1. Samuel"],
    )
    .uncased(&["שמואל א׳"], &["サムエル記上"], &["撒母耳记上"]),
    book(
        "2SA",
        &["2 Samuel"],
        &["2 Samuel"],
        &["2 Samuel"],
        &["2. Samuel"],
    )
    .uncased(&["שמואל ב׳"], &["サムエル記下"], &["撒母耳记下"]),
    book(
        "1KI",
        &["1 Rois"],
        &["1 Kings"],
        &["1 Reyes"],
        &["1. Könige"],
    )
    .uncased(&["מלכים א׳"], &["列王記上"], &["列王纪上"]),
    book(
        "2KI",
        &["2 Rois"],
        &["2 Kings"],
        &["2 Reyes"],
        &["2. Könige"],
    )
    .uncased(&["מלכים ב׳"], &["列王記下"], &["列王纪下"]),
    book(
        "1CH",
        &["1 Chroniques"],
        &["1 Chronicles"],
        &["1 Crónicas"],
        &["1. Chronik"],
    )
    .uncased(&["דברי הימים א׳"], &["歴代誌上"], &["历代志上"]),
    book(
        "2CH",
        &["2 Chroniques"],
        &["2 Chronicles"],
        &["2 Crónicas"],
        &["2. Chronik"],
    )
    .uncased(&["דברי הימים ב׳"], &["歴代誌下"], &["历代志下"]),
    book("EZR", &["Esdras"], &["Ezra"], &["Esdras"], &["Esra"]).uncased(
        &["עזרא"],
        &["エズラ記"],
        &["以斯拉记"],
    ),
    book(
        "NEH",
        &["Néhémie"],
        &["Nehemiah"],
        &["Nehemías"],
        &["Nehemia"],
    )
    .uncased(&["נחמיה"], &["ネヘミヤ記"], &["尼希米记"]),
    book("EST", &["Esther"], &["Esther"], &["Ester"], &["Ester"]).uncased(
        &["אסתר"],
        &["エステル記"],
        &["以斯帖记"],
    ),
    book("JOB", &["Job"], &["Job"], &["Job"], &["Ijob"]).uncased(
        &["איוב"],
        &["ヨブ記"],
        &["约伯记"],
    ),
    book(
        "PSA",
        &["Psaumes", "Psaume"],
        &["Psalms", "Psalm"],
        &["Salmos", "Salmo"],
        &["Psalmen", "Psalm"],
    )
    .uncased(&["תהלים"], &["詩編"], &["诗篇"]),
    book(
        "PRO",
        &["Proverbes"],
        &["Proverbs"],
        &["Proverbios"],
        &["Sprichwörter"],
    )
    .uncased(&["משלי"], &["箴言"], &["箴言"]),
    book(
        "ECC",
        &["Ecclésiaste"],
        &["Ecclesiastes"],
        &["Eclesiastés"],
        &["Kohelet"],
    )
    .uncased(&["קהלת"], &["コヘレトの言葉"], &["传道书"]),
    book(
        "SNG",
        &["Cantique des Cantiques", "Cantique"],
        &["Song of Songs"],
        &["Cantar de los Cantares"],
        &["Hoheslied"],
    )
    .uncased(&["שיר השירים"], &["雅歌"], &["雅歌"]),
    book("ISA", &["Ésaïe"], &["Isaiah"], &["Isaías"], &["Jesaja"]).uncased(
        &["ישעיהו"],
        &["イザヤ書"],
        &["以赛亚书"],
    ),
    book(
        "JER",
        &["Jérémie"],
        &["Jeremiah"],
        &["Jeremías"],
        &["Jeremia"],
    )
    .uncased(&["ירמיהו"], &["エレミヤ書"], &["耶利米书"]),
    book(
        "LAM",
        &["Lamentations"],
        &["Lamentations"],
        &["Lamentaciones"],
        &["Klagelieder"],
    )
    .uncased(&["איכה"], &["哀歌"], &["耶利米哀歌"]),
    book(
        "EZK",
        &["Ézéchiel"],
        &["Ezekiel"],
        &["Ezequiel"],
        &["Ezechiel"],
    )
    .uncased(&["יחזקאל"], &["エゼキエル書"], &["以西结书"]),
    book("DAN", &["Daniel"], &["Daniel"], &["Daniel"], &["Daniel"]).uncased(
        &["דניאל"],
        &["ダニエル書"],
        &["但以理书"],
    ),
    book("HOS", &["Osée"], &["Hosea"], &["Oseas"], &["Hosea"]).uncased(
        &["הושע"],
        &["ホセア書"],
        &["何西阿书"],
    ),
    book("JOL", &["Joël"], &["Joel"], &["Joel"], &["Joel"]).uncased(
        &["יואל"],
        &["ヨエル書"],
        &["约珥书"],
    ),
    book("AMO", &["Amos"], &["Amos"], &["Amós"], &["Amos"]).uncased(
        &["עמוס"],
        &["アモス書"],
        &["阿摩司书"],
    ),
    book("OBA", &["Abdias"], &["Obadiah"], &["Abdías"], &["Obadja"]).uncased(
        &["עבדיה"],
        &["オバデヤ書"],
        &["俄巴底亚书"],
    ),
    book("JON", &["Jonas"], &["Jonah"], &["Jonás"], &["Jona"]).uncased(
        &["יונה"],
        &["ヨナ書"],
        &["约拿书"],
    ),
    book("MIC", &["Michée"], &["Micah"], &["Miqueas"], &["Micha"]).uncased(
        &["מיכה"],
        &["ミカ書"],
        &["弥迦书"],
    ),
    book("NAM", &["Nahoum"], &["Nahum"], &["Nahúm"], &["Nahum"]).uncased(
        &["נחום"],
        &["ナホム書"],
        &["那鸿书"],
    ),
    book(
        "HAB",
        &["Habacuc"],
        &["Habakkuk"],
        &["Habacuc"],
        &["Habakuk"],
    )
    .uncased(&["חבקוק"], &["ハバクク書"], &["哈巴谷书"]),
    book(
        "ZEP",
        &["Sophonie"],
        &["Zephaniah"],
        &["Sofonías"],
        &["Zefanja"],
    )
    .uncased(&["צפניה"], &["ゼファニヤ書"], &["西番雅书"]),
    book("HAG", &["Aggée"], &["Haggai"], &["Ageo"], &["Haggai"]).uncased(
        &["חגי"],
        &["ハガイ書"],
        &["哈该书"],
    ),
    book(
        "ZEC",
        &["Zacharie"],
        &["Zechariah"],
        &["Zacarías"],
        &["Sacharja"],
    )
    .uncased(&["זכריה"], &["ゼカリヤ書"], &["撒迦利亚书"]),
    book(
        "MAL",
        &["Malachie"],
        &["Malachi"],
        &["Malaquías"],
        &["Maleachi"],
    )
    .uncased(&["מלאכי"], &["マラキ書"], &["玛拉基书"]),
    book(
        "MAT",
        &["Matthieu"],
        &["Matthew"],
        &["Mateo"],
        &["Matthäus"],
    )
    .uncased(&["מתי"], &["マタイ福音書"], &["马太福音"]),
    book("MRK", &["Marc"], &["Mark"], &["Marcos"], &["Markus"]).uncased(
        &["מרקוס"],
        &["マルコ福音書"],
        &["马可福音"],
    ),
    book("LUK", &["Luc"], &["Luke"], &["Lucas"], &["Lukas"]).uncased(
        &["לוקס"],
        &["ルカ福音書"],
        &["路加福音"],
    ),
    book("JHN", &["Jean"], &["John"], &["Juan"], &["Johannes"]).uncased(
        &["יוחנן"],
        &["ヨハネ福音書"],
        &["约翰福音"],
    ),
    book(
        "ACT",
        &["Actes des Apôtres", "Actes"],
        &["Acts of the Apostles"],
        &["Hechos de los Apóstoles"],
        &["Apostelgeschichte"],
    )
    .uncased(&["מעשי השליחים"], &["使徒言行録"], &["使徒行传"]),
    book("ROM", &["Romains"], &["Romans"], &["Romanos"], &["Römer"]).uncased(
        &["אל הרומיים"],
        &["ローマ書"],
        &["罗马书"],
    ),
    book(
        "1CO",
        &["1 Corinthiens"],
        &["1 Corinthians"],
        &["1 Corintios"],
        &["1. Korinther"],
    )
    .uncased(&["אל הקורינתיים א׳"], &["第一コリント書"], &["哥林多前书"]),
    book(
        "2CO",
        &["2 Corinthiens"],
        &["2 Corinthians"],
        &["2 Corintios"],
        &["2. Korinther"],
    )
    .uncased(&["אל הקורינתיים ב׳"], &["第二コリント書"], &["哥林多后书"]),
    book(
        "GAL",
        &["Galates"],
        &["Galatians"],
        &["Gálatas"],
        &["Galater"],
    )
    .uncased(&["אל הגלטיים"], &["ガラテヤ書"], &["加拉太书"]),
    book(
        "EPH",
        &["Éphésiens"],
        &["Ephesians"],
        &["Efesios"],
        &["Epheser"],
    )
    .uncased(&["אל האפסיים"], &["エフェソ書"], &["以弗所书"]),
    book(
        "PHP",
        &["Philippiens"],
        &["Philippians"],
        &["Filipenses"],
        &["Philipper"],
    )
    .uncased(&["אל הפיליפיים"], &["フィリピ書"], &["腓立比书"]),
    book(
        "COL",
        &["Colossiens"],
        &["Colossians"],
        &["Colosenses"],
        &["Kolosser"],
    )
    .uncased(&["אל הקולוסיים"], &["コロサイ書"], &["歌罗西书"]),
    book(
        "1TH",
        &["1 Thessaloniciens"],
        &["1 Thessalonians"],
        &["1 Tesalonicenses"],
        &["1. Thessalonicher"],
    )
    .uncased(
        &["אל התסלוניקיים א׳"],
        &["第一テサロニケ書"],
        &["帖撒罗尼迦前书"],
    ),
    book(
        "2TH",
        &["2 Thessaloniciens"],
        &["2 Thessalonians"],
        &["2 Tesalonicenses"],
        &["2. Thessalonicher"],
    )
    .uncased(
        &["אל התסלוניקיים ב׳"],
        &["第二テサロニケ書"],
        &["帖撒罗尼迦后书"],
    ),
    book(
        "1TI",
        &["1 Timothée"],
        &["1 Timothy"],
        &["1 Timoteo"],
        &["1. Timotheus"],
    )
    .uncased(&["אל טימותיוס א׳"], &["第一テモテ書"], &["提摩太前书"]),
    book(
        "2TI",
        &["2 Timothée"],
        &["2 Timothy"],
        &["2 Timoteo"],
        &["2. Timotheus"],
    )
    .uncased(&["אל טימותיוס ב׳"], &["第二テモテ書"], &["提摩太后书"]),
    book("TIT", &["Tite"], &["Titus"], &["Tito"], &["Titus"]).uncased(
        &["אל טיטוס"],
        &["テトス書"],
        &["提多书"],
    ),
    book(
        "PHM",
        &["Philémon"],
        &["Philemon"],
        &["Filemón"],
        &["Philemon"],
    )
    .uncased(&["אל פילימון"], &["フィレモン書"], &["腓利门书"]),
    book(
        "HEB",
        &["Hébreux"],
        &["Hebrews"],
        &["Hebreos"],
        &["Hebräer"],
    )
    .uncased(&["אל העברים"], &["ヘブライ書"], &["希伯来书"]),
    book("JAS", &["Jacques"], &["James"], &["Santiago"], &["Jakobus"]).uncased(
        &["אגרת יעקב"],
        &["ヤコブ書"],
        &["雅各书"],
    ),
    book(
        "1PE",
        &["1 Pierre"],
        &["1 Peter"],
        &["1 Pedro"],
        &["1. Petrus"],
    )
    .uncased(&["אגרת פטרוס א׳"], &["第一ペトロ書"], &["彼得前书"]),
    book(
        "2PE",
        &["2 Pierre"],
        &["2 Peter"],
        &["2 Pedro"],
        &["2. Petrus"],
    )
    .uncased(&["אגרת פטרוס ב׳"], &["第二ペトロ書"], &["彼得后书"]),
    book(
        "1JN",
        &["1 Jean"],
        &["1 John"],
        &["1 Juan"],
        &["1. Johannes"],
    )
    .uncased(&["אגרת יוחנן א׳"], &["第一ヨハネ書"], &["约翰一书"]),
    book(
        "2JN",
        &["2 Jean"],
        &["2 John"],
        &["2 Juan"],
        &["2. Johannes"],
    )
    .uncased(&["אגרת יוחנן ב׳"], &["第二ヨハネ書"], &["约翰二书"]),
    book(
        "3JN",
        &["3 Jean"],
        &["3 John"],
        &["3 Juan"],
        &["3. Johannes"],
    )
    .uncased(&["אגרת יוחנן ג׳"], &["第三ヨハネ書"], &["约翰三书"]),
    book("JUD", &["Jude"], &["Jude"], &["Judas"], &["Judas"]).uncased(
        &["אגרת יהודה"],
        &["ユダ書"],
        &["犹大书"],
    ),
    book(
        "REV",
        &["Apocalypse"],
        &["Revelation"],
        &["Apocalipsis"],
        &["Offenbarung"],
    )
    .uncased(&["חזון יוחנן"], &["ヨハネの黙示録"], &["启示录"]),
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
        he: &[],
        ja: &[],
        zh_hans: &[],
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
            for (langue, noms) in [
                ("fr", b.fr),
                ("en", b.en),
                ("es", b.es),
                ("de", b.de),
                ("he", b.he),
                ("ja", b.ja),
                ("zh-Hans", b.zh_hans),
            ] {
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
