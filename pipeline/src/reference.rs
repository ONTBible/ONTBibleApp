//! Le document de référence — `CLAUDE.md` — devient le lexique de la liseuse.
//!
//! C'est ici que se joue l'équivalent ONT de ce que Bible Strong fait avec les
//! numéros Strong : le glossaire des intraduisibles **est** le lexique, et il
//! est déjà écrit. Deux sources s'y combinent :
//!
//! - **§2.5** — la liste des formes *à baliser*. Elle dit ce qui est un
//!   intraduisible, donc ce qui devient une cible de toucher, et quelles
//!   formes dérivées retombent sur le même lemme.
//! - **§3** — les tables de terminologie fixée. Elles donnent l'hébreu, la
//!   traduction ONT arrêtée, et le champ sémantique complet.
//!
//! Le §2.6 fournit en plus les répertoires de noms de livres, d'où l'on tire le
//! titre hébreu de chaque slot.
//!
//! ## Pourquoi on lit le document plutôt que de le recopier
//!
//! Une décision terminologique prise dans le vault doit se retrouver dans la
//! liseuse au prochain build, sans qu'on ait à toucher au pipeline. Recopier le
//! glossaire ici en ferait une seconde source de vérité, et la seconde source
//! est toujours celle qu'on oublie de mettre à jour.
//!
//! Le prix est que ce module analyse un document **écrit pour être lu par un
//! humain**. Il est donc volontairement tolérant : une ligne qu'il ne
//! reconnaît pas est ignorée, jamais fatale.

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::{Path, PathBuf};

use once_cell::sync::Lazy;
use regex::Regex;

use crate::inline::{
    extract_hebrew, has_hebrew, parse_inline, plain_text, slugify, tidy, PlainOptions,
};
use crate::schema::{Block, GlossaryEntry};

/// Une forme balisée citée entre accents graves : `` `**chesed**` ``.
static TAGGED_FORM: Lazy<Regex> = Lazy::new(|| Regex::new(r"`\*\*([^`*]+)\*\*`").unwrap());

/// « Premier emploi en *Bereshit* 8:20 » → `Bereshit 8:20`.
static FIRST_USE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"(?i)premier emploi[^*]*\*([^*]+)\*\s*(\d+(?::[\d\-–]+)?)?").unwrap());

static HEADING: Lazy<Regex> = Lazy::new(|| Regex::new(r"^(#{1,6})\s+(.*)$").unwrap());
static TABLE_ROW: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\s*\|(.*)\|\s*$").unwrap());
static TABLE_SEPARATOR: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\s*\|[\s:|-]+\|\s*$").unwrap());
static NUMERO_SECTION: Lazy<Regex> = Lazy::new(|| Regex::new(r"^(\d+(?:\.\d+)*)\.?\s").unwrap());
static ITEM: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\s*[-+]\s+").unwrap());
static TETE_DE_NOTE: Lazy<Regex> = Lazy::new(|| Regex::new(r"^[\s/,;:—–-]+").unwrap());
static SECTION_3: Lazy<Regex> = Lazy::new(|| Regex::new(r"^3\.[123]$").unwrap());

struct Section {
    /// Le numéro tel qu'écrit — `2.5`, `3.2`.
    number: Option<String>,
    lines: Vec<String>,
}

/// Découpe le document en sections, repérées par leur numéro de titre.
fn split_sections(lines: &[String]) -> Vec<Section> {
    let mut sections = Vec::new();
    let mut current = Section {
        number: None,
        lines: Vec::new(),
    };

    for line in lines {
        if let Some(h) = HEADING.captures(line) {
            sections.push(current);
            let titre = h.get(2).unwrap().as_str().trim();
            current = Section {
                number: NUMERO_SECTION
                    .captures(titre)
                    .map(|m| m.get(1).unwrap().as_str().to_string()),
                lines: Vec::new(),
            };
            continue;
        }
        current.lines.push(line.clone());
    }
    sections.push(current);
    sections
}

/// Extrait les lignes de tableau d'une section, en cellules brutes.
fn table_rows(lines: &[String]) -> Vec<Vec<String>> {
    lines
        .iter()
        .filter(|l| TABLE_ROW.is_match(l) && !TABLE_SEPARATOR.is_match(l))
        .map(|l| {
            TABLE_ROW
                .captures(l)
                .unwrap()
                .get(1)
                .unwrap()
                .as_str()
                .split('|')
                .map(|c| c.trim().to_string())
                .collect()
        })
        .collect()
}

/// Le texte nu d'une cellule, hébreu compris.
fn cell_text(cell: &str) -> String {
    tidy(&plain_text(
        &parse_inline(cell),
        PlainOptions {
            level3: true,
            ..Default::default()
        },
    ))
}

