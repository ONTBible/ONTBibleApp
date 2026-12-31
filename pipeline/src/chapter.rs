//! Le parseur d'unité ONT — un fichier `.md` du vault devient un `Chapter`.
//!
//! Une « unité » au sens du §2.3 : un bloc fonctionnel, qui se clôt quand une
//! fonction cosmique est accomplie — pas quand un numéro de chapitre biblique
//! change. Les feuilles d'introduction (§2.7) passent par le même chemin, avec
//! `kind: intro`.

use std::collections::BTreeSet;

use once_cell::sync::Lazy;
use regex::Regex;

use crate::blocks::parse_blocks;
use crate::inline::{collect_terms, lint_markers, parse_inline, plain_text, tidy, PlainOptions};
use crate::schema::{
    Block, Chapter, ChapterKind, Footer, Inline, Reunion, Status, Subtitle, TermLevel, Verse,
};

/// Les exposants de la numérotation des versets (§2.2).
const SUPERSCRIPTS: [char; 10] = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];

fn est_exposant(c: char) -> bool {
    SUPERSCRIPTS.contains(&c)
}

/// `¹⁰` → `10`.
fn super_to_int(run: &str) -> u32 {
    let mut chiffres = String::new();
    for c in run.chars() {
        if let Some(i) = SUPERSCRIPTS.iter().position(|s| *s == c) {
            chiffres.push_str(&i.to_string());
        }
    }
    chiffres.parse().unwrap_or(0)
}

/// Les séquences d'exposants d'un texte, avec leur position en octets.
fn sequences_d_exposants(texte: &str) -> Vec<(usize, usize, String)> {
    let mut out = Vec::new();
    let mut debut: Option<usize> = None;
    let mut courant = String::new();

    for (i, c) in texte.char_indices() {
        if est_exposant(c) {
            if debut.is_none() {
                debut = Some(i);
            }
            courant.push(c);
        } else if let Some(d) = debut.take() {
            out.push((d, d + courant.len(), std::mem::take(&mut courant)));
        }
    }
    if let Some(d) = debut {
        out.push((d, d + courant.len(), courant));
    }
    out
}

/// Découpe un paragraphe en versets, si c'en est un.
///
/// Un paragraphe du vault porte souvent plusieurs versets à la suite —
/// `³ Ils cherchèrent… ⁴ Car le sol…`. Rend `None` si le paragraphe ne commence
/// pas par un exposant : c'est alors de la prose, et l'y forcer inventerait des
/// versets là où l'auteur n'en a pas mis.
pub fn split_verses(nodes: &[Inline]) -> Option<Vec<Verse>> {
    let Some(Inline::Text { v }) = nodes.first() else {
        return None;
    };
    if !v.trim_start().starts_with(est_exposant) {
        return None;
    }

    let mut verses: Vec<Verse> = Vec::new();
    let mut current: Option<Verse> = None;

    for node in nodes {
        let Inline::Text { v } = node else {
            if let Some(c) = current.as_mut() {
                c.nodes.push(node.clone());
            }
            continue;
        };

        let mut last = 0usize;
        for (debut, fin, run) in sequences_d_exposants(v) {
            let avant = &v[last..debut];
            if !avant.is_empty() {
                if let Some(c) = current.as_mut() {
                    c.nodes.push(Inline::Text {
                        v: avant.to_string(),
                    });
                }
            }
            if let Some(c) = current.take() {
                verses.push(c);
            }
            current = Some(Verse {
                n: super_to_int(&run),
                nodes: Vec::new(),
            });
            last = fin;
        }

        let reste = &v[last..];
        if !reste.is_empty() {
            if let Some(c) = current.as_mut() {
                c.nodes.push(Inline::Text {
                    v: reste.to_string(),
                });
            }
        }
    }

    if let Some(c) = current {
        verses.push(c);
    }
    if verses.is_empty() {
        return None;
    }

    // Chaque verset s'ouvre sur l'espace qui suivait son exposant : on le
    // retire, sinon tout le corpus commencerait par une espace.
    for verse in &mut verses {
        let vide = match verse.nodes.first_mut() {
            Some(Inline::Text { v }) => {
                *v = v.trim_start().to_string();
                v.is_empty()
            }
            _ => false,
        };
        if vide {
            verse.nodes.remove(0);
        }
        // **Aucun saut de ligne au bord d'un verset** (16/12/26). Les versets
        // d'un paragraphe se suivent sur des lignes consécutives, que
        // `parse_lines` relie par un `break` : il restait dans le verset
        // d'avant, et le site le rendait en `<br />`. C'est l'exposant qui
        // coupe, pas le saut. Un saut **dans** le verset reste.
        while matches!(verse.nodes.last(), Some(Inline::Break)) {
            verse.nodes.pop();
        }
        while matches!(verse.nodes.first(), Some(Inline::Break)) {
            verse.nodes.remove(0);
        }
    }
    Some(verses)
}

/// Transforme les paragraphes versifiés en blocs de versets.
///
/// **Un paragraphe sans numéro qui suit un verset en est la suite.** Les
/// paragraphes de lecture du vault (#245) coupent parfois un verset en deux :
/// « ⁸ ʾElohim nomma la Voûte : « Cieux ». », une ligne vide, puis « Il y eut
/// un soir, puis un matin — ce fut le deuxième jour. » La seconde moitié
/// sortait en paragraphe hors de tout verset : impossible à sélectionner ni à
/// toucher (Gloire, 17/12/26, sur Bereshit 1:8 ; neuf cas mesurés, tous des
/// suites). Elle rejoint le dernier verset, après un double saut qui garde le
/// paragraphe à l'écran. Un titre entre les deux rompt le lien : un
/// commentaire posé sous un titre reste un paragraphe.
fn lift_verses(blocks: Vec<Block>) -> Vec<Block> {
    let mut sortie: Vec<Block> = Vec::with_capacity(blocks.len());
    for block in blocks {
        let block = match block {
            Block::Para { nodes } => match split_verses(&nodes) {
                Some(verses) => Block::Verses { verses },
                None => Block::Para { nodes },
            },
            autre => autre,
        };
        if let Block::Para { nodes } = &block {
            if let Some(Block::Verses { verses }) = sortie.last_mut() {
                if let Some(dernier) = verses.last_mut() {
                    dernier.nodes.push(Inline::Break);
                    dernier.nodes.push(Inline::Break);
                    dernier.nodes.extend(nodes.iter().cloned());
                    continue;
                }
            }
        }
        sortie.push(block);
    }
    sortie
}

