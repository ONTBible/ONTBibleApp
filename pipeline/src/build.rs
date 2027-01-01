//! Le build — le vault devient des données consommables par une liseuse.
//!
//! ```text
//! dist/corpus.json        l'arborescence de navigation, les 70 slots
//! dist/books/<id>.json    le contenu complet d'un livre
//! dist/glossary.json      le lexique des intraduisibles
//! dist/shemot.json        les fiches des noms propres
//! dist/shemot/index.json  les mêmes, sans leur corps
//! dist/shemot/<part>.json leurs corps, une part par lettre
//! dist/shemot/<langue>/   les fiches traduites : titres (index.json), corps (<part>.json)
//! dist/occurrences.json   lemme → toutes ses occurrences
//! dist/search.json        l'index de recherche
//! dist/daily.json         le vivier du verset du jour
//! dist/manifest.json      les empreintes et les chiffres
//! dist/report.md          l'état du corpus et les anomalies repérées
//! ```
//!
//! Rien ici n'est propre à une plateforme : la sortie est du JSON que Swift,
//! Kotlin et Rust lisent aussi bien. Le choix du socle de l'app ne change pas
//! une ligne de ce fichier.

use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::fs;
use std::path::Path;

use serde::Serialize;

use crate::chapter::{parse_chapter, ChapterSource};
use crate::chuqqot;
use crate::config::{
    arbres, corpus_labels, corpus_root, display_name, dossier_d_arbre, glose, groupe, out, section,
    vault, verifier_les_noms_d_arbre, DeclaredSection, HUQQOT, REFERENCE, SKELETON,
};
use crate::controles;
use crate::emissions;
use crate::inline::{collect_shemot, collect_terms, plain_text, tidy, FoundTerm, PlainOptions};
use crate::inline::{declarer_les_livres, Systeme};
use crate::niveau_trois;
use crate::reference::{read_fiches, read_reference, BookName, Fiche, Reference};
use crate::renvois;
use crate::schema::{
    Block, Book, BookOutline, BuildStats, Chapter, ChapterKind, ChuqqotFile, Corpus, CorpusFile,
    CorpusOutline, DailyFile, DailyVerse, GlossaryEntry, GlossaryFile, Group, Inline, Manifest,
    Mode, ModeOutline, Occurrence, OccurrencesFile, PrononciationFile, SearchFile, SearchRecord,
    ShemEntry, ShemotFile, Status, Stub, TermLevel,
};
use crate::search::index_chapter;
use crate::shem_parts;
use crate::vault::{read_tree, VaultBook};

#[derive(Debug, Clone)]
pub struct Issue {
    pub file: String,
    pub line: usize,
    pub message: String,
}

/// Une forme balisée dans le texte qu'aucune entrée du glossaire ne couvre.
#[derive(Debug, Clone)]
struct Unknown {
    count: u32,
    /// La forme exacte, casse comprise.
    form: String,
    /// Où on l'a vue la première fois — `bereshit-18:24`.
    where_: String,
    sample: String,
}

/// Cherche le lemme connu dont la forme inconnue pourrait dériver.
///
/// Purement **indicatif** : c'est une piste pour l'auteur, pas un verdict. Le
/// critère est le préfixe, ce qui attrape les pluriels et les construits —
/// `tsadiqim` → `tsadiq`, `shaliachim` → `shaliach` — sans prétendre
/// comprendre la morphologie hébraïque.
fn guess_lemma<'a>(form: &str, known: impl Iterator<Item = &'a str>) -> Option<String> {
    let mut best: Option<&str> = None;
    for lemma in known {
        if lemma.len() < 4 || !form.starts_with(lemma) || form == lemma {
            continue;
        }
        if best.is_none_or(|b| lemma.len() > b.len()) {
            best = Some(lemma);
        }
    }
    best.map(str::to_string)
}

/// Un fragment de texte d'une unité, avec son numéro de verset s'il en a un.
struct TextUnit<'a> {
    verse: Option<u32>,
    nodes: &'a [Inline],
}

/// Parcourt tous les fragments de texte d'une unité.
fn text_units(chapter: &Chapter) -> Vec<TextUnit<'_>> {
    fn walk<'a>(blocks: &'a [Block], into: &mut Vec<TextUnit<'a>>) {
        for block in blocks {
            match block {
                Block::Verses { verses } => {
                    for v in verses {
                        into.push(TextUnit {
                            verse: Some(v.n),
                            nodes: &v.nodes,
                        });
                    }
                }
                Block::Para { nodes } | Block::Heading { nodes, .. } | Block::Quote { nodes } => {
                    into.push(TextUnit { verse: None, nodes })
                }
                Block::List { items, .. } => {
                    for item in items {
                        into.push(TextUnit {
                            verse: None,
                            nodes: item,
                        });
                    }
                }
                Block::Table { headers, rows } => {
                    for cell in headers {
                        into.push(TextUnit {
                            verse: None,
                            nodes: cell,
                        });
                    }
                    for row in rows {
                        for cell in row {
                            into.push(TextUnit {
                                verse: None,
                                nodes: cell,
                            });
                        }
                    }
                }
                Block::Rule => {}
            }
        }
    }

    let mut out = Vec::new();
    walk(&chapter.blocks, &mut out);
    if let Some(footer) = &chapter.footer {
        walk(&footer.notes, &mut out);
    }
    out
}

/// Un extrait de contexte centré sur la forme rencontrée.
///
/// `from` permet de viser la Nᵉ occurrence : un même verset porte souvent
/// plusieurs fois le même terme — trois `chesed` en *Bereshit* 19:19 — et trois
/// extraits identiques ne renseigneraient sur rien.
///
/// Tout se compte en **caractères** et non en octets : une fenêtre de cent
/// cinquante octets couperait au milieu d'un mot hébreu, où chaque lettre en
/// pèse deux, et rendrait de l'UTF-8 invalide.
fn make_snippet(plain: &str, form: &str, width: usize, from: usize) -> String {
    let chars: Vec<char> = plain.chars().collect();
    let forme: Vec<char> = form.chars().collect();

    let Some(at) = index_of_form(&chars, &forme, from) else {
        return chars
            .iter()
            .take(width)
            .collect::<String>()
            .trim()
            .to_string();
    };

    let half = width.saturating_sub(forme.len()) / 2;
    let start = at.saturating_sub(half);
    let end = (at + forme.len() + half).min(chars.len());

    let corps: String = chars[start..end].iter().collect();
    format!(
        "{}{}{}",
        if start > 0 { "…" } else { "" },
        corps.trim(),
        if end < chars.len() { "…" } else { "" }
    )
}

/// La position d'une forme, en caractères — **le mot entier d'abord**.
///
/// Depuis que le nom de Dieu prend sa majuscule dans les noms qui le portent,
/// `ʾÉl` se lit aussi à l'intérieur de `MīkhāʾÉl`, et l'extrait du premier se
/// calait sur le second. À défaut de mot entier, la première rencontre : une
/// forme collée à un préfixe doit garder son extrait.
fn index_of_form(haystack: &[char], needle: &[char], from: usize) -> Option<usize> {
    if needle.is_empty() || needle.len() > haystack.len() {
        return None;
    }
    let found = |i: &usize| haystack[*i..].starts_with(needle);
    let in_word = |c: Option<&char>| c.is_some_and(|c| c.is_alphanumeric());
    let whole = |i: &usize| {
        let before = i.checked_sub(1).and_then(|p| haystack.get(p));
        !in_word(before) && !in_word(haystack.get(i + needle.len()))
    };
    let last = haystack.len() - needle.len();
    (from..=last)
        .find(|i| found(i) && whole(i))
        .or_else(|| (from..=last).find(found))
}

struct ReadChapters {
    chapters: Vec<Chapter>,
    issues: Vec<Issue>,
    superseded: Vec<String>,
}

/// Les formes en litige, avec les fiches qui les déclarent — triées.
type DisputedForms = Vec<(String, Vec<String>)>;

/// Une forme disputée entre une fiche de mot courant et la fiche d'une entrée
/// du document de référence va à cette dernière (#967).
///
/// Avant que les mots courants partent, leurs fiches n'étaient pas publiées et
/// leurs `## Formes` ne comptaient pas : `kol-basar` allait à `basar`. Les
/// publier ne doit pas rendre inerte ce qui s'ouvrait déjà — douze formes le
/// 25 décembre 2026. La préséance suit le statut, comme celle du §2.5 sur les
/// fiches, et non l'alphabet : une entrée du document de référence est une
/// décision de traduction, un mot courant ne l'est pas.
///
/// Deux mots courants (`ben-bayit`), ou deux entrées du document, restent en
/// litige : rien ne les départage.
fn yield_to_reference_entries(
    disputed: DisputedForms,
    glossary: &[GlossaryEntry],
) -> (Vec<(String, String)>, DisputedForms) {
    let reference: HashSet<&str> = glossary
        .iter()
        .filter(|e| e.source_section.is_some())
        .map(|e| e.lemma.as_str())
        .collect();
    let mut yielded = Vec::new();
    let mut still = Vec::new();
    for (form, lemmas) in disputed {
        let mut held = lemmas.iter().filter(|l| reference.contains(l.as_str()));
        match (held.next(), held.next()) {
            (Some(only), None) => yielded.push((form, only.clone())),
            _ => still.push((form, lemmas)),
        }
    }
    (yielded, still)
}

/// Les formes que les fiches de `lexique/` déclarent, rattachées à leur lemme.
///
/// Une forme est écartée si elle est vide, si elle **est** la fiche, si elle
/// est une autre entrée du glossaire — elle garde alors la sienne —, ou si sa
/// fiche n'est pas publiée : y renvoyer donnerait un mot doré qui n'ouvre rien.
///
/// ## Une forme que deux fiches réclament reste inerte
///
/// `read_fiches` rend une `HashMap`, dont l'ordre de parcours change d'une
/// exécution à l'autre. Le premier jet gardait la première fiche rencontrée :
/// *vayomer bilibbo*, déclarée par `lev` et par `ʾamar`, ouvrait l'une ou
/// l'autre selon l'exécution, et **le même vault donnait deux `dist/`**. Relevé
/// le 10 décembre 2026 en construisant quatre fois le même vault.
///
/// Un ordre stable aurait rendu la sortie reproductible, pas juste : il aurait
/// tranché par l'alphabet. Le §2.5 ter du vault le refuse — une devinette ne
/// rend pas le mot inerte, elle l'envoie ailleurs sans le dire. La forme reste
/// donc inerte, et le rapport la nomme : c'est au vault de la laisser à une
/// seule fiche. Même règle que pour deux Shemot de même forme, dans
/// `niveau_trois`.
fn forms_declared_by_cards<'a>(
    cards: impl IntoIterator<Item = (&'a str, &'a [String])>,
    published: &HashSet<String>,
) -> (BTreeMap<String, String>, DisputedForms) {
    let mut claims: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    for (lemma, forms) in cards {
        if !published.contains(lemma) {
            continue;
        }
        for form in forms {
            let slug = crate::inline::slugify(form);
            if slug.is_empty() || slug == lemma || published.contains(&slug) {
                continue;
            }
            claims.entry(slug).or_default().insert(lemma.to_string());
        }
    }
    let mut declared = BTreeMap::new();
    let mut disputed = Vec::new();
    for (form, lemmas) in claims {
        let mut lemmas: Vec<String> = lemmas.into_iter().collect();
        if lemmas.len() == 1 {
            if let Some(only) = lemmas.pop() {
                declared.insert(form, only);
            }
        } else {
            disputed.push((form, lemmas));
        }
    }
    (declared, disputed)
}

/// Lit toutes les unités des deux arborescences.
///
/// Les fichiers d'un même livre peuvent venir de `locked/` et de
/// `brouillons/` : la clé de fusion est l'identifiant d'unité, et **le
/// brouillon l'emporte** (§12 — « pour ceux-ci, lire `brouillons/…` »).
fn read_chapters(racine: &Path) -> ReadChapters {
    // L'ordre de parcours est **conservé** : les unités verrouillées d'abord,
    // puis les brouillons, chacune dans l'ordre alphabétique des fichiers que
    // `read_tree` garantit.
    //
    // Un `BTreeMap` trierait les deux arborescences ensemble, ce qui est plus
    // canonique — mais changerait l'ordre des occurrences affichées sous une
    // fiche de lexique. Le déterminisme, qui est le vrai enjeu, vient déjà du
    // tri des fichiers dans `read_tree`.
    let mut ordre: Vec<String> = Vec::new();
    let mut chapters: HashMap<String, Chapter> = HashMap::new();
    let mut issues = Vec::new();
    let mut superseded = Vec::new();

    // Le statut vient de la **table**, non d'une comparaison sur le nom du
    // dossier. Avant, un `if etat == "locked" { … } else { Brouillon }` faisait
    // tomber tout arbre inconnu dans `Brouillon` — donc dans ce qui se publie.
    for (status, arbre) in arbres() {
        for book in read_tree(&dossier_d_arbre(racine, arbre)) {
            for file in &book.files {
                let absolu = book.dir.join(file);
                let Ok(text) = fs::read_to_string(&absolu) else {
                    continue;
                };
                // Composé : ce chemin sort dans le corpus (`source`), et sa forme
                // ne doit pas dépendre de la copie du vault (#1013). Le fichier
                // se lit par `absolu`, tel que le disque l'a nommé.
                let relatif = crate::inline::composer(
                    &absolu
                        .strip_prefix(racine)
                        .unwrap_or(&absolu)
                        .to_string_lossy(),
                );

                let parsed = parse_chapter(&ChapterSource {
                    path: relatif.clone(),
                    text,
                    book_id: book.id.clone(),
                    status,
                });
                let key = format!("{}/{}", book.id, parsed.chapter.id);

                if let Some(existante) = chapters.get(&key) {
                    if existante.status == Status::Brouillon {
                        continue;
                    }
                    superseded.push(existante.source.clone());
                }

                for issue in parsed.issues {
                    issues.push(Issue {
                        file: relatif.clone(),
                        line: issue.line,
                        message: issue.message,
                    });
                }
                if !chapters.contains_key(&key) {
                    ordre.push(key.clone());
                }
                chapters.insert(key, parsed.chapter);
            }
        }
    }

    ReadChapters {
        chapters: ordre
            .into_iter()
            .filter_map(|k| chapters.remove(&k))
            .collect(),
        issues,
        superseded,
    }
}

/// Assemble les livres du squelette et les unités rédigées.
fn assemble(
    skeleton: &[VaultBook],
    chapters: &[Chapter],
    names: &HashMap<String, BookName>,
    declared_sections: &BTreeMap<String, DeclaredSection>,
    short_names: &crate::config::ShortNames,
) -> Vec<Corpus> {
    let mut by_book: HashMap<&str, Vec<&Chapter>> = HashMap::new();
    for chapter in chapters {
        by_book.entry(&chapter.book_id).or_default().push(chapter);
    }

    let mut ordre_corpus: Vec<String> = Vec::new();
    let mut corpora: HashMap<String, Corpus> = HashMap::new();

    let mut slots: Vec<&VaultBook> = skeleton.iter().collect();
    slots.sort_by_key(|b| b.slot);

    for entry in slots {
        let mut units: Vec<Chapter> = by_book
            .get(entry.id.as_str())
            .map(|v| v.iter().map(|c| (*c).clone()).collect())
            .unwrap_or_default();
        units.sort_by_key(|u| u.n);

        let intro = units.iter().find(|u| u.kind == ChapterKind::Intro).cloned();
        let body: Vec<Chapter> = units
            .iter()
            .filter(|u| u.kind == ChapterKind::Chapter)
            .cloned()
            .collect();

        // Le nom canonique vient du §2.6 ; à défaut, du titre et du sous-titre
        // qu'un chapitre porte déjà.
        let declared = names.get(&entry.id);
        let from_title = body.first().map(|c| {
            c.title
                .trim_end_matches(|c: char| c.is_ascii_digit() || c.is_whitespace())
                .trim()
                .to_string()
        });
        let from_subtitle = body
            .first()
            .and_then(|c| c.subtitle.clone())
            .or_else(|| intro.as_ref().and_then(|i| i.subtitle.clone()));

        let book = Book {
            id: entry.id.clone(),
            slot: entry.slot,
            // Le titre de `corpus-order.md` d'abord — voir `config::ShortNames`.
            title: short_names
                .title(entry.slot)
                .cloned()
                .or_else(|| declared.map(|d| d.translit.clone()))
                .unwrap_or_else(|| {
                    from_title
                        .filter(|t| !t.is_empty())
                        .unwrap_or_else(|| display_name(&entry.id))
                }),
            french: from_subtitle
                .as_ref()
                .map(|s| s.french.clone())
                .unwrap_or_else(|| entry.french.clone()),
            glose: glose(&entry.id).map(str::to_string),
            short: short_names.get(entry.slot, &entry.id).cloned(),
            hebrew: declared
                .map(|d| d.hebrew.clone())
                .or_else(|| from_subtitle.as_ref().map(|s| s.hebrew.clone())),
            corpus_id: entry.corpus.id.clone(),
            mode_id: entry.mode.id.clone(),
            group_id: entry.groups.last().map(|g| g.id.clone()),
            empty: units.is_empty(),
            chapters: body,
            intro,
        };

        let corpus = corpora.entry(entry.corpus.id.clone()).or_insert_with(|| {
            ordre_corpus.push(entry.corpus.id.clone());
            let labels = corpus_labels(&entry.corpus.id, declared_sections);
            Corpus {
                id: entry.corpus.id.clone(),
                title: labels.title,
                french: labels.french,
                glose: labels.glose,
                order: entry.corpus.order,
                modes: Vec::new(),
            }
        });

        if !corpus.modes.iter().any(|m| m.id == entry.mode.id) {
            let (fr, gl) = section(&entry.mode.id).unwrap_or(("", None));
            corpus.modes.push(Mode {
                id: entry.mode.id.clone(),
                title: display_name(&entry.mode.id),
                french: (!fr.is_empty()).then(|| fr.to_string()),
                glose: gl.map(str::to_string),
                order: entry.mode.order,
                // Remplis après coup, quand tous les livres du mode sont
                // connus : l'ordre des conteneurs est celui de leurs livres,
                // et on ne le devine pas depuis le premier venu.
                groups: Vec::new(),
                books: Vec::new(),
            });
        }
        corpus
            .modes
            .iter_mut()
            .find(|m| m.id == entry.mode.id)
            .unwrap()
            .books
            .push(book);
    }

    let mut result: Vec<Corpus> = ordre_corpus
        .into_iter()
        .filter_map(|id| corpora.remove(&id))
        .collect();
    result.sort_by_key(|c| c.order);
    for corpus in &mut result {
        corpus.modes.sort_by_key(|m| m.order);
        for mode in &mut corpus.modes {
            mode.groups = groupes_du_mode(&mode.books);
        }
    }
    result
}

/// Les conteneurs d'un mode, dans l'ordre où leurs livres paraissent.
///
/// L'ordre vient des **livres**, jamais d'une liste écrite à côté : c'est le
/// corpus qui décide où tombe une coupure, et une liste recopiée finirait par
/// diverger de lui sans que rien ne le dise.
///
/// Un conteneur rencontré mais non déclaré dans `GROUPES` est **ignoré en
/// silence**, à dessein : le regroupement est un ornement de lecture, et une
/// table des matières qui refuse de se rendre pour un identifiant inconnu
/// coûterait plus au lecteur que le groupe ne lui apporte.
fn groupes_du_mode(books: &[Book]) -> Vec<Group> {
    let mut vus: Vec<&str> = Vec::new();
    for id in books.iter().filter_map(|b| b.group_id.as_deref()) {
        if !vus.contains(&id) {
            vus.push(id);
        }
    }
    vus.into_iter()
        .filter_map(|id| {
            let (french, glose, rupture) = groupe(id)?;
            Some(Group {
                id: id.to_string(),
                title: display_name(id),
                french: french.to_string(),
                glose: glose.map(str::to_string),
                rupture: rupture.map(str::to_string),
            })
        })
        .collect()
}

struct Indexed {
    occurrences: BTreeMap<String, Vec<Occurrence>>,
    shem_occurrences: BTreeMap<String, Vec<Occurrence>>,
    unknown: BTreeMap<String, Unknown>,
}

/// Avance le curseur d'une forme dans le texte de son niveau, et rend la
/// position d'où la chercher.
///
/// Une même forme peut paraître plusieurs fois dans un fragment : chaque
/// occurrence doit centrer son extrait sur **elle**, pas sur la première.
fn advance_cursor(
    plain_chars: &[char],
    found: &FoundTerm,
    family: &str,
    cursors: &mut HashMap<String, usize>,
) -> usize {
    let cle = format!("{family} {:?} {}", found.level, found.v);
    let from = *cursors.get(&cle).unwrap_or(&0);
    let forme: Vec<char> = found.v.chars().collect();
    let at = index_of_form(plain_chars, &forme, from);
    cursors.insert(
        cle,
        match at {
            Some(i) => i + forme.len(),
            None => from,
        },
    );
    from
}