fn as_blocks(text: &str) -> Option<Vec<Block>> {
    let t = text.trim();
    if t.is_empty() {
        None
    } else {
        Some(vec![Block::Para {
            nodes: parse_inline(t),
        }])
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// §2.5 — les formes à baliser
// ─────────────────────────────────────────────────────────────────────────────

struct TaggedTerm {
    lemma: String,
    title: String,
    forms: Vec<String>,
    note: String,
    first_use: Option<String>,
    /// L'hébreu que la note énonce au passage, quand le §3 n'en donne pas.
    hebrew: Option<String>,
}

/// Lit la liste des intraduisibles.
///
/// On n'extrait **que** les formes citées entre accents graves. Le reste de la
/// ligne est de la prose, qui peut elle-même contenir du gras d'emphase — le
/// confondre avec une forme balisée créerait de faux lemmes, et ces faux lemmes
/// deviendraient des mots dorés ouvrant des fiches vides.
fn read_tagged_terms(section: &Section) -> Vec<TaggedTerm> {
    let mut terms = Vec::new();

    for line in &section.lines {
        if !ITEM.is_match(line) {
            continue;
        }

        let forms: Vec<String> = TAGGED_FORM
            .captures_iter(line)
            .map(|m| m.get(1).unwrap().as_str().trim().to_string())
            .collect();
        if forms.is_empty() {
            continue;
        }

        // La prose restante, une fois les formes citées retirées.
        let sans_puce = ITEM.replace(line, "");
        let sans_formes = TAGGED_FORM.replace_all(&sans_puce, "");
        let note = TETE_DE_NOTE.replace(&sans_formes, "").trim().to_string();

        let first_use = FIRST_USE.captures(line).map(|m| {
            let livre = m.get(1).unwrap().as_str().trim();
            match m.get(2) {
                Some(renvoi) => format!("{livre} {}", renvoi.as_str()),
                None => livre.to_string(),
            }
        });

        // Le lemme vient de la **première** forme citée ; les formes dérivées
        // annoncées sur la même ligne y retombent (§2.5, règle de déduction).
        let title = forms[0].clone();
        terms.push(TaggedTerm {
            lemma: slugify(&title),
            title,
            hebrew: extract_hebrew(&note),
            forms,
            note,
            first_use,
        });
    }

    terms
}

// ─────────────────────────────────────────────────────────────────────────────
// §3 — les tables de terminologie fixée
// ─────────────────────────────────────────────────────────────────────────────

struct FixedTerm {
    lemma: String,
    title: String,
    /// Les autres graphies de la **même** entrée — `vayomer` pour `amar`.
    variantes: Vec<String>,
    hebrew: Option<String>,
    rendering: Option<String>,
    definition: String,
    section: String,
}

/// Lit les tables `| Terme hébreu | Translittération | Traduction ONT | … |`.
///
/// Une ligne peut porter plusieurs termes séparés par une barre oblique —
/// `*ishah* / *ish*`, `*goy* / *goyim*`. On les dédouble, en appariant les
/// hébreux correspondants **quand leur nombre concorde** ; sinon la cellule
/// entière vaut pour chacun, ce qui reste vrai.
fn read_fixed_terms(section: &Section) -> Vec<FixedTerm> {
    let mut terms = Vec::new();

    for cells in table_rows(&section.lines) {
        let (Some(hebrew_cell), Some(translit_cell)) = (cells.first(), cells.get(1)) else {
            continue;
        };
        // La ligne d'en-tête n'a pas d'hébreu dans sa première cellule : c'est
        // ce qui la distingue, sans avoir à compter les lignes.
        if !has_hebrew(hebrew_cell) {
            continue;
        }

        let split = |cell: &str| -> Vec<String> {
            cell.split('/')
                .map(cell_text)
                // Couper `*amar/vayomer*` sur la barre laisse une astérisque
                // orpheline de chaque côté : `*amar`, `vayomer*`. Le lemme n'en
                // souffrait pas — `slugify` les mange — mais le titre et les
                // formes les portaient jusqu'à l'écran.
                .map(|s| s.trim_matches(['*', ' ', '\u{a0}']).to_string())
                .filter(|s| !s.is_empty())
                .collect()
        };

        let translits = split(translit_cell);
        let hebrews = split(hebrew_cell);
        let renderings = cells.get(2).map(|c| split(c)).unwrap_or_default();
        let definition = cells
            .get(3)
            .map(|c| c.trim().to_string())
            .unwrap_or_default();

        let pick = |parts: &[String], index: usize| -> Option<String> {
            if parts.len() == translits.len() {
                parts.get(index).cloned()
            } else {
                parts.first().cloned()
            }
        };

        // **Un hébreu pour plusieurs translittérations = un seul terme.**
        //
        // La barre oblique sert à deux choses dans ces tables, et il fallait
        // les séparer. `אִשָּׁה / אִישׁ | *ishah* / *ish*` porte deux mots
        // hébreux : ce sont deux entrées, et le dédoublement est juste.
        // `אָמַר | *amar/vayomer*` n'en porte qu'un : c'est **une** entrée et
        // sa forme de récit, et le dédoublement fabriquait une entrée fantôme.
        //
        // Dix paires étaient dans ce cas — vayomer, vayar, vayavdel, vayiqra,
        // vayevarekh, vayekhullu, vayishbot, vayeqadesh, vayiten, vayedabber.
        // Chacune doublait sa racine avec la même définition, et un lecteur
        // qui touchait `vayomer` ouvrait une fiche jumelle au lieu de celle
        // d'`amar`.
        //
        // Le compte des hébreux tranche, et le code s'en servait déjà pour
        // apparier les cellules — il suffisait d'en tirer la conséquence.
        let une_seule_entrée = hebrews.len() != translits.len();
        let translits_retenus: Vec<&String> = if une_seule_entrée {
            translits.iter().take(1).collect()
        } else {
            translits.iter().collect()
        };

        for (index, translit) in translits_retenus.iter().enumerate() {
            terms.push(FixedTerm {
                lemma: slugify(translit),
                title: (*translit).clone(),
                variantes: if une_seule_entrée {
                    translits[1..].to_vec()
                } else {
                    Vec::new()
                },
                hebrew: pick(&hebrews, index),
                rendering: pick(&renderings, index),
                definition: definition.clone(),
                section: section.number.clone().unwrap_or_else(|| "3".into()),
            });
        }
    }

    terms
}

// ─────────────────────────────────────────────────────────────────────────────
// §2.6 — les répertoires de noms de livres
// ─────────────────────────────────────────────────────────────────────────────

/// Le nom d'un livre tel que le §2.6 le fixe.
#[derive(Debug, Clone)]
pub struct BookName {
    /// Le nom hébreu translittéré — le vrai titre du livre.
    pub translit: String,
    /// Le titre en écriture hébraïque.
    pub hebrew: String,
    /// Le nom français — **le pont de navigation** vers la Bible que le lecteur
    /// connaît (§2.6), et depuis le 10 septembre 2026 ce qui **dit la
    /// numérotation** : `Genèse 9:25` est la numérotation reçue, `Bereshit 9:8`
    /// l'unité ONT. Les trois formes de répertoire le portent en première
    /// cellule — mesuré, non supposé.
    pub french: String,
}

/// Associe à chaque identifiant de livre son nom canonique.
///
/// Les répertoires n'ont pas tous la même forme — trois ou quatre colonnes,
/// l'ordre varie. Plutôt que de coder chaque table, on repère dans chaque ligne
/// la cellule qui porte de l'hébreu et celle dont la translittération
/// correspond à un slot connu. La structure du vault fait donc foi, pas une
/// table écrite ici qui vieillirait.
fn read_book_names(section: &Section, known_ids: &HashSet<String>) -> HashMap<String, BookName> {
    let mut names = HashMap::new();
    // Les lignes qui ne visent aucun slot connu. Elles ne sont pas des
    // déchets : le répertoire porte **une entrée pour deux livres** quand
    // ceux-ci ne diffèrent que par leur rang — `El HaQorintiyim` couvre
    // *Alef* et *Bet*. Sans les garder, l'hébreu de onze livres se perdait
    // une ligne avant d'être lu.
    let mut couvrantes: HashMap<String, BookName> = HashMap::new();

    // **La réforme de la graphie ne sépare pas une ligne de son livre.** Elle
    // double les consonnes géminées et marque l'alef initial (*ʾEl
    // ha-Qorintiyyim*, *ʾIggeret*, *Timotiyyos*), mais les identifiants
    // viennent des noms de dossier, qui gardent l'ancienne écriture
    // (`el-ha-qorintiyim-alef`). La ligne ne se
    // rattachait à aucun livre, son nom français n'entrait pas dans la liste
    // blanche, et « 2 Corinthiens 12:1 » restait du texte (Gloire, 17/12/26).
    // Une ligne se rattache donc aussi par sa forme réduite — seulement si un
    // seul identifiant y répond : ce n'est pas deviner un nom, c'est
    // neutraliser ce que la réforme ajoute.
    let mut par_forme_reduite: HashMap<String, Vec<String>> = HashMap::new();
    for id in known_ids {
        par_forme_reduite
            .entry(forme_reduite(id))
            .or_default()
            .push(id.clone());
    }
    // Les voyelles aussi ont bougé le 21 décembre 2026 : *Shofətīm* pour
    // `shoftim`, *Mishlé* pour `mishlei`. En dernier recours, et toujours à la
    // condition qu'un seul livre réponde.
    let mut par_ossature: HashMap<String, Vec<String>> = HashMap::new();
    for id in known_ids {
        par_ossature
            .entry(ossature(id))
            .or_default()
            .push(id.clone());
    }
    let rattacher = |id: &str| -> Option<String> {
        if known_ids.contains(id) {
            return Some(id.to_string());
        }
        if let Some([unique]) = par_forme_reduite.get(&forme_reduite(id)).map(Vec::as_slice) {
            return Some(unique.clone());
        }
        match par_ossature.get(&ossature(id)).map(Vec::as_slice) {
            Some([unique]) => Some(unique.clone()),
            _ => None,
        }
    };

    for cells in table_rows(&section.lines) {
        let Some(hebrew_cell) = cells.iter().find(|c| has_hebrew(c)) else {
            continue;
        };
        // Les trois formes de répertoire mènent par le nom français.
        let french = cells.first().map(|c| cell_text(c)).unwrap_or_default();

        for cell in &cells {
            if cell == hebrew_cell {
                continue;
            }
            let translit = cell_text(cell);
            let brut = slugify(&translit);
            let rattache = rattacher(&brut);
            if !brut.is_empty() && rattache.is_none() {
                couvrantes.entry(brut.clone()).or_insert_with(|| BookName {
                    translit: translit.clone(),
                    hebrew: cell_text(hebrew_cell),
                    french: french.clone(),
                });
            }
            if let Some(id) = rattache.filter(|id| !names.contains_key(id)) {
                names.insert(
                    id,
                    BookName {
                        translit,
                        hebrew: cell_text(hebrew_cell),
                        french: french.clone(),
                    },
                );
                break;
            }
        }
    }

    numeroter(&mut names, &couvrantes, known_ids);
    names
}

/// Une clé sans ce que la réforme de la graphie ajoute : les demi-anneaux de
/// l'alef et de l'ayin (`ʾel` → `el`) et les consonnes redoublées
/// (`qorintiyyim` → `qorintiyim`, `iggeret` → `igeret`), le trait d'union des
/// préfixes et le `th` du tav (`be-reʾshith` → `bereshit`). Sert seulement à
/// rattacher une ligne du §2.6 à son livre ; voir `read_book_names`.
fn forme_reduite(id: &str) -> String {
    let mut sortie = String::with_capacity(id.len());
    let mut precedent: Option<char> = None;
    for c in id
        .chars()
        .filter(|c| !matches!(c, '\u{02BE}' | '\u{02BF}' | '-'))
        // Les dossiers sont en ASCII : `hanokh`, et `vayiqra` d'avant le `w`.
        .map(|c| match c {
            'ḥ' => 'h',
            'w' => 'v',
            c => c,
        })
    {
        if Some(c) == precedent && c.is_alphabetic() && !"aeiou".contains(c) {
            continue;
        }
        // Le tav sans dagesh s'écrit `th` depuis le 21 décembre 2026.
        if c == 'h' && precedent == Some('t') {
            continue;
        }
        sortie.push(c);
        precedent = Some(c);
    }
    sortie
}

/// Les consonnes d'une clé, sans ses voyelles ni les lettres qui en portent.
fn ossature(id: &str) -> String {
    forme_reduite(id)
        .chars()
        .filter(|c| !"aeiouyh".contains(*c))
        .collect()
}

/// Les ordinaux hébreux, dans l'ordre de l'alphabet.
///
/// La lettre suivie d'un *geresh* — `א׳` — est la notation usuelle du nombre
/// en hébreu. C'est ainsi qu'un livre numéroté se nomme.
const ORDINAUX: [(&str, &str); 3] = [("alef", "א׳"), ("bet", "ב׳"), ("gimel", "ג׳")];

/// Donne leur hébreu aux livres numérotés, à partir de l'entrée commune.
///
/// ## Pourquoi ils n'en avaient pas
///
/// Le répertoire du §2.6 porte **une entrée pour deux livres** — une seule
/// ligne `El HaQorintiyim` avec son hébreu, pour *Alef* et *Bet*. La recherche
/// se faisant sur le nom exact, `el-ha-qorintiyim-alef` ne trouvait rien : onze
/// livres s'affichaient sans écriture hébraïque au sommaire, alors que leur
/// hébreu existait une ligne plus haut.
///
/// ## Ce que cette passe ne fait pas
///
/// Elle n'écrase **jamais** une entrée existante. Un livre numéroté qui aurait
/// sa propre ligne au répertoire — avec un hébreu que personne ne peut
/// déduire — garde le sien. La déduction ne sert que là où le vault s'est tu.
fn numeroter(
    names: &mut HashMap<String, BookName>,
    couvrantes: &HashMap<String, BookName>,
    known_ids: &HashSet<String>,
) {
    for id in known_ids {
        if names.contains_key(id) {
            continue;
        }
        let Some((suffixe, ordinal)) = ORDINAUX
            .iter()
            .find(|(mot, _)| id.ends_with(&format!("-{mot}")))
        else {
            continue;
        };
        let base = &id[..id.len() - suffixe.len() - 1];
        let Some(commun) = names.get(base).or_else(|| couvrantes.get(base)) else {
            continue;
        };
        // **La translittération garde son rang.** Reprendre celle de l'entrée
        // commune ferait deux livres nommés `El HaQorintiyim`, et le sommaire
        // les présenterait comme un doublon. Seul l'hébreu se déduit ; le nom
        // ONT est déjà juste, il vient du corpus.
        let rang = match *suffixe {
            "alef" => "Alef",
            "bet" => "Bet",
            _ => "Gimel",
        };
        names.insert(
            id.clone(),
            BookName {
                translit: format!("{} {rang}", commun.translit),
                hebrew: format!("{} {ordinal}", commun.hebrew),
                // Le français est hérité **tel quel**. L'entrée commune porte
                // « 1-2 Corinthiens » : en tirer « 1 Corinthiens » serait une
                // déduction sur une forme que le vault n'écrit pas, et la
                // détection s'appuierait alors sur un nom inventé.
                french: commun.french.clone(),
            },
        );
    }
}

// ─────────────────────────────────────────────────────────────────────────────

pub struct Reference {
    /// Le glossaire, sans les décomptes — le build les remplit.
    pub glossary: Vec<GlossaryEntry>,
    /// Forme dérivée → lemme canonique.
    ///
    /// C'est la règle de déduction du §2.5 rendue exécutable : « toute forme
    /// dérivée d'un terme intraduisible est elle-même intraduisible ». Un
    /// `**anashim**` rencontré dans le texte doit ouvrir la fiche d'**ish**, un
    /// `**mishpatim**` celle de **mishpat**.
    ///
    /// Une forme qui possède sa propre entrée — **tov me'od** en a une,
    /// distincte de **tov** — n'y figure pas : elle reste son propre lemme.
    pub form_index: HashMap<String, String>,
    /// Identifiant de livre → nom canonique (§2.6).
    pub book_names: HashMap<String, BookName>,
}

/// Les fiches denses du vault — `lexique/<lemme>.md`, une par terme.
///
/// ## Ce que le fichier contient, et pourquoi seulement des paragraphes
///
/// Le titre `# Elohim` sert de repère à l'auteur dans Obsidian ; le pipeline
/// l'ignore. Tout le reste est de la prose, découpée en paragraphes sur les
/// lignes vides.
///
/// **Rien d'autre que des paragraphes.** `TermSheet.swift` ne rend que
/// `Block::Para` et laisse tomber le reste **sans rien dire** : un titre ou une
/// liste dans une fiche disparaîtrait chez le lecteur, en silence. C'est la
/// contrainte qui décide de la forme — et elle a une contrepartie : une fiche
/// faite de paragraphes traverse la mise à jour réseau du corpus, donc atteint
/// les apps **déjà installées**, sans compilation ni revue.
///
/// ## Ce qui n'est pas trouvé est dit
///
/// Une fiche dont le nom ne retombe sur aucune entrée serait écrite, committée,
/// publiée — et jamais lue par personne. Le pipeline la signale au lieu de la
/// laisser tomber.
/// Un paragraphe de fiche, avec ses titres.
///
/// **Les titres étaient jetés en silence.** Un `filter` écartait tout ce qui
/// commence par `#`, et le §2.5 ter du vault documentait cette perte en disant
/// que le reste « tombe sans rien dire ». C'était tenable tant qu'une fiche
/// était un bloc de prose ; ça ne l'est plus depuis qu'elle en porte trois — la
/// racine, le porteur, les renvois — que rien n'annonçait.
///
/// **Le niveau 1 reste écarté, lui, et pour une raison.** C'est le titre de la
/// fiche, c'est-à-dire le lemme, que la liseuse affiche déjà en tête. Le garder
/// ferait lire le mot deux fois de suite.
/// La prose d'un document du vault, découpée en blocs.
///
/// Partagée entre les fiches de `lexique/` et les chuqqot : elles emploient le
/// même vocabulaire — titres, `**intraduisibles**`, `==accentuations==`,
/// niveau 3. Leur écrire deux analyseurs donnerait deux grammaires pour une
/// seule langue, et elles divergeraient à la première correction.
pub fn blocs_de_prose(texte: &str) -> Vec<Block> {
    texte
        .split("\n\n")
        .map(str::trim)
        .filter(|p| !p.is_empty())
        .flat_map(blocks_of_paragraph)
        .collect()
}

/// A paragraph is one block, except when it introduces a list: then it is two.
fn blocks_of_paragraph(paragraph: &str) -> Vec<Block> {
    match crate::blocks::lead_in_and_list(paragraph) {
        Some((lead_in, list)) => lead_in
            .as_deref()
            .and_then(bloc_de_fiche)
            .into_iter()
            .chain([list])
            .collect(),
        None => bloc_de_fiche(paragraph).into_iter().collect(),
    }
}

fn bloc_de_fiche(paragraphe: &str) -> Option<Block> {
    let para = || {
        Some(Block::Para {
            nodes: parse_inline(&paragraphe.replace('\n', " ")),
        })
    };

    // **Une citation en retrait reste une citation** : le `>` sortait en
    // paragraphe ordinaire, chevron compris, et le site l'affichait tel quel
    // (35 paragraphes du lexique, relevés le 16/12/26). Les fiches d'iOS et
    // d'Android rendent déjà `Block::Quote`.
    if let Some(citation) = crate::blocks::quote_of_prose(paragraphe) {
        return Some(citation);
    }
    if let Some(tableau) = crate::blocks::table_of(paragraphe) {
        return Some(tableau);
    }
    if crate::blocks::is_rule_paragraph(paragraphe) {
        return Some(Block::Rule);
    }

    let diese = paragraphe.chars().take_while(|c| *c == '#').count();
    if diese == 0 {
        return para();
    }
    // `##Titre` sans espace n'est pas un titre Markdown : c'est du texte qui
    // commence par des dièses. Il reste donc du **texte** — le jeter serait
    // reproduire, sous une autre forme, la perte qu'on répare ici.
    let Some(reste) = paragraphe[diese..].strip_prefix(' ') else {
        return para();
    };
    let reste = reste.trim();
    if diese == 1 || reste.is_empty() {
        return None;
    }
    Some(Block::Heading {
        level: diese as u8,
        nodes: parse_inline(&reste.replace('\n', " ")),
    })
}

/// Une fiche du dossier `lexique/`.
///
/// Le **titre** est le nom du fichier tel qu'il est écrit — `Tuval-Qayin`,
/// `Na'amah` — et non le lemme normalisé. Il porte la casse et l'apostrophe, que
/// `slugify` retire pour joindre. Sans lui, la liseuse afficherait `naamah` en
/// tête d'une fiche dont le texte dit `Na'amah`.
#[derive(Debug, Clone)]
pub struct Fiche {
    pub titre: String,
    pub blocs: Vec<Block>,
    /// Les lignes de `## Formes` que la garde a écartées — de la prose, par
    /// construction.
    ///
    /// **Portées jusqu'au rapport plutôt que jetées.** Écarter en silence
    /// serait la même faute d'un cran plus bas : la fiche paraîtrait juste, et
    /// son auteur ne saurait pas que sa section porte une note en trop.
    pub refus_de_formes: Vec<String>,
    /// Les formes fléchies que la fiche déclare elle-même, §2.5 ter du vault.
    ///
    /// ## Pourquoi ici et non au §2.5 du document de référence
    ///
    /// Le §2.5 réserve `**…**` aux **intraduisibles**. Y déclarer `vayomer`
    /// ferait donc d'`amar` un intraduisible, et lui ferait perdre son rendu
    /// « formuler » du §3.1 — la déclaration d'une forme n'est pas la
    /// déclaration d'un intraduisible, et le même endroit ne peut pas dire les
    /// deux.
    ///
    /// L'auteur a tranché le 8 septembre 2026 : une fiche déclare ses propres
    /// formes, après son corps.
    ///
    /// ```text
    /// ## Formes
    ///
    /// vayomer · vayomru · amarti · vaʾomar
    /// ```
    ///
    /// ## Ce que ça n'est pas
    ///
    /// **Ce n'est pas de la résolution morphologique.** Le pipeline ne devine
    /// rien : il lit ce que l'auteur a écrit. Le mode d'échec qu'on refuse
    /// ailleurs — une règle qui se trompe et envoie vers la mauvaise fiche —
    /// ne s'ouvre pas ici, puisqu'il n'y a pas de règle.
    pub formes: Vec<String>,
    /// **Le numéro de Strong du lemme, et sa forme absolue**, §2.5 ter.
    ///
    /// ```text
    /// ## Source
    ///
    /// 559 · אָמַר
    /// ```
    ///
    /// ## Pourquoi dans la fiche et non au §3
    ///
    /// Arbitré par l'auteur le 11 septembre 2026, sur une mesure de la session
    /// du vault : au §3 le champ n'aurait couvert que **133 fiches sur 357**,
    /// parce que le §3 est un glossaire d'arbitrages de traduction et non un
    /// lexique — les deux tiers des fiches n'y ont aucune entrée. La fiche,
    /// elle, existe pour chaque mot.
    ///
    /// ## Ce que ce numéro achète
    ///
    /// La jointure d'un mot du texte source à sa fiche se fait aujourd'hui par
    /// la **forme hébraïque** : vocalisée d'abord, squelette consonantique
    /// ensuite. Le squelette ramasse les formes fléchies et confond ce qu'une
    /// voyelle sépare — `אֵת` la particule d'accusatif et `אֶת` la préposition
    /// « avec » ont le même.
    ///
    /// L'argument qui a emporté la décision est de la session du vault, et il
    /// vaut mieux que celui du coût :
    ///
    /// > un squelette qui se trompe est **silencieux**, un Strong qui se
    /// > trompe est **contredit par le témoin**.
    ///
    /// Le témoin WLC porte ce numéro pour chaque mot. Une jointure par Strong
    /// cesse donc d'être déduite et devient vérifiable.
    ///
    /// ## Un fait qui a décidé du reste
    ///
    /// En dérivant ces numéros, le vault a trouvé que **`Charan` porte
    /// `2771 a` et `2771 b`** — deux jours après que l'auteur eut séparé
    /// `Haran` de `Charan` à la main, après qu'une passe les eut fondus. Le
    /// témoin faisait déjà la distinction, avec une donnée que le dépôt
    /// contenait depuis toujours.
    pub source: Option<SourceDeclaree>,
    /// **La fiche nomme un porteur** — voir [`names_a_bearer`].
    pub names_a_bearer: bool,
    /// La ligne `Nature :` d'une fiche de mot — `verbe`, `nom divin`, ou rien
    /// (#1064). Voir [`declared_natures`].
    pub nature: Option<String>,
    /// La même ligne, dans une fiche de Shem (#1109). Vide pour un mot.
    pub shem_natures: Vec<String>,
    /// La ligne `Thème :` — voir [`crate::greek_lexicon::THEMES`].
    pub theme: Option<String>,
    /// Les noms grecs de `## Source` — voir [`greek_source_lines`].
    pub greek: Vec<crate::schema::GreekForm>,
    /// Les formes slavonnes de `## Source` — voir [`slavonic_source_lines`].
    pub source_forms: Vec<crate::schema::SourceForm>,
    /// La langue — voir [`declared_language`] ; `None` : l'hébreu.
    pub language: Option<String>,
}

/// La valeur d'une ligne `Clé : valeur` de la section `## Source` — `Nature`,
/// `Thème`. `None` sans la ligne.
///
/// Ces lignes suivent le numéro et la forme ; elles sont des données, et
/// sortent de la prose avec le reste de la section.
pub(crate) fn source_field(texte: &str, cle: &str) -> Option<String> {
    let mut dedans = false;
    for ligne in texte.lines() {
        let t = ligne.trim();
        if let Some(titre) = t.strip_prefix("## ") {
            dedans = titre.trim().eq_ignore_ascii_case("source");
            continue;
        }
        if !dedans {
            continue;
        }
        if let Some((k, v)) = t.split_once(':') {
            if k.trim().eq_ignore_ascii_case(cle) {
                let v = v.trim();
                return (!v.is_empty()).then(|| v.to_string());
            }
        }
    }
    None
}

fn is_greek(c: char) -> bool {
    matches!(c, '\u{0370}'..='\u{03FF}' | '\u{1F00}'..='\u{1FFF}')
}

/// **Les lignes grecques de `## Source`** — `G4074 · Πέτρος`, `— · γένημα`.
///
/// Une fiche de Shem en porte autant que son porteur a de noms dans le grec du
/// Nouveau Testament : *Kefaʾ* en a cinq (Πέτρος, Σίμων, Κηφᾶς, Συμεών,
/// Βαριωνᾶ). Une fiche grecque en porte une. Les lignes hébraïques
/// (`6951 · קָהָל`, `— · כֵּיפָא`) ne sont pas lues ici : c'est le travail de
/// [`source_declaree`].
///
/// Un numéro qui n'est ni `G…` ni `—` écarte la ligne : un numéro mal lu vaut
/// moins que pas de ligne.
pub(crate) fn greek_source_lines(texte: &str) -> Vec<crate::schema::GreekForm> {
    use unicode_normalization::UnicodeNormalization;
    let mut dedans = false;
    let mut lignes = Vec::new();
    for ligne in texte.lines() {
        let t = ligne.trim();
        if let Some(titre) = t.strip_prefix("## ") {
            dedans = titre.trim().eq_ignore_ascii_case("source");
            continue;
        }
        if !dedans {
            continue;
        }
        let Some((numero, forme)) = t.split_once('·') else {
            continue;
        };
        let (numero, forme) = (numero.trim(), forme.trim());
        if forme.is_empty() || !forme.chars().any(is_greek) {
            continue;
        }
        let strong = match numero {
            "—" => None,
            n if n.len() > 1
                && n.starts_with('G')
                && n[1..].chars().all(|c| c.is_ascii_digit()) =>
            {
                Some(n.to_string())
            }
            _ => continue,
        };
        lignes.push(crate::schema::GreekForm {
            strong,
            form: forme.nfc().collect(),
        });
    }
    lignes
}

const SLAVONIC: &str = "cu";

/// Le cyrillique et ses lettres anciennes : `ꙁ`, `ѧ`, le titlo, les suscrites.
fn is_slavonic(c: char) -> bool {
    matches!(c, '\u{0400}'..='\u{052F}' | '\u{1C80}'..='\u{1C8F}'
        | '\u{2DE0}'..='\u{2DFF}' | '\u{A640}'..='\u{A69F}')
}

/// **Les lignes slavonnes de `## Source`** — `— · ꙁухе` (#1215).
///
/// Le slavon n'a pas de numéro de Strong : une ligne numérotée n'en est pas une.
pub(crate) fn slavonic_source_lines(texte: &str) -> Vec<crate::schema::SourceForm> {
    use unicode_normalization::UnicodeNormalization;
    source_lines(texte)
        .filter_map(|ligne| ligne.trim().split_once('·'))
        .filter(|(numero, forme)| numero.trim() == "—" && forme.chars().any(is_slavonic))
        .map(|(_, forme)| crate::schema::SourceForm {
            language: SLAVONIC.to_string(),
            form: forme.trim().nfc().collect(),
        })
        .collect()
}

/// La langue d'une fiche, ou l'erreur qui nomme la fiche et la valeur inconnue.
///
/// 1. La ligne `Langue :` l'emporte — `araméen` → `arc`.
/// 2. Sans elle, une `## Source` qui ne porte que du grec, sans une lettre
///    hébraïque, fait une fiche grecque : *Barnabas* n'est pas hébreu.
/// 3. De même pour le slavon : *Zucheus* n'a pas d'autre témoin (#1215).
/// 4. Sinon, l'hébreu, qui sort comme une absence.
///
/// L'écriture ne sépare pas l'hébreu de l'araméen : seule la ligne le fait.
pub(crate) fn declared_language(texte: &str, fiche: &str) -> Result<Option<String>, String> {
    if let Some(langue) = source_field(texte, "Langue") {
        return crate::schema::LANGUAGES
            .iter()
            .find(|(nom, _)| nom.eq_ignore_ascii_case(&langue))
            .map(|(_, code)| code.map(str::to_string))
            .ok_or_else(|| {
                format!("`{fiche}` déclare « Langue : {langue} », hors de la liste fermée hébreu, araméen, grec, slavon")
            });
    }
    let hebraique =
        source_lines(texte).any(|l| l.chars().any(|c| ('\u{0590}'..='\u{05FF}').contains(&c)));
    if hebraique {
        return Ok(None);
    }
    if !greek_source_lines(texte).is_empty() {
        return Ok(Some("grc".to_string()));
    }
    Ok((!slavonic_source_lines(texte).is_empty()).then(|| SLAVONIC.to_string()))
}

/// Les lignes de la section `## Source`, sans le titre.
fn source_lines(texte: &str) -> impl Iterator<Item = &str> {
    let mut dedans = false;
    texte.lines().filter(move |ligne| {
        let t = ligne.trim();
        if let Some(titre) = t.strip_prefix("## ") {
            dedans = titre.trim().eq_ignore_ascii_case("source");
            return false;
        }
        dedans
    })
}

/// La nature déclarée, ou l'erreur qui nomme la fiche et la valeur inconnue.
///
/// `mot` est la nature par défaut : elle sort comme une absence, pour qu'une
/// fiche grecque sans ligne et une fiche hébraïque qui écrit « mot » disent la
/// même chose aux liseuses — `verbe`, `mot et verbe`, ou rien.
pub(crate) fn declared_nature(texte: &str, fiche: &str) -> Result<Option<String>, String> {
    match source_field(texte, "Nature") {
        Some(n) if n == "mot" => Ok(None),
        Some(n) if !crate::schema::NATURES.contains(&n.as_str()) => Err(format!(
            "`{fiche}` déclare « Nature : {n} », hors de la liste fermée « mot », {:?}",
            crate::schema::NATURES
        )),
        other => Ok(other),
    }
}

/// La nature d'une fiche, comme mot et comme Shem.
///
/// **La majuscule du fichier ne suffit pas à choisir.** `YHWH.md`, `Sheʾol.md`
/// et `Moreh.md` la portent et partent au glossaire : une nature de mot y est
/// donc admise, et « nom divin » atteint les deux entrées.
fn declared_natures(texte: &str, fiche: &str) -> Result<(Option<String>, Vec<String>), String> {
    let is_a_word = source_field(texte, "Nature")
        .is_some_and(|n| n == "mot" || crate::schema::NATURES.contains(&n.as_str()));
    if !names_a_bearer(fiche) {
        return Ok((declared_nature(texte, fiche)?, Vec::new()));
    }
    if !is_a_word {
        return Ok((None, declared_shem_natures(texte, fiche)?));
    }
    let nature = declared_nature(texte, fiche)?;
    let shem_natures = nature
        .iter()
        .filter(|n| *n == crate::schema::DIVINE_NAME)
        .cloned()
        .collect();
    Ok((nature, shem_natures))
}

/// Ce que désigne un Shem, ou l'erreur qui nomme la fiche et la valeur inconnue.
///
/// `Nature : personne · peuple · lieu` — l'ordre de la fiche est gardé : c'est
/// celui que le lecteur lira.
pub(crate) fn declared_shem_natures(texte: &str, fiche: &str) -> Result<Vec<String>, String> {
    let Some(ligne) = source_field(texte, "Nature") else {
        return Ok(Vec::new());
    };
    let mut natures: Vec<String> = Vec::new();
    for nature in ligne.split('·').map(str::trim) {
        if !crate::schema::SHEM_NATURES.contains(&nature) {
            return Err(format!(
                "`{fiche}` déclare « Nature : {ligne} » : « {nature} » est hors de la liste fermée {:?}",
                crate::schema::SHEM_NATURES
            ));
        }
        if !natures.iter().any(|n| n == nature) {
            natures.push(nature.to_string());
        }
    }
    Ok(natures)
}

/// **Une fiche de Shem se reconnaît à la majuscule de son nom de fichier.**
///
/// Le dossier `lexique/` tient deux espèces de fiches, et rien dans leur
/// texte ne les sépare à coup sûr : `## Le shém` ouvre la plupart des fiches
/// de noms, mais le vault permet « un titre propre à la scène », et les fiches
/// des porteurs anonymes (`La-femme-de-Noaḥ`) n'en ont pas. Mesuré sur la
/// copie d'essai du 23 décembre 2026 : 125 fiches de Shem sans `## Le shém`.
///
/// Le nom de fichier, lui, suit la règle de l'écriture : **un mot s'écrit en
/// minuscules, un nom porte sa majuscule** — `naḥash.md`, `ʾet-avec.md` d'un
/// côté, `Avraham.md`, `ʾEliʿezer.md`, `La-femme-de-Noaḥ.md` de l'autre. Même
/// derrière l'article : `ha-Qots.md` est un porteur. Sur les 3 928 fiches de
/// l'essai, le critère ne contredit le contenu qu'une fois (`ʾEhyeh`, un nom
/// divin écrit comme une fiche de mot), et il range alors du côté du nom.
///
/// Ce n'est pas la seule question posée à la fiche : un lemme du glossaire
/// reste un terme même s'il porte une majuscule (`YHWH`, `ʾEl`). C'est
/// `build` qui tranche, puisque c'est lui qui connaît le glossaire.
pub fn names_a_bearer(stem: &str) -> bool {
    stem.chars().any(char::is_uppercase)
}

/// Ce que la section `## Source` d'une fiche déclare.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SourceDeclaree {
    /// Le numéro de Strong, **nu** — `559`, `1254 a`.
    ///
    /// Sans le préfixe de segmentation du témoin : `c/853` appartient à
    /// l'occurrence, pas au lemme. La lettre, elle, reste — `1254 a` et
    /// `1254 b` sont deux mots.
    ///
    /// **Absent quand la fiche écrit `—`**, et c'est une déclaration, pas un
    /// oubli (vault, 23 décembre 2026) : un nom hors du lexique de Strong n'a
    /// pas de numéro, et deux porteurs qui partagent le même — les deux Lèmèkh —
    /// n'en prennent aucun. L'hébreu se lit alors **pour l'affichage
    /// seulement** : sans numéro, il ne joint jamais un mot du verset à une
    /// fiche — sinon toucher un Nāḥōř ouvrirait la fiche de son homonyme.
    pub strong: Option<String>,
    /// La forme absolue en hébreu — celle du dictionnaire.
    ///
    /// Les formes fléchies sont déjà dans `## Formes` ; celle-ci est le lemme.
    pub hebreu: String,
}

/// Les formes déclarées d'une fiche, lues de sa section `## Formes`.
///
/// **Jusqu'au `##` suivant, et pas plus loin.** La section vit après le corps ;
/// prendre tout ce qui suit ramasserait la section d'après.
///
/// Le séparateur est le point médian `·`, celui que l'auteur emploie. Les
/// formes ne sont **pas** slugifiées ici : c'est l'appelant qui le fait, avec
/// `inline::slugify`, la même fonction que le reste du pipeline. Réimplémenter
/// la normalisation dans un lecteur neuf, ce serait rouvrir le défaut des
/// demi-anneaux savants par la porte d'à côté — `vayaʿas` et `vayaas` ne se
/// rejoindraient plus.
/// La source déclarée d'une fiche, lue de sa section `## Source`.
///
/// Même forme et même emplacement que `formes_declarees` : jusqu'au `##`
/// suivant, et pas plus loin.
///
/// **Rend `None` dès que la ligne n'a pas la forme attendue**, et c'est
/// délibéré : un numéro mal lu vaut moins que pas de numéro. Une jointure qui
/// s'appuie sur lui doit pouvoir croire qu'il est exact — c'est toute la
/// raison de l'avoir écrit.
fn source_declaree(texte: &str) -> Option<SourceDeclaree> {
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
        // Le point médian, celui que l'auteur emploie partout.
        let (strong, hebreu) = t.split_once('·')?;
        let strong = strong.trim();
        let hebreu = hebreu.trim();
        // `—` déclare « pas de numéro » : l'hébreu reste lisible, pourvu
        // qu'il en soit. `— · *(aucun témoin hébreu)*` ne déclare rien.
        if strong == "—" {
            return crate::inline::has_hebrew(hebreu).then(|| SourceDeclaree {
                strong: None,
                hebreu: hebreu.to_string(),
            });
        }
        // Le numéro commence par un chiffre — sinon on lit autre chose que ce
        // qu'on croit, et mieux vaut se taire.
        if strong.is_empty()
            || hebreu.is_empty()
            || !strong.starts_with(|c: char| c.is_ascii_digit())
        {
            return None;
        }
        return Some(SourceDeclaree {
            strong: Some(strong.to_string()),
            hebreu: hebreu.to_string(),
        });
    }
    None
}