static PARENTHESES: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\((.+)\)$").unwrap());

/// Lit le sous-titre de référence — `*(Genèse / בְּרֵאשִׁית 18:1-33)*`.
///
/// Le nom français n'est qu'un pont de navigation (§2.6) ; le renvoi biblique
/// est la **seule trace** de la numérotation d'origine, la numérotation ONT
/// repartant toujours de ¹ (§2.2).
pub fn parse_subtitle(block: &Block) -> Option<Subtitle> {
    let Block::Para { nodes } = block else {
        return None;
    };

    let brut = tidy(&plain_text(
        nodes,
        PlainOptions {
            level3: true,
            ..Default::default()
        },
    ));
    let inner = PARENTHESES.captures(&brut)?.get(1)?.as_str().to_string();
    let cut = inner.find(" / ")?;

    let french = inner[..cut].trim().to_string();
    let right = inner[cut + 3..].trim().to_string();

    // L'hébreu ne porte pas de chiffres arabes : le premier chiffre ouvre le
    // renvoi biblique, s'il y en a un. Une introduction n'en a pas — elle ne
    // recouvre aucun verset — et c'est le piège que `#[serde(default)]` ne
    // couvre pas côté liseuse : la clé est là, elle vaut `null`.
    let digit = right.char_indices().find(|(_, c)| c.is_ascii_digit());
    let (hebrew, reference) = match digit {
        None => (right.clone(), None),
        Some((i, _)) => {
            let r = right[i..].trim().to_string();
            (
                right[..i].trim().to_string(),
                if r.is_empty() { None } else { Some(r) },
            )
        }
    };

    Some(Subtitle {
        french,
        hebrew,
        reference,
    })
}

static VERSION: Lazy<Regex> = Lazy::new(|| Regex::new(r"(?i)version\s+([\d.]+)").unwrap());
static VERROUILLE: Lazy<Regex> = Lazy::new(|| Regex::new(r"(?i)verrouill").unwrap());
static STATE_LINE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"(?i)version\s+\d|verrouill|à valider").unwrap());

/// Lit le pied de page : la ligne d'état, puis ses notes éventuelles.
///
/// **L'état ne se lit que dans le premier paragraphe.** Chercher dans tout ce
/// qui suit le filet prenait une introduction entière pour un pied, parce
/// qu'elle parlait « des autres versions » d'un texte ; et un « verrouillé »
/// dans une phrase aurait marqué l'unité comme verrouillée.
fn parse_footer(blocks: &[Block]) -> Option<Footer> {
    let Some(Block::Para { nodes }) = blocks.first() else {
        return None;
    };
    let state_line = tidy(&plain_text(nodes, PlainOptions::default()));

    if !STATE_LINE.is_match(&state_line) {
        return None;
    }

    Some(Footer {
        version: VERSION
            .captures(&state_line)
            .and_then(|c| c.get(1).map(|m| m.as_str().to_string())),
        locked: VERROUILLE.is_match(&state_line),
        notes: blocks[1..].to_vec(),
    })
}

pub struct ChapterSource {
    /// Chemin relatif à la racine du vault.
    pub path: String,
    pub text: String,
    pub book_id: String,
    pub status: Status,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Issue {
    pub line: usize,
    pub message: String,
}

pub struct ParsedChapter {
    pub chapter: Chapter,
    /// Anomalies de balisage repérées, avec leur numéro de ligne.
    pub issues: Vec<Issue>,
}

static NOM_FICHIER: Lazy<Regex> = Lazy::new(|| Regex::new(r"^(.+)-(\d+)(-intro)?$").unwrap());

/// Déduit le numéro d'unité et le type depuis le nom de fichier.
fn read_file_name(path: &str) -> (String, u32, ChapterKind) {
    let id = path
        .rsplit('/')
        .next()
        .unwrap_or(path)
        .trim_end_matches(".md")
        .to_string();

    match NOM_FICHIER.captures(&id) {
        Some(m) => (
            id.clone(),
            m.get(2).and_then(|g| g.as_str().parse().ok()).unwrap_or(0),
            if m.get(3).is_some() {
                ChapterKind::Intro
            } else {
                ChapterKind::Chapter
            },
        ),
        None => (id, 0, ChapterKind::Chapter),
    }
}

/// Où s'arrête ce qui sera publié.
///
/// Rend l'indice de la première ligne du paratexte, ou le nombre de lignes
/// s'il n'y en a pas. La décision est celle de `parse_footer`, pas une règle
/// écrite en double : on cherche le dernier filet dont la suite s'analyse
/// comme un pied de page.
fn fin_du_corps(lines: &[String]) -> usize {
    for (index, ligne) in lines.iter().enumerate().rev() {
        if ligne.trim() != "---" {
            continue;
        }
        if parse_footer(&parse_blocks(&lines[index + 1..])).is_some() {
            return index;
        }
    }
    lines.len()
}

static COMMENTAIRE: Lazy<Regex> = Lazy::new(|| Regex::new(r"(?s)%%(.*?)%%").unwrap());
static REUNIS: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\s*réunis\s*:(.*)$").unwrap());
static PLAGE_REUNIE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^(\d+):(\d+)\s*[—–-]\s*(\d+)$").unwrap());

/// Le texte sans ses commentaires Obsidian `%% … %%`, et ce qu'ils disaient.
///
/// Obsidian ne les montre pas à la lecture ; l'app et le site ne doivent pas
/// les montrer non plus. Chaque commentaire est remplacé par ses seuls retours
/// à la ligne, pour que les numéros de ligne des anomalies restent ceux du
/// fichier. Le contenu revient avec la ligne où il commence.
fn sans_commentaires(texte: &str) -> (String, Vec<(usize, String)>) {
    let mut dits = Vec::new();
    let nettoye = COMMENTAIRE.replace_all(texte, |c: &regex::Captures<'_>| {
        let debut = c.get(0).map_or(0, |m| m.start());
        let ligne = texte[..debut].matches('\n').count() + 1;
        let contenu = c.get(1).map_or("", |m| m.as_str());
        dits.push((ligne, contenu.to_string()));
        "\n".repeat(contenu.matches('\n').count())
    });
    (nettoye.into_owned(), dits)
}