/// Construit l'index inversé des intraduisibles **et des Shemot**.
///
/// C'est ce qui rend possible le geste à la Bible Strong : toucher `chesed`
/// ouvre sa fiche **et** la liste de tous les passages où il paraît. Un nom
/// propre ouvre la sienne de la même façon, depuis le 23 décembre 2026.
fn index_occurrences(
    chapters: &[Chapter],
    glossary: &mut [GlossaryEntry],
    form_index: &HashMap<String, String>,
    shem_lemmas: &HashSet<String>,
    greek_keys: &HashSet<String>,
) -> Indexed {
    let known: HashSet<String> = glossary.iter().map(|e| e.lemma.clone()).collect();
    let mut occurrences: BTreeMap<String, Vec<Occurrence>> = BTreeMap::new();
    let mut shem_occurrences: BTreeMap<String, Vec<Occurrence>> = BTreeMap::new();
    let mut unknown: BTreeMap<String, Unknown> = BTreeMap::new();

    for chapter in chapters {
        for unit in text_units(chapter) {
            let mut terms = Vec::new();
            collect_terms(unit.nodes, TermLevel::Body, &mut terms);
            let mut shemot = Vec::new();
            collect_shemot(unit.nodes, TermLevel::Body, &mut shemot);
            // Un nom sans fiche n'a nulle part où lister ses passages : le
            // relevé « Shemot sans fiche » du rapport le dit déjà.
            shemot.retain(|s| shem_lemmas.contains(&s.lemma));
            if terms.is_empty() && shemot.is_empty() {
                continue;
            }

            // Deux textes de référence : le corps seul, et le corps avec ses
            // gloses. Chaque forme est cherchée dans **celui de son niveau**,
            // sinon l'extrait ne la contiendrait pas.
            let corps = tidy(&plain_text(unit.nodes, PlainOptions::default()));
            let avec_gloses = tidy(&plain_text(
                unit.nodes,
                PlainOptions {
                    gloss: true,
                    ..Default::default()
                },
            ));
            let corps_chars: Vec<char> = corps.chars().collect();
            let gloses_chars: Vec<char> = avec_gloses.chars().collect();

            let mut cursors: HashMap<String, usize> = HashMap::new();

            // Un mot grec ouvre l'autre lexique, qui liste déjà ses versets : il
            // n'a pas d'entrée ici, et n'est pas inconnu pour autant.
            terms.retain(|t| !greek_keys.contains(&t.lemma));

            for term in terms {
                // La règle de déduction du §2.5 : une forme dérivée ouvre la
                // fiche de son lemme.
                let lemma = if known.contains(&term.lemma) {
                    Some(term.lemma.clone())
                } else {
                    form_index.get(&term.lemma).cloned()
                };

                let (plain, plain_chars) = match term.level {
                    TermLevel::Body => (&corps, &corps_chars),
                    TermLevel::Gloss => (&avec_gloses, &gloses_chars),
                };

                let from = advance_cursor(plain_chars, &term, "term", &mut cursors);

                let Some(lemma) = lemma else {
                    unknown
                        .entry(term.lemma.clone())
                        .and_modify(|u| u.count += 1)
                        .or_insert_with(|| Unknown {
                            count: 1,
                            form: term.v.clone(),
                            where_: match unit.verse {
                                Some(v) => format!("{}:{}", chapter.id, v),
                                None => chapter.id.clone(),
                            },
                            sample: make_snippet(plain, &term.v, 110, from),
                        });
                    continue;
                };

                occurrences.entry(lemma).or_default().push(Occurrence {
                    book_id: chapter.book_id.clone(),
                    chapter_id: chapter.id.clone(),
                    verse: unit.verse,
                    form: term.v.clone(),
                    level: term.level,
                    snippet: make_snippet(plain, &term.v, 150, from),
                });
            }

            for shem in shemot {
                let (plain, plain_chars) = match shem.level {
                    TermLevel::Body => (&corps, &corps_chars),
                    TermLevel::Gloss => (&avec_gloses, &gloses_chars),
                };
                let from = advance_cursor(plain_chars, &shem, "shem", &mut cursors);
                shem_occurrences
                    .entry(shem.lemma.clone())
                    .or_default()
                    .push(Occurrence {
                        book_id: chapter.book_id.clone(),
                        chapter_id: chapter.id.clone(),
                        verse: unit.verse,
                        form: shem.v.clone(),
                        level: shem.level,
                        snippet: make_snippet(plain, &shem.v, 150, from),
                    });
            }
        }
    }

    for entry in glossary.iter_mut() {
        let vide = Vec::new();
        let list = occurrences.get(&entry.lemma).unwrap_or(&vide);
        entry.count = list.len() as u32;
        entry.body_count = list.iter().filter(|o| o.level == TermLevel::Body).count() as u32;
        entry.gloss_count = entry.count - entry.body_count;
    }

    Indexed {
        occurrences,
        shem_occurrences,
        unknown,
    }
}

/// **Les fiches livrées dans `shemot.json`** : toute fiche de porteur qui
/// n'est pas un lemme du glossaire, et toute fiche qu'un `[[…]]` du publié
/// atteint — voir l'en-tête de la règle, dans `build`.
fn delivered_shemot(
    fiches: &HashMap<String, Fiche>,
    glossary: &[GlossaryEntry],
    named_in_corpus: Vec<String>,
) -> Vec<String> {
    let lemmes: HashSet<&str> = glossary.iter().map(|e| e.lemma.as_str()).collect();
    let mut delivered = named_in_corpus;
    delivered.retain(|l| fiches.contains_key(l));
    delivered.extend(
        fiches
            .iter()
            .filter(|(l, f)| {
                f.names_a_bearer && !lemmes.contains(l.as_str()) && l.as_str() != PRONONCIATION
            })
            .map(|(l, _)| l.clone()),
    );
    delivered.sort();
    delivered.dedup();

    // **Une fiche publiée nomme, elle aussi.**
    //
    // Une fiche publiée est du corpus publié : ses `[[…]]` sont rendus et
    // touchables. `Shem-fils-de-Noach` était visé **trente-sept fois** depuis
    // d'autres fiches et n'entrait dans aucun index : le lecteur touchait un
    // nom en terre brûlée qui n'ouvrait rien.
    //
    // Depuis que toute fiche de porteur part, la boucle ne sert plus qu'aux
    // fiches **de mots** qu'un `[[…]]` désigne — `[[Gan]]` vers `gan`. Point
    // fixe, et non une passe : une fiche nouvellement publiée peut en nommer
    // une autre.
    //
    // **Toute fiche publiée nomme — de glossaire comme de Shem.**
    // `lexique/qahal` nomme `[[Sinai]]` quatre fois : un parcours limité aux
    // fiches de Shem laissait le lien mort.
    loop {
        let connus: HashSet<&str> = delivered.iter().map(String::as_str).collect();
        let mut neufs: Vec<String> = Vec::new();
        let sources: Vec<&Vec<Block>> = delivered
            .iter()
            .filter_map(|l| fiches.get(l).map(|f| &f.blocs))
            .chain(glossary.iter().filter_map(|e| e.definition.as_ref()))
            .chain(glossary.iter().filter_map(|e| e.tagging_note.as_ref()))
            .collect();
        for blocs in sources {
            for bloc in blocs {
                controles::pour_chaque_inline(bloc, &mut |n| {
                    if let Inline::Shem { lemma, .. } = n {
                        if !connus.contains(lemma.as_str()) && fiches.contains_key(lemma) {
                            neufs.push(lemma.clone());
                        }
                    }
                });
            }
        }
        if neufs.is_empty() {
            break;
        }
        delivered.extend(neufs);
        delivered.sort();
        delivered.dedup();
    }
    delivered
}

/// **Les entrées des fiches de mots courants** — celles que ni le §2.5 ni le
/// §3 ne portent (#967).
///
/// Une fiche de porteur n'en donne jamais : `delivered_shemot` les livre
/// toutes. La feuille de prononciation non plus : elle vit dans `lexique/`
/// sans être une fiche.
///
/// Non balisées, puisque le texte ne les marque pas, et **sans section** :
/// c'est ce qui les tient hors de « Vocabulaire fixé ». Le titre, la
/// définition, le numéro et l'hébreu viennent de la fiche, posés ensuite par
/// le même chemin que pour les termes (`wear_fiche`).
fn everyday_word_entries(
    fiches: &HashMap<String, Fiche>,
    glossary: &[GlossaryEntry],
) -> Vec<GlossaryEntry> {
    let lemmes: HashSet<&str> = glossary.iter().map(|e| e.lemma.as_str()).collect();
    let mut entries: Vec<GlossaryEntry> = fiches
        .iter()
        .filter(|(lemme, fiche)| {
            !fiche.names_a_bearer
                && lemme.as_str() != PRONONCIATION
                && !lemmes.contains(lemme.as_str())
        })
        .map(|(lemme, fiche)| GlossaryEntry {
            lemma: lemme.clone(),
            title: fiche.titre.clone(),
            tagged: false,
            forms: Vec::new(),
            // L'hébreu que les liseuses affichent en tête de fiche. Pour un
            // terme il vient du §3 ; un mot courant n'y est pas, il vient donc
            // de sa fiche — **seulement numéroté** : un hébreu sans numéro
            // joindrait par la forme, et deux homographes (`min`,
            // `min-preposition`) se confondraient.
            hebrew: fiche
                .source
                .as_ref()
                .filter(|s| s.strong.is_some())
                .map(|s| s.hebreu.clone()),
            strong: None,
            hebreu_de_la_fiche: None,
            greek: Vec::new(),
            rendering: None,
            definition: None,
            tagging_note: None,
            first_use: None,
            source_section: None,
            count: 0,
            body_count: 0,
            gloss_count: 0,
            nature: fiche.nature.clone(),
            theme: fiche.theme.clone(),
            language: fiche.language.clone(),
        })
        .collect();
    entries.sort_by(|a, b| a.lemma.cmp(&b.lemma));
    entries
}

/// **Les mots courants qu'aucun verset n'ouvre** : livrés, mais sans numéro.
///
/// Un mot courant ne se touche pas dans la traduction — le texte ne le marque
/// pas. Il s'ouvre depuis le verset hébreu, par son numéro (`## Source`).
/// Sans numéro, il n'est plus qu'une ligne du Lexique que seul un parcours
/// alphabétique trouve. C'est l'héritière de la garde des fiches orphelines :
/// le même défaut — une fiche écrite que le verset ne mène pas — un cran plus
/// loin.
fn unnumbered_everyday_words(glossary: &[GlossaryEntry]) -> Vec<String> {
    glossary
        .iter()
        .filter(|e| e.source_section.is_none() && e.strong.is_none())
        .map(|e| e.lemma.clone())
        .collect()
}

/// **L'ordre du texte**, pour les listes de passages.
///
/// Les unités arrivent à l'index dans l'ordre de leurs identifiants, triés
/// comme des chaînes : `bereshit-11` passait avant `bereshit-4`, et le premier
/// passage d'une fiche n'était pas le premier du livre. Décision d'iOS, le
/// 23 décembre 2026 : le pipeline trie, une fois, et les trois liseuses
/// reçoivent la liste dans l'ordre de lecture — le livre dans l'ordre du
/// corpus, puis l'unité par son numéro, puis le verset, puis le corps avant la
/// glose. À clés égales, l'ordre d'écriture reste (tri stable).
struct ReadingOrder {
    book_rank: HashMap<String, usize>,
    unit_number: HashMap<String, u32>,
}

impl ReadingOrder {
    fn new<'a>(
        books_in_corpus_order: impl IntoIterator<Item = &'a str>,
        chapters: &[Chapter],
    ) -> Self {
        let mut book_rank = HashMap::new();
        for (rank, id) in books_in_corpus_order.into_iter().enumerate() {
            book_rank.entry(id.to_string()).or_insert(rank);
        }
        let unit_number = chapters.iter().map(|c| (c.id.clone(), c.n)).collect();
        ReadingOrder {
            book_rank,
            unit_number,
        }
    }

    fn sort(&self, table: &mut BTreeMap<String, Vec<Occurrence>>) {
        for list in table.values_mut() {
            list.sort_by_key(|o| {
                (
                    // Un livre que le corpus ne publie pas passe en dernier,
                    // plutôt que de s'intercaler au hasard.
                    self.book_rank
                        .get(&o.book_id)
                        .copied()
                        .unwrap_or(usize::MAX),
                    self.unit_number
                        .get(&o.chapter_id)
                        .copied()
                        .unwrap_or(u32::MAX),
                    o.verse.unwrap_or(0),
                    matches!(o.level, TermLevel::Gloss),
                )
            });
        }
    }
}

/// Ce qu'une fiche de Shem apporte à la jointure des mots du verset.
///
/// **Un hébreu sans numéro ne joint rien.** Le vault l'écrit pour l'affichage
/// (`— · לֶמֶךְ`) : deux porteurs qui partagent une forme se confondraient ici,
/// et toucher un Nāḥōř ouvrirait la fiche de son homonyme (bereshit-11,
/// 23 décembre 2026).
fn shem_for_linking(e: &ShemEntry) -> crate::sources::FichePourLaJointure<'_> {
    crate::sources::FichePourLaJointure {
        lemme: e.lemma.as_str(),
        hebreu: e.strong.as_ref().and(e.hebrew.as_deref()),
        strong: e.strong.as_deref(),
        shem: true,
    }
}

/// Porte sur chaque fiche de Shem ce que l'index a relevé : ses formes et ses
/// comptes. Une fiche sans passage reçoit des comptes à zéro — mesurés, donc
/// présents —, ce qui la distingue d'un corpus qui ne les mesurait pas.
fn with_occurrence_stats(
    mut shemot: Vec<ShemEntry>,
    shem_occurrences: &BTreeMap<String, Vec<Occurrence>>,
) -> Vec<ShemEntry> {
    for shem in &mut shemot {
        let vide = Vec::new();
        let list = shem_occurrences.get(&shem.lemma).unwrap_or(&vide);
        let mut forms: Vec<String> = Vec::new();
        for o in list {
            if !forms.contains(&o.form) {
                forms.push(o.form.clone());
            }
        }
        let body = list.iter().filter(|o| o.level == TermLevel::Body).count() as u32;
        shem.forms = forms;
        shem.body_count = Some(body);
        shem.gloss_count = Some(list.len() as u32 - body);
    }
    shemot
}

// ─────────────────────────────────────────────────────────────────────────────
// Les formes de sortie
// ─────────────────────────────────────────────────────────────────────────────

// Les formes de sortie vivent dans `schema` — voir « Les fichiers publiés ».
// Elles étaient privées ici, ce qui obligeait chaque liseuse à les redeviner à
// la lecture : c'est précisément la divergence que `schema` existe pour
// empêcher. Il ne reste ici que les fabriques, qui allègent un `Book` en
// `BookOutline`.

fn stub(chapter: &Chapter) -> Stub {
    Stub {
        id: chapter.id.clone(),
        n: chapter.n,
        title: chapter.title.clone(),
        status: chapter.status,
        verse_count: chapter.verse_count,
        reference: chapter.subtitle.as_ref().and_then(|s| s.reference.clone()),
    }
}

fn outline(book: &Book) -> BookOutline {
    BookOutline {
        id: book.id.clone(),
        slot: book.slot,
        title: book.title.clone(),
        french: book.french.clone(),
        glose: book.glose.clone(),
        short: book.short.clone(),
        hebrew: book.hebrew.clone(),
        group_id: book.group_id.clone(),
        empty: book.empty,
        intro: book.intro.as_ref().map(stub),
        chapters: book.chapters.iter().map(stub).collect(),
    }
}

/// Le nom de la feuille de prononciation dans `lexique/`.
///
/// Nommée ici plutôt qu'écrite deux fois : elle sert à l'exclure des fiches
/// orphelines **et** à l'émettre, et les deux doivent parler du même fichier.
const PRONONCIATION: &str = "prononciation";

/// **La feuille de prononciation, ses renvois résolus.**
///
/// Elle partait telle que lue : ses « Genèse 1:1 » sortaient sans `cible` ni
/// `usfm`, et la liseuse, ne sachant où les ouvrir, disait « Genèse n'est pas
/// encore traduite ». Relevé par l'auteur le 23 décembre 2026, alors que la
/// Genèse est traduite. Les fiches et les Shemot passaient déjà par là.
fn pronunciation_blocks(blocs: &[Block], index: &renvois::Index) -> Vec<Block> {
    let mut blocs = blocs.to_vec();
    renvois::resoudre_les_references(&mut blocs, index);
    blocs
}

/// Le dossier des feuilles de prononciation traduites, relatif à `dist/` :
/// un fichier par langue. Le français reste `prononciation.json`.
const PRONUNCIATION_DIR: &str = "prononciation";

/// La feuille d'une langue, prête à écrire : son titre — le `#` traduit, ou
/// le titre français s'il manque — et son corps, renvois résolus.
fn translated_pronunciation(
    sheet: &crate::reference::TranslatedFiche,
    french_title: &str,
    index: &renvois::Index,
) -> PrononciationFile {
    PrononciationFile {
        schema: 1,
        title: sheet
            .title
            .clone()
            .unwrap_or_else(|| french_title.to_string()),
        blocks: pronunciation_blocks(&sheet.blocks, index),
    }
}

fn write_json<T: Serialize>(file: &Path, data: &T) -> std::io::Result<usize> {
    let body = crate::sources::corps_json(data).expect("sérialisation");
    if let Some(parent) = file.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(file, &body)?;
    Ok(body.len())
}

// ─────────────────────────────────────────────────────────────────────────────

pub struct BuildResult {
    pub stats: BuildStats,
    /// Les fiches de Shem traduites émises, par langue — `("en", 3 278)`.
    pub translated_shemot: Vec<(String, usize)>,
    /// Les mots d'or traduits émis, par langue — `("en", 223)`.
    pub translated_glossary: Vec<(String, usize)>,
    /// Les langues dont la feuille de prononciation traduite est émise.
    pub translated_pronunciations: Vec<String>,
    pub search_records: usize,
    pub issues: usize,
    pub bytes: usize,
    /// Les `**…**` d'une fiche qui ne mènent à aucune entrée.
    ///
    /// Compté à part des `unknown_terms`, qui ne relèvent que le corps du
    /// texte : une fiche ne passe pas par l'indexation des chapitres, et sa
    /// faute restait donc muette.
    pub ors_morts: usize,
    /// Les `[[…]]` du corpus qui ne mènent à aucune fiche.
    ///
    /// Ce ne sont **pas des erreurs** : le §2.10 veut qu'une fiche dise ce qui
    /// reste à venir, et le vault porte des renvois vers des porteurs pas encore
    /// écrits. C'est la liste de ce qui manque, et c'est pour ça qu'on ne
    /// dégrade pas le Shem en texte nu — dégrader ferait disparaître la liste.
    pub shemot_sans_fiche: usize,
    /// Les intraduisibles **déclarés au §2.5 et jamais définis au §3**.
    ///
    /// Le trou que ce compteur bouche : `neshamah`, `emunah`, `tsadiq`,
    /// `tsedaqah` et `mabbul` étaient balisés dans tout le corpus, affichés en
    /// or et touchables, et le §3 ne disait rien d'eux. Trois gardes les ont
    /// laissés passer — celle du site, et les deux d'ici.
    ///
    /// Aucune ne se trompait. Toutes vérifiaient que le mot **mène** quelque
    /// part, jamais que ce quelque part **dise** quelque chose. C'est plus
    /// facile à écrire, et c'est ce qui reste faux.
    pub sans_definition: usize,
    /// Le nombre d'**occurrences** de liens livrés qui n'ouvrent rien.
    pub liens_morts: usize,
    /// Le nombre de **lemmes distincts** concernés — ce qu'il y a à corriger.
    pub liens_morts_lemmes: usize,
    /// Les unités dont la densité d'apparat tombe sous la moitié de la
    /// référence du §4.1.
    pub sous_glosees: usize,
    /// Combien de chapitres la mesure a couverts — le dénominateur du chiffre
    /// précédent, sans lequel il ne veut rien dire.
    pub chapitres_mesures: usize,
    /// La moins glosée, et sa valeur.
    ///
    /// **Un compteur seul devient un décor.** « 24 unités sous le seuil » ne
    /// change pas d'un build à l'autre et cesse d'être lu ; le nom de la
    /// dernière, lui, bouge dès qu'on travaille — et c'est celle par laquelle
    /// on commencerait.
    pub moins_glosee: Option<(String, f64)>,
    /// Les plages à cheval dont la longueur déduite a été confrontée au témoin
    /// **et** tombe juste.
    /// Les mots que plusieurs fiches revendiquaient — voir `BilanDesDisputes`.
    pub disputes: crate::sources::BilanDesDisputes,
    pub plages_mesurees: usize,
    /// Celles qu'aucun témoin n'a permis de confronter.
    ///
    /// **Le dénominateur manquant, et il n'est pas décoratif.** Sans lui, « 1
    /// plage mesurée » se lit comme « tout est vérifié » alors que ça peut
    /// vouloir dire « une sur douze ». C'est la forme exacte du défaut qu'un
    /// contrôle qui rend vert faute d'avoir regardé produit : la même sortie
    /// qu'un contrôle qui a regardé.
    pub plages_non_mesurees: usize,
}