/// **Ce qui ne peut pas être une forme.**
///
/// Une section `Formes` qui contient une phrase est une erreur d'écriture
/// *certaine* : il n'existe aucun cas légitime. Le parseur prenait pourtant
/// toute ligne non vide et la découpait sur `·` — une note en prose posée là
/// devenait donc une clé de jointure qui ne correspondrait jamais à rien.
///
/// Quatre fiches le faisaient depuis des semaines, neuf fausses formes en
/// sortaient, et ==rien ne pouvait le dire== : ni l'écriture, ni la
/// construction, ni la CI. La session du vault en a ajouté une quatrième sans
/// le remarquer, puis a trouvé la cause en reconstruisant — le 28 septembre
/// 2026.
///
/// ## Le critère, et les deux mesures qu'il a fallu
///
/// **La première portait sur le mauvais référentiel.** Relevée dans
/// `glossary.json` — le corpus *publié* —, elle donnait 21 caractères pour la
/// plus longue forme, et un seuil de 28 paraissait large. Passé sur le vault
/// réel, ce seuil a écarté trois formes parfaitement légitimes :
/// `vayehi hachemesh baʾah vaʿallatah` et deux de leurs sœurs. ==Le publié est
/// plus ancien que le vault, et mesurer sur lui répond à une autre question.==
///
/// La seconde mesure porte sur les **777 entrées du vault**, et elle tranche :
///
/// ```text
/// formes légitimes    4 mots au maximum, 34 caractères
/// les trois proses    9 et 10 mots, 35 à 54 caractères
/// ```
///
/// **La longueur ne sépare pas** — 34 contre 35, un caractère d'écart. Le
/// nombre de mots, lui, laisse cinq mots de marge. Le seuil est à six : la
/// moitié de plus que la plus longue forme connue, trois de moins que la plus
/// courte prose rencontrée.
///
/// La ponctuation reste un motif à part : **aucune** des 777 entrées n'en
/// porte, ni de chiffre, et elle attrape deux des trois proses à elle seule.
fn ne_peut_pas_etre_une_forme(candidat: &str) -> bool {
    const MOTS_MAX: usize = 6;
    candidat.split_whitespace().count() > MOTS_MAX
        || candidat
            .chars()
            .any(|c| c.is_ascii_digit() || ".,;:—…()".contains(c))
}