/// Lit `réunis : 2:11-12 ; 3:4-6` dans les commentaires de l'unité.
///
/// Seule la forme à un chapitre est admise : une réunion qui enjamberait deux
/// chapitres bibliques n'a pas de cas dans le corpus, et l'accepter sans
/// épreuve serait promettre une jointure que rien ne vérifie.
fn lire_les_reunions(commentaires: &[(usize, String)]) -> (Vec<Reunion>, Vec<Issue>) {
    let mut reunions = Vec::new();
    let mut issues = Vec::new();
    for (ligne, contenu) in commentaires {
        let Some(c) = REUNIS.captures(contenu.trim()) else {
            continue;
        };
        for morceau in c[1].split(';').map(str::trim).filter(|m| !m.is_empty()) {
            let lue = PLAGE_REUNIE.captures(morceau).and_then(|p| {
                Some(Reunion {
                    chapitre: nombre(p.get(1))?,
                    premier: nombre(p.get(2))?,
                    dernier: nombre(p.get(3))?,
                })
            });
            match lue {
                Some(r) if r.premier < r.dernier => reunions.push(r),
                _ => issues.push(Issue {
                    line: *ligne,
                    message: format!(
                        "réunion « {morceau} » illisible — la forme est `chapitre:premier-dernier`, \
                         sur au moins deux versets (`2:11-12`)"
                    ),
                }),
            }
        }
    }
    (reunions, issues)
}

/// Parse un fichier du vault en unité ONT.
pub fn parse_chapter(source: &ChapterSource) -> ParsedChapter {
    let (texte, commentaires) = sans_commentaires(&source.text);
    let (reunions, issues_des_reunions) = lire_les_reunions(&commentaires);
    let lines: Vec<String> = texte
        .split('\n')
        .map(|l| l.trim_end_matches('\r').to_string())
        .collect();
    let (id, n, kind) = read_file_name(&source.path);

    // **On ne contrôle que ce qui sera publié.**
    //
    // Le contrôle passait sur toutes les lignes du fichier, paratexte compris
    // — le bloc « Décisions terminologiques » qui suit le dernier filet et que
    // `parse_footer` écarte du corps. Or ce paratexte imbrique volontiers
    // italique et gras (`***emunah*`), ce que `lint_markers` signale à juste
    // titre pour un verset et à tort pour une note d'apparat.
    //
    // Le rapport annonçait ainsi vingt-deux anomalies dont **aucune**
    // n'atteignait un lecteur. Un rapport qui crie au loup n'est pas seulement
    // inutile : il enterre le vrai déséquilibre qui viendra un jour dans un
    // verset.
    //
    // La borne n'est pas devinée — elle rejoue la décision de l'analyseur en
    // appelant `parse_footer` lui-même. Une note d'apparat qui cesserait d'en
    // être une redeviendrait donc contrôlée, sans que personne y pense.
    let fin_du_corps = fin_du_corps(&lines);
    let issues: Vec<Issue> = lines
        .iter()
        .take(fin_du_corps)
        .enumerate()
        .flat_map(|(index, line)| {
            lint_markers(line).into_iter().map(move |message| Issue {
                line: index + 1,
                message,
            })
        })
        .chain(issues_des_reunions)
        .chain(texte.contains("%%").then(|| Issue {
            line: texte[..texte.find("%%").unwrap_or(0)].matches('\n').count() + 1,
            message: "commentaire `%%` jamais refermé — il paraîtrait en clair".to_string(),
        }))
        .collect();

    let blocks = parse_blocks(&lines);

    // En-tête : le titre, puis éventuellement le sous-titre de référence.
    let mut cursor = 0usize;
    let mut title_nodes = parse_inline(&id);
    if let Some(Block::Heading { level: 1, nodes }) = blocks.first() {
        title_nodes = nodes.clone();
        cursor += 1;
    }

    let mut subtitle = None;
    if let Some(bloc) = blocks.get(cursor) {
        subtitle = parse_subtitle(bloc);
        if subtitle.is_some() {
            cursor += 1;
        }
    }

    // Pied de page : ce qui suit le **dernier** filet, s'il s'annonce comme
    // tel. On ne se fie pas à la position mais au contenu — un filet est un
    // ornement fréquent, et prendre le premier venu emporterait du corps.
    let mut body: Vec<Block> = blocks[cursor..].to_vec();
    let mut footer = None;
    if let Some(dernier) = body.iter().rposition(|b| matches!(b, Block::Rule)) {
        let candidat = &body[dernier + 1..];
        footer = parse_footer(candidat);
        if footer.is_some() {
            body.truncate(dernier);
        }
    }

    // Le filet qui sépare l'en-tête du corps n'est qu'un ornement.
    while matches!(body.first(), Some(Block::Rule)) {
        body.remove(0);
    }

    let body = lift_verses(body);

    // **Une citation numérotée est un verset, et elle compte.** Le compte ne
    // lisait que les blocs de versets : les cinq citations d'un chapitre (dont
    // Jérémie 6:16 au verset 34) restaient dehors, et le sélecteur s'arrêtait
    // à 30 versets sur 35 (Gloire, 17/12/26). L'app rend déjà ces citations
    // comme des versets (`quotedVerse`) ; le compte les suit.
    let verse_count: u32 = body
        .iter()
        .map(|b| match b {
            Block::Verses { verses } => verses.len() as u32,
            Block::Quote { nodes } => split_verses(nodes).map_or(0, |v| v.len() as u32),
            _ => 0,
        })
        .sum();

    // `BTreeSet` plutôt qu'un tri après coup : il déduplique et ordonne d'un
    // seul geste, dans l'ordre lexicographique — le même que `Array.sort()`
    // sur des chaînes ASCII, ce que les lemmes sont toujours.
    let mut lemmas = BTreeSet::new();
    for bloc in &body {
        let mut trouves = Vec::new();
        match bloc {
            Block::Verses { verses } => {
                for verse in verses {
                    collect_terms(&verse.nodes, TermLevel::Body, &mut trouves);
                }
            }
            Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
                collect_terms(nodes, TermLevel::Body, &mut trouves);
            }
            _ => {}
        }
        for t in trouves {
            lemmas.insert(t.lemma);
        }
    }

    ParsedChapter {
        chapter: Chapter {
            id: id.clone(),
            book_id: source.book_id.clone(),
            kind,
            n,
            title: tidy(&plain_text(&title_nodes, PlainOptions::default())),
            title_nodes,
            subtitle,
            status: source.status,
            blocks: body,
            footer,
            verse_count,
            lemmas: lemmas.into_iter().collect(),
            source: source.path.clone(),
            reunions,
        },
        issues,
    }
}