/// Construit le corpus. Rend les chiffres, ou l'erreur qui a tout arrêté.
pub fn build() -> Result<BuildResult, String> {
    let racine = vault();
    let sortie = out();
    // Les arbres du corpus — `corpus/` ou la racine, voir `corpus_root`. Tout
    // le reste du vault se lit depuis `racine`.
    let corpus = corpus_root(&racine)?;
    verifier_les_noms_d_arbre(&corpus)?;
    verifier_les_noms_d_arbre(&racine.join(HUQQOT))?;

    let skeleton = read_tree(&corpus.join(SKELETON));
    if skeleton.is_empty() {
        return Err(format!(
            "Aucun slot trouvé sous {}. Vérifier ONT_VAULT.",
            corpus.join(SKELETON).display()
        ));
    }

    let ids: HashSet<String> = skeleton.iter().map(|b| b.id.clone()).collect();
    let texte_reference = fs::read_to_string(racine.join(REFERENCE))
        .map_err(|e| format!("lecture de {REFERENCE} : {e}"))?;
    let Reference {
        mut glossary,
        mut form_index,
        book_names,
    } = read_reference(&texte_reference, &ids);

    // **Les livres que la détection de références reconnaîtra**, §2.6 du vault.
    //
    // Posé ici et pas ailleurs : `read_chapters` appelle `parse_inline` plus
    // bas, et sans déclaration préalable aucune référence ne serait détectée.
    // L'ordre est une dépendance réelle, pas une commodité.
    //
    // Le nom dit la numérotation — décision de l'auteur du 10 septembre 2026.
    // Quatre livres portent le même nom dans les deux langues (`Amos`, `Ruth`,
    // `Esther`, `Daniel`) : le français est posé **en second** et l'emporte,
    // parce qu'aucun d'eux n'a d'unité ONT et que la numérotation reçue est
    // donc la seule qu'une référence puisse viser. Le §2.6 inscrit cette
    // limite ; le jour où l'un d'eux sera traduit, il lui faudra une marque.
    let mut livres: BTreeMap<String, Systeme> = BTreeMap::new();
    for nom in book_names.values() {
        if !nom.translit.is_empty() {
            livres.insert(nom.translit.clone(), Systeme::Ont);
        }
    }
    for nom in book_names.values() {
        if !nom.french.is_empty() {
            livres.insert(nom.french.clone(), Systeme::Recu);
        }
    }
    // Les noms reçus des parties de livres que l'ONT réunit — « 1 Rois »,
    // « Néhémie » — n'ont pas de slot à eux, donc pas de ligne au §2.6. Ils
    // viennent de la table du pipeline, qui porte aussi leur code USFM — et
    // les noms des fiches traduites, « *Genesis* 12:3 », « *Génesis* 12:3 ».
    for book in crate::usfm::RECEIVED_BOOKS {
        for nom in book.names() {
            livres.insert(nom.to_string(), Systeme::Recu);
        }
    }
    declarer_les_livres(livres);

    // Les fiches denses recouvrent la définition tirée de `CLAUDE.md`. Elles ne
    // remplacent que ce champ : l'hébreu, les formes, le rendu et la règle de
    // balisage restent au document de référence, qui en est la source.
    let fiches = read_fiches(&racine)?;
    // **Le lexique grec (#1063)**, lu tôt : une fiche refusée ou une clé de
    // table sans fiche arrête la construction avant qu'on ait bâti le reste.
    // Les noms que les tables désignent (`Kefaʾ`) sont des fiches de
    // `lexique/`, donc des clés de `fiches`.
    let fiches_grecques = crate::greek_lexicon::read_fiches(&racine)?;
    let greek_keys: HashSet<String> = fiches_grecques.iter().map(|f| f.key.clone()).collect();
    let tables_grecques =
        crate::greek_lexicon::read_tables(&racine, &greek_keys, &fiches.keys().cloned().collect())?;
    // Les mêmes fiches, traduites — `traductions/<langue>/lexique/`. Leur
    // titre et leur corps seulement : voir `TranslatedFiche`.
    let translated_fiches = crate::reference::read_translated_fiches(&racine)?;

    // **Les fiches de mots courants partent aussi** (#967).
    //
    // Une fiche de mot n'était livrée que si son lemme avait une entrée au
    // §2.5 ou au §3. Quarante-sept fiches (`bayit`, `yom`, `ben`…) n'en ont
    // pas, et n'ont pas à en avoir : le §2.5 ter du vault réserve le §3 aux
    // arbitrages de traduction. Elles ont été écrites pour s'ouvrir depuis le
    // verset hébreu, par leur numéro, et n'atteignaient personne.
    //
    // Elles entrent ici, avant que les fiches recouvrent le glossaire : leur
    // numéro et leur hébreu passent alors par le même chemin que ceux des
    // termes, et la jointure des mots du verset les trouve.
    //
    // **Sans section**, et c'est ce qui les distingue : « Vocabulaire fixé »
    // ne montre que les entrées non balisées **portées par une section** du
    // document de référence. Décision d'iOS, 25 décembre 2026.
    glossary.extend(everyday_word_entries(&fiches, &glossary));
    glossary.sort_by(|a, b| a.lemma.cmp(&b.lemma));

    // **Les formes que les fiches déclarent elles-mêmes**, §2.5 ter du vault.
    //
    // Le §2.5 du document de référence réserve `**…**` aux intraduisibles : y
    // déclarer `vayomer` ferait d'`amar` un intraduisible, et lui ferait perdre
    // son rendu « formuler » du §3.1. Le même endroit ne peut pas dire les deux,
    // et l'auteur a tranché le 8 septembre 2026 — la fiche déclare ses formes,
    // après son corps.
    //
    // Le pipeline ne les lisait pas. Trente-quatre fiches, cent soixante-quatre
    // formes écrites, et **zéro effet** : trois builds sur trois états du vault
    // rendaient le même nombre d'inertes. Le contrôle positif était sous le
    // nez — `asah.md` déclare `vayaʿas`, et le rapport du même build l'imprimait
    // en inerte à six occurrences.
    //
    // **Une forme ouvre la fiche de son lemme, pas la sienne** : c'est la règle
    // que le corps applique déjà pour `**gibborim**` → `gibbor`.
    //
    // Trois gardes, et la même règle que `read_reference` applique au §2.5 :
    //
    //   - une forme qui **est** la fiche reste elle-même ;
    //   - une forme qui est **une autre entrée** du glossaire garde la sienne —
    //     `asah` déclarerait-il `melakhah` que `melakhah` ouvrirait toujours sa
    //     propre fiche ;
    //   - une forme déjà réclamée par le §2.5 n'est pas reprise. Ce n'est pas
    //     une préférence : c'est le refus d'une résolution qui changerait selon
    //     l'ordre de lecture du dossier `lexique/`, lequel n'est pas un sens.
    //   - une forme que **deux fiches** déclarent reste inerte, et le rapport
    //     la nomme — voir `forms_declared_by_cards`.
    let lemmes_du_glossaire: HashSet<String> = glossary.iter().map(|e| e.lemma.clone()).collect();
    let (formes_des_fiches, mut formes_disputees) = forms_declared_by_cards(
        fiches
            .iter()
            .map(|(lemme, fiche)| (lemme.as_str(), fiche.formes.as_slice())),
        &lemmes_du_glossaire,
    );
    // Une forme que le §2.5 tient déjà n'est pas en litige : elle garde son
    // lemme, quoi que disent les fiches.
    formes_disputees.retain(|(forme, _)| !form_index.contains_key(forme));
    let (cedees, formes_disputees) = yield_to_reference_entries(formes_disputees, &glossary);
    for (forme, lemme) in formes_des_fiches.into_iter().chain(cedees) {
        form_index.entry(forme).or_insert(lemme);
    }
    // Les graphies en `th` du §2.9, une fois toutes les formes réunies.
    let mut known = form_index.clone();
    known.extend(lemmes_du_glossaire.iter().map(|l| (l.clone(), l.clone())));
    form_index.extend(crate::inline::tav_index(&known));
    let form_index = form_index;
    let mut display_only_hebrew: HashSet<String> = HashSet::new();
    for entry in glossary.iter_mut() {
        if let Some(fiche) = fiches.get(&entry.lemma) {
            if hebrew_is_for_display_only(entry, fiche) {
                display_only_hebrew.insert(entry.lemma.clone());
            }
            wear_fiche(entry, fiche);
            // **La source déclarée traverse jusqu'à l'entrée émise.**
            //
            // Écrite dans la fiche et non au §3, sur arbitrage de l'auteur : au
            // §3 le champ n'aurait couvert que 133 fiches sur 357, le §3 étant
            // un glossaire d'arbitrages de traduction et non un lexique.
            //
            // Elle était écrite dans 216 fiches et **personne ne la recevait** :
            // le pipeline lisait `## Formes` et rien d'autre. C'est le même
            // défaut que les formes déclarées ont connu trois jours plus tôt —
            // cent soixante-quatre formes écrites, zéro effet — et il se
            // reconnaît au même signe : une donnée que l'auteur écrit et qu'un
            // lecteur n'a jamais appris à lire.
            // Sans numéro, l'hébreu de la fiche ne sert qu'à l'affichage —
            // et `hebreu_de_la_fiche` est une clé de jointure : il n'y entre pas.
            if let Some((source, strong)) = fiche
                .source
                .as_ref()
                .and_then(|s| Some((s, s.strong.as_ref()?)))
            {
                entry.strong = Some(strong.clone());
                entry.hebreu_de_la_fiche = Some(source.hebreu.clone());
            }
        }
    }

    // Un mot d'or qui ne mène nulle part, dans une fiche.
    //
    // Le §2.5 réserve `**…**` aux intraduisibles : le mot sort en or et promet
    // une entrée de lexique. Employé pour insister — « le poids **réel** » —,
    // il promet une fiche qui n'existe pas, et c'est le défaut même que le
    // §2.5 bis a été écrit pour supprimer.
    //
    // Le rapport le relève déjà pour le **corps du texte**. Les fiches y
    // échappaient : elles n'entrent pas dans `index_occurrences`, qui ne
    // parcourt que les chapitres. Trois lots de fiches ont donc été écrits avec
    // la faute, et rien ne l'a dit — c'est la vigilance qui rattrapait, ce qui
    // ne tient pas à cent fiches.
    let connus: HashSet<String> = glossary
        .iter()
        .flat_map(|e| {
            std::iter::once(e.lemma.clone())
                .chain(e.forms.iter().map(|f| crate::inline::slugify(f)))
        })
        // Les formes que les fiches déclarent et leurs graphies en `th`
        // ouvrent une fiche elles aussi.
        .chain(form_index.keys().cloned())
        .chain(greek_keys.iter().cloned())
        .collect();
    let mut ors_morts: Vec<String> = Vec::new();
    for entry in &glossary {
        // **D'où vient la définition**, et non « d'où on la croit venue ». Une
        // entrée sans fiche tire sa définition du `CLAUDE.md` : annoncer
        // `lexique/merkavah.md` enverrait corriger un fichier qui n'existe pas.
        let source = if fiches.contains_key(&entry.lemma) {
            format!("lexique/{}.md", entry.lemma)
        } else {
            format!("CLAUDE.md — entrée {}", entry.title)
        };
        for bloc in entry.definition.iter().flatten() {
            let Block::Para { nodes } = bloc else {
                continue;
            };
            collect_or_morts(nodes, &connus, &source, &mut ors_morts);
        }
    }
    ors_morts.sort();
    ors_morts.dedup();

    // **Les refus de la garde des formes**, relevés à la source.
    //
    // Triés par fiche pour qu'un rapport se relise à l'identique d'une
    // construction à l'autre : un ordre de `HashMap` ferait diverger deux
    // sorties du même vault, et la confrontation au manifeste rougirait sans
    // qu'aucun contenu ait changé.
    let mut proses_dans_les_formes: Vec<(String, String)> = fiches
        .values()
        .flat_map(|f| {
            f.refus_de_formes
                .iter()
                .map(|ligne| (f.titre.clone(), ligne.clone()))
        })
        .collect();
    proses_dans_les_formes.sort();

    // **Déclaré n'est pas défini.** `tagged` dit que le terme est balisé (§2.5),
    // `definition` qu'il a un champ sémantique (§3). Un terme peut avoir l'un
    // sans l'autre : il paraît alors en or, il est touchable, et sa fiche
    // n'apprend rien.
    let sans_definition: Vec<String> = glossary
        .iter()
        .filter(|e| e.tagged && e.definition.is_none())
        .map(|e| e.title.clone())
        .collect();

    let lu = read_chapters(&corpus);
    // Les libellés des sections que la table publique ne connaît pas — celles
    // de l'atelier —, lus dans le vault qu'on construit. Voir
    // `config::read_declared_sections`.
    let declared_sections = crate::config::read_declared_sections(&racine);
    // Les noms courts, lus au même endroit — voir `config::read_short_names`.
    let short_names = crate::config::read_short_names(&racine);
    let mut corpora = assemble(
        &skeleton,
        &lu.chapters,
        &book_names,
        &declared_sections,
        &short_names,
    );

    // **Les renvois se lient après l'assemblage, et il n'y a pas le choix.**
    //
    // Résoudre « Bereshit 9:5 » demande de savoir quelle unité couvre 9:1-17,
    // donc de connaître **toutes** les plages du corpus. On ne peut pas le
    // faire en lisant un chapitre : à ce moment-là, on ignore encore ce que
    // contiennent les autres.
    {
        let index = renvois::Index::nouveau(&corpora);
        for corpus in &mut corpora {
            for mode in &mut corpus.modes {
                for livre in &mut mode.books {
                    // `intro` **et** `chapters` : un livre peut n'être qu'une
                    // intro — `chazon-avraham` n'a aucun chapitre —, et un
                    // renvoi écrit là n'était lié nulle part.
                    for unite in unites_mut(livre) {
                        let origine = unite.id.clone();
                        renvois::lier(&mut unite.blocks, &index, &origine);
                        // La même table, pour les nœuds que `lier` ne voit
                        // plus : une référence reconnue à la lecture n'est
                        // plus du texte nu quand il passe. Et sur l'unité
                        // entière, pas seulement son corps — les notes de pied
                        // et les titres en portent aussi.
                        renvois::resoudre_l_unite(unite, &index);
                    }
                }
            }
        }
    }
    // **Le lemme canonique, écrit dans le nœud livré.**
    //
    // Sans ce passage, `**gibborim**` sort avec `lemma: "gibborim"` alors que
    // l'entrée s'appelle `gibbor` : la résolution par `form_index` n'existait
    // que pour compter les occurrences, et le nœud que la liseuse reçoit ne la
    // voyait jamais. Deux cent vingt-quatre liens livrés n'ouvraient rien, dont
    // cent trente-trois dans des corps de chapitre.
    //
    // Ici plutôt que dans le tokeniseur : `inline.rs` ne connaît pas le
    // glossaire, et lui passer la table le ferait dépendre de ce qu'il sert à
    // produire.
    {
        let formes: BTreeMap<String, String> = form_index
            .iter()
            .map(|(f, l)| (f.clone(), l.clone()))
            .collect();
        for corpus in &mut corpora {
            for mode in &mut corpus.modes {
                for livre in &mut mode.books {
                    for unite in unites_mut(livre) {
                        controles::canoniser(&mut unite.blocks, &formes);
                        if let Some(pied) = &mut unite.footer {
                            controles::canoniser(&mut pied.notes, &formes);
                        }
                    }
                }
            }
        }
    }

    // **Les Shemot sans fiche**, relevés sur le corpus assemblé — donc sur ce
    // que le lecteur verra, et non sur ce que le vault contient. Un renvoi dans
    // une unité non publiée ne doit pas figurer dans la liste de travail.
    let noms_de_fiches: HashSet<String> = fiches.keys().cloned().collect();
    let mut shemot_sans_fiche: Vec<String> = Vec::new();
    for corpus in &corpora {
        for mode in &corpus.modes {
            for livre in &mode.books {
                for unite in unites(livre) {
                    for bloc in &unite.blocks {
                        match bloc {
                            Block::Para { nodes } | Block::Heading { nodes, .. } => {
                                collect_shemot_sans_fiche(
                                    nodes,
                                    &noms_de_fiches,
                                    &mut shemot_sans_fiche,
                                )
                            }
                            Block::Verses { verses } => {
                                for v in verses {
                                    collect_shemot_sans_fiche(
                                        &v.nodes,
                                        &noms_de_fiches,
                                        &mut shemot_sans_fiche,
                                    )
                                }
                            }
                            _ => {}
                        }
                    }
                }
            }
        }
    }
    shemot_sans_fiche.sort();
    shemot_sans_fiche.dedup();

    // **L'intro compte autant qu'un chapitre.** Trois parcours l'oubliaient —
    // celui-ci, celui des Shemot sans fiche, et le lieur de renvois — alors que
    // le rendu, lui, y arrivait. Deux chemins sur la même donnée, l'un complet
    // et l'autre non : le lecteur voyait un nom en terre brûlée, le touchait,
    // et la feuille ne trouvait rien.
    //
    // `Yaho'el` était le seul lemme du corpus à n'exister que dans une intro,
    // rendu huit fois et indexé zéro. `chazon-avraham` n'a **aucun chapitre** :
    // tout son contenu est une intro, et ses six autres Shemot n'étaient
    // sauvés que par leurs occurrences ailleurs. Relevé par la session du
    // vault, en comparant les lemmes rendus dans `dist/books` à l'index.
    //
    // **Toute fiche de Shem est livrée, qu'un `[[…]]` l'atteigne ou non.**
    //
    // Décision de Gloire du 23 décembre 2026, qui renverse celle d'avant :
    // « chaque personne, sans exception ». La règle précédente ne publiait que
    // les porteurs qu'une unité ou une fiche publiée nommait — embarquer les
    // autres, disait-elle, ferait payer au lecteur des noms qu'aucune unité
    // écrite ne prononce. Mais le lexique des personnes est une œuvre en soi :
    // le vault en écrit près de trois mille, et le lecteur doit pouvoir ouvrir
    // n'importe lequel, y compris celui d'un livre que l'ONT n'a pas encore
    // traduit. La carte des personnes, qui rattache les mots du texte hébreu à
    // leur fiche, en dépend : elle désigne des porteurs de toute la Bible.
    //
    // Est livrée comme Shem **toute fiche qui nomme un porteur** — voir
    // `reference::names_a_bearer` — **et qui n'est pas un lemme du glossaire**,
    // plus, comme avant, toute fiche qu'un `[[…]]` du publié atteint (`gan` est
    // un lemme du glossaire *et* un lieu nommé `[[Gan]]`).
    //
    // Le relevé du corpus reste donc : il ne décide plus des porteurs, il
    // décide des fiches de mots qu'un `[[…]]` désigne.
    let mut named_in_corpus: Vec<String> = Vec::new();
    for corpus in &corpora {
        for mode in &corpus.modes {
            for livre in &mode.books {
                for unite in unites(livre) {
                    for bloc in &unite.blocks {
                        // **Toute la prose, citations, listes et tableaux
                        // compris.** Seuls les paragraphes, titres et versets
                        // étaient lus : un nom posé dans une citation en
                        // retrait n'était « employé » nulle part, sa fiche ne
                        // partait pas, et son lien ouvrait dans le vide —
                        // relevé par la session du vault le 17/12/26 (« 1099
                        // nœuds touchables hors de portée »).
                        match bloc {
                            Block::Para { nodes }
                            | Block::Heading { nodes, .. }
                            | Block::Quote { nodes } => {
                                collect_shem_lemmes(nodes, &mut named_in_corpus)
                            }
                            Block::Verses { verses } => {
                                for v in verses {
                                    collect_shem_lemmes(&v.nodes, &mut named_in_corpus)
                                }
                            }
                            Block::List { items, .. } => {
                                for item in items {
                                    collect_shem_lemmes(item, &mut named_in_corpus)
                                }
                            }
                            Block::Table { headers, rows } => {
                                for cellule in headers.iter().chain(rows.iter().flatten()) {
                                    collect_shem_lemmes(cellule, &mut named_in_corpus)
                                }
                            }
                            Block::Rule => {}
                        }
                    }
                }
            }
        }
    }
    named_in_corpus.sort();
    named_in_corpus.dedup();
    let shemot_employes = delivered_shemot(&fiches, &glossary, named_in_corpus);
    // Une fiche de mot qu'un `[[…]]` désigne part déjà comme Shem — `[[Gan]]`
    // vers `gan`. La livrer aussi comme mot courant la mettrait deux fois au
    // Lexique, sous deux espèces.
    {
        let comme_shem: HashSet<&str> = shemot_employes.iter().map(String::as_str).collect();
        glossary.retain(|e| e.source_section.is_some() || !comme_shem.contains(e.lemma.as_str()));
    }

    // Une fiche de mot ne peut plus être orpheline : toute fiche qui n'est ni
    // de porteur ni la feuille de prononciation part, comme terme ou comme
    // Shem. La garde porte désormais sur ce qui les ouvre (voir
    // `unnumbered_everyday_words`).
    let mots_sans_numero = unnumbered_everyday_words(&glossary);

    let mut shemot: Vec<ShemEntry> = shemot_employes
        .iter()
        .filter_map(|lemme| {
            fiches.get(lemme).map(|fiche| ShemEntry {
                lemma: lemme.clone(),
                title: fiche.titre.clone(),
                definition: fiche.blocs.clone(),
                // **La Source traverse jusqu'à l'entrée émise.** Elle s'arrêtait
                // ici : le vault l'écrit dans 119 fiches de Shem, et le champ
                // n'existait pas pour la porter.
                strong: fiche.source.as_ref().and_then(|s| s.strong.clone()),
                hebrew: fiche.source.as_ref().map(|s| s.hebreu.clone()),
                greek: fiche.greek.clone(),
                source_forms: fiche.source_forms.clone(),
                natures: fiche.shem_natures.clone(),
                language: fiche.language.clone(),
                // Remplis par `with_occurrence_stats`, une fois l'index bâti.
                forms: Vec::new(),
                body_count: None,
                gloss_count: None,
            })
        })
        .collect();

    // **Les fiches de Shem traduites**, rangées dans l'ordre de `shemot` et
    // réduites aux fiches livrées : une traduction de fiche que le français
    // ne livre pas n'a personne pour l'ouvrir.
    //
    // Elles traversent **toutes les passes qui suivent**, aux côtés des
    // fiches françaises — canonisation, niveau 3, renvois. Une passe qui
    // oublierait les traductions rendrait en anglais des mots dorés inertes,
    // là même où le français les rend touchables.
    let mut translated_shemot: Vec<(String, Vec<shem_parts::TranslatedCard>)> = translated_fiches
        .iter()
        .map(|(language, by_key)| (language.clone(), shem_parts::translated(&shemot, by_key)))
        .collect();

    // **Les mots d'or traduits**, lus dans les mêmes dossiers que les fiches
    // de Shem — `traductions/<langue>/lexique/berit.md` — et joints par la
    // même clé. Ils n'étaient pas émis : un lecteur en anglais qui touchait un
    // mot d'or lisait du français. Eux aussi traversent toutes les passes qui
    // suivent.
    let mut translated_glossary: Vec<(String, Vec<shem_parts::TranslatedCard>)> = translated_fiches
        .iter()
        .map(|(language, by_key)| {
            (
                language.clone(),
                shem_parts::translated_glossary(&glossary, by_key),
            )
        })
        .filter(|(_, entries)| !entries.is_empty())
        .collect();

    // **Les fiches de Shemot aussi.** Oubliées au premier essai, et le contrôle
    // l'a dit : après avoir canonisé le corps et les fiches de glossaire, il
    // restait dix-huit liens morts, **tous dans des fiches de la couche des
    // Shemot** — `lexique/avraham`, `lexique/bet-el`, `lexique/gilgamesh`.
    //
    // Elles portent des `**intraduisibles**` comme n'importe quelle prose, et
    // elles sont livrées et touchables. Une correction qui s'arrête au
    // glossaire laisse la moitié du lexique dans l'état qu'elle vient de
    // condamner.
    {
        let formes: BTreeMap<String, String> = form_index
            .iter()
            .map(|(f, l)| (f.clone(), l.clone()))
            .collect();
        for e in &mut shemot {
            controles::canoniser(&mut e.definition, &formes);
        }
        for e in translated_shemot
            .iter_mut()
            .chain(translated_glossary.iter_mut())
            .flat_map(|(_, entries)| entries)
        {
            controles::canoniser(&mut e.definition, &formes);
        }
    }

    // Les fiches sont livrées comme le corps, et leurs `**…**` sont touchables.
    {
        let formes: BTreeMap<String, String> = form_index
            .iter()
            .map(|(f, l)| (f.clone(), l.clone()))
            .collect();
        for e in &mut glossary {
            if let Some(d) = &mut e.definition {
                controles::canoniser(d, &formes);
            }
            if let Some(n) = &mut e.tagging_note {
                controles::canoniser(n, &formes);
            }
        }
    }

    // **Le niveau 3 devient touchable.**
    //
    // Le lecteur lit `(*chesed* / חֶסֶד)`, il est dessus, et rien ne répondait —
    // alors que le même mot balisé `**chesed**` trente lignes plus haut ouvre
    // sa fiche. L'appareil s'arrêtait au corps du texte, à l'endroit précis où
    // le lecteur le demande.
    //
    // **Ici et pas ailleurs, pour deux raisons.** Le tokeniseur ne connaît pas
    // le glossaire — lui passer la table le ferait dépendre de ce qu'il sert à
    // produire. Et surtout : à ce point-ci, `shemot` et `glossary` sont ceux
    // qui seront **livrés**. Résoudre plus tôt, contre les fiches du disque,
    // minterait un lien vers une fiche qu'aucun `[[…]]` n'emploie et qui
    // n'entre donc pas dans `shemot.json` : un mot doré qui n'ouvre rien.
    //
    // Le détail de la décision — et de ce qu'on refuse de deviner — vit dans
    // `niveau_trois.rs`.
    let (restes_du_niveau_trois, translit_index) = {
        // Une fiche de Shem déclare ses formes comme les autres : *Kūsh* ouvre
        // `Koush`, que sa clé seule ne laisse pas retrouver.
        let published: HashSet<String> = shemot.iter().map(|e| e.lemma.clone()).collect();
        let (shem_forms, _) = forms_declared_by_cards(
            published
                .iter()
                .filter_map(|l| fiches.get(l).map(|f| (l.as_str(), f.formes.as_slice()))),
            &published,
        );
        let index = niveau_trois::Index::nouveau(
            glossary.iter().map(|e| e.lemma.clone()),
            form_index.iter().map(|(f, l)| (f.clone(), l.clone())),
            published
                .iter()
                .map(|l| (l.clone(), l.clone()))
                .chain(shem_forms),
        );
        let mut restes = niveau_trois::Restes::default();
        for corpus in &mut corpora {
            for mode in &mut corpus.modes {
                for livre in &mut mode.books {
                    for unite in unites_mut(livre) {
                        niveau_trois::resoudre_l_unite(unite, &index, &mut restes);
                    }
                }
            }
        }
        // Les fiches aussi : elles sont livrées et lues comme le corps, et
        // elles écrivent du niveau 3 plus densément que lui. S'arrêter au
        // corpus laisserait inerte l'endroit même où l'on explique un mot.
        for e in &mut shemot {
            niveau_trois::resoudre(&mut e.definition, &index, &mut restes);
        }
        // Les traductions aussi, mais leurs restes ne vont pas au rapport :
        // il parle du vault français, et l'anglais y doublerait chaque ligne.
        let mut restes_des_traductions = niveau_trois::Restes::default();
        for e in translated_shemot
            .iter_mut()
            .chain(translated_glossary.iter_mut())
            .flat_map(|(_, entries)| entries)
        {
            niveau_trois::resoudre(&mut e.definition, &index, &mut restes_des_traductions);
        }
        for e in &mut glossary {
            if let Some(d) = &mut e.definition {
                niveau_trois::resoudre(d, &index, &mut restes);
            }
            if let Some(n) = &mut e.tagging_note {
                niveau_trois::resoudre(n, &index, &mut restes);
            }
        }
        (restes, index)
    };
    // **Les renvois des fiches, résolus comme ceux des livres.**
    //
    // Le lexique et les noms propres citent des passages — « Genèse 1:1 »,
    // « Psaumes 16:7 » — et la passe des livres ne les voyait pas : ils
    // sortaient sans `cible` ni `usfm`, inertes là même où l'on explique un
    // mot. Mesuré le 16 décembre 2026 sur le corpus public : 197 renvois
    // reçus, dont 74 vers la Genèse, qui est traduite.
    {
        let index = renvois::Index::nouveau(&corpora);
        for e in &mut shemot {
            renvois::resoudre_les_references(&mut e.definition, &index);
        }
        // Écrits dans la langue de la fiche — « *Genesis* 12:3 » —, ils se
        // résolvent par la table des noms reçus, voir `usfm::RECEIVED_BOOKS`.
        for e in translated_shemot
            .iter_mut()
            .chain(translated_glossary.iter_mut())
            .flat_map(|(_, entries)| entries)
        {
            renvois::resoudre_les_references(&mut e.definition, &index);
        }
        for e in &mut glossary {
            if let Some(d) = &mut e.definition {
                renvois::resoudre_les_references(d, &index);
            }
            if let Some(n) = &mut e.tagging_note {
                renvois::resoudre_les_references(n, &index);
            }
        }
    }
    // Le corpus se fige ici — après la dernière passe qui le retouche. Les
    // relevés d'entre-temps ne font que le lire.
    let corpora = corpora;
    let shemot = shemot;
    let translated_shemot = translated_shemot;
    let translated_glossary = translated_glossary;

    // **Les chuqqot**, lues des deux arbres et publiées d'un seul.
    //
    // La garde vit dans `chuqqot::lire` et non ici : un brouillon n'entre
    // jamais dans la valeur publiée, donc aucun chemin d'écriture ne peut le
    // reprendre par mégarde. Voir l'en-tête du module pour la décision de
    // l'auteur et sa raison.
    let mut chuqqot = chuqqot::lire(&racine, &corpus, &arbres());
    // Leurs renvois aussi : sans `usfm`, aucun renvoi de l'onglet Ḥuqqot ne
    // s'ouvrait dans une Bible externe. Mesuré le 16 décembre 2026 : 281
    // renvois, aucun code de livre.
    {
        let index = renvois::Index::nouveau(&corpora);
        for c in &mut chuqqot.publiees {
            renvois::resoudre_les_references(&mut c.blocks, &index);
        }
    }
    // Leurs mots aussi, comme ceux des unités et des fiches : sans ces deux
    // passes, une forme fléchie y gardait un lemme qu'aucune fiche livrée ne
    // porte, et le mot doré n'ouvrait rien (#1172).
    {
        let formes: BTreeMap<String, String> = form_index
            .iter()
            .map(|(f, l)| (f.clone(), l.clone()))
            .collect();
        // Le rapport suit le corpus publié ; les ḥuqqot n'y ajoutent pas leurs
        // translittérations non résolues.
        let mut unreported = niveau_trois::Restes::default();
        for c in &mut chuqqot.publiees {
            controles::canoniser(&mut c.blocks, &formes);
            niveau_trois::resoudre(&mut c.blocks, &translit_index, &mut unreported);
        }
    }
    let chuqqot = chuqqot;

    let shem_lemmas: HashSet<String> = shemot.iter().map(|s| s.lemma.clone()).collect();
    let mut indexed = index_occurrences(
        &lu.chapters,
        &mut glossary,
        &form_index,
        &shem_lemmas,
        &greek_keys,
    );
    let order = ReadingOrder::new(
        corpora
            .iter()
            .flat_map(|c| c.modes.iter().flat_map(|m| m.books.iter()))
            .map(|b| b.id.as_str()),
        &lu.chapters,
    );
    order.sort(&mut indexed.occurrences);
    order.sort(&mut indexed.shem_occurrences);
    let shemot = with_occurrence_stats(shemot, &indexed.shem_occurrences);

    let books: Vec<&Book> = corpora
        .iter()
        .flat_map(|c| c.modes.iter().flat_map(|m| m.books.iter()))
        .collect();
    let written: Vec<&&Book> = books.iter().filter(|b| !b.empty).collect();

    let _ = fs::remove_dir_all(&sortie);
    let mut bytes = 0usize;

    // Chaque fichier est écrit depuis sa forme de `schema`, et non depuis un
    // `json!` monté à la main. La différence n'est pas cosmétique : une clé
    // mal orthographiée dans un `json!` passe la compilation et ne se voit
    // qu'à la lecture, chez la liseuse, sous la forme d'un champ manquant.
    bytes += write_json(
        &sortie.join("corpus.json"),
        &CorpusFile {
            schema: 1,
            corpora: corpora
                .iter()
                .map(|c| CorpusOutline {
                    id: c.id.clone(),
                    title: c.title.clone(),
                    french: c.french.clone(),
                    glose: c.glose.clone(),
                    order: c.order,
                    modes: c
                        .modes
                        .iter()
                        .map(|m| ModeOutline {
                            id: m.id.clone(),
                            title: m.title.clone(),
                            french: m.french.clone(),
                            glose: m.glose.clone(),
                            order: m.order,
                            groups: m.groups.clone(),
                            books: m.books.iter().map(outline).collect(),
                        })
                        .collect(),
                })
                .collect(),
        },
    )
    .map_err(|e| e.to_string())?;

    for book in &written {
        bytes += write_json(
            &sortie.join("books").join(format!("{}.json", book.id)),
            *book,
        )
        .map_err(|e| e.to_string())?;
    }

    // Écrit même vide : un fichier absent et un fichier sans entrée ne se
    // distinguent pas côté liseuse, et l'un des deux voudrait dire « le réseau
    // a échoué ».
    bytes += write_json(
        &sortie.join("chuqqot.json"),
        &ChuqqotFile {
            schema: 1,
            entries: chuqqot.publiees.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    bytes += write_json(
        &sortie.join("shemot.json"),
        &ShemotFile {
            schema: 1,
            entries: shemot.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    // **Les mêmes fiches, partagées** — un index sans corps et une part par
    // lettre. `shemot.json` ci-dessus reste émis entier : le site le compile
    // dans son binaire, et les versions de l'app déjà installées le lisent.
    // Voir `shem_parts`.
    let decoupe = shem_parts::split(&shemot);
    let dossier_des_parts = sortie.join(shem_parts::SHEMOT_DIR);
    bytes += write_json(
        &dossier_des_parts.join(shem_parts::INDEX_FILE),
        &decoupe.index,
    )
    .map_err(|e| e.to_string())?;
    for (cle, part) in &decoupe.parts {
        bytes += write_json(&dossier_des_parts.join(format!("{cle}.json")), part)
            .map_err(|e| e.to_string())?;
    }

    // **Les fiches traduites, une langue par dossier** — `shemot/en/index.json`
    // pour les titres, `shemot/en/<part>.json` pour les corps, sous la même
    // clé de part que le français. Une fiche non traduite n'y est pas : la
    // liseuse retombe sur le français, fiche par fiche.
    for (language, entries) in &translated_shemot {
        let split = shem_parts::split_translation(entries);
        let dossier = dossier_des_parts.join(language);
        bytes += write_json(&dossier.join(shem_parts::INDEX_FILE), &split.index)
            .map_err(|e| e.to_string())?;
        for (cle, part) in &split.parts {
            bytes += write_json(&dossier.join(format!("{cle}.json")), part)
                .map_err(|e| e.to_string())?;
        }
    }

    // Le lexique grec : un index lu à l'ouverture, des parts sous 200 Ko lues
    // à l'ouverture d'une fiche. Rien n'est écrit sans fiches — le vault
    // d'avant le grec rend le même `dist/` qu'avant. Voir `greek_lexicon`.
    if !fiches_grecques.is_empty() {
        let lexique = crate::greek_lexicon::split(&fiches_grecques, &tables_grecques);
        let dossier = sortie
            .join(crate::schema::LEXIQUES_DIR)
            .join(crate::greek_lexicon::LANGUAGE);
        bytes += write_json(&dossier.join(shem_parts::INDEX_FILE), &lexique.index)
            .map_err(|e| e.to_string())?;
        for (cle, part) in &lexique.parts {
            bytes += write_json(&dossier.join(format!("{cle}.json")), part)
                .map_err(|e| e.to_string())?;
        }
    }

    let mut translated_pronunciations: Vec<String> = Vec::new();
    // La feuille de prononciation, quand le vault la porte.
    //
    // Absente, on n'écrit rien : la liseuse a un état vide qui dit ce qu'elle
    // attend. Écrire un fichier au titre correct et au corps vide lui ferait
    // croire qu'elle a reçu quelque chose.
    if let Some(feuille) = fiches.get(PRONONCIATION) {
        // **Le titre vient du `#` de tête, pas du nom de fichier.**
        //
        // `read_fiches` donne pour titre le nom du fichier, et c'est juste pour
        // une fiche de lemme : `chesed.md` s'affiche « chesed ». Une feuille,
        // elle, porte une phrase — « Comment se prononce ce qui est écrit » —
        // et le nom du fichier n'en est que le rangement.
        //
        // Sans ça, le Mac affichait « prononciation » en titre de carte.
        // Le `#` de tête est **écarté par `read_fiches`** — le titre d'une
        // fiche vient de son nom de fichier, et le répéter en tête ferait
        // doublon. Pour cette feuille, c'est l'inverse : le nom du fichier
        // n'est qu'un rangement, la phrase du `#` est le titre.
        //
        // On le relit donc à la source plutôt que de changer `read_fiches`,
        // dont trois cent trente-quatre fiches dépendent.
        let titre = std::fs::read_to_string(
            racine
                .join(crate::config::LEXIQUE)
                .join(format!("{PRONONCIATION}.md")),
        )
        .ok()
        .and_then(|t| {
            t.lines()
                .find(|l| l.starts_with("# "))
                .map(|l| l[2..].trim().to_string())
        })
        .unwrap_or_else(|| feuille.titre.clone());
        let index = renvois::Index::nouveau(&corpora);
        bytes += write_json(
            &sortie.join("prononciation.json"),
            &PrononciationFile {
                schema: 1,
                title: titre.clone(),
                blocks: pronunciation_blocks(&feuille.blocs, &index),
            },
        )
        .map_err(|e| e.to_string())?;

        // **La feuille traduite, un fichier par langue** —
        // `prononciation/en.json`, de `traductions/en/lexique/prononciation.md`.
        // Elle sortait en français seul, alors que le vault la traduit. Une
        // langue qui ne la traduit pas n'a pas de fichier : la liseuse garde
        // la française, entière.
        let dossier = sortie.join(PRONUNCIATION_DIR);
        for (language, by_key) in &translated_fiches {
            if let Some(sheet) = by_key.get(PRONONCIATION) {
                bytes += write_json(
                    &dossier.join(format!("{language}.json")),
                    &translated_pronunciation(sheet, &titre, &index),
                )
                .map_err(|e| e.to_string())?;
                translated_pronunciations.push(language.clone());
            }
        }
    }

    bytes += write_json(
        &sortie.join("glossary.json"),
        &GlossaryFile {
            schema: 1,
            entries: glossary.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    // **Les mots d'or traduits, une langue par dossier** —
    // `glossary/en/index.json` pour les titres et la part de chaque fiche,
    // `glossary/en/<part>.json` pour les corps. Le français reste entier dans
    // `glossary.json` ; une fiche non traduite n'est pas dans le dossier, et
    // la liseuse garde la française.
    let dossier_du_glossaire = sortie.join(shem_parts::GLOSSARY_DIR);
    for (language, entries) in &translated_glossary {
        let split = shem_parts::split_glossary_translation(entries);
        let dossier = dossier_du_glossaire.join(language);
        bytes += write_json(&dossier.join(shem_parts::INDEX_FILE), &split.index)
            .map_err(|e| e.to_string())?;
        for (cle, part) in &split.parts {
            bytes += write_json(&dossier.join(format!("{cle}.json")), part)
                .map_err(|e| e.to_string())?;
        }
    }

    bytes += write_json(
        &sortie.join("occurrences.json"),
        &OccurrencesFile {
            schema: 1,
            by_lemma: indexed.occurrences.clone(),
            by_shem: indexed.shem_occurrences.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    // L'index de recherche : un enregistrement par verset, titre ou paragraphe.
    let mut search_records: Vec<SearchRecord> = Vec::new();
    for book in &written {
        for unit in unites(book) {
            search_records.extend(index_chapter(unit));
        }
    }
    bytes += write_json(
        &sortie.join("search.json"),
        &SearchFile {
            schema: 1,
            records: search_records.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    // ── La couche des langues sources ────────────────────────────────────
    //
    // Facultative : un vault sans `sources/` construit comme avant. Ce n'est
    // pas une branche morte — c'est ce qui fait que la chaîne du site et de
    // l'app n'est pas otage de cette couche-ci.
    let numero_vers_slug: BTreeMap<u32, String> =
        skeleton.iter().map(|b| (b.slot, b.id.clone())).collect();
    let transmissions = crate::sources::lire_transmissions(&racine)?;
    let unites_toutes: Vec<crate::schema::Chapter> =
        written.iter().flat_map(|b| unites(b).cloned()).collect();

    // **La jointure d'un mot source à sa fiche se construit ici**, et pas dans
    // `sources`, parce que c'est ici que le glossaire existe. Le module des
    // sources n'a pas à savoir d'où viennent les fiches — il reçoit une table
    // et s'en sert.
    let mut liaison = crate::sources::LiaisonDesMots::nouvelle(
        glossary
            .iter()
            .map(|e| {
                crate::sources::FichePourLaJointure {
                    lemme: e.lemma.as_str(),
                    // **`hebreu_de_la_fiche` en repli, et les deux champs ne disent
                    // pas la même chose.**
                    //
                    // `hebrew` vient de la puce du §2.5, entre parenthèses ; celle-ci
                    // vient de la section `## Source` de la fiche. La puce de **YHWH
                    // est volontairement nue**, le §7 réservant son traitement — donc
                    // le nom divin n'avait aucune forme à comparer, et l'arbitre le
                    // laissait inerte.
                    //
                    // Mesuré : 14 fiches sur 158 sont dans ce cas, dont `yhwh` et
                    // `yhwh-elohim`, et à elles deux elles portaient **95 des 144 mots
                    // inertes** de Bereshit. J'allais demander au vault d'écrire ce
                    // qu'il avait déjà écrit, sous un autre nom de champ — c'est la
                    // session du vault qui l'a relevé.
                    //
                    // Le §3 d'abord quand il existe : il est le lieu du terme, la
                    // fiche est le lieu du mot.
                    hebreu: e
                        .hebrew
                        .as_deref()
                        .or(e.hebreu_de_la_fiche.as_deref())
                        .filter(|_| !display_only_hebrew.contains(&e.lemma)),
                    strong: e.strong.as_deref(),
                    shem: false,
                }
            })
            // **Et les Shemot, par la même porte.**
            //
            // Le témoin ne sait pas qu'un mot est un concept ou un porteur : il dit un
            // numéro et une forme. La jointure n'a donc pas à connaître deux chemins —
            // seule la **cible** diffère, `ont://shem/` au lieu de `ont://term/`.
            //
            // Elles n'y entraient pas, et 350 noms propres de la Genèse restaient
            // muets au toucher : Noach, Sarai, Lot, Nachor. Leur fiche existait, elle
            // déclarait son numéro, et la table qui joint ne l'avait jamais vue.
            .chain(shemot.iter().map(shem_for_linking)),
    );
    // Les mots courants cèdent leur mot à un construit voisin — voir
    // `rendre_aux_construits`. Ce sont les entrées sans section (#967).
    liaison.mots_courants(
        glossary
            .iter()
            .filter(|e| e.source_section.is_none())
            .map(|e| e.lemma.as_str()),
    );

    // **La translittération des mots sources se récolte ici, sur le corpus
    // assemblé**, pour la même raison que la ligne d'au-dessus : c'est ici que
    // les deux moitiés existent en même temps. Les couples
    // `(*bereshit* / בְּרֵאשִׁית)` vivent dans les apparats du niveau 3, donc dans
    // les unités ; les mots à translittérer vivent dans les `.jsonl` du vault,
    // que `sources::preparer` lira à la ligne suivante.
    //
    // `unites_toutes` plutôt que `corpora` : c'est le même contenu — il en est
    // cloné — mais déjà **filtré sur le publié**, et déjà à plat. Un slot vide
    // n'a rien à dire sur un mot que le lecteur lit aujourd'hui.
    //
    // Et rien n'est inventé : ce qui manque reste absent. Voir
    // `sources::Translitterations`.
    let translitterations = crate::sources::translitterations(&unites_toutes);

    // **La carte des personnes désigne une fiche par son nom de fichier** —
    // `Ḥawwah` —, et `shemot.json` la range sous sa clé, `ḥawwah`. Le passage
    // de l'un à l'autre est `slugify`, le même que `read_fiches` applique : deux
    // chemins écrits séparément divergeraient. Seule une fiche **livrée**
    // répond ; une clé qui n'en désigne aucune arrête la construction, dans
    // `sources::attach_persons`.
    let delivered_persons: HashSet<&str> = shemot.iter().map(|e| e.lemma.as_str()).collect();
    let resolve_person = |key: &str| {
        let lemma = crate::inline::slugify(key);
        delivered_persons.contains(lemma.as_str()).then_some(lemma)
    };

    let preparation = crate::sources::preparer(
        &racine,
        &unites_toutes,
        &transmissions,
        &numero_vers_slug,
        crate::sources::WordAnnotations {
            liaison: &mut liaison,
            translitterations: &translitterations,
            resolve_person: &resolve_person,
        },
        &crate::config::genere(),
    )?;
    if let Some(sources) = &preparation {
        bytes += write_json(&sortie.join("sources/manifeste.json"), &sources.manifeste)
            .map_err(|e| e.to_string())?;
        for (relatif, livre) in &sources.fichiers {
            bytes += write_json(&sortie.join(relatif), livre).map_err(|e| e.to_string())?;
        }
        for (relatif, editions) in &sources.fichiers_editions {
            bytes += write_json(&sortie.join(relatif), editions).map_err(|e| e.to_string())?;
        }

        // **Le manifeste vient de parler de ces fichiers ; on les lui oppose.**
        //
        // Après l'écriture et non avant : un contrôle qui vérifierait la
        // promesse contre la structure en mémoire ne mesurerait que sa propre
        // cohérence. Ce qui compte est ce que le client téléchargera.
        let ecarts = crate::sources::confronter_le_manifeste(&sources.manifeste, &sortie);
        if !ecarts.is_empty() {
            return Err(format!(
                "le manifeste des sources ne décrit pas ce qui a été écrit :\n  {}",
                ecarts.join("\n  ")
            ));
        }
        for dit in &sources.ecartees {
            eprintln!("source écartée — {dit}");
        }
        for dit in &sources.releves {
            eprintln!("numérotation — {dit}");
        }
        // **Le bilan des translittérations, dit et non supposé.**
        //
        // `discordants` est celui qui prouve quelque chose : il compte les mots
        // que le verset et le corpus translittèrent différemment — exactement
        // ce que la table plate perdait. À zéro, la jointure à l'occurrence
        // n'aurait rien changé en pratique, et mieux vaudrait le savoir que
        // croire avoir corrigé quelque chose.
        let bilan = &sources.translitterations;
        eprintln!(
            "translittérations — {} formes sûres au corpus, {} refusées hors contexte ; \
             {} mots sur {} ({:.1} %) : {} par leur propre verset, {} par la table du vault, \
             {} par le corpus, dont {} que le corpus refusait et {} qu'il donnait autres",
            translitterations.retenues(),
            translitterations.refusees(),
            bilan.couverts(),
            bilan.total(),
            if bilan.total() == 0 {
                0.0
            } else {
                f64::from(bilan.couverts()) * 100.0 / f64::from(bilan.total())
            },
            bilan.par_le_verset,
            bilan.par_la_table,
            bilan.par_le_corpus,
            bilan.recuperes,
            bilan.discordants,
        );
        eprintln!(
            "personnes — {} mots du texte source rattachés à une fiche de Shem par la carte",
            sources.person_words
        );
    }

    // ── L'épreuve des plages à cheval ────────────────────────────────────
    //
    // **Ici, et nulle part ailleurs, parce que c'est le seul point du build où
    // les deux moitiés de la question existent en même temps.**
    //
    // La passe des renvois, bien plus haut, a fait *déduire* à `interne` la
    // longueur du premier chapitre de chaque plage à cheval — elle n'avait
    // que le corpus ONT sous la main. La longueur *réelle* n'apparaît qu'à la
    // ligne d'au-dessus, quand `sources::preparer` a lu les `.jsonl` du vault.
    // Confronter l'une à l'autre plus tôt serait mesurer une affirmation
    // contre rien ; plus tard, il n'y a plus de « plus tard » utile.
    //
    // Et l'on mesure bien **ce que la passe a produit** : `unites_toutes` est
    // cloné de `written`, qui emprunte `corpora` — la structure même que
    // `resoudre_l_unite` a mutée. Rien entre les deux ne touche aux
    // sous-titres ni aux versets ; seule la canonisation des lemmes passe, et
    // elle ne descend que dans les nœuds inline.
    //
    // Le verdict, lui, est prononcé tout en bas, à côté du cliquet des liens
    // morts : un échec ici laisserait `dist/report.md` non écrit, et celui qui
    // le reçoit n'aurait plus que le message pour tout relevé.
    let deductions = renvois::eprouver_les_deductions(
        &unites_toutes,
        &preparation
            .as_ref()
            .map(|s| s.longueurs_de_chapitre.clone())
            .unwrap_or_default(),
    );
    // **Non mesuré se dit, il ne se tait pas.** Un vault sans `sources/`, un
    // livre sans témoin, deux témoins qui se contredisent : l'épreuve n'a
    // alors rien à confronter, et le silence se lirait comme un succès.
    for dit in &deductions.non_mesurees {
        eprintln!("plage à cheval non mesurée — {dit}");
    }

    // ── Le vivier du verset du jour ──────────────────────────────────────
    //
    // Un fichier à part, et pas l'index de recherche : celui-ci range un texte
    // **replié** — minuscules, accents retirés — parfait pour chercher,
    // illisible pour afficher.
    //
    // Il est petit et plat pour une raison précise : un widget iOS dispose
    // d'une trentaine de mégaoctets et doit se dessiner en quelques dizaines de
    // millisecondes. Y charger `books/bereshit.json` et ses 750 Ko d'arbre
    // d'inline le ferait tomber.
    let workshop = crate::config::workshop_requested();
    let mut daily: Vec<DailyVerse> = Vec::new();
    for book in &written {
        for unit in unites(book) {
            // La règle vit ici, dans la fabrique du vivier, et pas dans chacun
            // des trois endroits qui l'affichent — sinon elle finit appliquée à
            // deux endroits sur trois.
            if !belongs_to_daily_pool(unit.status, workshop) {
                continue;
            }
            for block in &unit.blocks {
                let Block::Verses { verses } = block else {
                    continue;
                };
                for verse in verses {
                    // Le corps seul, sans l'appareil : un verset du jour se lit
                    // d'une traite, et les gloses font parfois quarante mots.
                    let text = tidy(&plain_text(&verse.nodes, PlainOptions::default()));
                    // Une fenêtre de longueur, et rien de plus savant. Trop
                    // court, le verset est une amorce sans sens propre ; trop
                    // long, il déborde du widget et arrive tronqué dans une
                    // notification.
                    //
                    // Comptée en **caractères** : en octets, un verset riche en
                    // hébreu serait écarté à tort, chaque lettre en pesant deux.
                    let longueur = text.chars().count();
                    if !(110..=300).contains(&longueur) {
                        continue;
                    }
                    daily.push(DailyVerse {
                        b: book.id.clone(),
                        c: unit.id.clone(),
                        n: verse.n,
                        r: format!("{}:{}", unit.title, verse.n),
                        t: text,
                    });
                }
            }
        }
    }
    bytes += write_json(
        &sortie.join("daily.json"),
        &DailyFile {
            schema: 1,
            verses: daily,
        },
    )
    .map_err(|e| e.to_string())?;

    let stats = BuildStats {
        books: books.len() as u32,
        books_written: written.len() as u32,
        chapters: written.iter().map(|b| b.chapters.len() as u32).sum(),
        intros: written.iter().filter(|b| b.intro.is_some()).count() as u32,
        verses: written
            .iter()
            .map(|b| b.chapters.iter().map(|c| c.verse_count).sum::<u32>())
            .sum(),
        glossary_entries: glossary.len() as u32,
        occurrences: indexed.occurrences.values().map(Vec::len).sum::<usize>() as u32,
        unknown_terms: indexed.unknown.keys().cloned().collect(),
        unused_entries: glossary
            .iter()
            .filter(|e| e.tagged && e.count == 0)
            .map(|e| e.lemma.clone())
            .collect(),
    };

    bytes += write_json(
        &sortie.join("manifest.json"),
        &Manifest {
            schema: 1,
            contrat: crate::schema::CONTRAT_DES_NOEUDS,
            // L'estampille du **contenu**, pas de la compilation — la date du
            // dernier commit du vault, passée par `ONT_GENERE`.
            //
            // Le déterminisme est intact : deux exécutions sur le même vault
            // rendent la même date, donc le même octet, donc aucun
            // retéléchargement inutile. Un horodatage de build l'aurait rompu.
            //
            // Elle n'a servi à rien jusqu'au jour où un bundle est devenu plus
            // récent que le corpus publié. Une empreinte dit que deux corpus
            // diffèrent ; elle ne dit jamais lequel vient après.
            generated_at: crate::config::genere(),
            // **Le nom du vault, pas son chemin.**
            //
            // Le chemin absolu de la machine qui bâtit se retrouvait dans un
            // fichier committé : il basculait d'un contributeur à l'autre —
            // `ONTBibleApp/` chez l'un, `ONTBibleApp-android/` chez l'autre —
            // et faisait diverger la sortie de deux builds du même vault, ce qui
            // contredit le déterminisme que tout le reste tient. Il révélait
            // aussi l'arborescence du disque de qui publie.
            //
            // Personne ne le lit — ni les liseuses, ni le site. Il sert à dire
            // **de quel vault** un corpus vient, et le nom du dossier suffit.
            vault: racine
                .file_name()
                .map(|n| n.to_string_lossy().to_string())
                .unwrap_or_default(),
            stats: stats.clone(),
        },
    )
    .map_err(|e| e.to_string())?;

    // **Les deux contrôles se calculent sur ce qui vient d'être écrit.**
    //
    // Pas sur le vault, pas sur une structure intermédiaire : sur les mêmes
    // valeurs que `write_json` a sérialisées quelques lignes plus haut. C'est
    // toute leur raison d'être — le rapport rendait `0` en normalisant
    // autrement que le fichier livré.
    let unites_publiees: Vec<&Chapter> = written.iter().flat_map(|b| unites(b)).collect();
    let liens_morts = controles::liens_morts(
        &unites_publiees,
        &glossary,
        &shemot,
        &chuqqot.publiees,
        &greek_keys,
    );
    let hors_de_portee = controles::hors_de_portee(&unites_publiees);
    let formes_partagees = controles::formes_a_deux_proprietaires(&glossary);
    let deux_couches = controles::lemmes_des_deux_couches(&glossary, &shemot);
    // **Les introductions sont hors de ce contrôle, et par construction.**
    //
    // Le §2.7 leur donne exactement la fonction inverse : elles portent le
    // cadre *une fois, en amont*, « afin que le corps garde la voix vécue et
    // que les gloses restent légères ». Une feuille d'introduction sans glose
    // fait donc son travail. La signaler, c'est reprocher à une chose d'être
    // ce qu'elle doit être — et six intros signalées d'office suffiraient à
    // faire de cette section un bruit qu'on cesse de lire.
    let mut densites: Vec<controles::Densite> = written
        .iter()
        .flat_map(|b| b.chapters.iter())
        .map(controles::densite)
        .collect();
    densites.sort_by(|a, b| {
        a.pour_mille()
            .partial_cmp(&b.pour_mille())
            .unwrap_or(std::cmp::Ordering::Equal)
    });

    // **Le cliquet, posé après l'écriture du rapport et avant de rendre.**
    //
    // Après, pour que `dist/report.md` existe quand l'échec survient : sans
    // lui, celui qui reçoit l'échec n'a que le nombre et doit refaire à la main
    // le relevé que le pipeline vient de faire.
    // ── Ce qui est émis, et ce que les liseuses lisent ───────────────────
    //
    // Le relevé se fait **ici**, sur `dist/` déjà écrit : tout ce que le build
    // émet l'est plus haut, et le seul fichier qui manque encore est
    // `report.md` — celui qui va porter ce relevé. `emissions` le sait et
    // l'exempte ; sans quoi le contrôle s'accuserait lui-même à chaque build.
    //
    // Le module se branche par **deux lignes seulement**, et c'est délibéré :
    // sa section s'ajoute au rapport après coup au lieu de passer par
    // `Anomalies`. Deux autres sessions travaillent dans ce fichier ; leur
    // imposer un conflit de fusion sur une structure partagée, pour une section
    // qui n'a besoin d'aucune de ses données, serait un coût sans contrepartie.
    let ecarts_d_emission = emissions::rapprocher(
        &emissions::relever_dist(&sortie).map_err(|e| e.to_string())?,
        &emissions::lire_les_sources(&emissions::racine_du_depot()),
    );

    let mut rapport = format_report(
        &corpora,
        &glossary,
        &Anomalies {
            issues: &lu.issues,
            unknown: &indexed.unknown,
            superseded: &lu.superseded,
            mots_sans_numero: &mots_sans_numero,
            ors_morts: &ors_morts,
            proses_dans_les_formes: &proses_dans_les_formes,
            formes_disputees: &formes_disputees,
            shemot_sans_fiche: &shemot_sans_fiche,
            niveau_trois: &restes_du_niveau_trois,
            chuqqot_en_attente: &chuqqot.en_attente,
            chuqqot_ecarts: &chuqqot.ecarts,
            liens_morts: &liens_morts,
            densites: &densites,
            hors_de_portee,
            formes_partagees: &formes_partagees,
            deux_couches: &deux_couches,
        },
        &racine,
    );
    rapport.push('\n');
    rapport.push_str(&emissions::lignes_du_rapport(&ecarts_d_emission).join("\n"));
    rapport.push('\n');
    rapport.push_str(
        &crate::greek_lexicon::report_lines(&racine, &fiches_grecques, &tables_grecques).join("\n"),
    );
    rapport.push('\n');
    fs::write(sortie.join("report.md"), rapport).map_err(|e| e.to_string())?;

    // Le même cliquet que pour les liens morts, et posé pour la même raison :
    // après l'écriture du rapport, pour que celui qui reçoit l'échec ait sous
    // la main le relevé au lieu du seul nombre.
    if ecarts_d_emission.iter().any(|e| e.rouge()) {
        return Err(emissions::dire_l_echec(&ecarts_d_emission));
    }

    // Le même cliquet que les deux précédents, et posé pour la même raison :
    // après l'écriture du rapport, pour que celui qui reçoit l'échec ait le
    // relevé sous la main au lieu du seul nombre.
    //
    // **On refuse les corps différents, pas le recouvrement.** Refuser tout
    // recouvrement arrêterait le corpus d'aujourd'hui sur `moreh`, dont les
    // deux couches rendent les mêmes 63 blocs — une décision du vault qui se
    // tient. Ne rien refuser laisserait passer le cas où le lecteur ouvre une
    // définition qui n'est pas celle du mot touché.
    let couches_divergentes: Vec<&controles::LemmeDesDeuxCouches> =
        deux_couches.iter().filter(|d| !d.memes_blocs).collect();
    if !couches_divergentes.is_empty() {
        let liste: Vec<String> = couches_divergentes
            .iter()
            .map(|d| {
                format!(
                    "  {} — glossaire « {} », Shem « {} »",
                    d.lemme, d.titre_au_glossaire, d.titre_chez_les_shemot
                )
            })
            .collect();
        return Err(format!(
            "{} lemme(s) vivent dans les deux couches avec des corps DIFFERENTS :\n\
             \n\
             {}\n\
             \n\
             Le lecteur touche un mot et reçoit la fiche de l'autre sens, sans que\n\
             rien ne rougisse : `liens_morts` demande « ce lemme a-t-il une entrée ? »,\n\
             jamais « a-t-il LA BONNE ? ». Un contrôle qui vérifie chaque élément\n\
             contre l'ensemble ne voit jamais deux éléments qui se percutent entre eux.\n\
             \n\
             `dist/report.md` vient d'être écrit, section « Lemmes portés par les deux\n\
             couches ».\n\
             \n\
             Deux remèdes, et c'est le vault qui tranche :\n\
             — scinder la fiche en deux, sous deux lemmes distincts, si ce sont deux\n\
             mots (c'est le cas quand `## Source` déclare deux Strongs) ;\n\
             — ou n'en garder qu'une couche, en retirant le nom propre du corpus ou\n\
             l'entrée du glossaire.\n\
             \n\
             Un recouvrement de corps IDENTIQUE ne passe pas par ici : il est seulement\n\
             rapporté. C'est le cas de `moreh`, et il se tient.",
            couches_divergentes.len(),
            liste.join("\n")
        ));
    }

    let occurrences_mortes: usize = liens_morts.iter().map(|l| l.occurrences).sum();
    let plafond = controles::plafond_liens_morts(
        crate::config::workshop_requested(),
        std::env::var("ONT_PLAFOND_LIENS_MORTS").ok().as_deref(),
    )?;
    if plafond != controles::PLAFOND_LIENS_MORTS {
        eprintln!(
            "plafond des liens morts desserré à {plafond} pour l'atelier (ONT_PLAFOND_LIENS_MORTS) — {occurrences_mortes} mesurés"
        );
    }
    if occurrences_mortes > plafond {
        return Err(format!(
            "{occurrences_mortes} liens livrés n'ouvrent rien, le plafond est à {}.\n\
             \n\
             Le compte a monté : une balise neuve pointe sur un lemme qui n'existe\n\
             pas dans l'index livré. `dist/report.md` vient d'être écrit et nomme\n\
             lesquels, section « Liens livrés qui n'ouvrent rien ».\n\
             \n\
             Deux issues, et une seule est bonne selon le cas :\n\
             — si la forme est déclarée au §2.5, l'entrée existe sous le lemme du\n\
             singulier et c'est l'émission qu'il faut corriger, pas la balise ;\n\
             — si rien ne la déclare, c'est une fiche à écrire ou un gras à retirer.\n\
             \n\
             Relever `PLAFOND_LIENS_MORTS` est possible, et se dit dans le commit :\n\
             un cliquet qu'on desserre sans le nommer ne cliquette plus.",
            plafond
        ));
    }

    // **Le verdict de l'épreuve des plages à cheval.**
    //
    // Pas de plafond ici, et pas d'exemption pour les brouillons non plus —
    // contrairement à la garde de jointure de `sources`, qui peut se contenter
    // de ne rien émettre pour une unité douteuse. Un renvoi résolu, lui, est
    // déjà dans le corps publié quand on s'en aperçoit, et il y est aussi
    // depuis des unités verrouillées qui pointent vers le brouillon fautif.
    // Il n'existe pas d'état « on s'abstient » : soit le verset visé est
    // juste, soit le lecteur atterrit une ligne à côté, avec assurance.
    if !deductions.discordances.is_empty() {
        return Err(format!(
            "la longueur déduite d'un premier chapitre ne correspond plus au témoin :\n\
             \n\
             {}\n\
             \n\
             `renvois::interne` déduit la longueur du premier chapitre d'une plage à\n\
             cheval — « d:a — f:b » — depuis le nombre de versets de l'unité :\n\
             \n\
                 longueur(d) = compte - b + a - 1\n\
             \n\
             Elle ne peut pas s'apercevoir qu'une unité a **réuni** deux versets,\n\
             puisque c'est de ce compte-là qu'elle part. L'écart ci-dessus dit qu'elle\n\
             vient de le faire, et tout renvoi visant un verset situé après la réunion\n\
             pointerait désormais une ligne à côté — sans que rien ne le montre.\n\
             \n\
             Deux issues, et une seule est bonne selon le cas :\n\
             — si le sous-titre annonce une plage que l'unité ne couvre pas, c'est le\n\
             sous-titre qu'il faut corriger dans le vault ;\n\
             — si la réunion est voulue (§2.2), c'est `renvois::longueur_du_premier`\n\
             qui doit apprendre à refuser — rendre `None` plutôt qu'un nombre faux,\n\
             comme `interne` le fait déjà quand `annonces != compte` sur une plage\n\
             d'un seul chapitre. Le renvoi mène alors à l'unité sans viser de verset,\n\
             ce qui est le comportement dégradé prévu.\n\
             \n\
             Relever la garde en la faisant taire n'est pas une issue : elle mesure\n\
             exactement ce que la déduction ne sait pas voir toute seule.",
            deductions.discordances.join("\n")
        ));
    }

    Ok(BuildResult {
        stats,
        translated_shemot: translated_shemot
            .iter()
            .map(|(language, entries)| (language.clone(), entries.len()))
            .collect(),
        translated_pronunciations,
        translated_glossary: translated_glossary
            .iter()
            .map(|(language, entries)| (language.clone(), entries.len()))
            .collect(),
        search_records: search_records.len(),
        issues: lu.issues.len(),
        bytes,
        ors_morts: ors_morts.len(),
        shemot_sans_fiche: shemot_sans_fiche.len(),
        sans_definition: sans_definition.len(),
        liens_morts: liens_morts.iter().map(|l| l.occurrences).sum(),
        liens_morts_lemmes: liens_morts.len(),
        sous_glosees: densites
            .iter()
            .filter(|d| sous_glosee(d, &densites))
            .count(),
        chapitres_mesures: densites.len(),
        moins_glosee: densites.first().map(|d| (d.unite.clone(), d.pour_mille())),
        disputes: preparation.as_ref().map(|p| p.disputes).unwrap_or_default(),
        plages_mesurees: deductions.mesurees.len(),
        plages_non_mesurees: deductions.non_mesurees.len(),
    })
}

/// Descend dans un arbre d'inline et relève les termes sans entrée.
/// Récolte les lemmes de tous les Shemot rencontrés.
fn collect_shem_lemmes(nodes: &[Inline], out: &mut Vec<String>) {
    for n in nodes {
        match n {
            Inline::Shem { lemma, .. } => out.push(lemma.clone()),
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => collect_shem_lemmes(children, out),
            Inline::Translit {
                trailing: Some(trailing),
                ..
            } => collect_shem_lemmes(trailing, out),
            _ => {}
        }
    }
}

/// Récolte les Shemot dont la fiche manque.
///
/// Le pendant de [`collect_or_morts`] pour la troisième couche. Il ne dit pas
/// « ce nom est faux » mais « ce porteur n'a pas encore sa fiche » — c'est une
/// liste de travail, pas une liste d'erreurs.
fn collect_shemot_sans_fiche(nodes: &[Inline], fiches: &HashSet<String>, out: &mut Vec<String>) {
    for n in nodes {
        match n {
            Inline::Shem { v, lemma } => {
                if !fiches.contains(lemma) {
                    out.push(format!("**{v}** — `lexique/{lemma}.md`"));
                }
            }
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => collect_shemot_sans_fiche(children, fiches, out),
            Inline::Translit {
                trailing: Some(trailing),
                ..
            } => collect_shemot_sans_fiche(trailing, fiches, out),
            _ => {}
        }
    }
}

fn collect_or_morts(
    nodes: &[Inline],
    connus: &HashSet<String>,
    source: &str,
    out: &mut Vec<String>,
) {
    for n in nodes {
        match n {
            Inline::Term { v, lemma } => {
                if !connus.contains(lemma) {
                    out.push(format!("`{source}` — **{v}**"));
                }
            }
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => collect_or_morts(children, connus, source, out),
            Inline::Translit {
                trailing: Some(trailing),
                ..
            } => collect_or_morts(trailing, connus, source, out),
            _ => {}
        }
    }
}

/// Ce que le rapport relève, en un seul paramètre.
///
/// Groupé parce que la liste s'allongeait à chaque contrôle ajouté, et que
/// huit paramètres positionnels finissent par se prendre l'un pour l'autre —
/// tous des tranches, tous du même type.
struct Anomalies<'a> {
    issues: &'a [Issue],
    unknown: &'a BTreeMap<String, Unknown>,
    superseded: &'a [String],
    mots_sans_numero: &'a [String],
    ors_morts: &'a [String],
    /// Les lignes de `## Formes` écartées parce qu'elles sont de la prose.
    ///
    /// `(fiche, ligne)` — pour qu'on sache où corriger sans chercher.
    proses_dans_les_formes: &'a [(String, String)],
    /// Les formes que plusieurs fiches déclarent, laissées inertes — voir
    /// `forms_declared_by_cards`. `(forme, fiches)`.
    formes_disputees: &'a [(String, Vec<String>)],
    /// Les Shemot que le corpus nomme et pour lesquels aucune fiche n'existe.
    ///
    /// **Ils étaient comptés, triés, dédoublonnés — puis seul `.len()`
    /// survivait**, et le `Vec` était jeté. Le rapport annonçait « 10 Shemot
    /// sans fiche » sans dire lesquels, ce qui ne permet à personne d'agir :
    /// il faut alors refaire à la main le relevé que le pipeline venait de
    /// faire. Les trois autres compteurs ont tous leur section ; celui-ci
    /// était le seul à n'avoir qu'un nombre.
    shemot_sans_fiche: &'a [String],
    /// Les liens **livrés** qui ne retombent sur aucune entrée livrée.
    ///
    /// Distinct de `ors_morts` et de `shemot_sans_fiche`, qui demandent « une
    /// fiche existe-t-elle pour ce terme ? » en traversant `forms`. Celui-ci
    /// demande « le lemme écrit dans le nœud est-il une clé du fichier
    /// d'index ? » — la question que se pose la liseuse, et la seule qui dise
    /// ce que le lecteur obtiendra.
    liens_morts: &'a [controles::LienMort],
    /// La densité d'apparat par unité, §4.1.
    densites: &'a [controles::Densite],
    /// Les nœuds touchables que les parcours restreints ne visitent pas.
    hors_de_portee: usize,
    /// Les formes que deux entrées revendiquent.
    formes_partagees: &'a [(String, Vec<String>)],
    /// Les lemmes que `glossary.json` et `shemot.json` portent tous les deux.
    ///
    /// Rapportés quand les deux couches rendent le même corps — c'est le cas de
    /// `moreh`, et il se tient. Le build **refuse** quand les corps diffèrent :
    /// un seul des deux sens atteindrait alors le lecteur.
    deux_couches: &'a [controles::LemmeDesDeuxCouches],
    /// Les chuqqot écrites qui attendent leur validation.
    ///
    /// **Ce n'est pas une anomalie, c'est du travail en cours** — et c'est
    /// pour ça que la section le dit au lieu de le compter. Sans elle, six
    /// textes écrits restent invisibles à qui décide quoi valider : le
    /// pipeline ne lisait même pas leur dossier, et l'onglet de l'app
    /// annonçait « ils ne sont pas encore écrits » alors qu'ils l'étaient.
    chuqqot_en_attente: &'a [String],
    /// Les désaccords entre la liste d'ordre de l'introduction et les textes
    /// publiés. L'ordre à l'écran paraît juste tant qu'on ne compare pas ;
    /// c'est la seule place où la comparaison se lit.
    chuqqot_ecarts: &'a chuqqot::Ecarts,
    /// Les translittérations de niveau 3 qu'aucune fiche publiée ne couvre.
    ///
    /// **Classées par fréquence, et c'est tout l'intérêt de la section.** La
    /// liste brute en compte plus de mille : annoncée à plat, elle décourage au
    /// lieu d'orienter. Classée, elle dit par quoi commencer — déclarer la
    /// forme la plus fréquente rend touchables ses vingt-six occurrences d'un
    /// coup.
    niveau_trois: &'a niveau_trois::Restes,
}

/// Une unité tombe-t-elle **très en dessous** de la référence du §4.1 ?
///
/// Le §4.1 écrit *« très en dessous »* sans le chiffrer, et il a raison de ne
/// pas le faire : c'est un jugement. Le contrôle doit pourtant trancher pour
/// nommer quelqu'un, donc il pose son seuil **ici, en clair, à la moitié** —
/// et le rapport l'écrit, afin que le seuil se discute au lieu de se subir.
fn sous_glosee(d: &controles::Densite, toutes: &[controles::Densite]) -> bool {
    let Some(reference) = toutes.iter().find(|r| r.unite == controles::REFERENCE) else {
        // Sans la référence dans le corpus bâti, on ne compare rien plutôt que
        // de comparer à une constante inventée.
        return false;
    };
    d.unite != controles::REFERENCE && d.pour_mille() < reference.pour_mille() / 2.0
}

fn format_report(
    corpora: &[Corpus],
    glossary: &[GlossaryEntry],
    a: &Anomalies,
    racine: &Path,
) -> String {
    let Anomalies {
        issues,
        unknown,
        superseded,
        mots_sans_numero,
        ors_morts,
        proses_dans_les_formes,
        formes_disputees,
        shemot_sans_fiche,
        niveau_trois: restes_du_niveau_trois,
        chuqqot_en_attente,
        chuqqot_ecarts,
        liens_morts,
        densites,
        hors_de_portee,
        formes_partagees,
        deux_couches,
    } = *a;
    let books: Vec<&Book> = corpora
        .iter()
        .flat_map(|c| c.modes.iter().flat_map(|m| m.books.iter()))
        .collect();
    let written: Vec<&&Book> = books.iter().filter(|b| !b.empty).collect();

    let mut l: Vec<String> = vec![
        "# ONT — rapport de build".into(),
        String::new(),
        format!("Vault : `{}`", racine.display()),
        String::new(),
        "## Couverture".into(),
        String::new(),
        format!("- Slots au total : **{}**", books.len()),
        format!("- Slots rédigés : **{}**", written.len()),
        format!(
            "- Unités : **{}** chapitres, **{}** feuilles d'introduction",
            written.iter().map(|b| b.chapters.len()).sum::<usize>(),
            written.iter().filter(|b| b.intro.is_some()).count()
        ),
        format!(
            "- Versets : **{}**",
            written
                .iter()
                .map(|b| b.chapters.iter().map(|c| c.verse_count).sum::<u32>())
                .sum::<u32>()
        ),
        String::new(),
        "| Livre | Slot | Verrouillés | Brouillons | Intro | Versets |".into(),
        "|---|---:|---:|---:|:-:|---:|".into(),
    ];

    for book in &written {
        let locked = book
            .chapters
            .iter()
            .filter(|c| c.status == Status::Locked)
            .count();
        let drafts = book.chapters.len() - locked;
        let verses: u32 = book.chapters.iter().map(|c| c.verse_count).sum();
        l.push(format!(
            "| *{}* | {} | {} | {} | {} | {} |",
            book.title,
            book.slot,
            locked,
            drafts,
            if book.intro.is_some() { "✓" } else { "—" },
            verses
        ));
    }

    let used: Vec<&GlossaryEntry> = glossary.iter().filter(|e| e.count > 0).collect();
    l.extend([
        String::new(),
        "## Glossaire".into(),
        String::new(),
        format!(
            "- Entrées : **{}** — dont **{}** intraduisibles balisés",
            glossary.len(),
            glossary.iter().filter(|e| e.tagged).count()
        ),
        format!(
            "- Entrées attestées dans le corpus rédigé : **{}**",
            used.len()
        ),
        String::new(),
        "### Les vingt intraduisibles les plus présents".into(),
        String::new(),
        "| Terme | Hébreu | Corps | Gloses | Total | Premier emploi |".into(),
        "|---|---|---:|---:|---:|---|".into(),
    ]);

    let mut tries = used.clone();
    tries.sort_by_key(|t| std::cmp::Reverse(t.count));
    for e in tries.iter().take(20) {
        l.push(format!(
            "| **{}** | {} | {} | {} | {} | {} |",
            e.title,
            e.hebrew.as_deref().unwrap_or("—"),
            e.body_count,
            e.gloss_count,
            e.count,
            e.first_use.as_deref().unwrap_or("—")
        ));
    }

    // Un mot courant ne s'ouvre que depuis le verset hébreu, par son numéro.
    // Sans `## Source` numérotée, sa fiche est livrée mais aucun verset n'y
    // mène : seul un parcours alphabétique du Lexique la trouve.
    if !mots_sans_numero.is_empty() {
        l.extend([
            String::new(),
            "## Mots courants sans numéro".into(),
            String::new(),
            "Ces fiches de mots sont livrées au Lexique, mais aucun verset ne les".into(),
            "ouvre : le texte ne les marque pas, et leur `## Source` ne déclare".into(),
            "aucun numéro. Une fiche de personne porte la majuscule de son nom".into(),
            "(`Avraham.md`) : elle part alors comme Shem.".into(),
            String::new(),
        ]);
        for f in mots_sans_numero {
            l.push(format!("- `lexique/{f}.md`"));
        }
    }

    // Une forme que deux fiches déclarent ne se tranche pas ici : choisir
    // serait deviner, et le lecteur arriverait sur une fiche sans savoir que
    // l'autre existait. Elle reste inerte jusqu'à ce que le vault la laisse à
    // une seule fiche.
    if !formes_disputees.is_empty() {
        l.extend([
            String::new(),
            "## Formes que plusieurs fiches déclarent".into(),
            String::new(),
            "Ces formes restent inertes : le pipeline ne choisit pas entre deux".into(),
            "fiches. Garder chacune dans la section `## Formes` d'une seule fiche.".into(),
            String::new(),
        ]);
        for (forme, fiches) in formes_disputees {
            let fiches: Vec<String> = fiches.iter().map(|f| format!("`lexique/{f}.md`")).collect();
            l.push(format!("- `{forme}` — {}", fiches.join(", ")));
        }
    }

    // Un nom propre que le texte porte sans qu'aucune fiche ne l'explique :
    // le lecteur touche le mot et n'obtient rien.
    if !shemot_sans_fiche.is_empty() {
        l.extend([
            String::new(),
            "## Shemot sans fiche".into(),
            String::new(),
            "Ces noms propres sont employés dans le corpus publié et n'ont pas".into(),
            "de fiche dans `lexique/`. Le nom du fichier doit être le lemme.".into(),
            String::new(),
        ]);
        for s in shemot_sans_fiche {
            l.push(format!("- {s}"));
        }
    }

    // Les chuqqot écrites et retenues. Ni une anomalie, ni un oubli : une
    // décision qui attend, et qui n'est visible nulle part ailleurs.
    if !chuqqot_en_attente.is_empty() {
        l.extend([
            String::new(),
            "## Chuqqot écrites, en attente de validation".into(),
            String::new(),
            format!(
                "{} chuqqot sont rédigées dans `huqqot/drafts/` et **ne sont pas",
                chuqqot_en_attente.len()
            ),
            "distribuées**. C'est la règle, arbitrée le 9 septembre 2026 : une unité de".into(),
            "traduction voyage marquée « Brouillon » — le lecteur sait où il met les".into(),
            "pieds —, mais un **énoncé permanent** « en attente de validation » se".into(),
            "contredit lui-même.".into(),
            String::new(),
            "Le geste est de la passer dans `huqqot/locked/`. Rien d'autre : la lecture".into(),
            "des deux arbres est déjà là, et la garde vit dans `chuqqot::lire`.".into(),
            String::new(),
        ]);
        for titre in chuqqot_en_attente {
            l.push(format!("- {titre}"));
        }
    }

    // L'ordre déclaré et ce qui a été lu ne s'accordent pas.
    if !chuqqot_ecarts.hors_liste.is_empty() || !chuqqot_ecarts.orphelins.is_empty() {
        l.extend([
            String::new(),
            "## Chuqqot et liste d'ordre en désaccord".into(),
            String::new(),
            "L'ordre de lecture est la première liste numérotée de l'introduction ;".into(),
            "chaque item commence par le titre exact d'un texte, tel que sa ligne `# `".into(),
            "l'écrit. Ce qui suit ne s'y accorde pas.".into(),
        ]);
        if !chuqqot_ecarts.hors_liste.is_empty() {
            l.extend([
                String::new(),
                "Publiés sans place dans la liste — rangés à la fin, par ordre alphabétique :"
                    .into(),
                String::new(),
            ]);
            for titre in &chuqqot_ecarts.hors_liste {
                l.push(format!("- {titre}"));
            }
        }
        if !chuqqot_ecarts.orphelins.is_empty() {
            l.extend([
                String::new(),
                "Items de la liste qui ne commencent par aucun titre publié :".into(),
                String::new(),
            ]);
            for item in &chuqqot_ecarts.orphelins {
                l.push(format!("- {item}"));
            }
        }
    }

    // Le niveau 3 que le lecteur voit et ne peut pas ouvrir. Ce n'est pas une
    // anomalie — le corpus est correct —, c'est une **liste de travail**.
    if !restes_du_niveau_trois.0.is_empty() {
        let total = restes_du_niveau_trois.total();
        l.extend([
            String::new(),
            "## Niveau 3 non résolu — par où déclarer".into(),
            String::new(),
            format!(
                "{total} translittérations `(*ainsi* / hébreu)` restent inertes : {} formes",
                restes_du_niveau_trois.0.len()
            ),
            "distinctes qu'aucun lemme, aucune forme déclarée et aucun Shem".into(),
            "publié ne couvre. Elles s'affichent normalement — elles ne répondent".into(),
            "simplement pas au doigt.".into(),
            String::new(),
            "**Rien ne se devine ici, et c'est délibéré.** `vayiven` vient de".into(),
            "`banah`, `lehavdil` de `badal` : la morphologie hébraïque le dit, une".into(),
            "règle mécanique le raterait. Et une règle qui se trompe ne rend pas le".into(),
            "mot inerte — elle le rend touchable **vers la mauvaise fiche**, ce que".into(),
            "personne ne voit.".into(),
            String::new(),
            "Le chemin est donc la déclaration, et **elle a son endroit** :".into(),
            String::new(),
            "```text".into(),
            "lexique/<lemme>.md, après le corps".into(),
            String::new(),
            "## Formes".into(),
            String::new(),
            "vayomer · vayomru · amarti".into(),
            "```".into(),
            String::new(),
            "**Pas au §2.5 du document de référence** : celui-ci réserve `**…**`".into(),
            "aux intraduisibles, et y déclarer `vayomer` ferait d'`amar` un".into(),
            "intraduisible — lui faisant perdre son rendu « formuler » du §3.1. Le".into(),
            "même endroit ne peut pas dire les deux.".into(),
            String::new(),
            "Pour un nom propre, c'est la fiche de Shem qu'il faut écrire.".into(),
            String::new(),
            "Chaque ligne d'ici rend touchables toutes ses occurrences d'un coup,".into(),
            "et pour toujours.".into(),
            String::new(),
            "| occurrences | forme |".into(),
            "|---:|---|".into(),
        ]);
        // **Les cinquante premières, et le reste annoncé.** Le rapport se lit ;
        // mille lignes ne se lisent pas. Mais une coupe muette se lirait comme
        // « voilà tout », donc elle se dit.
        const PREMIERES: usize = 50;
        let classees = restes_du_niveau_trois.par_frequence();
        for (forme, n) in classees.iter().take(PREMIERES) {
            l.push(format!("| {n} | `{forme}` |"));
        }
        if classees.len() > PREMIERES {
            l.extend([
                String::new(),
                format!(
                    "…et {} autres formes, à une ou deux occurrences pour la plupart.",
                    classees.len() - PREMIERES
                ),
            ]);
        }
    }

    // Le gras d'insistance dans une fiche promet une fiche qui n'existe pas.
    if !ors_morts.is_empty() {
        l.extend([
            String::new(),
            "## Mots d'or sans fiche, dans le lexique".into(),
            String::new(),
            "`**…**` promet une entrée de lexique. Employé pour insister, il".into(),
            "promet une fiche absente — c'est le défaut que le §2.5 bis supprime.".into(),
            "Passer ces formes en `==…==` (accentuation), ou leur écrire une entrée.".into(),
            String::new(),
        ]);
        for o in ors_morts {
            l.push(format!("- {o}"));
        }
    }

    // **Une section `Formes` qui contient une phrase est une erreur d'écriture
    // certaine** — il n'existe aucun cas légitime. Le parseur les ingérait
    // sans se plaindre, et la faute ne pouvait se voir ni à l'écriture, ni à
    // la construction, ni en CI : quatre fiches la portaient depuis des
    // semaines, neuf fausses clés de jointure en sortaient.
    //
    // Relevé par la session du vault le 28 septembre 2026, en reconstruisant.
    // La garde vit dans `reference::ne_peut_pas_etre_une_forme` ; cette
    // section est ce qui la rend visible — écarter en silence serait la même
    // faute d'un cran plus bas.
    if !proses_dans_les_formes.is_empty() {
        l.extend([
            String::new(),
            "## De la prose dans une section `Formes`".into(),
            String::new(),
            "Ces lignes ont été **écartées** : une forme ne porte ni ponctuation".into(),
            "de phrase, ni chiffre, et ne dépasse pas six mots. Prises".into(),
            "pour des formes, elles deviendraient des clés de jointure qui ne".into(),
            "correspondraient jamais à rien.".into(),
            String::new(),
            "Le remède : un titre `##` avant la note, pour qu'elle sorte de la".into(),
            "section.".into(),
            String::new(),
        ]);
        for (fiche, ligne) in proses_dans_les_formes {
            l.push(format!("- `{fiche}` — {ligne}"));
        }
    }

    if !unknown.is_empty() {
        let lemmes: Vec<&str> = glossary.iter().map(|e| e.lemma.as_str()).collect();
        l.extend([
            String::new(),
            "## Formes en gras absentes du glossaire".into(),
            String::new(),
            "Le §2.5 réserve `**…**` *exclusivement* aux intraduisibles. Chaque forme".into(),
            "ci-dessous est soit un intraduisible à déclarer, soit du gras à retirer.".into(),
            String::new(),
            "| Forme | Occ. | Où | Piste | Contexte |".into(),
            "|---|---:|---|---|---|".into(),
        ]);

        let mut rows: Vec<(&String, &Unknown)> = unknown.iter().collect();
        rows.sort_by_key(|r| std::cmp::Reverse(r.1.count));
        for (slug, info) in rows {
            let piste = guess_lemma(slug, lemmes.iter().copied())
                .map(|g| format!("dérivé de **{g}** ?"))
                .unwrap_or_else(|| "—".into());
            l.push(format!(
                "| `{}` | {} | {} | {} | {} |",
                info.form,
                info.count,
                info.where_,
                piste,
                info.sample.replace('|', "\\|")
            ));
        }
    }

    if !liens_morts.is_empty() {
        let occurrences: usize = liens_morts.iter().map(|l| l.occurrences).sum();
        let (recuperables, a_ecrire): (Vec<_>, Vec<_>) =
            liens_morts.iter().partition(|l| l.entree_reelle.is_some());
        l.extend([
            String::new(),
            "## Liens livrés qui n'ouvrent rien".into(),
            String::new(),
            format!(
                "**{occurrences} occurrences, {} lemmes distincts.** Mesuré sur `dist/` et",
                liens_morts.len()
            ),
            "non sur le vault : chaque `lemma` émis est comparé aux clés du fichier".into(),
            "d'index livré **dans le même build**. C'est la question que se pose la".into(),
            "liseuse, et la seule qui dise ce que le lecteur obtiendra.".into(),
            String::new(),
            "Les autres sections demandent *« une fiche existe-t-elle pour ce".into(),
            "terme ? »* en traversant `forms`, et peuvent donc rendre `0` pendant".into(),
            "que celle-ci compte des centaines : c'est exactement l'écart qui a".into(),
            "laissé passer le défaut — le rapport normalisait autrement que le".into(),
            "consommateur.".into(),
        ]);

        if !recuperables.is_empty() {
            l.extend([
                String::new(),
                "### L'entrée existe, sous un autre lemme".into(),
                String::new(),
                "La forme est **déclarée** au §2.5 et retombe bien sur une entrée —".into(),
                "mais le nœud livré porte la forme fléchie au lieu du lemme canonique,".into(),
                "et la liseuse indexe par lemme exact. ==Le lecteur reçoit un démenti".into(),
                "faux== : le mot est documenté, on lui dit qu'il ne l'est pas.".into(),
                String::new(),
                "Le remède est **à l'émission**. Le porter chez les consommateurs".into(),
                "obligerait chaque plateforme à réécrire sa propre normalisation pour".into(),
                "faire se rejoindre `mal'akhim` et `malakhim` — et deux normalisations".into(),
                "écrites séparément divergent, ce qui rendrait le défaut intermittent".into(),
                "au lieu de systématique.".into(),
                String::new(),
                "| Affiché | Lemme émis | Entrée réelle | Occ. | Vu d'abord |".into(),
                "|---|---|---|---:|---|".into(),
            ]);
            for m in &recuperables {
                l.push(format!(
                    "| {} | `{}` | `{}` | {} | `{}` |",
                    m.forme,
                    m.lemme,
                    m.entree_reelle.as_deref().unwrap_or("—"),
                    m.occurrences,
                    m.ou
                ));
            }
        }

        if !a_ecrire.is_empty() {
            l.extend([
                String::new(),
                "### Aucune entrée ne déclare cette forme".into(),
                String::new(),
                "Ceux-là sont une vraie liste de travail : la fiche est à écrire, ou".into(),
                "la balise est à retirer.".into(),
                String::new(),
                "| Affiché | Lemme émis | Couche | Occ. | Vu d'abord |".into(),
                "|---|---|---|---:|---|".into(),
            ]);
            for m in &a_ecrire {
                l.push(format!(
                    "| {} | `{}` | {} | {} | `{}` |",
                    m.forme, m.lemme, m.couche, m.occurrences, m.ou
                ));
            }
        }
    }

    if hors_de_portee > 0 || !formes_partagees.is_empty() {
        l.extend([
            String::new(),
            "## Ce que les autres parcours ne voient pas".into(),
            String::new(),
            "Deux relevés qui ne corrigent rien et ne jugent rien. Ils disent".into(),
            "seulement si un `0` affiché ailleurs est un zéro de corpus ou un zéro".into(),
            "d'instrument — **les deux s'écrivent pareil, et c'est le premier qu'on**".into(),
            "**lit**.".into(),
            String::new(),
        ]);
        if hors_de_portee > 0 {
            l.extend([
                format!(
                    "- **{hors_de_portee} nœuds touchables hors de portée des parcours restreints.**"
                ),
                "  `collect_shem_lemmes` et `collect_shemot_sans_fiche` ne lisent que".into(),
                "  `Heading`, `Para` et `Verses` de `blocks` : ni pied de section, ni".into(),
                "  liste, ni citation, ni tableau. Leur verdict peut être juste ; il".into(),
                "  n'est pas *démontré* tant que ce nombre n'est pas nul.".into(),
            ]);
        }
        if !formes_partagees.is_empty() {
            l.extend([
                format!(
                    "- **{} formes revendiquées par plusieurs entrées.** Le §2.5 en cite",
                    formes_partagees.len()
                ),
                "  certaines dans la puce voisine pour les en *écarter*, et l'extraction".into(),
                "  ne distingue pas une citation d'une déclaration. Sans conséquence".into(),
                "  aujourd'hui — la forme sort avec le lemme de sa propre entrée. Le jour".into(),
                "  où l'ordre de lecture changera, elle sortira avec l'autre :".into(),
                String::new(),
            ]);
            for (forme, lemmes) in formes_partagees {
                l.push(format!("  - `{forme}` → {}", lemmes.join(", ")));
            }
        }
    }

    // Un lemme présent dans les deux couches livrées. La section existe même
    // quand tout va bien, parce que c'est le cas « tout va bien » qui demande
    // une explication : un recouvrement se lit comme une anomalie, et celui-ci
    // est une décision du vault.
    if !deux_couches.is_empty() {
        let divergents = deux_couches.iter().filter(|d| !d.memes_blocs).count();
        l.extend([
            String::new(),
            "## Lemmes portés par les deux couches".into(),
            String::new(),
            "`glossary.json` et `shemot.json` se construisent par deux critères".into(),
            "distincts sur la **même** table de fiches : rien n'interdit à une fiche".into(),
            "de satisfaire les deux. Ce qui suit n'est donc pas forcément une faute —".into(),
            "le vault réunit parfois deux Strongs sur une fiche, et la majuscule du".into(),
            "titre distingue alors le nom propre du concept.".into(),
            String::new(),
            "Le corps est ce qui compte : identique, le lecteur lit la même chose par".into(),
            "les deux chemins. Différent, **un seul des deux sens l'atteint** — et le".into(),
            "build s'arrête, parce qu'aucun autre contrôle ne le verrait.".into(),
            String::new(),
        ]);
        for d in deux_couches {
            let verdict = if d.memes_blocs {
                "même corps"
            } else {
                "**corps différents**"
            };
            l.push(format!(
                "- `{}` — glossaire « {} », Shem « {} » · {verdict}",
                d.lemme, d.titre_au_glossaire, d.titre_chez_les_shemot
            ));
        }
        if divergents > 0 {
            l.extend([
                String::new(),
                format!(
                    "**{divergents} de ces lemmes portent des corps différents.** Le build \
                     refuse : voir la sortie d'erreur."
                ),
            ]);
        }
    }

    if !densites.is_empty() {
        let reference = densites.iter().find(|d| d.unite == controles::REFERENCE);
        l.extend([
            String::new(),
            "## Densité d'apparat, par unité".into(),
            String::new(),
            "Le §4.1 impose de compter avant de clore — *« le seul contrôle qui ne".into(),
            "dépende pas de ce que le traducteur a fini par trouver évident »*. Une".into(),
            "commande qu'il faut penser à lancer est une commande qu'on oublie ;".into(),
            "elle tourne donc ici.".into(),
            String::new(),
            "**On rapporte aux mots du corps, non aux versets.** Un verset ONT n'a".into(),
            "pas de longueur fixe — le *Chazon Avraham* découpe une phrase de témoin".into(),
            "en plusieurs versets courts là où *Bereshit* suit le verset biblique.".into(),
            "Un ratio par verset dirait ce qu'on a décidé du découpage, pas ce qu'on".into(),
            "a écrit d'apparat.".into(),
            String::new(),
            "Deux colonnes, et il faut les deux : la **fréquence** dit si".into(),
            "l'implicite a été explicité *là où il se trouve*, le **volume** dit".into(),
            "s'il l'a été du tout. Une unité peut porter tout le volume attendu en".into(),
            "quelques blocs énormes — c'est lisible sur la page et illisible pour".into(),
            "l'œil qui suit le texte.".into(),
            String::new(),
        ]);
        match reference {
            Some(r) => l.push(format!(
                "Référence §4.1 — `{}` : **{:.1}** gloses / 1000 mots, volume **{:.2}**.",
                r.unite,
                r.pour_mille(),
                r.volume()
            )),
            None => l.push(
                "*La référence `bereshit-4` n'est pas dans ce build : aucune unité \
n'est signalée, faute de point de comparaison.*"
                    .into(),
            ),
        }
        // **Par livre d'abord.** La question que ce relevé pose n'est pas
        // « ce chapitre est-il assez glosé ? » mais « ce livre est-il sur un
        // autre régime ? » — et vingt-six lignes qui la répètent à chaque build
        // sont vingt-cinq façons de cesser de la lire.
        let mut par_livre: BTreeMap<&str, (usize, usize, usize, usize)> = BTreeMap::new();
        for d in densites {
            let e = par_livre.entry(d.livre.as_str()).or_default();
            e.0 += 1;
            e.1 += d.gloses;
            e.2 += d.mots_corps;
            if sous_glosee(d, densites) {
                e.3 += 1;
            }
        }
        l.extend([
            String::new(),
            "| Livre | Chapitres | gl./1000 mots | Sous le seuil |".into(),
            "|---|---:|---:|---:|".into(),
        ]);
        let mut lignes: Vec<(f64, String)> = par_livre
            .iter()
            .map(|(livre, (n, gl, mots, sous))| {
                let pm = if *mots == 0 {
                    0.0
                } else {
                    1000.0 * *gl as f64 / *mots as f64
                };
                (
                    pm,
                    format!(
                        "| `{livre}` | {n} | {pm:.1} | {} |",
                        if *sous == 0 {
                            "—".to_string()
                        } else {
                            format!("{sous} / {n}")
                        }
                    ),
                )
            })
            .collect();
        lignes.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal));
        for (_, ligne) in lignes {
            l.push(ligne);
        }

        l.extend([
            String::new(),
            "<details><summary>Le détail par chapitre</summary>".into(),
            String::new(),
            "| Unité | Versets | Gloses | gl./1000 mots | Volume | Plus longue | |".into(),
            "|---|---:|---:|---:|---:|---:|:-:|".into(),
        ]);
        for d in densites {
            let marque = if d.unite == controles::REFERENCE {
                "réf."
            } else if sous_glosee(d, densites) {
                "⚠"
            } else {
                ""
            };
            l.push(format!(
                "| `{}` | {} | {} | {:.1} | {:.2} | {} | {} |",
                d.unite,
                d.versets,
                d.gloses,
                d.pour_mille(),
                d.volume(),
                d.plus_longue,
                marque
            ));
        }
        l.extend([String::new(), "</details>".into()]);
        if reference.is_some() {
            l.extend([
                String::new(),
                "⚠ = sous **la moitié** de la référence. Le §4.1 écrit *« très en".into(),
                "dessous »* sans le chiffrer, et il a raison — c'est un jugement. Le".into(),
                "seuil est posé ici, en clair, pour qu'il se discute plutôt qu'il ne".into(),
                "se subisse. Un signalement n'est pas une faute : un livre peut".into(),
                "déclarer un régime allégé, et sa feuille d'introduction le dit.".into(),
                String::new(),
                "**Les feuilles d'introduction ne sont pas mesurées.** Le §2.7 leur".into(),
                "donne la fonction inverse — porter le cadre une fois en amont *afin".into(),
                "que* les gloses du corps restent légères. Une intro sans glose fait".into(),
                "son travail.".into(),
            ]);
        }
    }

    if !issues.is_empty() {
        // `BTreeSet` sur les fichiers : l'ordre du rapport ne doit pas dépendre
        // de l'ordre de parcours.
        let fichiers: BTreeSet<&str> = issues.iter().map(|i| i.file.as_str()).collect();
        l.extend([
            String::new(),
            "## Marqueurs déséquilibrés".into(),
            String::new(),
        ]);
        for fichier in fichiers {
            l.push(format!("- `{fichier}`"));
            for issue in issues.iter().filter(|i| i.file == fichier) {
                l.push(format!("  - ligne {} — {}", issue.line, issue.message));
            }
        }
    }

    if !superseded.is_empty() {
        l.extend([
            String::new(),
            "## Unités verrouillées masquées par un brouillon".into(),
            String::new(),
        ]);
        for f in superseded {
            l.push(format!("- `{f}`"));
        }
    }

    l.join("\n") + "\n"
}

/// Toutes les unités d'un livre — **l'intro comprise**.
///
/// Elle est une unité comme une autre : elle porte du texte, des Shemot, des
/// intraduisibles et des renvois. `chazon-avraham` n'est *que* cela — aucun
/// chapitre —, donc l'oublier revient à ne pas lire le livre.
///
/// Cette fonction existe parce que l'oubli s'est produit **trois fois**, dans
/// trois parcours écrits à des moments différents, pendant que deux autres
/// faisaient correctement `intro.iter().chain(chapters.iter())`. Un idiome
/// juste mais recopié à la main se recopie mal ; celui-ci ne se recopie plus.
///
/// Le défaut ne se voyait pas : le rendu atteignait les intros, l'indexeur non.
/// Deux chemins sur la même donnée, dont un seul complet. `Yaho'el` était rendu
/// huit fois en terre brûlée et absent de `shemot.json` — on touchait le nom,
/// la feuille ne trouvait rien.
fn unites(livre: &Book) -> impl Iterator<Item = &Chapter> {
    livre.intro.iter().chain(livre.chapters.iter())
}

/// La même, pour qui doit écrire dedans. Voir [`unites`].
fn unites_mut(livre: &mut Book) -> impl Iterator<Item = &mut Chapter> {
    livre.intro.iter_mut().chain(livre.chapters.iter_mut())
}

/// L'hébreu de cette entrée viendra-t-il de sa seule fiche, sans numéro ?
///
/// Il s'affiche, mais ne joint aucun mot du verset : par la forme seule, deux
/// homographes (`min`, `min-preposition`) se confondraient.
fn hebrew_is_for_display_only(entry: &GlossaryEntry, fiche: &crate::reference::Fiche) -> bool {
    entry.hebrew.is_none() && fiche.source.as_ref().is_some_and(|s| s.strong.is_none())
}

/// Donne à une entrée de glossaire ce que sa fiche dit au lecteur.
fn wear_fiche(entry: &mut GlossaryEntry, fiche: &crate::reference::Fiche) {
    entry.definition = Some(fiche.blocs.clone());
    // Le `# …` de la fiche est ce que le lecteur lit en tête, comme pour les
    // noms (#729) : la clé garde sa graphie, le titre suit celle du texte.
    entry.title = fiche.titre.clone();
    // La note du §2.5 est une consigne de traduction : elle cite nos règles par
    // leur numéro, et les applis l'affichaient sous la fiche. Décision de
    // Gloire, 23/12/26 : aucun lecteur ne voit nos règles internes.
    entry.tagging_note = None;
    entry.nature = fiche.nature.clone();
    entry.theme = fiche.theme.clone();
    entry.language = fiche.language.clone();
    entry.greek = fiche.greek.clone();
    // Vingt-trois mots, dont YHWH, n'ont pas d'hébreu au document de référence :
    // aucune liseuse n'affiche `hebreu_de_la_fiche`, et leur fiche s'ouvrait
    // sans lui (#1147).
    if entry.hebrew.is_none() {
        entry.hebrew = fiche.source.as_ref().map(|s| s.hebreu.clone());
    }
}

/// Une unité peut-elle donner le verset du jour ?
///
/// Dans le corpus publié, seules les **verrouillées** : un brouillon ne fait
/// pas référence (§12) et n'a rien à faire sur un écran d'accueil. Dans le
/// paquet de l'atelier, toutes : qui y a accès veut un verset du jour qui
/// couvre tout (Gloire, 25/12/26).
fn belongs_to_daily_pool(status: Status, workshop: bool) -> bool {
    workshop || status == Status::Locked
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_locked_units_reach_the_published_daily_pool() {
        assert!(belongs_to_daily_pool(Status::Locked, false));
        assert!(!belongs_to_daily_pool(Status::Brouillon, false));
        assert!(!belongs_to_daily_pool(Status::Workshop, false));
    }

    #[test]
    fn the_workshop_daily_pool_covers_everything() {
        for status in [Status::Locked, Status::Brouillon, Status::Workshop] {
            assert!(belongs_to_daily_pool(status, true), "{status:?}");
        }
    }

    #[test]
    fn the_pronunciation_sheet_resolves_its_references() {
        let blocs = vec![Block::Para {
            nodes: vec![Inline::Reference {
                v: "2 Rois 2:11".into(),
                livre: "2 Rois".into(),
                systeme: "recu".into(),
                chapitre: 2,
                portee: crate::schema::PorteeDeLaReference::Verset { n: 11 },
                cible: None,
                usfm: None,
            }],
        }];
        // Un index vide suffit : le code USFM d'un nom numéroté se lit du nom
        // seul, ce qui prouve que la feuille passe par la résolution.
        let resolved = pronunciation_blocks(&blocs, &renvois::Index::nouveau(&[]));
        let Some(Block::Para { nodes }) = resolved.first() else {
            panic!("the paragraph must survive");
        };
        let Some(Inline::Reference { usfm, .. }) = nodes.first() else {
            panic!("the reference must survive");
        };
        assert_eq!(usfm.as_deref(), Some("2KI"));
    }

    /// La feuille traduite porte son propre titre, et ses renvois passent par
    /// la même résolution que la française.
    #[test]
    fn a_translated_pronunciation_sheet_keeps_its_title_and_resolves_its_references() {
        let reference = Inline::Reference {
            v: "2 Kings 2:11".into(),
            livre: "2 Kings".into(),
            systeme: "recu".into(),
            chapitre: 2,
            portee: crate::schema::PorteeDeLaReference::Verset { n: 11 },
            cible: None,
            usfm: None,
        };
        let mut sheet = crate::reference::TranslatedFiche {
            title: Some("How to say what is written".into()),
            blocks: vec![Block::Para {
                nodes: vec![reference],
            }],
        };
        let index = renvois::Index::nouveau(&[]);

        let english = translated_pronunciation(&sheet, "Comment se prononce", &index);
        assert_eq!(english.title, "How to say what is written");
        let Some(Block::Para { nodes }) = english.blocks.first() else {
            panic!("the paragraph must survive");
        };
        let Some(Inline::Reference { usfm, .. }) = nodes.first() else {
            panic!("the reference must survive");
        };
        assert_eq!(usfm.as_deref(), Some("2KI"));

        // Sans `#` traduit, le titre français plutôt qu'un titre vide.
        sheet.title = None;
        let untitled = translated_pronunciation(&sheet, "Comment se prononce", &index);
        assert_eq!(untitled.title, "Comment se prononce");
    }

    /// La note du §2.5 parle au traducteur : une entrée qui a sa fiche ne la
    /// livre pas.
    #[test]
    fn an_entry_with_its_fiche_drops_the_translator_note() {
        let source = "## 2.5 Marquage\n\n- `**ruaḥ**` — intraduisible : le souffle (§2.9).\n";
        let mut entry = read_reference(source, &HashSet::new()).glossary.remove(0);
        assert!(entry.tagging_note.is_some());

        let fiche = crate::reference::Fiche {
            titre: "řūaḥ".into(),
            blocs: vec![Block::Rule],
            refus_de_formes: vec![],
            formes: vec![],
            source: None,
            names_a_bearer: false,
            nature: None,
            shem_natures: Vec::new(),
            theme: None,
            greek: Vec::new(),
            source_forms: Vec::new(),
            language: None,
        };
        wear_fiche(&mut entry, &fiche);

        assert!(entry.tagging_note.is_none());
        assert_eq!(entry.title, "řūaḥ");
        assert_eq!(entry.definition.map(|blocs| blocs.len()), Some(1));
    }

    fn bereshit_4(verses: Vec<crate::schema::Verse>) -> Chapter {
        Chapter {
            id: "bereshit-4".into(),
            book_id: "bereshit".into(),
            kind: ChapterKind::Chapter,
            n: 4,
            title: "Bereshit 4".into(),
            title_nodes: vec![],
            subtitle: None,
            status: Status::Brouillon,
            blocks: vec![Block::Verses { verses }],
            footer: None,
            verse_count: 0,
            lemmas: vec![],
            source: "bereshit.md".into(),
            reunions: Vec::new(),
        }
    }

    fn shem_entry(lemma: &str) -> ShemEntry {
        ShemEntry {
            lemma: lemma.into(),
            title: lemma.into(),
            definition: vec![],
            strong: None,
            hebrew: None,
            greek: Vec::new(),
            source_forms: Vec::new(),
            natures: Vec::new(),
            forms: Vec::new(),
            body_count: None,
            gloss_count: None,
            language: None,
        }
    }

    /// Les passages suivent l'ordre de lecture : `bereshit-4` avant
    /// `bereshit-11`, que le tri de chaînes inversait ; le livre dans l'ordre
    /// du corpus ; et, dans un verset, le corps avant la glose.
    #[test]
    fn les_passages_suivent_l_ordre_du_texte() {
        fn passage(book: &str, chapter: &str, verse: u32, level: TermLevel) -> Occurrence {
            Occurrence {
                book_id: book.into(),
                chapter_id: chapter.into(),
                verse: Some(verse),
                form: "Qayin".into(),
                level,
                snippet: String::new(),
            }
        }
        let mut b4 = bereshit_4(vec![]);
        b4.n = 4;
        let mut b11 = bereshit_4(vec![]);
        b11.id = "bereshit-11".into();
        b11.n = 11;
        let mut shemot_2 = bereshit_4(vec![]);
        shemot_2.id = "shemot-2".into();
        shemot_2.book_id = "shemot".into();
        shemot_2.n = 2;
        let order = ReadingOrder::new(["bereshit", "shemot"], &[b11, b4, shemot_2]);

        let mut table = BTreeMap::from([(
            "qayin".to_string(),
            vec![
                passage("shemot", "shemot-2", 1, TermLevel::Body),
                passage("bereshit", "bereshit-11", 2, TermLevel::Gloss),
                passage("bereshit", "bereshit-4", 17, TermLevel::Gloss),
                passage("bereshit", "bereshit-4", 17, TermLevel::Body),
                passage("bereshit", "bereshit-4", 1, TermLevel::Body),
            ],
        )]);
        order.sort(&mut table);
        let lieux: Vec<(&str, Option<u32>, TermLevel)> = table["qayin"]
            .iter()
            .map(|o| (o.chapter_id.as_str(), o.verse, o.level))
            .collect();
        assert_eq!(
            lieux,
            [
                ("bereshit-4", Some(1), TermLevel::Body),
                ("bereshit-4", Some(17), TermLevel::Body),
                ("bereshit-4", Some(17), TermLevel::Gloss),
                ("bereshit-11", Some(2), TermLevel::Gloss),
                ("shemot-2", Some(1), TermLevel::Body),
            ]
        );
    }

    /// YHWH n'a pas d'hébreu au document de référence : sa fiche le donne. Un
    /// hébreu déjà arrêté ne cède pas à celui de la fiche (#1147).
    #[test]
    fn a_word_shows_the_original_form_its_card_declares() {
        let hebrew_card = |strong: Option<&str>| {
            let (_, mut card) = fiche("mot", vec![]);
            card.source = Some(crate::reference::SourceDeclaree {
                strong: strong.map(Into::into),
                hebreu: "יְהוָה".into(),
            });
            card
        };
        let mut without = glossary_entry("mot");
        wear_fiche(&mut without, &hebrew_card(Some("3068")));
        assert_eq!(without.hebrew.as_deref(), Some("יְהוָה"));

        let mut settled = glossary_entry("mot");
        settled.hebrew = Some("קָהָל".into());
        wear_fiche(&mut settled, &hebrew_card(Some("3068")));
        assert_eq!(settled.hebrew.as_deref(), Some("קָהָל"));

        // Sans numéro, il s'affiche et ne joint rien ; celui du document de
        // référence, lui, continue de joindre.
        let mut unnumbered = glossary_entry("mot");
        assert!(hebrew_is_for_display_only(&unnumbered, &hebrew_card(None)));
        assert!(!hebrew_is_for_display_only(
            &unnumbered,
            &hebrew_card(Some("3068"))
        ));
        assert!(!hebrew_is_for_display_only(&settled, &hebrew_card(None)));
        wear_fiche(&mut unnumbered, &hebrew_card(None));
        assert_eq!(unnumbered.hebrew.as_deref(), Some("יְהוָה"));

        let (_, mut greek_card) = fiche("mot", vec![]);
        greek_card.greek = vec![crate::schema::GreekForm {
            strong: Some("G58".into()),
            form: "ἀγορά".into(),
        }];
        let mut greek = glossary_entry("mot");
        wear_fiche(&mut greek, &greek_card);
        assert_eq!((greek.hebrew, greek.greek), (None, greek_card.greek));
    }

    /// L'hébreu d'une fiche sans numéro s'affiche, mais n'entre pas dans la
    /// jointure ; avec un numéro, les deux y entrent ensemble.
    #[test]
    fn un_hebreu_sans_numero_ne_joint_aucun_mot() {
        let mut sans_numero = shem_entry("lamekh-fils-de-metoushael");
        sans_numero.hebrew = Some("לֶמֶךְ".into());
        let porte = shem_for_linking(&sans_numero);
        assert_eq!((porte.hebreu, porte.strong), (None, None));

        let mut numerote = shem_entry("qayin");
        numerote.hebrew = Some("קַיִן".into());
        numerote.strong = Some("7014 b".into());
        let porte = shem_for_linking(&numerote);
        assert_eq!((porte.hebreu, porte.strong), (Some("קַיִן"), Some("7014 b")));
    }

    /// Un nom propre ouvre ses passages comme un intraduisible : corps et
    /// gloses séparés, extrait centré sur lui, et dans **sa** table — `moreh`
    /// nomme à la fois un intraduisible et un porteur.
    #[test]
    fn les_shemot_ont_leurs_occurrences_dans_une_table_a_part() {
        let chapitre = bereshit_4(vec![
            crate::schema::Verse {
                n: 1,
                nodes: crate::inline::parse_inline("Et [[Qayin]] naquit"),
            },
            crate::schema::Verse {
                n: 17,
                nodes: crate::inline::parse_inline(
                    "[[Qayin]] bâtit une ville *[que [[Qayin]] nomme comme son fils]*",
                ),
            },
            crate::schema::Verse {
                n: 18,
                nodes: crate::inline::parse_inline("[[Moreh]] et **moreh** et [[Inconnu]]"),
            },
        ]);
        let mut glossary = vec![];
        let shem_lemmas: HashSet<String> =
            ["qayin", "moreh"].iter().map(|s| s.to_string()).collect();
        let indexed = index_occurrences(
            &[chapitre],
            &mut glossary,
            &HashMap::new(),
            &shem_lemmas,
            &HashSet::new(),
        );

        let qayin = &indexed.shem_occurrences["qayin"];
        let lieux: Vec<(Option<u32>, TermLevel)> =
            qayin.iter().map(|o| (o.verse, o.level)).collect();
        assert_eq!(
            lieux,
            [
                (Some(1), TermLevel::Body),
                (Some(17), TermLevel::Body),
                (Some(17), TermLevel::Gloss),
            ]
        );
        assert!(qayin.iter().all(|o| o.snippet.contains("Qayin")));

        // Le porteur dans sa table, l'intraduisible dans la sienne.
        assert_eq!(indexed.shem_occurrences["moreh"].len(), 1);
        assert!(!indexed.occurrences.contains_key("qayin"));
        // Un nom sans fiche n'a pas de table où vivre.
        assert!(!indexed.shem_occurrences.contains_key("inconnu"));

        let shemot = with_occurrence_stats(
            vec![shem_entry("qayin"), shem_entry("hevel")],
            &indexed.shem_occurrences,
        );
        assert_eq!(shemot[0].forms, ["Qayin"]);
        assert_eq!(
            (shemot[0].body_count, shemot[0].gloss_count),
            (Some(2), Some(1))
        );
        // Mesuré et jamais employé : zéro, pas « inconnu ».
        assert_eq!(
            (shemot[1].body_count, shemot[1].gloss_count),
            (Some(0), Some(0))
        );
        assert!(shemot[1].forms.is_empty());
    }

    /// Une unité d'introduction dans un livre qui n'a que ça.
    fn livre_sans_chapitre(lemme: &str) -> Book {
        let unite = Chapter {
            id: "chazon-avraham-0-intro".into(),
            book_id: "chazon-avraham".into(),
            kind: ChapterKind::Intro,
            n: 0,
            title: "Chazon Avraham — introduction".into(),
            title_nodes: vec![],
            subtitle: None,
            status: Status::Brouillon,
            blocks: vec![Block::Para {
                nodes: vec![Inline::Shem {
                    v: "Yaho'el".into(),
                    lemma: lemme.into(),
                }],
            }],
            footer: None,
            verse_count: 0,
            lemmas: vec![],
            source: "chazon-avraham.md".into(),
            reunions: Vec::new(),
        };
        Book {
            id: "chazon-avraham".into(),
            slot: 1,
            title: "Chazon Avraham".into(),
            french: "Apocalypse d'Abraham".into(),
            glose: None,
            short: None,
            hebrew: None,
            corpus_id: "nistarot".into(),
            mode_id: "nistarot".into(),
            group_id: None,
            chapters: vec![],
            intro: Some(unite),
            empty: false,
        }
    }

    /// **Un livre peut n'être qu'une introduction, et il faut le lire.**
    ///
    /// `chazon-avraham` n'a aucun chapitre. Trois parcours ne regardaient que
    /// `chapters` : l'indexeur des Shemot, le relevé de ceux sans fiche, et le
    /// lieur de renvois. Le rendu, lui, atteignait les intros — deux chemins
    /// sur la même donnée, dont un seul complet.
    ///
    /// `Yaho'el` était rendu huit fois en terre brûlée et absent de
    /// `shemot.json` : on touchait le nom, la feuille ne trouvait rien. Et la
    /// garde des fiches orphelines, qui s'appuie sur cette liste, l'aurait
    /// dénoncé comme du travail perdu — on aurait supprimé une fiche valide
    /// sur la foi du rapport.
    ///
    /// Relevé par la session du vault, en comparant les lemmes rendus dans
    /// `dist/books` à ceux de l'index. Deux chemins, deux comptes : 205 et 194.
    #[test]
    fn un_livre_sans_chapitre_est_lu_quand_meme() {
        let livre = livre_sans_chapitre("yahoel");
        assert_eq!(unites(&livre).count(), 1, "l'intro n'a pas été parcourue");

        let mut vus: Vec<String> = Vec::new();
        for unite in unites(&livre) {
            for bloc in &unite.blocks {
                if let Block::Para { nodes } = bloc {
                    collect_shem_lemmes(nodes, &mut vus);
                }
            }
        }
        assert_eq!(vus, ["yahoel"], "le Shem de l'intro n'est pas indexé");
    }

    /// L'intro vient **avant** les chapitres, et s'ajoute sans les remplacer.
    #[test]
    fn l_intro_s_ajoute_aux_chapitres_sans_les_evincer() {
        let mut livre = livre_sans_chapitre("yahoel");
        let mut chapitre = livre.intro.clone().unwrap();
        chapitre.id = "chazon-avraham-1".into();
        chapitre.n = 1;
        livre.chapters = vec![chapitre];
        let ids: Vec<&str> = unites(&livre).map(|u| u.id.as_str()).collect();
        assert_eq!(ids, ["chazon-avraham-0-intro", "chazon-avraham-1"]);
    }

    /// Le rapport nommait un nombre sans jamais nommer sa substance.
    ///
    /// Les Shemot sans fiche étaient calculés, triés, dédoublonnés — puis seul
    /// `.len()` survivait. « 10 Shemot sans fiche » ne permet à personne
    /// d'agir : il faut refaire à la main le relevé que le pipeline vient de
    /// faire. C'est ce qu'a dû faire la session du vault pour les retrouver.
    #[test]
    fn le_rapport_nomme_les_shemot_sans_fiche() {
        let sans = ["**Par'oh** — `lexique/paroh.md`".to_string()];
        // **Le cliquet, posé après l'écriture du rapport et avant de rendre.**
        //
        // Après, pour que `dist/report.md` existe quand l'échec survient : sans
        // lui, celui qui reçoit l'échec n'a que le nombre et doit refaire à la main
        // le relevé que le pipeline vient de faire.
        let rapport = format_report(
            &[],
            &[],
            &Anomalies {
                issues: &[],
                unknown: &BTreeMap::new(),
                superseded: &[],
                mots_sans_numero: &[],
                ors_morts: &[],
                proses_dans_les_formes: &[],
                formes_disputees: &[],
                chuqqot_en_attente: &[],
                chuqqot_ecarts: &chuqqot::Ecarts::default(),
                niveau_trois: &niveau_trois::Restes::default(),
                shemot_sans_fiche: &sans,
                liens_morts: &[],
                densites: &[],
                hors_de_portee: 0,
                formes_partagees: &[],
                deux_couches: &[],
            },
            Path::new("/vault"),
        );
        assert!(
            rapport.contains("## Shemot sans fiche"),
            "la section manque"
        );
        assert!(rapport.contains("Par'oh"), "le nom manque : {rapport}");
    }

    /// Une section vide ne s'écrit pas — comme les trois autres.
    #[test]
    fn sans_shem_orphelin_la_section_ne_parait_pas() {
        // **Le cliquet, posé après l'écriture du rapport et avant de rendre.**
        //
        // Après, pour que `dist/report.md` existe quand l'échec survient : sans
        // lui, celui qui reçoit l'échec n'a que le nombre et doit refaire à la main
        // le relevé que le pipeline vient de faire.
        let rapport = format_report(
            &[],
            &[],
            &Anomalies {
                issues: &[],
                unknown: &BTreeMap::new(),
                superseded: &[],
                mots_sans_numero: &[],
                ors_morts: &[],
                proses_dans_les_formes: &[],
                formes_disputees: &[],
                chuqqot_en_attente: &[],
                chuqqot_ecarts: &chuqqot::Ecarts::default(),
                niveau_trois: &niveau_trois::Restes::default(),
                shemot_sans_fiche: &[],
                liens_morts: &[],
                densites: &[],
                hors_de_portee: 0,
                formes_partagees: &[],
                deux_couches: &[],
            },
            Path::new("/vault"),
        );
        assert!(!rapport.contains("## Shemot sans fiche"));
    }

    #[test]
    fn l_extrait_se_centre_sur_la_forme() {
        let texte = "au commencement Elohim orchestra les cieux et la terre";
        let extrait = make_snippet(texte, "Elohim", 30, 0);
        assert!(extrait.contains("Elohim"));
    }

    #[test]
    fn l_extrait_ne_coupe_pas_au_milieu_d_un_caractere() {
        // Le cas qui distingue Rust de JavaScript : chaque lettre hébraïque
        // pèse deux octets. Une fenêtre comptée en octets rendrait de l'UTF-8
        // invalide, donc une panique.
        let texte = "וַיֵּרָא אֵלָיו יְהוָה וְהוּא יֹשֵׁב פֶּתַח הָאֹהֶל";
        let extrait = make_snippet(texte, "יְהוָה", 20, 0);
        assert!(!extrait.is_empty());
    }

    #[test]
    fn la_seconde_occurrence_donne_un_autre_extrait() {
        // Trois `chesed` dans un même verset ne doivent pas donner trois fois
        // le même extrait.
        let texte = "premier chesed puis beaucoup de mots au milieu et enfin second chesed final";
        let a = make_snippet(texte, "chesed", 30, 0);
        let b = make_snippet(texte, "chesed", 30, 40);
        assert_ne!(a, b);
    }

    #[test]
    fn the_excerpt_finds_the_word_not_the_name_that_contains_it() {
        let text = "MīkhāʾÉl se leva, et tout le peuple avec lui, pour louer ʾÉl ce jour-là";
        let excerpt = make_snippet(text, "ʾÉl", 20, 0);
        assert!(excerpt.contains("louer ʾÉl"), "{excerpt}");
    }

    #[test]
    fn a_form_stuck_to_a_prefix_keeps_its_excerpt() {
        let excerpt = make_snippet("il monta vers hāʾÉl avant la nuit", "ʾÉl", 20, 0);
        assert!(excerpt.contains("hāʾÉl"), "{excerpt}");
    }

    #[test]
    fn la_piste_prend_le_prefixe_le_plus_long() {
        let connus = ["tsadiq", "tsa", "shaliach"];
        assert_eq!(
            guess_lemma("tsadiqim", connus.into_iter()),
            Some("tsadiq".into())
        );
        // Un lemme de moins de quatre lettres ne fait pas une piste : il
        // attraperait n'importe quoi.
        assert_eq!(guess_lemma("tsadiqim", ["tsa"].into_iter()), None);
    }

    #[test]
    fn une_forme_egale_a_son_lemme_n_est_pas_une_piste() {
        assert_eq!(guess_lemma("chesed", ["chesed"].into_iter()), None);
    }

    fn publies(lemmes: &[&str]) -> HashSet<String> {
        lemmes.iter().map(|l| (*l).to_string()).collect()
    }

    /// Une forme qu'une seule fiche déclare ouvre cette fiche.
    #[test]
    fn une_forme_declaree_une_seule_fois_ouvre_sa_fiche() {
        let formes = vec!["vayomer".to_string()];
        let (declarees, disputees) =
            forms_declared_by_cards([("amar", formes.as_slice())], &publies(&["amar"]));
        assert_eq!(declarees.get("vayomer"), Some(&"amar".to_string()));
        assert!(disputees.is_empty());
    }

    /// **Deux fiches, une forme : inerte, et nommée — dans les deux ordres.**
    ///
    /// L'ordre inversé est l'épreuve : c'est lui que la `HashMap` de
    /// `read_fiches` changeait d'une exécution à l'autre.
    #[test]
    fn une_forme_que_deux_fiches_declarent_reste_inerte_quel_que_soit_l_ordre() {
        let communes = vec!["vayomer bilibbo".to_string()];
        let publiees = publies(&["lev", "amar"]);
        let a = forms_declared_by_cards(
            [("lev", communes.as_slice()), ("amar", communes.as_slice())],
            &publiees,
        );
        let b = forms_declared_by_cards(
            [("amar", communes.as_slice()), ("lev", communes.as_slice())],
            &publiees,
        );
        assert_eq!(a, b);
        let (declarees, disputees) = a;
        assert!(declarees.is_empty(), "{declarees:?}");
        assert_eq!(disputees.len(), 1);
        assert_eq!(disputees[0].1, vec!["amar".to_string(), "lev".to_string()]);
    }

    fn fiche(stem: &str, blocs: Vec<Block>) -> (String, Fiche) {
        (
            crate::inline::slugify(stem),
            Fiche {
                titre: stem.into(),
                blocs,
                refus_de_formes: vec![],
                formes: vec![],
                source: None,
                names_a_bearer: crate::reference::names_a_bearer(stem),
                nature: None,
                shem_natures: Vec::new(),
                theme: None,
                greek: Vec::new(),
                source_forms: Vec::new(),
                language: None,
            },
        )
    }

    fn glossary_entry(lemma: &str) -> GlossaryEntry {
        GlossaryEntry {
            lemma: lemma.into(),
            title: lemma.into(),
            tagged: true,
            forms: vec![],
            hebrew: None,
            strong: None,
            hebreu_de_la_fiche: None,
            greek: Vec::new(),
            rendering: None,
            definition: None,
            tagging_note: None,
            first_use: None,
            source_section: None,
            nature: None,
            theme: None,
            count: 0,
            body_count: 0,
            gloss_count: 0,
            language: None,
        }
    }

    /// Le lexique d'épreuve : deux porteurs qu'aucun `[[…]]` n'atteint, un
    /// lieu qui est aussi un lemme du glossaire, une fiche de mot sans lemme,
    /// un lemme du glossaire au nom majuscule, et la feuille de prononciation.
    fn lexique_d_epreuve() -> (HashMap<String, Fiche>, Vec<GlossaryEntry>) {
        let fiches: HashMap<String, Fiche> = [
            fiche("Avraham", vec![Block::Rule]),
            fiche("Mitsrayim", vec![Block::Rule]),
            fiche("gan", vec![Block::Rule]),
            fiche("naḥash", vec![Block::Rule]),
            fiche("YHWH", vec![Block::Rule]),
            fiche(PRONONCIATION, vec![Block::Rule]),
        ]
        .into_iter()
        .collect();
        let glossary = vec![glossary_entry("gan"), glossary_entry("yhwh")];
        (fiches, glossary)
    }

    /// **Toute fiche de porteur part, qu'un `[[…]]` l'atteigne ou non** —
    /// décision du 23 décembre 2026. Contre la règle d'avant, `Avraham` et
    /// `Mitsrayim`, qu'aucun lien ne nomme ici, restaient dans le vault.
    ///
    /// Et la règle ne se prend pas à la lettre : une fiche de mot sans lemme
    /// (`naḥash`) n'est pas une personne, un lemme du glossaire reste un
    /// terme même en majuscules (`YHWH`), et la feuille de prononciation n'est
    /// pas une fiche. `gan` part parce qu'un `[[Gan]]` le désigne.
    #[test]
    fn toute_fiche_de_porteur_est_livree_liee_ou_non() {
        let (fiches, glossary) = lexique_d_epreuve();
        let livrees = delivered_shemot(&fiches, &glossary, vec!["gan".into()]);
        assert_eq!(livrees, ["avraham", "gan", "mitsrayim"]);
    }

    /// **Une fiche de mot courant part, sans section** (#967). Contre la règle
    /// d'avant, `naḥash`, qu'aucun lemme du glossaire ne porte, restait dans
    /// le vault et le rapport la disait orpheline.
    ///
    /// Les porteurs n'en donnent pas (ils partent comme Shem), un lemme du
    /// glossaire non plus (il a déjà son entrée), ni la feuille de
    /// prononciation, qui n'est pas une fiche.
    /// `kol-basar` s'ouvrait sur `basar` avant que `kol` soit publiée : il
    /// doit continuer. `ben-bayit`, entre deux mots courants, reste en litige.
    #[test]
    fn un_mot_courant_cede_la_forme_a_une_entree_du_document() {
        let mut basar = glossary_entry("basar");
        basar.source_section = Some("3.1".into());
        let mut kol = glossary_entry("kol");
        kol.source_section = None;
        let mut ben = glossary_entry("ben");
        ben.source_section = None;
        let mut bayit = glossary_entry("bayit");
        bayit.source_section = None;
        let disputees = vec![
            (
                "kol-basar".to_string(),
                vec!["basar".to_string(), "kol".to_string()],
            ),
            (
                "ben-bayit".to_string(),
                vec!["bayit".to_string(), "ben".to_string()],
            ),
        ];
        let (cedees, restantes) = yield_to_reference_entries(disputees, &[basar, kol, ben, bayit]);
        assert_eq!(cedees, [("kol-basar".to_string(), "basar".to_string())]);
        assert_eq!(restantes.len(), 1);
        assert_eq!(restantes[0].0, "ben-bayit");
    }

    #[test]
    fn une_fiche_de_mot_courant_part_sans_section() {
        let (fiches, glossary) = lexique_d_epreuve();
        let entrees = everyday_word_entries(&fiches, &glossary);
        let lemmes: Vec<&str> = entrees.iter().map(|e| e.lemma.as_str()).collect();
        assert_eq!(lemmes, ["naḥash"]);
        assert!(!entrees[0].tagged, "le texte ne marque pas un mot courant");
        assert_eq!(
            entrees[0].source_section, None,
            "aucune section ne le porte"
        );
        assert_eq!(entrees[0].title, "naḥash");
    }

    /// La garde qui succède à celle des orphelines : un mot courant que le
    /// verset ne peut pas ouvrir, faute de numéro. Une entrée du document de
    /// référence n'y paraît jamais — elle se touche dans le texte ou porte un
    /// rendu.
    #[test]
    fn un_mot_courant_sans_numero_est_signale() {
        let mut numerote = glossary_entry("bayit");
        numerote.source_section = None;
        numerote.strong = Some("1004".into());
        let mut muet = glossary_entry("naḥash");
        muet.source_section = None;
        let mut fixe = glossary_entry("bara");
        fixe.source_section = Some("3.1".into());
        assert_eq!(
            unnumbered_everyday_words(&[numerote, muet, fixe]),
            ["naḥash"]
        );
    }

    /// Une fiche non publiée ne revendique rien : elle ne crée pas de litige.
    #[test]
    fn une_fiche_non_publiee_ne_dispute_pas_une_forme() {
        let communes = vec!["vayomer bilibbo".to_string()];
        let (declarees, disputees) = forms_declared_by_cards(
            [("lev", communes.as_slice()), ("sim", communes.as_slice())],
            &publies(&["lev"]),
        );
        assert!(disputees.is_empty());
        assert_eq!(declarees.values().next(), Some(&"lev".to_string()));
    }
}