/// Les formes déclarées, et **ce qui a été refusé** — jamais l'un sans
/// l'autre.
///
/// Rendre les refus plutôt que de les taire : une ligne écartée en silence
/// serait la même faute d'un cran plus bas. Le rapport les nomme, l'auteur de
/// la fiche voit ce que sa section porte de trop.
pub(crate) fn formes_et_refus(texte: &str) -> (Vec<String>, Vec<String>) {
    let (mut formes, mut refus) = (Vec::new(), Vec::new());
    let mut dedans = false;
    for ligne in texte.lines() {
        let t = ligne.trim();
        if let Some(titre) = t.strip_prefix("## ") {
            dedans = titre.trim().eq_ignore_ascii_case("formes");
            continue;
        }
        if dedans && !t.is_empty() {
            for f in t.split('·').map(str::trim).filter(|f| !f.is_empty()) {
                if ne_peut_pas_etre_une_forme(f) {
                    refus.push(f.to_string());
                } else {
                    formes.push(f.to_string());
                }
            }
        }
    }
    (formes, refus)
}

/// The card as a reader should see it: `## Formes` and `## Source` are data for
/// the joins, already carried by [`Fiche::formes`] and [`Fiche::source`].
///
/// Elles sortaient aussi en prose : le lecteur voyait « 7307 · רוּחַ », et des
/// notes de travail (« Dérivé du témoin, non tapé ») dans 351 fiches
/// (relevé le 23/12/26).
pub(crate) fn without_machine_sections(text: &str) -> String {
    let mut in_machine_section = false;
    text.lines()
        .filter(|line| {
            if let Some(title) = line.strip_prefix("## ") {
                in_machine_section = ["formes", "source"]
                    .iter()
                    .any(|section| title.trim().eq_ignore_ascii_case(section));
            }
            !in_machine_section
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// Les fiches de `lexique/`, par clé — ou l'erreur qui nomme deux fiches
/// tombées sur la même.
///
/// ## Deux fiches, une clé : une erreur de build, et non un écrasement
///
/// La clé est `slugify(nom du fichier)` : casse abaissée, apostrophes et
/// accents français ôtés (`ʾ` et `ʿ`, eux, restent — ce sont des consonnes).
/// `Malkah.md` et `malkah.md` y tombent donc ensemble, et la seconde lue
/// remplaçait la première sans un mot : un porteur et un mot, l'un des deux
/// disparu du lexique.
///
/// APFS ne les distingue pas non plus : sur le Mac, les deux fichiers ne
/// peuvent même pas coexister, et `git` en garde un seul selon l'ordre du
/// checkout. Le défaut ne se voit donc qu'ailleurs — la CI, un clone Linux —,
/// ce qui est la pire place pour le découvrir. On refuse, en nommant les deux.
pub fn read_fiches(racine: &Path) -> Result<HashMap<String, Fiche>, String> {
    let mut fiches = HashMap::new();
    let noms = fiche_files(&racine.join(crate::config::LEXIQUE))?;

    for chemin in noms {
        let Ok(texte) = std::fs::read_to_string(&chemin) else {
            continue;
        };
        let nom = chemin
            .file_stem()
            .map(|s| s.to_string_lossy().into_owned())
            .unwrap_or_default();
        let lemme = slugify(&nom);
        let blocs: Vec<Block> = blocs_de_prose(&without_machine_sections(&texte));
        if !blocs.is_empty() {
            let (formes, refus_de_formes) = formes_et_refus(&texte);
            let source = source_declaree(&texte);
            let (nature, shem_natures) = declared_natures(&texte, &nom)?;
            let language = declared_language(&texte, &nom)?;
            fiches.insert(
                lemme,
                Fiche {
                    titre: titre_de_fiche(&texte)
                        .filter(|t| *t != nom)
                        .unwrap_or_else(|| titre_lisible(&nom)),
                    blocs,
                    formes,
                    refus_de_formes,
                    source,
                    names_a_bearer: names_a_bearer(&nom),
                    nature,
                    shem_natures,
                    theme: crate::greek_lexicon::declared_theme(&texte, &nom)?,
                    greek: greek_source_lines(&texte),
                    source_forms: slavonic_source_lines(&texte),
                    language,
                },
            );
        }
    }
    Ok(fiches)
}

/// Les fichiers `.md` d'un dossier de fiches, triés — ou l'erreur qui nomme
/// deux fiches tombées sur la même clé. Un dossier absent n'en porte aucune.
pub(crate) fn fiche_files(dossier: &Path) -> Result<Vec<PathBuf>, String> {
    let Ok(entrées) = std::fs::read_dir(dossier) else {
        return Ok(Vec::new());
    };

    let mut noms: Vec<_> = entrées
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|x| x == "md"))
        .collect();
    noms.sort();

    let collisions = slug_collisions(noms.iter().filter_map(|p| {
        p.file_name()
            .map(|n| n.to_string_lossy().into_owned())
            .zip(p.file_stem().map(|s| slugify(&s.to_string_lossy())))
    }));
    if !collisions.is_empty() {
        return Err(format!(
            "deux fiches de `{}` tombent sur la même clé — APFS ne les distingue \
             pas, et l'une effacerait l'autre. Renommer l'une des deux :\n  {}",
            dossier.display(),
            collisions.join("\n  ")
        ));
    }
    Ok(noms)
}

/// Une fiche traduite : **son titre et son corps, rien d'autre.**
///
/// Pas de `source`, pas de `formes` : la fiche traduite recopie `## Source`
/// et `## Formes` du français, parfois avec une note traduite à côté du
/// numéro, et ce sont des données de jointure. Elles restent lues dans la
/// fiche française, qui en est la seule source. Le type ne leur laisse pas de
/// place : aucun chemin ne peut les reprendre d'ici par mégarde.
#[derive(Debug, Clone, PartialEq)]
pub struct TranslatedFiche {
    /// Le `# …` de tête, dans la langue de la fiche ; `None` sans lui.
    pub title: Option<String>,
    pub blocks: Vec<Block>,
}

/// Une fiche traduite, lue de son texte — avec le même traitement que la
/// fiche française : sections de jointure ôtées, puis `blocs_de_prose`.
pub fn translated_fiche(text: &str) -> Option<TranslatedFiche> {
    let blocks = blocs_de_prose(&without_machine_sections(text));
    (!blocks.is_empty()).then(|| TranslatedFiche {
        title: titre_de_fiche(text),
        blocks,
    })
}

/// Un code de langue tel que le vault nomme ses dossiers — `en`, `zh-Hans`,
/// ou une variante régionale, `en-GB`, qui ne porte que les fiches qui
/// diffèrent de sa langue.
///
/// Le nom du dossier devient un chemin de `dist/` et une clé de manifeste :
/// rien d'autre que de l'ASCII alphanumérique et un tiret n'y entre. Le
/// français n'est pas une traduction : `lexique/` le porte.
fn is_language_code(name: &str) -> bool {
    let mut parts = name.split('-');
    let head_ok = parts
        .next()
        .is_some_and(|h| (2..=3).contains(&h.len()) && h.chars().all(|c| c.is_ascii_lowercase()));
    head_ok
        && parts.all(|p| !p.is_empty() && p.chars().all(|c| c.is_ascii_alphanumeric()))
        && name != "fr"
}

/// Les fiches traduites du vault, par langue puis par clé.
///
/// Lit `traductions/<langue>/lexique/*.md` pour chaque dossier de langue qui
/// porte un `lexique/` ; les autres (`outils/`) sont ignorés. La clé est celle
/// de la fiche française : `slugify` du nom de fichier.
pub fn read_translated_fiches(
    racine: &Path,
) -> Result<BTreeMap<String, HashMap<String, TranslatedFiche>>, String> {
    let mut by_language = BTreeMap::new();
    let Ok(dossiers) = std::fs::read_dir(racine.join(crate::config::TRANSLATIONS)) else {
        return Ok(by_language);
    };
    for dossier in dossiers.flatten() {
        let language = dossier.file_name().to_string_lossy().into_owned();
        let lexique = dossier.path().join(crate::config::LEXIQUE);
        if !is_language_code(&language) || !lexique.is_dir() {
            continue;
        }
        let mut fiches = HashMap::new();
        for chemin in fiche_files(&lexique)? {
            let Ok(texte) = std::fs::read_to_string(&chemin) else {
                continue;
            };
            let Some(stem) = chemin.file_stem().map(|s| s.to_string_lossy().into_owned()) else {
                continue;
            };
            if let Some(fiche) = translated_fiche(&texte) {
                fiches.insert(slugify(&stem), fiche);
            }
        }
        by_language.insert(language, fiches);
    }
    Ok(by_language)
}

/// Les clés que plusieurs fichiers revendiquent, une ligne par clé, chaque
/// fichier nommé : `malkah — Malkah.md, malkah.md`.
///
/// Séparée de la lecture du dossier pour que l'épreuve l'atteigne sans
/// dépendre du système de fichiers — APFS refuserait justement d'écrire les
/// deux fichiers qu'elle doit opposer.
fn slug_collisions(files: impl IntoIterator<Item = (String, String)>) -> Vec<String> {
    let mut by_slug: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for (file, slug) in files {
        by_slug.entry(slug).or_default().push(file);
    }
    by_slug
        .into_iter()
        .filter(|(_, files)| files.len() > 1)
        .map(|(slug, mut files)| {
            files.sort();
            format!("{slug} — {}", files.join(", "))
        })
        .collect()
}

/// **Le titre affiché d'une fiche : son `# …`**, quand elle en porte un — et
/// non le nom de son fichier (16/12/26). Une fiche par personne a donné des
/// noms de fichiers composés, `Lamekh-fils-de-Metoushael`, que le lexique
/// affichait tels quels ; Gloire : « Lamekh, fils de… ». Le fichier garde son
/// nom, qui fait la clé ; le titre se lit dans la fiche, où le vault l'écrit
/// pour le lecteur. Sans `# …`, le nom du fichier reste le titre.
///
/// Un titre s'affiche nu : l'emphase y tombe **partout**, et non aux seuls
/// bouts — « Le roi que \*\*YHWH\*\* appelle son fils » montrait ses
/// astérisques (Gloire, 1/01/27).
pub(crate) fn titre_de_fiche(texte: &str) -> Option<String> {
    let ligne = texte.lines().map(str::trim).find(|l| !l.is_empty())?;
    let titre = ligne.strip_prefix("# ")?.replace('*', "");
    let titre = titre.trim();
    (!titre.is_empty()).then(|| titre.to_string())
}

/// **Le repli : un nom de fichier composé, rendu lisible** (Gloire, 16/12/26 :
/// « un petit script qui rend correctement "-" en " " sans changer le nom des
/// .md »). Seuls les tirets autour des mots de liaison tombent : un tiret qui
/// fait partie du nom reste (*Bat-Shevaʿ*, *Tuval-Qayin*).
///
/// `Lamekh-fils-de-Metoushael` → « Lamekh, fils de Metoushael » ;
/// `Yeshuaʿ-de-Natsrat` → « Yeshuaʿ de Natsrat » ; après *qui*, c'est une
/// phrase : `Ḥanokh-qui-marche-avec-ʾElohim` → « Ḥanokh, qui marche avec
/// ʾElohim ». Le `# …` de la fiche, quand il dit autre chose que le nom du
/// fichier, l'emporte : c'est le vault qui a le dernier mot.
fn titre_lisible(nom: &str) -> String {
    // Les relations ouvrent une apposition, précédée d'une virgule.
    const RELATIONS: [&str; 15] = [
        "fils", "fille", "frère", "sœur", "femme", "mari", "père", "mère", "roi", "reine", "qui",
        "le", "la", "les", "melekh",
    ];
    // Les liaisons se lisent avec une espace, sans virgule.
    const LIAISONS: [&str; 5] = ["de", "d", "du", "des", "et"];
    let mots: Vec<&str> = nom.split('-').collect();
    let mut sortie = String::new();
    let mut phrase = false;
    for (i, mot) in mots.iter().enumerate() {
        if i == 0 {
            sortie.push_str(mot);
            continue;
        }
        let precedent = mots[i - 1];
        if phrase {
            sortie.push(' ');
        } else if RELATIONS.contains(mot) {
            sortie.push_str(", ");
            phrase = *mot == "qui";
        } else if LIAISONS.contains(mot)
            || RELATIONS.contains(&precedent)
            || LIAISONS.contains(&precedent)
        {
            sortie.push(' ');
        } else {
            sortie.push('-');
        }
        sortie.push_str(mot);
    }
    sortie
}

/// Lit `CLAUDE.md` et en tire le glossaire et les noms de livres.
pub fn read_reference(texte: &str, known_book_ids: &HashSet<String>) -> Reference {
    let lignes: Vec<String> = texte
        .split('\n')
        .map(|l| l.trim_end_matches('\r').to_string())
        .collect();
    let sections = split_sections(&lignes);

    let tagged: Vec<TaggedTerm> = sections
        .iter()
        .filter(|s| s.number.as_deref() == Some("2.5"))
        .flat_map(read_tagged_terms)
        .collect();

    let fixed: Vec<FixedTerm> = sections
        .iter()
        .filter(|s| s.number.as_deref().is_some_and(|n| SECTION_3.is_match(n)))
        .flat_map(read_fixed_terms)
        .collect();

    let mut book_names = HashMap::new();
    for section in sections
        .iter()
        .filter(|s| s.number.as_deref() == Some("2.6"))
    {
        for (id, name) in read_book_names(section, known_book_ids) {
            book_names.entry(id).or_insert(name);
        }
    }

    // Les intraduisibles d'abord — ils sont la colonne vertébrale du lexique —
    // puis le vocabulaire fixé vient les enrichir ou s'ajouter.
    //
    // `BTreeMap` plutôt qu'une table de hachage suivie d'un tri : le glossaire
    // sort trié par lemme, et les lemmes sont en ASCII pur — l'ordre des
    // octets y coïncide avec l'ordre alphabétique.
    let mut entries: BTreeMap<String, GlossaryEntry> = BTreeMap::new();

    for term in &tagged {
        let mut formes = Vec::new();
        for f in &term.forms {
            if !formes.contains(f) {
                formes.push(f.clone());
            }
        }
        entries.insert(
            term.lemma.clone(),
            GlossaryEntry {
                lemma: term.lemma.clone(),
                title: term.title.clone(),
                tagged: true,
                forms: formes,
                hebrew: term.hebrew.clone(),
                // Posés plus tard, quand les fiches recouvrent les entrées :
                // ils viennent de la fiche, pas du document de référence.
                strong: None,
                hebreu_de_la_fiche: None,
                greek: Vec::new(),
                rendering: None,
                definition: None,
                tagging_note: as_blocks(&term.note),
                first_use: term.first_use.clone(),
                source_section: Some("2.5".into()),
                nature: None,
                theme: None,
                count: 0,
                body_count: 0,
                gloss_count: 0,
                language: None,
            },
        );
    }

    for term in &fixed {
        if let Some(existante) = entries.get_mut(&term.lemma) {
            // `get_or_insert` : le §2.5 a la préséance, le §3 comble les trous.
            if existante.hebrew.is_none() {
                existante.hebrew = term.hebrew.clone();
            }
            if existante.rendering.is_none() {
                existante.rendering = term.rendering.clone();
            }
            if existante.definition.is_none() {
                existante.definition = as_blocks(&term.definition);
            }
            // Les graphies de récit rejoignent les formes de l'entrée, pour
            // que `vayomer` retombe sur `amar` au lieu de rester orphelin.
            for v in &term.variantes {
                if !existante.forms.contains(v) {
                    existante.forms.push(v.clone());
                }
            }
            existante.source_section = Some(format!("2.5 + {}", term.section));
            continue;
        }
        entries.insert(
            term.lemma.clone(),
            GlossaryEntry {
                lemma: term.lemma.clone(),
                title: term.title.clone(),
                tagged: false,
                forms: std::iter::once(term.title.clone())
                    .chain(term.variantes.iter().cloned())
                    .collect(),
                hebrew: term.hebrew.clone(),
                strong: None,
                hebreu_de_la_fiche: None,
                greek: Vec::new(),
                rendering: term.rendering.clone(),
                definition: as_blocks(&term.definition),
                tagging_note: None,
                first_use: None,
                source_section: Some(term.section.clone()),
                nature: None,
                theme: None,
                count: 0,
                body_count: 0,
                gloss_count: 0,
                language: None,
            },
        );
    }

    // Une forme citée au §2.5 est un intraduisible, **même si sa fiche vient
    // d'une table du §3** — c'est le cas de `tov me'od`, listé comme forme de
    // `tov` mais doté de sa propre définition.
    for term in &tagged {
        for form in &term.forms {
            if let Some(entree) = entries.get_mut(&slugify(form)) {
                entree.tagged = true;
            }
        }
    }

    // Les formes dérivées qui n'ont pas de fiche propre pointent vers leur
    // lemme.
    let mut form_index = HashMap::new();
    for term in &tagged {
        for form in &term.forms {
            let slug = slugify(form);
            if slug != term.lemma && !entries.contains_key(&slug) {
                form_index.insert(slug, term.lemma.clone());
            }
        }
    }

    Reference {
        glossary: entries.into_values().collect(),
        form_index,
        book_names,
    }
}

#[cfg(test)]
mod source_de_fiche {
    use super::source_declaree;

    fn fiche(source: &str) -> String {
        format!("# Qayin\n\nLe premier fils.\n\n## Source\n\n{source}\n")
    }

    #[test]
    fn un_numero_et_son_hebreu_se_lisent_ensemble() {
        let s = source_declaree(&fiche("7014 b · קַיִן")).expect("source lue");
        assert_eq!(s.strong.as_deref(), Some("7014 b"));
        assert_eq!(s.hebreu, "קַיִן");
    }

    /// `—` : pas de numéro, et l'hébreu reste — pour l'affichage.
    #[test]
    fn un_tiret_declare_un_hebreu_sans_numero() {
        let s = source_declaree(&fiche("— · לֶמֶךְ")).expect("source lue");
        assert_eq!(s.strong, None);
        assert_eq!(s.hebreu, "לֶמֶךְ");
    }

    /// Sans hébreu à droite, le tiret ne déclare rien : rien ne s'affiche.
    #[test]
    fn un_tiret_sans_hebreu_ne_declare_rien() {
        assert_eq!(source_declaree(&fiche("— · *(aucun témoin hébreu)*")), None);
    }

    /// La garde d'origine tient : ce qui n'est ni un numéro ni `—` se tait.
    #[test]
    fn une_ligne_d_une_autre_forme_se_tait() {
        assert_eq!(source_declaree(&fiche("voir · קַיִן")), None);
    }

    /// **Un porteur que le texte ne nomme pas**, et dont la fiche existe
    /// quand même : pas de numéro, pas d'hébreu, et rien ne casse.
    #[test]
    fn un_porteur_sans_nom_ne_declare_rien() {
        assert_eq!(
            source_declaree(&fiche("— · *(le texte ne donne pas son nom)*")),
            None
        );
    }
}

/// Les deux formes de `## Source` des fiches de personnes sans hébreu, lues
/// par `read_fiches` sur un vrai dossier : la fiche entre, sans source, et
/// sa prose reste — la section `## Source` ne sort pas en texte.
/// Les fiches traduites : la même clé que la française, son titre et son
/// corps — jamais ses sections de jointure.
#[cfg(test)]
mod fiches_traduites {
    use super::{read_fiches, read_translated_fiches, translated_fiche};
    use crate::schema::Block;

    const FRENCH: &str = "# Le serviteur d'ʾAvřāhām\n\n## Au puits\n\nIl part avec dix chameaux (*Genèse* 24:10).\n\n## Source\n\n— · *(le texte ne donne pas son nom)*\n";
    const ENGLISH: &str = "# The servant of ʾAvřāhām\n\n## At the well\n\nHe leaves with ten camels (*Genesis* 24:10).\n\n## Formes\n\nʿèvèd\n\n## Source\n\n5650 · עֶבֶד *(the text does not give the name)*\n";

    fn text_of(blocks: &[Block]) -> String {
        serde_json::to_string(blocks).expect("sérialisable")
    }

    /// **`## Source` ne vient jamais de la fiche traduite.** Elle recopie la
    /// section du français, et elle peut y glisser une note traduite — ou,
    /// comme ici, un numéro que le français n'a pas : rien n'en sort.
    #[test]
    fn la_source_et_les_formes_de_la_fiche_traduite_ne_sortent_pas() {
        let fiche = translated_fiche(ENGLISH).expect("la fiche se lit");
        let corps = text_of(&fiche.blocks);
        assert!(corps.contains("ten camels"), "{corps}");
        for absent in ["5650", "עֶבֶד", "does not give", "ʿèvèd", "Source", "Formes"] {
            assert!(
                !corps.contains(absent),
                "« {absent} » sort de la fiche traduite : {corps}"
            );
        }
        assert_eq!(fiche.title.as_deref(), Some("The servant of ʾAvřāhām"));
    }

    fn vault_with(files: &[(&str, &str)]) -> std::path::PathBuf {
        static NEXT: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
        let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        let racine = std::env::temp_dir().join(format!("ont-traduites-{}-{n}", std::process::id()));
        let _ = std::fs::remove_dir_all(&racine);
        for (path, text) in files {
            let chemin = racine.join(path);
            std::fs::create_dir_all(chemin.parent().expect("un dossier")).expect("dossier");
            std::fs::write(chemin, text).expect("fiche d'épreuve");
        }
        racine
    }

    #[test]
    fn les_fiches_traduites_se_rangent_par_langue_sous_la_cle_francaise() {
        let racine = vault_with(&[
            ("lexique/Le-serviteur-d-ʾAvraham.md", FRENCH),
            ("traductions/en/lexique/Le-serviteur-d-ʾAvraham.md", ENGLISH),
            ("traductions/outils/CONSIGNE.md", "# Consigne"),
            ("traductions/fr/lexique/Le-serviteur-d-ʾAvraham.md", FRENCH),
        ]);
        let francaises = read_fiches(&racine).expect("lexique lisible");
        let traduites = read_translated_fiches(&racine).expect("traductions lisibles");
        let _ = std::fs::remove_dir_all(&racine);

        assert_eq!(traduites.keys().collect::<Vec<_>>(), vec!["en"]);
        let cle = francaises.keys().next().expect("une fiche française");
        let anglaise = traduites["en"].get(cle).expect("la même clé");
        assert!(text_of(&anglaise.blocks).contains("ten camels"));
        // Et la fiche française garde sa source, lue chez elle.
        assert!(francaises[cle].source.is_none());
    }

    /// La variante britannique vit à côté de l'anglais, sous son propre
    /// code, et ne porte que les fiches qui en diffèrent : elle sort en
    /// `shemot/en-GB/`, et la liseuse replie fiche par fiche sur `en`.
    #[test]
    fn a_regional_variant_is_read_under_its_own_code() {
        const BRITISH: &str =
            "# The servant of ʾAvraham\n\nHe honoured his master with ten camels.\n";
        let racine = vault_with(&[
            ("lexique/Le-serviteur-d-ʾAvraham.md", FRENCH),
            ("lexique/Avraham.md", FRENCH),
            ("traductions/en/lexique/Le-serviteur-d-ʾAvraham.md", ENGLISH),
            ("traductions/en/lexique/Avraham.md", ENGLISH),
            (
                "traductions/en-GB/lexique/Le-serviteur-d-ʾAvraham.md",
                BRITISH,
            ),
        ]);
        let traduites = read_translated_fiches(&racine).expect("traductions lisibles");
        let _ = std::fs::remove_dir_all(&racine);

        assert_eq!(traduites.keys().collect::<Vec<_>>(), vec!["en", "en-GB"]);
        assert_eq!(traduites["en"].len(), 2);
        // Une seule fiche diffère : la variante n'en porte qu'une.
        assert_eq!(traduites["en-GB"].len(), 1);
        let britannique = traduites["en-GB"].values().next().expect("une fiche");
        assert!(text_of(&britannique.blocks).contains("honoured"));
    }

    #[test]
    fn un_vault_sans_traductions_n_en_rend_aucune() {
        let racine = vault_with(&[("lexique/Avraham.md", FRENCH)]);
        let traduites = read_translated_fiches(&racine).expect("lisible");
        let _ = std::fs::remove_dir_all(&racine);
        assert!(traduites.is_empty());
    }
}

#[cfg(test)]
mod fiches_sans_hebreu {
    use super::read_fiches;

    fn vault_with(files: &[(&str, &str)]) -> std::path::PathBuf {
        let racine = {
            // Un compteur, et non l'horloge seule : macOS rend la microseconde,
            // et deux épreuves lancées en parallèle tombaient sur le même
            // dossier — l'une effaçait celui de l'autre.
            static NEXT: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
            let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            std::env::temp_dir().join(format!("ont-fiches-{}-{n}", std::process::id()))
        };
        let _ = std::fs::remove_dir_all(&racine);
        let lexique = racine.join(crate::config::LEXIQUE);
        std::fs::create_dir_all(&lexique).expect("dossier d'épreuve");
        for (name, text) in files {
            std::fs::write(lexique.join(name), text).expect("fiche d'épreuve");
        }
        racine
    }

    fn read_one(name: &str, source_line: &str) -> super::Fiche {
        let racine = vault_with(&[(
            name,
            &format!("# Porteur\n\n## Le shém\n\nUn porteur.\n\n## Source\n\n{source_line}\n"),
        )]);
        let mut fiches = read_fiches(&racine).expect("lexique lisible");
        let _ = std::fs::remove_dir_all(&racine);
        fiches
            .remove(&crate::inline::slugify(name.trim_end_matches(".md")))
            .expect("la fiche est lue")
    }

    /// *Kefaʾ* : une ligne araméenne, cinq noms grecs, et la prose qui suit.
    #[test]
    fn les_noms_grecs_d_un_porteur_sont_lus_dans_l_ordre() {
        let fiche = read_one(
            "Kefaʾ.md",
            "— · כֵּיפָא\nG4074 · Πέτρος\nG4613 · Σίμων\nG2786 · Κηφᾶς\nG4826 · Συμεών\nG920 · Βαριωνᾶ\n\nLe nom vient du grec · Κηφᾶς.",
        );
        let lus: Vec<(Option<&str>, &str)> = fiche
            .greek
            .iter()
            .map(|g| (g.strong.as_deref(), g.form.as_str()))
            .collect();
        assert_eq!(
            lus,
            [
                (Some("G4074"), "Πέτρος"),
                (Some("G4613"), "Σίμων"),
                (Some("G2786"), "Κηφᾶς"),
                (Some("G4826"), "Συμεών"),
                (Some("G920"), "Βαριωνᾶ"),
            ],
            "l'araméen et la prose ne sont pas des noms grecs"
        );
    }

    /// La ligne `Langue` l'emporte ; sans elle, l'écriture de la Source.
    #[test]
    fn la_langue_d_une_fiche() {
        let cas = [
            ("Avraham.md", "85 · אַבְרָהָם", None),
            ("Barnabas.md", "G921 · Βαρναβᾶς\nG2501 · Ἰωσήφ", Some("grc")),
            ("Lustra.md", "— · Λύστρα", Some("grc")),
            ("Yaʿaqov.md", "3290 · יַעֲקֹב\nG2384 · Ἰακώβ", None),
            ("Kefaʾ.md", "— · כֵּיפָא\nG4074 · Πέτρος", None),
            (
                "Kefaʾ.md",
                "— · כֵּיפָא\nG4074 · Πέτρος\nLangue : araméen",
                Some("arc"),
            ),
            ("Agabos.md", "— · *(aucun témoin hébreu)*", None),
            ("Zucheus.md", "— · ꙁухе", Some("cu")),
            (
                "Yahoʾel.md",
                "— · і҃аоилъ\nUne restitution : יַהוֹאֵל.\nLangue : slavon",
                Some("cu"),
            ),
        ];
        for (nom, source, attendue) in cas {
            assert_eq!(
                read_one(nom, source).language.as_deref(),
                attendue,
                "{nom} : {source}"
            );
        }
    }

    #[test]
    fn a_slavonic_form_is_kept_apart_from_hebrew_and_greek() {
        let zucheus = read_one("Zucheus.md", "— · ꙁухе\nLa copie de Volokolamsk · ꙁухеи");
        let forms: Vec<_> = zucheus
            .source_forms
            .iter()
            .map(|f| f.form.as_str())
            .collect();
        assert_eq!(forms, ["ꙁухе"], "la prose n'est pas une forme");
        assert_eq!(zucheus.source_forms[0].language, "cu");
        assert!(zucheus.source.is_none() && zucheus.greek.is_empty());
        assert!(read_one("Lustra.md", "— · Λύστρα").source_forms.is_empty());
    }

    #[test]
    fn une_langue_hors_liste_arrete_la_lecture() {
        let racine = vault_with(&[(
            "Porteur.md",
            "# Porteur\n\n## Le shém\n\nUn porteur.\n\n## Source\n\n85 · אַבְרָהָם\nLangue : syriaque\n",
        )]);
        let lu = read_fiches(&racine);
        let _ = std::fs::remove_dir_all(&racine);
        let e = lu.expect_err("syriaque n'est pas dans la liste");
        assert!(e.contains("syriaque"), "{e}");
    }

    /// *qāhāl* : le nom et le verbe, dans les deux filtres (#1064).
    #[test]
    fn mot_et_verbe_est_une_nature() {
        let f = read_one("porteur.md", "6951 + 6950 · קָהָל\nNature : mot et verbe");
        assert_eq!(f.nature.as_deref(), Some("mot et verbe"));
        assert_eq!(
            read_one("porteur.md", "6951 · קָהָל\nNature : mot").nature,
            None
        );
    }

    /// *Kənaʿan* est un homme, un peuple et un pays (#1109).
    #[test]
    fn un_shem_dit_tout_ce_qu_il_designe() {
        let f = read_one(
            "Kenaʿan.md",
            "3667 a · כְּנָעַן\nNature : personne · peuple · lieu",
        );
        assert_eq!(f.shem_natures, ["personne", "peuple", "lieu"]);
        assert_eq!(f.nature, None, "un Shem n'est ni un verbe ni un mot");
        assert_eq!(
            read_one("Semeur.md", "—\nNature : figure").shem_natures,
            ["figure"]
        );
        assert!(read_one("Kenaʿan.md", "3667 a · כְּנָעַן")
            .shem_natures
            .is_empty());
    }

    #[test]
    fn un_mot_hebreu_porte_son_theme() {
        let f = read_one("ʾozen.md", "241 · אֹזֶן\nNature : mot\nThème : corps");
        assert_eq!(f.theme.as_deref(), Some("corps"));
    }

    /// `YHWH.md` porte une majuscule, `ʾelohim.md` non : les deux sont des noms
    /// de YHWH, et partent au glossaire (#1109).
    #[test]
    fn un_nom_divin_l_est_quelle_que_soit_sa_casse() {
        for nom in ["YHWH.md", "ʾelohim.md"] {
            let f = read_one(nom, "3068 · יהוה\nNature : nom divin");
            assert_eq!(f.nature.as_deref(), Some("nom divin"), "{nom}");
        }
        let shem = read_one("ʾEhyeh.md", "1961 · אֶהְיֶה\nNature : nom divin");
        assert_eq!(shem.shem_natures, ["nom divin"]);
        // `Sheʾol.md` : une majuscule, et un mot.
        let word = read_one("Sheʾol.md", "7585 · שְׁאוֹל\nNature : mot");
        assert_eq!((word.nature, word.shem_natures.len()), (None, 0));
    }

    #[test]
    fn une_nature_de_shem_hors_liste_arrete_la_lecture() {
        let racine = vault_with(&[(
            "Porteur.md",
            "# Porteur\n\n## Le shém\n\nUn porteur.\n\n## Source\n\n85 · אַבְרָהָם\nNature : personne · ville\n",
        )]);
        let lu = read_fiches(&racine);
        let _ = std::fs::remove_dir_all(&racine);
        let e = lu.expect_err("ville n'est pas dans la liste");
        assert!(e.contains("Porteur") && e.contains("ville"), "{e}");
    }

    #[test]
    fn un_porteur_sans_nom_grec_n_en_porte_aucun() {
        assert!(read_one("Agabos.md", "— · *(aucun témoin hébreu)*")
            .greek
            .is_empty());
        assert!(read_one("Avraham.md", "85 · אַבְרָהָם").greek.is_empty());
        let lustra = read_one("Lustra.md", "— · Λύστρα");
        assert_eq!(lustra.greek.len(), 1);
        assert_eq!(lustra.greek[0].strong, None);
    }

    #[test]
    fn aucun_temoin_hebreu_est_accepte() {
        let fiche = read_one("Agabos.md", "— · *(aucun témoin hébreu)*");
        assert_eq!(fiche.source, None);
        assert!(fiche.names_a_bearer);
        assert!(
            !format!("{:?}", fiche.blocs).contains("témoin"),
            "la Source ne sort pas en prose"
        );
        assert!(
            format!("{:?}", fiche.blocs).contains("Un porteur"),
            "la prose reste"
        );
    }

    #[test]
    fn le_texte_ne_donne_pas_son_nom_est_accepte() {
        let fiche = read_one(
            "La-femme-de-Noach.md",
            "— · *(le texte ne donne pas son nom)*",
        );
        assert_eq!(fiche.source, None);
        assert!(fiche.names_a_bearer);
        assert!(
            !format!("{:?}", fiche.blocs).contains("son nom"),
            "la Source ne sort pas en prose"
        );
        assert!(
            format!("{:?}", fiche.blocs).contains("Un porteur"),
            "la prose reste"
        );
    }

    /// **Deux fiches, une clé : refusé, et les deux sont nommées.** Sur
    /// APFS les deux fichiers ne peuvent pas coexister ; l'épreuve oppose donc
    /// deux noms que seule l'apostrophe distingue, qui tombent sur la même clé
    /// par le même chemin.
    #[test]
    fn deux_fiches_a_la_meme_cle_arretent_le_build() {
        let racine = vault_with(&[
            ("Kenaan.md", "# Kenaan\n\nUn pays.\n"),
            ("Kena'an.md", "# Kena'an\n\nLe même pays.\n"),
            ("Avraham.md", "# Avraham\n\nUn porteur.\n"),
        ]);
        let lu = read_fiches(&racine);
        let _ = std::fs::remove_dir_all(&racine);
        let erreur = lu.expect_err("deux fiches à la même clé");
        assert!(
            erreur.contains("kenaan — Kena'an.md, Kenaan.md"),
            "les deux fiches sont nommées : {erreur}"
        );
        assert!(!erreur.contains("Avraham"), "{erreur}");
    }
}

#[cfg(test)]
mod especes_de_fiches {
    use super::{names_a_bearer, slug_collisions};

    /// La casse, que le système de fichiers du Mac confond, se refuse aussi.
    #[test]
    fn la_casse_seule_fait_une_collision() {
        let collisions = slug_collisions([
            ("Malkah.md".to_string(), "malkah".to_string()),
            ("malkah.md".to_string(), "malkah".to_string()),
            ("Avraham.md".to_string(), "avraham".to_string()),
        ]);
        assert_eq!(collisions, ["malkah — Malkah.md, malkah.md"]);
    }

    #[test]
    fn un_nom_porte_sa_majuscule_un_mot_n_en_porte_pas() {
        assert!(names_a_bearer("Avraham"));
        assert!(names_a_bearer("ʾEliʿezer"));
        assert!(names_a_bearer("La-femme-de-Noaḥ"));
        assert!(names_a_bearer("ha-Qots"), "même derrière l'article");
        assert!(!names_a_bearer("naḥash"));
        assert!(!names_a_bearer("ʾet-avec"));
    }
}

#[cfg(test)]
mod formes_de_fiche {
    use super::formes_et_refus;

    /// **Sur une fixture, pas sur le vault.** Le vault a ses `## Formes` sur une
    /// branche, pas sur `main` : une épreuve qui lirait `lexique/` mesurerait
    /// l'état d'un dépôt voisin, et rougirait ou verdirait selon la branche
    /// qu'on a sous la main. Ce qui se mesure ici est le **lecteur**.
    #[test]
    fn la_section_formes_se_lit_jusqu_au_titre_suivant() {
        let fiche = "\
# amar

Le verbe de la parole.

## Formes

vayomer · vayomru · vaʾomar · amarti

## Ailleurs

Ce paragraphe n'est pas une forme.
";
        assert_eq!(
            formes_et_refus(fiche).0,
            ["vayomer", "vayomru", "vaʾomar", "amarti"]
        );
    }

    /// Une fiche sans section n'en déclare aucune — et n'échoue pas.
    #[test]
    fn une_fiche_sans_section_ne_declare_rien() {
        assert!(formes_et_refus("# chesed\n\nLa bonté fidèle.\n")
            .0
            .is_empty());
    }

    /// **Le point médian seul sépare.** Une forme peut contenir un tiret ou une
    /// espace — `mot tamut` en est une — et découper autrement les couperait.
    #[test]
    fn le_point_median_seul_separe() {
        assert_eq!(
            formes_et_refus("## Formes\n\nmot tamut · ha-adam\n").0,
            ["mot tamut", "ha-adam"]
        );
    }

    /// La section peut tenir sur plusieurs lignes : le vault en écrit de
    /// longues, et rien n'oblige à les tenir sur une seule.
    #[test]
    fn plusieurs_lignes_se_cumulent() {
        assert_eq!(
            formes_et_refus("## Formes\n\nun · deux\n\ntrois\n").0,
            ["un", "deux", "trois"]
        );
    }

    /// **Rien n'est slugifié ici.** L'appelant emploie `inline::slugify`, la
    /// même fonction que tout le pipeline. Normaliser dans ce lecteur-ci
    /// rouvrirait le défaut des demi-anneaux savants par la porte d'à côté :
    /// `vayaʿas` et `vayaas` cesseraient de se rejoindre.
    #[test]
    fn les_formes_sortent_telles_qu_ecrites() {
        assert_eq!(formes_et_refus("## Formes\n\nvayaʿas\n").0, ["vayaʿas"]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Un titre dans la graphie du 21 décembre se rattache à son dossier ASCII.
    #[test]
    fn un_titre_reforme_garde_son_livre() {
        for (title, id) in [
            ("Bə-řéʾshīth", "bereshit"),
            ("Wa-yiqřāʾ", "vayiqra"),
            ("Bə-midbař", "bemidbar"),
            ("Ḥănōkh", "hanokh"),
            ("ʾÉl ha-Qōřintiyyīm ʾĀlèf", "el-ha-qorintiyim-alef"),
        ] {
            assert_eq!(
                super::forme_reduite(&slugify(title)),
                super::forme_reduite(id)
            );
        }
    }

    fn reference(texte: &str) -> Reference {
        read_reference(texte, &HashSet::new())
    }

    #[test]
    fn une_forme_citee_devient_un_intraduisible() {
        let r = reference("## 2.5 Les intraduisibles\n\n- `**chesed**` — la loyauté d'alliance\n");
        assert_eq!(r.glossary.len(), 1);
        assert_eq!(r.glossary[0].lemma, "chesed");
        assert!(r.glossary[0].tagged);
        assert!(r.glossary[0].tagging_note.is_some());
    }

    #[test]
    fn du_gras_de_prose_ne_cree_pas_de_lemme() {
        // Le piège : `**…**` sert aussi à insister dans le document de
        // référence. Sans les accents graves, ce ne sont pas des formes.
        let r =
            reference("## 2.5 Les intraduisibles\n\n- ceci est **important** mais pas un terme\n");
        assert!(r.glossary.is_empty());
    }

    #[test]
    fn les_formes_derivees_pointent_vers_leur_lemme() {
        // La règle de déduction du §2.5 rendue exécutable.
        let r = reference("## 2.5 Les intraduisibles\n\n- `**ish**` / `**anashim**` — l'Être\n");
        assert_eq!(r.form_index.get("anashim"), Some(&"ish".to_string()));
        assert!(
            !r.form_index.contains_key("ish"),
            "un lemme ne pointe pas vers lui-même"
        );
    }

    #[test]
    fn le_premier_emploi_se_lit() {
        let r = reference(
            "## 2.5 Les intraduisibles\n\n- `**emunah**` — premier emploi en *Bereshit* 15:6\n",
        );
        assert_eq!(r.glossary[0].first_use.as_deref(), Some("Bereshit 15:6"));
    }

    #[test]
    fn une_table_du_paragraphe_3_donne_hebreu_et_rendu() {
        let r = reference(
            "## 3.1 Terminologie\n\n\
             | Terme | Translittération | Traduction ONT | Champ |\n\
             |---|---|---|---|\n\
             | בָּרָא | *bara* | orchestrer | mettre en ordre |\n",
        );
        let e = &r.glossary[0];
        assert_eq!(e.lemma, "bara");
        assert_eq!(e.rendering.as_deref(), Some("orchestrer"));
        assert!(
            !e.tagged,
            "le vocabulaire fixé n'est pas balisé dans le texte"
        );
        assert!(e.definition.is_some());
    }

    #[test]
    fn l_en_tete_d_une_table_n_est_pas_un_terme() {
        // Elle se reconnaît à l'absence d'hébreu dans sa première cellule —
        // pas à sa position, qui varie.
        let r = reference(
            "## 3.1 Terminologie\n\n| Terme | Translittération |\n|---|---|\n| בָּרָא | *bara* |\n",
        );
        assert_eq!(r.glossary.len(), 1);
    }

    #[test]
    fn le_paragraphe_2_5_a_la_preseance_sur_le_3() {
        // Un terme balisé **et** défini garde son statut d'intraduisible, et
        // gagne la définition du §3.
        let r = reference(
            "## 2.5 Les intraduisibles\n\n- `**chesed**` — la loyauté\n\n\
             ## 3.1 Terminologie\n\n| T | Tr | ONT | Champ |\n|---|---|---|---|\n\
             | חֶסֶד | *chesed* | fidélité | la loyauté d'alliance |\n",
        );
        assert_eq!(r.glossary.len(), 1, "une seule fiche, pas deux");
        let e = &r.glossary[0];
        assert!(e.tagged);
        assert_eq!(e.rendering.as_deref(), Some("fidélité"));
        assert_eq!(e.source_section.as_deref(), Some("2.5 + 3.1"));
    }

    /// **Toute entrée du document de référence porte sa section** (#967).
    ///
    /// Le filtre « Vocabulaire fixé » des trois liseuses s'y fie : non balisé
    /// **et** porté par une section. Les fiches de mots courants partent sans
    /// section, et c'est ce qui les en tient dehors. Une entrée du §2.5 ou du
    /// §3 qui la perdrait quitterait le filtre sans un bruit.
    #[test]
    fn toute_entree_du_document_de_reference_porte_sa_section() {
        let r = reference(
            "## 2.5 Les intraduisibles\n\n- `**chesed**` — la loyauté\n- `**ruach**` — le souffle\n\n\
             ## 3.1 Terminologie\n\n| T | Tr | ONT | Champ |\n|---|---|---|---|\n\
             | חֶסֶד | *chesed* | fidélité | la loyauté d'alliance |\n\
             | בָּרָא | *bara* | orchestrer | mettre en ordre |\n\n\
             ## 3.3 Autres\n\n| T | Tr | ONT | Champ |\n|---|---|---|---|\n\
             | אָמַר | *amar* | formuler | dire |\n",
        );
        assert_eq!(r.glossary.len(), 4);
        for e in &r.glossary {
            assert!(
                e.source_section.is_some(),
                "`{}` a perdu sa section",
                e.lemma
            );
        }
    }

    #[test]
    fn une_ligne_a_plusieurs_termes_se_dedouble() {
        let r = reference(
            "## 3.2 Terminologie\n\n| T | Tr | ONT | Champ |\n|---|---|---|---|\n\
             | עָרְלָה / עָרֵל | *orlah* / *arel* | a / b | c |\n",
        );
        let lemmes: Vec<_> = r.glossary.iter().map(|e| e.lemma.as_str()).collect();
        assert_eq!(lemmes, ["arel", "orlah"], "triés par lemme");
    }

    #[test]
    fn le_glossaire_sort_trie() {
        let r = reference("## 2.5 Les intraduisibles\n\n- `**zayin**` — z\n- `**aleph**` — a\n");
        let lemmes: Vec<_> = r.glossary.iter().map(|e| e.lemma.as_str()).collect();
        assert_eq!(lemmes, ["aleph", "zayin"]);
    }
}

#[cfg(test)]
mod fiches {
    use super::{bloc_de_fiche, titre_de_fiche, titre_lisible};

    use crate::schema::Inline;

    /// Une citation repliée sur deux lignes est une seule phrase : pas de
    /// coupure forcée, et le surlignage qui chevauche la ligne se referme.
    #[test]
    fn une_citation_de_fiche_se_lit_comme_une_phrase() {
        let bloc = super::bloc_de_fiche(
            "> Une phrase qui se replie à la largeur de l'éditeur et ==dont le surlignage\n> passe la ligne== — puis se poursuit.",
        );
        let Some(Block::Quote { nodes }) = bloc else {
            panic!("une citation attendue, reçu {bloc:?}");
        };
        assert!(
            !nodes.iter().any(|n| matches!(n, Inline::Break)),
            "{nodes:?}"
        );
        let texte = format!("{nodes:?}");
        assert!(
            !texte.contains("=="),
            "le surlignage reste en toutes lettres : {texte}"
        );
    }

    /// Un tableau de fiche est un tableau, pas un paragraphe de barres.
    #[test]
    fn un_tableau_de_fiche_est_un_tableau() {
        let bloc = super::bloc_de_fiche(
            "| mot | ce qu'il désigne |\n|---|---|\n| *basar* | la chair |\n| *nefesh* | le souffle |",
        );
        let Some(Block::Table { headers, rows }) = bloc else {
            panic!("un tableau attendu, reçu {bloc:?}");
        };
        assert_eq!(headers.len(), 2);
        assert_eq!(rows.len(), 2);
    }

    /// Les puces d'une fiche sont une liste, et une puce repliée reste une puce.
    #[test]
    fn the_bullets_of_a_card_are_a_list() {
        let blocks = super::blocs_de_prose(
            "On le dit ainsi :\n- *ř* : roulé du bout de la langue,\n  jamais de la gorge.\n- *ou* : comme dans « loup ».",
        );
        let [Block::Para { .. }, Block::List { ordered, items }] = blocks.as_slice() else {
            panic!("un paragraphe puis une liste attendus, reçu {blocks:?}");
        };
        assert!(!ordered);
        assert_eq!(items.len(), 2);
        assert!(!items[0].iter().any(|n| matches!(n, Inline::Break)));
    }

    /// Les sections de jointure ne s'affichent pas ; la rubrique des sources,
    /// et ce qui les suit, si.
    #[test]
    fn a_reader_does_not_see_the_machine_sections() {
        let seen = super::without_machine_sections(
            "# ruaḥ\n\nLe souffle.\n\n## D'où nous le savons\n\n- Khan.\n\n## Formes\n\nruḥot\n\n## Source\n\n7307 · רוּחַ\n\nNote.\n\n## Voir aussi\n\nLe vent.",
        );
        assert!(seen.contains("D'où nous le savons") && seen.contains("Le vent."));
        assert!(!seen.contains("ruḥot") && !seen.contains("7307") && !seen.contains("Note."));
    }

    /// Un nombre en tête de ligne au milieu d'une phrase n'ouvre pas une liste.
    #[test]
    fn a_wrapped_year_does_not_open_a_list() {
        let blocks = super::blocs_de_prose("Le codex fut copié en l'an\n1008. Il est à Leningrad.");
        assert!(
            matches!(blocks.as_slice(), [Block::Para { .. }]),
            "{blocks:?}"
        );
    }

    /// Des barres sans ligne de séparation restent du texte.
    #[test]
    fn des_barres_sans_separation_restent_un_paragraphe() {
        let bloc = super::bloc_de_fiche("| ceci | n'est pas un tableau |");
        assert!(matches!(bloc, Some(Block::Para { .. })), "{bloc:?}");
    }

    /// Un `---` seul est un filet, pas trois tirets affichés.
    #[test]
    fn un_filet_de_fiche_est_un_filet() {
        assert!(matches!(super::bloc_de_fiche("---"), Some(Block::Rule)));
    }

    /// Le repli rend lisible un nom composé, sans toucher aux tirets d'un nom.
    #[test]
    fn un_nom_de_fichier_compose_se_lit() {
        assert_eq!(
            titre_lisible("Lamekh-fils-de-Metoushael"),
            "Lamekh, fils de Metoushael"
        );
        assert_eq!(titre_lisible("Yeshuaʿ-de-Natsrat"), "Yeshuaʿ de Natsrat");
        assert_eq!(
            titre_lisible("Yaʿaqov-frère-de-Yeshuaʿ"),
            "Yaʿaqov, frère de Yeshuaʿ"
        );
        assert_eq!(
            titre_lisible("Ḥanokh-qui-marche-avec-ʾElohim"),
            "Ḥanokh, qui marche avec ʾElohim"
        );
        assert_eq!(titre_lisible("Bat-Shevaʿ"), "Bat-Shevaʿ");
        assert_eq!(titre_lisible("Tuval-Qayin"), "Tuval-Qayin");
        assert_eq!(
            titre_lisible("Miryam-fille-de-Bat-Shevaʿ"),
            "Miryam, fille de Bat-Shevaʿ"
        );
        assert_eq!(titre_lisible("Natan-le-naviʾ"), "Natan, le naviʾ");
        assert_eq!(
            titre_lisible("Dareyawesh-melekh-de-Paras"),
            "Dareyawesh, melekh de Paras"
        );
        assert_eq!(titre_lisible("Malki-tsedeq"), "Malki-tsedeq");
    }

    /// Le titre lisible de la fiche l'emporte sur le nom de son fichier.
    #[test]
    fn le_titre_de_la_fiche_vient_de_son_titre_de_niveau_un() {
        assert_eq!(
            titre_de_fiche("# Lamekh, fils de Metoushaʾël\n\n## Prononciation").as_deref(),
            Some("Lamekh, fils de Metoushaʾël")
        );
        assert_eq!(titre_de_fiche("## Prononciation\n\ndu texte"), None);
        assert_eq!(titre_de_fiche("#Sans espace"), None);
        for (source, affiche) in [
            (
                "# Le roi que **YHWH** appelle son fils",
                "Le roi que YHWH appelle son fils",
            ),
            ("# Le serviteur de **YHWH**", "Le serviteur de YHWH"),
            (
                "# *Lamekh*, fils de Metoushaʾël",
                "Lamekh, fils de Metoushaʾël",
            ),
        ] {
            assert_eq!(titre_de_fiche(source).as_deref(), Some(affiche));
        }
    }
    use crate::schema::Block;

    fn titre(bloc: &Option<Block>) -> Option<(u8, String)> {
        match bloc {
            Some(Block::Heading { level, nodes }) => Some((
                *level,
                crate::inline::plain_text(nodes, crate::inline::PlainOptions::default()),
            )),
            _ => None,
        }
    }

    /// **Une citation en retrait reste une citation** (16/12/26). Le `>` du
    /// vault sortait en paragraphe ordinaire, chevron compris, et le site
    /// l'affichait tel quel — 35 paragraphes du lexique, relevés par le Vault
    /// et le site. Le texte cité garde ses guillemets, et perd son chevron.
    #[test]
    fn une_citation_en_retrait_devient_un_bloc_de_citation() {
        let bloc = bloc_de_fiche("> « *Le texte cité* », dit-il.\n> Et la suite.");
        let Some(Block::Quote { nodes }) = bloc else {
            panic!("pas une citation : {bloc:?}");
        };
        let texte = crate::inline::plain_text(&nodes, crate::inline::PlainOptions::default());
        assert!(!texte.contains('>'), "le chevron est resté : {texte}");
        assert!(texte.starts_with("« Le texte cité »"), "{texte}");
        assert!(texte.contains("Et la suite."), "{texte}");
    }

    /// Un paragraphe dont **une seule** ligne commence par `>` n'est pas une
    /// citation : la prose qui en contient un reste de la prose.
    #[test]
    fn un_chevron_dans_la_prose_ne_fait_pas_une_citation() {
        assert!(matches!(
            bloc_de_fiche("Du texte.\n> une ligne"),
            Some(Block::Para { .. })
        ));
    }

    /// **Les titres portent la structure d'une fiche.**
    ///
    /// Une fiche porte trois mouvements — la racine, le porteur, les renvois —
    /// et sans titres ils arrivent collés en un seul flot. Le « Voir aussi »
    /// surtout devient une liste de renvois qui suit la prose sans rien pour
    /// l'annoncer.
    #[test]
    fn un_titre_de_niveau_deux_est_gardé() {
        assert_eq!(
            titre(&bloc_de_fiche("## Voir aussi")),
            Some((2, "Voir aussi".to_string()))
        );
        assert_eq!(
            titre(&bloc_de_fiche("### Le porteur")),
            Some((3, "Le porteur".to_string()))
        );
    }

    /// **Le niveau 1 reste écarté**, et ce n'est pas un oubli : c'est le titre
    /// de la fiche, donc le lemme, que la liseuse affiche déjà en tête.
    #[test]
    fn le_niveau_un_ne_redit_pas_le_lemme() {
        assert!(bloc_de_fiche("# Avraham").is_none());
    }

    /// `##Titre` sans espace n'est pas un titre Markdown.
    #[test]
    fn des_dièses_collés_ne_font_pas_un_titre() {
        assert!(matches!(
            bloc_de_fiche("##pas-un-titre"),
            Some(Block::Para { .. })
        ));
    }

    /// Un titre vide ne laisse pas une ligne creuse dans la fiche.
    #[test]
    fn un_titre_sans_texte_disparaît() {
        assert!(bloc_de_fiche("## ").is_none());
    }

    /// Et le corps reste du corps, niveau 3 compris — c'est ce qui fait vivre
    /// l'hébreu dans les fiches.
    #[test]
    fn la_prose_garde_ses_nœuds() {
        let bloc = bloc_de_fiche("La racine (*chanakh* / חָנַךְ) dit l'inauguration.");
        let Some(Block::Para { nodes }) = bloc else {
            panic!("un paragraphe devait rester un paragraphe");
        };
        assert!(
            nodes
                .iter()
                .any(|n| matches!(n, crate::schema::Inline::Translit { .. })),
            "le niveau 3 s'est perdu : {nodes:?}",
        );
    }
}

#[cfg(test)]
mod la_prose_n_est_pas_une_forme {
    use super::*;

    /// **Les trois proses réellement trouvées**, relevées par la session du
    /// vault le 28 septembre 2026 dans `YHWH.md`, `min-preposition.md` et
    /// `bein.md`.
    ///
    /// Elles sont ici telles qu'elles étaient écrites : une épreuve qui
    /// inventerait ses cas ne garantirait rien de ce qui est arrivé.
    #[test]
    fn les_trois_proses_trouvees_sont_refusees() {
        let fiche = "## Formes\n\
                     Le témoin porte 820 emplois préfixés — be-, le-, mi-.\n\
                     Les formes assimilées — mikol, mimei — perdent le noun.\n\
                     Le bet perd son dagesh après un mot ouvert\n";
        let (formes, refus) = formes_et_refus(fiche);
        assert!(
            formes.is_empty(),
            "de la prose est entrée dans les formes : {formes:?}"
        );
        assert_eq!(
            refus.len(),
            3,
            "trois lignes de prose, trois refus : {refus:?}"
        );
    }

    /// **Et les vraies formes passent** — dont celle qui piège un critère au
    /// compteur de mots.
    ///
    /// Dont les trois formes composées que le premier seuil — calibré sur le
    /// corpus publié — avait écartées à tort : elles font 33 et 34 signes,
    /// pour quatre mots.
    #[test]
    fn les_vraies_formes_passent_meme_a_quatre_mots() {
        let fiche = "## Formes\n\
                     basar ʾechad · kohen gadol · lo tahor\n\
                     L'Être façonné du sol\n\
                     vayehi hachemesh baʾah vaʿallatah\n\
                     ben-shemonim shanah veshesh shanim\n\
                     venichreta hanefesh hahi meʿammeha\n";
        let (formes, refus) = formes_et_refus(fiche);
        assert!(
            refus.is_empty(),
            "une vraie forme a été refusée : {refus:?}"
        );
        assert_eq!(formes.len(), 7, "{formes:?}");
        assert!(formes.contains(&"L'Être façonné du sol".to_string()));
    }

    /// **La garde rougit contre le code d'avant** — exigence du dépôt.
    ///
    /// Avant, `formes_declarees` prenait toute ligne non vide. On le rejoue
    /// ici à l'identique : si cette épreuve cessait de montrer neuf entrées
    /// là où la garde n'en laisse aucune, c'est que le défaut aurait changé
    /// de forme et que la garde mesurerait autre chose.
    #[test]
    fn le_parseur_d_avant_ingerait_bien_la_prose() {
        let fiche = "## Formes\n\
                     Le témoin porte 820 emplois préfixés — be-, le-, mi-.\n";
        let avant: Vec<String> = fiche
            .lines()
            .skip(1)
            .flat_map(|l| l.split('·').map(str::trim).filter(|f| !f.is_empty()))
            .map(str::to_string)
            .collect();
        assert_eq!(avant.len(), 1, "le code d'avant prenait la ligne entière");
        assert!(
            formes_et_refus(fiche).0.is_empty(),
            "la garde ne rattrape pas ce que le code d'avant laissait passer"
        );
    }

    /// Un chiffre suffit, même dans une ligne courte : aucune des 261 formes
    /// publiées n'en porte.
    #[test]
    fn un_chiffre_disqualifie() {
        // Et la longueur ne disqualifie pas : 34 signes, quatre mots.
        assert!(!ne_peut_pas_etre_une_forme(
            "ben-shemonim shanah veshesh shanim"
        ));
        assert!(ne_peut_pas_etre_une_forme("820 emplois"));
        assert!(!ne_peut_pas_etre_une_forme("shalom"));
    }
}

#[cfg(test)]
mod noms_de_livres {
    use super::{read_book_names, Section};
    use std::collections::HashSet;

    /// Une ligne écrite dans la nouvelle graphie (consonnes géminées
    /// redoublées) se rattache au livre dont le dossier garde l'ancienne.
    #[test]
    fn la_gemination_ne_separe_pas_une_ligne_de_son_livre() {
        let section = Section {
            number: Some("2.6".into()),
            lines: vec![
                "| Français | ONT | Hébreu |".into(),
                "|---|---|---|".into(),
                "| 2 Corinthiens | *ʾEl ha-Qorintiyyim Bet* | אֶל הַקּוֹרִינְתִּיִּים ב׳ |".into(),
            ],
        };
        let ids: HashSet<String> = ["el-ha-qorintiyim-bet".to_string()].into();
        let noms = read_book_names(&section, &ids);
        let nom = noms
            .get("el-ha-qorintiyim-bet")
            .expect("la ligne doit se rattacher au livre");
        assert_eq!(nom.french, "2 Corinthiens");
    }

    /// Deux livres qui ne diffèrent que par une gémination ne se volent pas
    /// leur ligne : sans rattachement unique, la ligne ne se rattache pas.
    #[test]
    fn une_forme_reduite_ambigue_ne_rattache_rien() {
        let section = Section {
            number: Some("2.6".into()),
            lines: vec![
                "| Français | ONT | Hébreu |".into(),
                "|---|---|---|".into(),
                "| Exemple | *Abbabb* | אבב |".into(),
            ],
        };
        // « abbab » et « ababb » se réduisent tous deux à « abab » : la ligne
        // « Abbabb » n'a pas de livre unique, elle ne se rattache à aucun.
        let ambigus: HashSet<String> = ["abbab".to_string(), "ababb".to_string()].into();
        assert!(read_book_names(&section, &ambigus).is_empty());
        // Et l'exact gagne toujours.
        let exact: HashSet<String> = ["abbabb".to_string(), "abab".to_string()].into();
        assert!(read_book_names(&section, &exact).contains_key("abbabb"));
    }
}