// ───────────────────────────────────────────────────────────────────────────
// L'index des renvois — de la numérotation ONT vers la numérotation reçue
// ───────────────────────────────────────────────────────────────────────────

/// La plage biblique qu'un sous-titre déclare, une fois lue.
///
/// Le sous-titre est la **seule trace** de la numérotation d'origine, celle de
/// l'ONT repartant de ¹ à chaque **parashah** (§2.2). Le vault n'écrit que ces
/// quatre formes — relevées sur les 22 unités qui en portent une, non supposées.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PlageBiblique {
    /// `6` — le chapitre entier. Sa longueur n'est pas déclarée : ce sont les
    /// versets de l'unité qui la donnent.
    ChapitreEntier(u32),
    /// `18:1-33` — une plage de versets dans un seul chapitre. C'est la seule
    /// forme qui déclare son propre compte, donc la seule qui se contrôle.
    Versets {
        chapitre: u32,
        premier: u32,
        dernier: u32,
    },
    /// `7-8` — des chapitres entiers, que la numérotation ONT sépare en autant
    /// de séries puisqu'elle repart de ¹ à chaque frontière.
    Chapitres { premier: u32, dernier: u32 },
    /// `1:1 — 2:3` — la plage traverse une frontière de chapitre.
    Traversee {
        depuis: (u32, u32),
        jusqu_a: (u32, u32),
    },
}

/// Pourquoi une unité n'a pas pu être indexée.
///
/// Elle **refuse** au lieu de deviner, et c'est tout l'objet du type. Une
/// correspondance fausse ne rend pas le renvoi inerte : elle l'envoie **au
/// mauvais verset**, et le lecteur arrive ailleurs sans que rien ne le lui
/// dise. Un renvoi cassé se voit ; un renvoi qui ment, jamais.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum IndexRefuse {
    /// Le sous-titre porte une forme qu'on ne sait pas lire.
    PlageIllisible(String),
    /// La plage annonce un nombre de versets, l'unité en porte un autre.
    /// C'est la somme de contrôle, et elle attrape les trous du corpus.
    CompteDiscordant { attendu: u32, reel: u32 },
    /// La plage annonce N chapitres, la numérotation n'y montre pas N séries.
    SeriesDiscordantes { chapitres: u32, series: usize },
    /// L'unité ne porte aucun verset numéroté — une introduction, ou de la prose.
    AucunVerset,
}

static PLAGE_TRAVERSEE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^(\d+):(\d+)\s*[—–-]\s*(\d+):(\d+)$").unwrap());
static PLAGE_VERSETS: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^(\d+):(\d+)\s*[—–-]\s*(\d+)$").unwrap());
static PLAGE_CHAPITRES: Lazy<Regex> = Lazy::new(|| Regex::new(r"^(\d+)\s*[—–-]\s*(\d+)$").unwrap());
static PLAGE_CHAPITRE: Lazy<Regex> = Lazy::new(|| Regex::new(r"^(\d+)$").unwrap());

fn nombre(c: Option<regex::Match<'_>>) -> Option<u32> {
    c?.as_str().parse().ok()
}

/// Lit le renvoi brut du sous-titre — `"18:1-33"` — en plage structurée.
///
/// L'ordre des essais compte : la traversée porte deux `:` et serait happée par
/// la forme à un seul chapitre, qui n'en attend qu'un.
pub fn lire_la_plage(reference: &str) -> Option<PlageBiblique> {
    let r = reference.trim();
    if let Some(c) = PLAGE_TRAVERSEE.captures(r) {
        return Some(PlageBiblique::Traversee {
            depuis: (nombre(c.get(1))?, nombre(c.get(2))?),
            jusqu_a: (nombre(c.get(3))?, nombre(c.get(4))?),
        });
    }
    if let Some(c) = PLAGE_VERSETS.captures(r) {
        return Some(PlageBiblique::Versets {
            chapitre: nombre(c.get(1))?,
            premier: nombre(c.get(2))?,
            dernier: nombre(c.get(3))?,
        });
    }
    if let Some(c) = PLAGE_CHAPITRES.captures(r) {
        return Some(PlageBiblique::Chapitres {
            premier: nombre(c.get(1))?,
            dernier: nombre(c.get(2))?,
        });
    }
    if let Some(c) = PLAGE_CHAPITRE.captures(r) {
        return Some(PlageBiblique::ChapitreEntier(nombre(c.get(1))?));
    }
    None
}

/// Découpe la suite des numéros ONT en séries — une série se rompt quand le
/// numéro cesse de croître, c'est-à-dire à chaque redémarrage du §2.2.
fn series(versets: &[u32]) -> Vec<&[u32]> {
    let mut coupes = vec![0usize];
    for i in 1..versets.len() {
        if versets[i] <= versets[i - 1] {
            coupes.push(i);
        }
    }
    coupes.push(versets.len());
    coupes.windows(2).map(|w| &versets[w[0]..w[1]]).collect()
}

/// Donne, pour chaque verset de l'unité, sa coordonnée dans la numérotation
/// reçue — `(chapitre, verset)`.
///
/// N'a besoin d'aucune Bible : la plage et la structure des versets suffisent,
/// et c'est délibéré. Un pipeline qui devrait embarquer un texte source pour
/// résoudre un renvoi dépendrait d'une donnée que le vault ne contrôle pas.
pub fn indexer(plage: &PlageBiblique, versets: &[u32]) -> Result<Vec<(u32, u32)>, IndexRefuse> {
    if versets.is_empty() {
        return Err(IndexRefuse::AucunVerset);
    }
    match plage {
        // Le chapitre entier : la longueur n'est pas déclarée, donc rien à
        // contrôler. Les numéros ONT sont ceux du chapitre.
        PlageBiblique::ChapitreEntier(c) => Ok(versets.iter().map(|v| (*c, *v)).collect()),

        // La seule forme qui déclare son compte — donc la seule qui se contrôle.
        PlageBiblique::Versets {
            chapitre,
            premier,
            dernier,
        } => {
            let attendu = dernier.saturating_sub(*premier) + 1;
            let reel = versets.len() as u32;
            if attendu != reel {
                return Err(IndexRefuse::CompteDiscordant { attendu, reel });
            }
            Ok(versets
                .iter()
                .map(|v| (*chapitre, premier + v - 1))
                .collect())
        }

        // Des chapitres entiers : c'est la numérotation ONT qui dit où ils se
        // séparent, puisqu'elle repart de ¹ (§2.2).
        PlageBiblique::Chapitres { premier, dernier } => {
            let attendus = dernier.saturating_sub(*premier) + 1;
            let series = series(versets);
            if series.len() != attendus as usize {
                return Err(IndexRefuse::SeriesDiscordantes {
                    chapitres: attendus,
                    series: series.len(),
                });
            }
            Ok(series
                .iter()
                .enumerate()
                .flat_map(|(k, serie)| serie.iter().map(move |v| (premier + k as u32, *v)))
                .collect())
        }

        // La traversée. Le vault la traite de deux façons — `bereshit-7` repart
        // de ¹, `bereshit-1` continue —, et les deux se lisent : deux séries
        // donnent les deux chapitres, une seule se coupe par la queue, dont la
        // plage déclare la longueur.
        PlageBiblique::Traversee { depuis, jusqu_a } => {
            let (c1, v1) = *depuis;
            let (c2, v2) = *jusqu_a;
            let series = series(versets);
            if series.len() == 2 {
                let mut out: Vec<(u32, u32)> = series[0].iter().map(|v| (c1, v1 + v - 1)).collect();
                out.extend(series[1].iter().map(|v| (c2, *v)));
                return Ok(out);
            }
            let total = versets.len() as u32;
            if total <= v2 {
                return Err(IndexRefuse::CompteDiscordant {
                    attendu: v2 + 1,
                    reel: total,
                });
            }
            let tete = total - v2;
            Ok(versets
                .iter()
                .enumerate()
                .map(|(i, v)| {
                    if (i as u32) < tete {
                        (c1, v1 + v - 1)
                    } else {
                        (c2, *v - tete)
                    }
                })
                .collect())
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// **Un verset ne finit pas par un saut de ligne** (16/12/26). Dans un
    /// paragraphe, les versets se suivent sur des lignes consécutives ;
    /// `parse_lines` les relie par un `break`, qui finissait dans le verset
    /// d'avant. Le site rend chaque `break` en `<br />` : chaque verset y
    /// repartait à la ligne. C'est l'exposant qui coupe, pas le saut.
    #[test]
    fn un_verset_ne_finit_pas_par_un_saut() {
        let nodes = vec![
            Inline::Text {
                v: "¹ Au commencement".into(),
            },
            Inline::Break,
            Inline::Text {
                v: "² Et la terre".into(),
            },
        ];
        let verses = split_verses(&nodes).expect("des versets");
        assert_eq!(verses.len(), 2);
        assert!(
            !verses
                .iter()
                .any(|v| matches!(v.nodes.last(), Some(Inline::Break))
                    || matches!(v.nodes.first(), Some(Inline::Break))),
            "un saut reste au bord d'un verset : {verses:?}"
        );
    }

    /// Un saut **à l'intérieur** d'un verset reste : il sépare deux lignes du
    /// même verset, et c'est du texte.
    #[test]
    fn un_paragraphe_sans_numero_prolonge_le_verset() {
        let blocs = vec![
            Block::Para {
                nodes: vec![Inline::Text {
                    v: "⁷ Il fit. ⁸ Il nomma la Voûte.".into(),
                }],
            },
            Block::Para {
                nodes: vec![Inline::Text {
                    v: "Il y eut un soir.".into(),
                }],
            },
            Block::Heading {
                level: 2,
                nodes: vec![Inline::Text {
                    v: "Jour suivant".into(),
                }],
            },
            Block::Para {
                nodes: vec![Inline::Text {
                    v: "Un commentaire sous un titre.".into(),
                }],
            },
        ];
        let sortie = super::lift_verses(blocs);
        assert_eq!(sortie.len(), 3, "{sortie:?}");
        let Block::Verses { verses } = &sortie[0] else {
            panic!("des versets attendus : {sortie:?}");
        };
        assert_eq!(verses.len(), 2);
        let texte = format!("{:?}", verses[1].nodes);
        assert!(
            texte.contains("Il y eut un soir"),
            "la suite n'a pas rejoint le verset 8 : {texte}"
        );
        assert!(
            matches!(sortie[2], Block::Para { .. }),
            "un paragraphe sous un titre reste un paragraphe"
        );
    }

    #[test]
    fn un_saut_dans_un_verset_reste() {
        let nodes = vec![
            Inline::Text {
                v: "¹ Première ligne".into(),
            },
            Inline::Break,
            Inline::Text {
                v: "seconde ligne".into(),
            },
        ];
        let verses = split_verses(&nodes).expect("un verset");
        assert!(verses[0].nodes.iter().any(|n| matches!(n, Inline::Break)));
    }

    #[test]
    fn un_paragraphe_versifie_se_decoupe() {
        let nodes = parse_inline("¹ Au commencement ² Et la terre ³ Et Elohim");
        let versets = split_verses(&nodes).expect("trois versets");
        assert_eq!(versets.len(), 3);
        assert_eq!(versets[0].n, 1);
        assert_eq!(versets[2].n, 3);
    }

    #[test]
    fn un_exposant_a_deux_chiffres_se_lit() {
        let nodes = parse_inline("¹⁰ Le dixième ¹¹ Le onzième");
        let versets = split_verses(&nodes).unwrap();
        assert_eq!(versets[0].n, 10);
        assert_eq!(versets[1].n, 11);
    }

    #[test]
    fn de_la_prose_n_est_pas_versifiee() {
        // Une feuille d'introduction n'a pas de versets. Les inventer
        // donnerait des renvois qui ne correspondent à rien.
        let nodes = parse_inline("Cette introduction ne porte aucun exposant.");
        assert!(split_verses(&nodes).is_none());
    }

    #[test]
    fn l_espace_qui_suit_l_exposant_est_retire() {
        let nodes = parse_inline("¹ Au commencement");
        let versets = split_verses(&nodes).unwrap();
        let Inline::Text { v } = &versets[0].nodes[0] else {
            panic!("du texte")
        };
        assert!(
            !v.starts_with(' '),
            "« {v} » ne doit pas commencer par une espace"
        );
    }

    #[test]
    fn un_sous_titre_separe_le_francais_l_hebreu_et_le_renvoi() {
        let bloc = Block::Para {
            nodes: parse_inline("(Genèse / בְּרֵאשִׁית 18:1-33)"),
        };
        let sous_titre = parse_subtitle(&bloc).expect("un sous-titre");
        assert_eq!(sous_titre.french, "Genèse");
        assert_eq!(sous_titre.reference.as_deref(), Some("18:1-33"));
        assert!(!sous_titre.hebrew.is_empty());
    }

    #[test]
    fn une_introduction_n_a_pas_de_renvoi() {
        //
        // Elle ne recouvre aucun verset. Le champ vaut `null` et non l'absence
        // — un piège pour qui déclare seulement `#[serde(default)]`.
        let bloc = Block::Para {
            nodes: parse_inline("(Genèse / בְּרֵאשִׁית)"),
        };
        let sous_titre = parse_subtitle(&bloc).unwrap();
        assert_eq!(sous_titre.reference, None);
    }

    #[test]
    fn le_nom_de_fichier_donne_le_numero_et_le_type() {
        let (id, n, kind) = read_file_name("locked/…/bereshit-18.md");
        assert_eq!(id, "bereshit-18");
        assert_eq!(n, 18);
        assert_eq!(kind, ChapterKind::Chapter);

        let (id, n, kind) = read_file_name("toledot-adam-ve-chavah-0-intro.md");
        assert_eq!(id, "toledot-adam-ve-chavah-0-intro");
        assert_eq!(n, 0);
        assert_eq!(kind, ChapterKind::Intro);
    }

    fn source_avec(entete: &str) -> ChapterSource {
        ChapterSource {
            path: "locked/bereshit-2.md".into(),
            text: format!(
                "# Bereshit 2\n*(Genèse / בְּרֵאשִׁית 2:4-25)*\n{entete}\n---\n\n\
                 ¹ Le premier. ² Le second.\n"
            ),
            book_id: "bereshit".into(),
            status: Status::Locked,
        }
    }

    /// La réunion se lit sous le sous-titre, et le commentaire ne se publie
    /// pas : ni dans le sous-titre, ni dans le corps, ni dans le JSON.
    #[test]
    fn une_reunion_se_declare_dans_un_commentaire_qui_ne_se_publie_pas() {
        let parsed = parse_chapter(&source_avec("%% réunis : 2:11-12 %%\n"));
        assert_eq!(
            parsed.chapter.reunions,
            [Reunion {
                chapitre: 2,
                premier: 11,
                dernier: 12
            }]
        );
        assert_eq!(
            parsed
                .chapter
                .subtitle
                .as_ref()
                .and_then(|s| s.reference.as_deref()),
            Some("2:4-25")
        );
        assert_eq!(parsed.chapter.verse_count, 2);
        assert!(parsed.issues.is_empty(), "{:?}", parsed.issues);
        let json = serde_json::to_string(&parsed.chapter).expect("sérialisable");
        assert!(!json.contains("%%") && !json.contains("réunis"), "{json}");
        assert!(!json.contains("reunions"), "{json}");
    }

    #[test]
    fn plusieurs_reunions_se_separent_par_un_point_virgule() {
        let parsed = parse_chapter(&source_avec("%% réunis : 2:11-12 ; 2:20–22 %%\n"));
        assert_eq!(
            parsed.chapter.reunions,
            [
                Reunion {
                    chapitre: 2,
                    premier: 11,
                    dernier: 12
                },
                Reunion {
                    chapitre: 2,
                    premier: 20,
                    dernier: 22
                },
            ]
        );
    }

    /// Une déclaration mal écrite ne se devine pas : elle se signale, avec sa
    /// ligne, et ne réunit rien.
    #[test]
    fn une_reunion_illisible_se_signale() {
        for faute in [
            "%% réunis : 2:11 %%",
            "%% réunis : 2:12-11 %%",
            "%% réunis : onze %%",
        ] {
            let parsed = parse_chapter(&source_avec(faute));
            assert!(parsed.chapter.reunions.is_empty(), "{faute}");
            assert_eq!(parsed.issues.len(), 1, "{faute} : {:?}", parsed.issues);
            assert_eq!(parsed.issues[0].line, 3, "{faute}");
        }
    }

    /// Un commentaire sans rapport ne réunit rien et disparaît quand même ;
    /// les lignes qu'il couvrait gardent leur numéro.
    #[test]
    fn un_commentaire_sur_plusieurs_lignes_disparait_sans_decaler_les_lignes() {
        let parsed = parse_chapter(&source_avec("%% note de travail\nsur deux lignes %%\n"));
        assert!(parsed.chapter.reunions.is_empty());
        let json = serde_json::to_string(&parsed.chapter).expect("sérialisable");
        assert!(!json.contains("note de travail"), "{json}");

        let (nettoye, dits) = sans_commentaires("a\n%% b\nc %%\nd");
        assert_eq!(nettoye, "a\n\n\nd");
        assert_eq!(dits, [(2, " b\nc ".to_string())]);
    }

    #[test]
    fn un_commentaire_jamais_referme_se_signale() {
        let parsed = parse_chapter(&source_avec("%% réunis : 2:11-12\n"));
        assert!(parsed.chapter.reunions.is_empty());
        assert!(
            parsed
                .issues
                .iter()
                .any(|i| i.message.contains("jamais refermé") && i.line == 3),
            "{:?}",
            parsed.issues
        );
    }

    /// Une citation qui porte un numéro de verset compte parmi les versets.
    #[test]
    fn une_citation_numerotee_compte_parmi_les_versets() {
        let source = ChapterSource {
            path: "locked/bereshit-1.md".into(),
            text: "# Bereshit 1\n\n(Genèse / בְּרֵאשִׁית 1:1-31)\n\n---\n\n\
                   ¹ Il dit : ² Car il est écrit :\n\n\
                   > ³ « Placez-vous sur les chemins. »\n\n\
                   ⁴ Et la suite.\n\n---\n\n\
                   *Bereshit 1 — Version 1.0 — verrouillée*\n"
                .into(),
            book_id: "bereshit".into(),
            status: Status::Locked,
        };
        assert_eq!(parse_chapter(&source).chapter.verse_count, 4);
    }

    #[test]
    fn une_unite_complete_se_parse() {
        let source = ChapterSource {
            path: "locked/bereshit-1.md".into(),
            text: "# Bereshit 1\n\n(Genèse / בְּרֵאשִׁית 1:1-31)\n\n---\n\n\
                   ¹ Quand **Elohim** commença ² Et la terre\n\n---\n\n\
                   *Bereshit 1 — Version 1.0 — verrouillée*\n"
                .into(),
            book_id: "bereshit".into(),
            status: Status::Locked,
        };
        let parsed = parse_chapter(&source);
        let c = parsed.chapter;

        assert_eq!(c.title, "Bereshit 1");
        assert_eq!(c.verse_count, 2);
        assert_eq!(c.lemmas, vec!["elohim"]);
        assert_eq!(c.subtitle.unwrap().reference.as_deref(), Some("1:1-31"));

        let pied = c.footer.expect("un pied de page");
        assert!(pied.locked);
        assert_eq!(pied.version.as_deref(), Some("1.0"));
    }

    fn footer_after_last_rule(text: &str) -> Option<Footer> {
        parse_chapter(&ChapterSource {
            path: "locked/livre-0-intro.md".into(),
            text: format!("# Un livre\n\n*Feuille d'introduction.*\n\n---\n\n{text}\n"),
            book_id: "livre".into(),
            status: Status::Locked,
        })
        .chapter
        .footer
    }

    #[test]
    fn an_introduction_mentioning_versions_stays_in_the_body() {
        assert_eq!(
            footer_after_last_rule("## Contexte\n\nConnu par le grec et les autres versions."),
            None
        );
        assert_eq!(
            footer_after_last_rule("Connu par le grec et les autres versions."),
            None
        );
        assert_eq!(
            footer_after_last_rule("Un paragraphe.\n\nLe texte verrouillé fait référence."),
            None
        );
    }

    #[test]
    fn a_state_line_is_read_alone() {
        let footer = footer_after_last_rule(
            "*Livre 3 — Version 1.2 — en cours*\n\nCette note parle d'un texte verrouillé.",
        )
        .expect("une ligne d'état");

        assert_eq!(footer.version.as_deref(), Some("1.2"));
        assert!(!footer.locked);
        assert_eq!(footer.notes.len(), 1);
        assert!(footer_after_last_rule("*Livre 3 — à valider.*").is_some());
    }
}

#[cfg(test)]
mod tests_du_paratexte {
    use super::*;

    /// Le paratexte n'est pas contrôlé — il n'est pas publié.
    #[test]
    fn le_paratexte_ne_produit_pas_d_anomalie() {
        let source = ChapterSource {
            path: "locked/bereshit-15.md".into(),
            text: "# Bereshit 15\n\n## La vision\n\n1. Un verset sans défaut.\n\n---\n\n\
                   *Bereshit 15 — Version 1.0 — verrouillée*\n\
                   - ***emunah* (אֱמוּנָה) — intraduisible, avec **YHWH** dedans*\n"
                .into(),
            book_id: "bereshit".into(),
            status: Status::Locked,
        };
        let parsed = parse_chapter(&source);
        assert!(
            parsed.issues.is_empty(),
            "le paratexte a été contrôlé alors qu'il n'est pas publié : {:?}",
            parsed.issues
        );
    }

    /// Et le corps, lui, l'est toujours — c'est ce que la correction ne doit
    /// pas emporter avec elle.
    #[test]
    fn un_desequilibre_dans_le_corps_reste_signale() {
        let source = ChapterSource {
            path: "locked/bereshit-15.md".into(),
            text: "# Bereshit 15\n\n## La vision\n\n1. Un **davar non refermé ici.\n\n---\n\n\
                   *Bereshit 15 — Version 1.0 — verrouillée*\n"
                .into(),
            book_id: "bereshit".into(),
            status: Status::Locked,
        };
        let parsed = parse_chapter(&source);
        assert!(
            parsed
                .issues
                .iter()
                .any(|i| i.message.contains("intraduisible")),
            "un déséquilibre du corps a été perdu : {:?}",
            parsed.issues
        );
    }
}

#[cfg(test)]
mod tests_de_l_index {
    use super::*;

    #[test]
    fn les_quatre_formes_du_vault_se_lisent() {
        //
        // Les quatre seules formes relevées sur les 22 unités qui portent un
        // renvoi. La traversée doit passer AVANT la plage à un chapitre : elle
        // porte deux `:` et serait happée par elle.
        assert_eq!(
            lire_la_plage("18:1-33"),
            Some(PlageBiblique::Versets {
                chapitre: 18,
                premier: 1,
                dernier: 33
            })
        );
        assert_eq!(
            lire_la_plage("1:1 — 2:3"),
            Some(PlageBiblique::Traversee {
                depuis: (1, 1),
                jusqu_a: (2, 3)
            })
        );
        assert_eq!(
            lire_la_plage("7-8"),
            Some(PlageBiblique::Chapitres {
                premier: 7,
                dernier: 8
            })
        );
        assert_eq!(lire_la_plage("6"), Some(PlageBiblique::ChapitreEntier(6)));
        assert_eq!(lire_la_plage("n'importe quoi"), None);
    }

    #[test]
    fn le_verset_huit_de_l_unite_neuf_est_l_arur_sur_kenaan() {
        //
        // LE témoin. C'est ce verset qui a produit les deux seules références
        // fautives du corpus : une glose annonçait l'*arur* sur Kenaʿan et
        // renvoyait à « Bereshit 9:8 », que la lecture biblique menait à
        // l'ouverture de la **berith**. L'unité 9 couvre Gn 9:18-29, donc son
        // verset ⁸ est Gn 9:25 — et Gn 9:25 est bien l'*arur*.
        let plage = lire_la_plage("9:18-29").expect("une plage");
        let versets: Vec<u32> = (1..=12).collect();
        let index = indexer(&plage, &versets).expect("un index");
        assert_eq!(index[7], (9, 25));
        assert_eq!(index[0], (9, 18));
        assert_eq!(index[11], (9, 29));
    }

    #[test]
    fn le_compte_qui_ne_tombe_pas_refuse_au_lieu_de_deviner() {
        //
        // `bereshit-2` annonce Gn 2:4-25, soit 22 versets, et n'en porte que
        // 21 — un trou que le pipeline signale déjà par un autre chemin.
        // L'index ne comble pas : il refuse. Deviner ici décalerait tous les
        // versets suivants d'un rang, et le lecteur arriverait à côté sans que
        // rien ne le lui dise.
        let plage = lire_la_plage("2:4-25").expect("une plage");
        let versets: Vec<u32> = (1..=21).collect();
        assert_eq!(
            indexer(&plage, &versets),
            Err(IndexRefuse::CompteDiscordant {
                attendu: 22,
                reel: 21
            })
        );
    }

    #[test]
    fn deux_chapitres_se_separent_par_le_redemarrage_de_la_numerotation() {
        //
        // `bereshit-7` couvre Gn 7-8 et repart de ¹ à la frontière (§2.2) :
        // 24 versets puis 22. C'est la numérotation qui dit où couper — aucune
        // Bible n'est nécessaire.
        let plage = lire_la_plage("7-8").expect("une plage");
        let mut versets: Vec<u32> = (1..=24).collect();
        versets.extend(1..=22u32);
        let index = indexer(&plage, &versets).expect("un index");
        assert_eq!(index[0], (7, 1));
        assert_eq!(index[23], (7, 24));
        assert_eq!(index[24], (8, 1));
        assert_eq!(index[45], (8, 22));
    }

    #[test]
    fn une_traversee_continue_se_coupe_par_sa_queue() {
        //
        // `bereshit-1` couvre Gn 1:1 — 2:3 et NE repart PAS de ¹ : une seule
        // série de 34. Il s'écarte du §2.2, et l'index le lit quand même — la
        // plage déclare la longueur de la queue, donc la tête s'en déduit.
        let plage = lire_la_plage("1:1 — 2:3").expect("une plage");
        let versets: Vec<u32> = (1..=34).collect();
        let index = indexer(&plage, &versets).expect("un index");
        assert_eq!(index[30], (1, 31));
        assert_eq!(index[31], (2, 1));
        assert_eq!(index[33], (2, 3));
    }

    #[test]
    fn une_unite_sans_verset_refuse() {
        let plage = lire_la_plage("6").expect("une plage");
        assert_eq!(indexer(&plage, &[]), Err(IndexRefuse::AucunVerset));
    }
}
