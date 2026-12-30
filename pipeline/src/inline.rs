//! Le tokeniseur inline — le cœur du pipeline.
//!
//! Il transforme une ligne de markdown ONT en `Vec<Inline>`, en préservant les
//! trois niveaux du §2.1 au lieu de les aplatir en texte riche générique. C'est
//! ce qui permet à la liseuse d'offrir « gloses on/off », « hébreu on/off », et
//! le toucher sur un intraduisible.
//!
//! ## L'ordre de reconnaissance décide de tout
//!
//! Les marqueurs se chevauchent — `*[`, `(*`, `**`, `*` commencent tous par le
//! même caractère, ou presque. Cet ordre n'est donc pas un style, c'est la
//! grammaire :
//!
//! ```text
//! 1. *[ … ]*        la glose        avant l'italique — elle commence par `*`
//! 2. (* … * / …)    le niveau 3     avant l'italique — il commence par `(*`
//! 3. ** … **        l'intraduisible avant l'italique — `**` avant `*`
//! 3b. == … ==       l'accentuation
//! 4. [[ … ]]        le lien
//! 5. * … *          l'italique ordinaire
//! ```
//!
//! ## Il ne se plaint jamais
//!
//! Chaque motif retombe proprement en texte s'il ne se referme pas. Un fichier
//! mal formé produit du texte lisible, jamais une exception — c'est un vault
//! écrit à la main, et une coquille ne doit pas faire échouer un build entier.
//! Le signalement des coquilles est le travail de `lint_markers`, à part.
//!
//! ## Sur les indices
//!
//! Tout est indexé en **octets**, pas en caractères. C'est ce que Rust impose
//! sur `&str`, et c'est sans conséquence ici : les marqueurs cherchés sont tous
//! en ASCII, donc leurs positions tombent toujours sur une frontière de
//! caractère. Le contenu entre marqueurs, lui, n'est jamais découpé au milieu.

use once_cell::sync::Lazy;
use regex::Regex;
use std::collections::{BTreeMap, HashMap};
use std::sync::OnceLock;

use crate::schema::{Inline, PorteeDeLaReference, TermLevel};

/// L'écriture hébraïque, par sa propriété Unicode.
///
/// Elle couvre les consonnes, le niqqud et les te'amim — sans qu'aucun
/// caractère hébreu n'ait à figurer dans ce fichier.
static HEBREW_CHAR: Lazy<Regex> = Lazy::new(|| Regex::new(r"\p{Hebrew}").unwrap());

/// Des mots hébreux consécutifs, séparés par des espaces ou des tirets, sont
/// regroupés en une seule séquence — c'est l'unité de rendu RTL. Les découper
/// mot à mot inverserait leur ordre à l'affichage.
static HEBREW_RUN: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"\p{Hebrew}+(?:[\s-]*\p{Hebrew}+)*").unwrap());

/// Les marques combinantes — diacritiques à retirer pour la mise en clé.
static COMBINING_MARK: Lazy<Regex> = Lazy::new(|| Regex::new(r"\p{M}").unwrap());

/// `(*translittération* / hébreu)` — le niveau 3.
///
/// La translittération ne peut pas contenir d'astérisque : le §2.5 exclut le
/// balisage à l'intérieur du niveau 3, ce qui rend la reconnaissance non
/// ambiguë. Un `(*Bereshit* 12:6 — …)` — un renvoi en italique dans une glose —
/// ne correspond pas, faute du séparateur ` / `.
static TRANSLIT: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^\(\*([^*\n]+?)\*\s*/\s*([^)\n]+?)\)").unwrap());

/// L'hébreu en tête de la seconde moitié du niveau 3, avec la ponctuation qui
/// appartient à la citation : `אִם... אֶקַּח`, `בַּר־תַּלְמַי`. Tout autre signe —
/// virgule, barre, point-virgule, lettre latine — ouvre la suite.
static LEADING_HEBREW: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^\p{Hebrew}+(?:[\s.…–-]*\p{Hebrew}+)*(?:\s*(?:\.{3}|…))?").unwrap());

/// `[texte](cible)` — lien markdown.
static MD_LINK: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\[([^\]\n]*)\]\(([^)\n]*)\)").unwrap());

/// Ce qu'un intraduisible ne peut pas être.
///
/// Le §2.5 réserve `**…**` *exclusivement* aux intraduisibles : un terme, pas
/// une proposition. Sans ce garde-fou, un astérisque orphelin — il y en a dans
/// les pieds de page du vault — apparierait deux marqueurs très éloignés et
/// avalerait une phrase entière dans un faux lemme.
const TERM_MAX_LENGTH: usize = 48;

static TERM_FORBIDDEN: Lazy<Regex> = Lazy::new(|| Regex::new(r"[.;!?]\s|\n").unwrap());

/// Sépare `clé|libellé` : la clé joint, le libellé s'affiche. Sans barre, le
/// texte est les deux à la fois.
///
/// La même règle pour les trois marques qui s'ouvrent : `**clé|mot**`,
/// `[[clé|nom]]` et `((clé|renvoi))`. Un mot d'or en a besoin quand plusieurs
/// fiches déclarent sa forme : *bənōth* est « les filles » ou « bâtir », et la
/// forme seule reste inerte. La phrase, elle, dit laquelle.
fn split_key_and_label(marked: &str) -> (&str, &str) {
    match marked.split_once('|') {
        Some((key, label)) => (key.trim(), label.trim()),
        None => (marked, marked),
    }
}

/// Le dossier qui désigne une fiche grecque dans une clé : `**grec/psukhē|psukhē**`.
const GREEK_KEY_PREFIX: &str = "grec/";

/// Le lemme d'un mot d'or, d'après sa clé.
///
/// Le lexique grec a ses propres clés (`grc-psukhe`) : sans le dossier devant,
/// un mot grec ouvrirait la fiche hébraïque du même nom, ou aucune.
fn gold_lemma(key: &str) -> String {
    match key.strip_prefix(GREEK_KEY_PREFIX) {
        Some(stem) => crate::greek_lexicon::key_of(stem),
        None => slugify(key),
    }
}

fn looks_like_term(value: &str) -> bool {
    !value.is_empty()
        // En **caractères** et non en octets : la borne de quarante-huit vaut
        // pour ce qu'on lit, pas pour ce qu'UTF-8 en fait. Un terme accentué
        // pèse plus d'octets que de lettres, et le compter en octets le
        // rejetterait plus tôt qu'un terme sans accent de même longueur.
        && value.chars().count() <= TERM_MAX_LENGTH
        && !TERM_FORBIDDEN.is_match(value)
        && !slugify(value).is_empty()
}

/// Réduit une forme balisée à sa clé de jointure avec le glossaire.
///
/// Les apostrophes tombent — `mal'akh` → `malakh`, `She'ol` → `sheol` — parce
/// qu'elles appartiennent à la translittération et non au terme ; les
/// diacritiques français tombent aussi. Le reste devient des tirets, ce qui
/// garde distincts les termes composés : `el-elyon`, `ha-satan`, `tov-meod`.
pub fn slugify(input: &str) -> String {
    // Décomposition canonique, puis retrait des marques : c'est ce que fait
    // `normalize('NFD')` en JavaScript. Sans dépendance ICU, on se contente de
    // décomposer les latins accentués, seul cas qui se présente dans le vault.
    // **Les lettres savantes ne descendent pas dans la décomposition.**
    //
    // Voir `LETTRES_SAVANTES` : elles sont mises à l'abri avant le NFD, parce
    // qu'une fois décomposées elles sont indiscernables d'un accent français.
    //
    // **Composer d'abord.** Les lettres savantes ne se reconnaissent que
    // composées : un nom de fichier arrivé en NFD (H + U+0323 au lieu de Ḥ,
    // par bsdtar ou une copie macOS) passait l'abri sans y entrer, et `Ḥaran`
    // tombait sur `Haran`. La clé ne doit pas dépendre de la façon dont le
    // vault est arrivé sur le disque (#1013, 24 décembre 2026).
    let compose = composer(input);
    let protege = proteger_les_savantes(&compose);
    let decompose = decomposer(&protege);
    let sans_marques = COMBINING_MARK.replace_all(&decompose, "");
    let minuscules = rendre_les_savantes(&sans_marques).to_lowercase();

    let mut out = String::with_capacity(minuscules.len());
    let mut tiret_en_attente = false;
    for c in minuscules.chars() {
        match c {
            // **Les apostrophes tombent ; les demi-anneaux restent.** Ce sont
            // deux choses que l'œil confond et que l'hébreu sépare.
            //
            // L'apostrophe droite, la courbe et la modificatrice U+02BC sont de
            // la **ponctuation** : elles appartiennent à la façon d'écrire la
            // translittération, pas au mot.
            '\'' | '\u{2019}' | '\u{02BC}' => {}
            // `ʾ` (U+02BE) et `ʿ` (U+02BF) sont les **deux vrais signes
            // savants** — l'alef et le ayin. Ce sont des **consonnes de
            // l'hébreu**, pas des ornements : les jeter revient à confondre
            // deux mots que le texte distingue par une lettre.
            //
            // ## Ce que leur chute coûtait, mesuré
            //
            // `malʾakh` — l'envoyé — et `malakh` — régner, 347 emplois —
            // tombaient sur la même clé `malakh`. La fiche du second ne pouvait
            // donc pas être écrite : sa place était prise. Décision de l'auteur
            // du 12 septembre 2026, prise en connaissance du prix.
            //
            // Six clés fusionnaient ainsi dans tout le corpus — `olam`, `adam`,
            // `ra`, `adonai`, `rasha`, `arel` — et **36 entrées du glossaire
            // sur 143** portent un demi-anneau dans l'une de leurs formes.
            //
            // ## Le prix, et qui le paie
            //
            // Aucun état de lecteur n'est indexé par lemme : les surlignages et
            // la position de lecture sont à `chapterId#verse` sur les deux
            // plateformes (`Reader.swift`, `Reader.kt`). **Zéro migration de
            // données.**
            //
            // Le site, lui, publie `/fr/lexique/<lemme>` et les déclare dans
            // son `sitemap.xml`. Les clés qui changent y deviennent des 404 —
            // d'où la table de redirections qui accompagne ce changement.
            //
            // ## Le prix invisible, qui n'est pas dans ces comptes
            //
            // **Le système cesse d'être indulgent.** Jusqu'ici, une fiche qui
            // omettait le demi-anneau d'une graphie était rattrapée par le
            // pardon du slug. Désormais elle sera simplement **invisible**, et
            // rien ne le dira — c'est le défaut qu'on accepte pour en corriger
            // un autre, et il vaut d'être écrit plutôt que découvert.
            //
            // **Traités exactement comme une lettre**, séparateur compris. Ce
            // n'est pas un détail de forme : `basar ʾechad` doit rendre
            // `basar-ʾechad`, et une branche qui se contente d'annuler le tiret
            // en attente rend `basarʾechad` — le composé perd sa charnière.
            // Mesuré : c'est le seul des vingt-deux lemmes déplacés dont la
            // clé ne se déduisait pas de l'ancienne, et c'est ce qui l'a
            // trahi.
            '\u{02BE}' | '\u{02BF}' => {
                if tiret_en_attente && !out.is_empty() {
                    out.push('-');
                }
                tiret_en_attente = false;
                out.push(c);
            }
            // **Les lettres savantes, traitées exactement comme une lettre.**
            //
            // Sans cette branche elles tomberaient dans le `_` ci-dessous et
            // deviendraient un tiret : `naḥash` rendrait `na-ash`, ce qui est
            // pire que la fusion qu'on corrige — une clé qui ne ressemble plus
            // à rien, et qu'aucune fiche ne retrouverait.
            c if est_savante(c) => {
                if tiret_en_attente && !out.is_empty() {
                    out.push('-');
                }
                tiret_en_attente = false;
                out.push(c);
            }
            c if c.is_ascii_alphanumeric() => {
                if tiret_en_attente && !out.is_empty() {
                    out.push('-');
                }
                tiret_en_attente = false;
                out.push(c);
            }
            // **Le shva se lit `e` dans une clé.** La graphie du vault l'écrit
            // `ə` depuis le 21 décembre 2026 (§2.9), et les clés l'écrivent
            // `e` : `bəřīth` et `berit` sont le même mot. Aucune clé n'a jamais
            // porté `ə` ; sans cette branche il deviendrait un tiret.
            'ə' => {
                if tiret_en_attente && !out.is_empty() {
                    out.push('-');
                }
                tiret_en_attente = false;
                out.push('e');
            }
            _ => tiret_en_attente = true,
        }
    }
    out
}

/// Les graphies d'une clé où un `t` s'écrit `th` : `berit` → `berith`.
///
/// Le vault rend le tav sans dagesh par `th` depuis le 21 décembre 2026, et ses
/// clés gardent `t`. Le même mot s'écrit des deux façons selon le verset
/// (*tōhū*, *thohū*) : c'est donc la **table des formes** qui les connaît, pas
/// [`slugify`] — y replier `th` changerait la clé des fiches grecques
/// (*theos*), qui sont des adresses du site.
///
/// `ts` est le tsade et `tt` un tav redoublé : ni l'un ni l'autre ne s'écrit
/// `th`.
pub(crate) fn tav_spellings(slug: &str) -> Vec<String> {
    const MAX_TAVS: usize = 5;
    let letters: Vec<char> = slug.chars().collect();
    let tavs: Vec<usize> = (0..letters.len())
        .filter(|&i| letters[i] == 't')
        .filter(|&i| !matches!(letters.get(i + 1), Some('h' | 's' | 't')))
        .filter(|&i| i == 0 || letters[i - 1] != 't')
        .take(MAX_TAVS)
        .collect();
    (1..1usize << tavs.len())
        .map(|choice| {
            let mut spelling = String::with_capacity(slug.len() + tavs.len());
            for (i, letter) in letters.iter().enumerate() {
                spelling.push(*letter);
                if tavs
                    .iter()
                    .position(|&t| t == i)
                    .is_some_and(|rank| choice & (1 << rank) != 0)
                {
                    spelling.push('h');
                }
            }
            spelling
        })
        .collect()
}

/// Complète une table de formes par leurs graphies en `th`.
///
/// `known` associe chaque clé au lemme qu'elle ouvre. Une graphie déjà prise
/// garde son lemme, et une graphie que deux lemmes réclament reste absente :
/// un mot inerte se voit, un mot qui ouvre la fiche d'un autre ne se voit pas.
pub(crate) fn tav_index(known: &HashMap<String, String>) -> HashMap<String, String> {
    let mut claimed: HashMap<String, Option<String>> = HashMap::new();
    for (key, lemma) in known {
        for spelling in tav_spellings(key) {
            if known.contains_key(&spelling) {
                continue;
            }
            claimed
                .entry(spelling)
                .and_modify(|owner| {
                    if owner.as_deref() != Some(lemma) {
                        *owner = None;
                    }
                })
                .or_insert_with(|| Some(lemma.clone()));
        }
    }
    claimed
        .into_iter()
        .filter_map(|(spelling, owner)| owner.map(|lemma| (spelling, lemma)))
        .collect()
}

/// Décompose une chaîne en forme canonique NFD.
///
/// C'est ce que fait `normalize('NFD')` en JavaScript : chaque caractère
/// précomposé devient sa lettre de base suivie de ses marques combinantes, que
/// l'appelant retire ensuite.
///
/// ## Une table écrite à la main ne suffit pas
///
/// La première version en était une, justifiée par « le vault est en français,
/// les seuls diacritiques sont ceux-là ». C'était faux, et le portage l'a
/// prouvé : sur 2,1 Mo de sortie, deux enregistrements divergeaient — un `š` de
/// translittération savante, et un `≠` d'un commentaire de traduction. Le
/// second est le plus instructif : il se décompose en `=` suivi d'une barre
/// oblique combinante, ce qu'aucune table de lettres accentuées n'aurait prévu.
///
/// Une normalisation partielle est une normalisation fausse. Elle ne se
/// trompe que sur les caractères auxquels on n'a pas pensé — c'est-à-dire
/// exactement ceux qui posent problème.
pub(crate) fn decomposer_public(input: &str) -> String {
    decomposer(input)
}

/// L'identifiant de dossier d'un livre, à partir de son titre : [`slugify`],
/// puis **toutes** les marques repliées — lettres savantes comprises — et les
/// demi-anneaux ôtés.
///
/// Les identifiants de livre sont de l'ASCII écrit à la main
/// (`bereshit`, `divrei-hayamim`), quand `slugify` garde `ḥ` et `ʿ` exprès, pour que
/// deux fiches de lexique ne tombent pas sur une clé. Mesuré le 11 décembre
/// 2026 : avec `slugify` seul, aucun nom court déclaré n'atteignait son livre.
pub(crate) fn book_id_slug(input: &str) -> String {
    let decomposed = decomposer(&slugify(input));
    COMBINING_MARK
        .replace_all(&decomposed, "")
        .chars()
        .filter(|c| !matches!(c, '\u{02BF}' | '\u{02BE}'))
        .collect()
}

/// Les lettres de la translittération savante dont la marque **distingue une
/// consonne de l'hébreu**, et qui doivent donc survivre au slug.
///
/// ## Pourquoi une liste de lettres et non une liste de marques
///
/// C'est la question qu'on se pose d'abord, et la réponse est mesurée :
///
/// ```text
/// é  →  'e' + COMBINING ACUTE ACCENT     français, doit tomber
/// ś  →  's' + COMBINING ACUTE ACCENT     le sin, doit rester
/// ```
///
/// ==La même marque sert aux deux.== Garder « l'accent aigu » garderait les
/// accents français ; les jeter tous jetterait le sin. Seule la **lettre
/// composée** porte l'information, et c'est donc elle qu'on nomme.
///
/// ## Ce que leur chute coûterait, mesuré sur les 379 fiches
///
/// `slugify` décompose en NFD puis retire les marques combinantes. `ḥ` est
/// U+1E25, qui décompose en `h` + U+0323 : ==le point tombe, le `h` reste==.
///
/// En simulant chaque graphie savante sur les formes publiées :
///
/// ```text
///                              collisions   dont nouvelles
/// aujourd'hui                       6            —
/// het    ch → ḥ   point souscrit    8           +2   ham/cham, haran/charan
/// shin   sh → š   caron             7           +1
/// tet, tsade, qof, voyelles longues 6            0
/// ```
///
/// **Chaque paire nouvelle oppose un he à un het** — exactement ce que la
/// graphie sépare. Et `Haran` et `Charan` ont *déjà* été fondus le 8 septembre
/// 2026 : deux Shem sous une clé pendant deux jours, et les gloses verrouillées
/// de *Bereshit* 11 se sont mises à expliquer une homonymie qui n'existait pas.
/// ==Un artefact d'outil relu comme un fait du texte.==
///
/// ## Le précédent, et pourquoi la liste est plus large que le besoin
///
/// Les demi-anneaux `ʾ` et `ʿ` sont gardés depuis le 12 septembre 2026, pour
/// la même raison et après la même mesure — `malʾakh` et `malakh` tombaient sur
/// une clé. Ils n'ont pas besoin d'être ici : ils ne se décomposent pas.
///
/// Le shin n'est pas dans le corpus aujourd'hui, et il y est quand même : la
/// mesure dit qu'il coûterait une collision le jour où il arriverait, et
/// ==une liste qui n'attend que ce qui est déjà là se refait à chaque graphie
/// nouvelle==. Les autres y sont parce qu'elles ne coûtent rien et qu'elles
/// ferment le mode d'échec plutôt qu'un de ses cas.
const LETTRES_SAVANTES: [(char, char); 14] = [
    ('ḥ', '\u{F8F0}'), // het    U+1E25  h + point souscrit
    ('Ḥ', '\u{F8F1}'),
    ('ṭ', '\u{F8F2}'), // tet    U+1E6D  t + point souscrit
    ('Ṭ', '\u{F8F3}'),
    ('ṣ', '\u{F8F4}'), // tsade  U+1E63  s + point souscrit
    ('Ṣ', '\u{F8F5}'),
    ('ḳ', '\u{F8F6}'), // qof    U+1E33  k + point souscrit
    ('Ḳ', '\u{F8F7}'),
    ('š', '\u{F8F8}'), // shin   U+0161  s + caron
    ('Š', '\u{F8F9}'),
    ('ś', '\u{F8FA}'), // sin    U+015B  s + accent aigu
    ('Ś', '\u{F8FB}'),
    // **Le bet spirant**, U+1E07 — `b` + macron **souscrit**, une marque de
    // plus que le point des précédentes et qui tombe exactement pareil.
    //
    // Décision de l'auteur du 3 décembre 2026, et sa raison tient en une
    // phrase : *« je veux pouvoir le lire et le savoir, et je ne parle pas
    // encore hébreu pour pouvoir le lire en hébreu »*. La graphie porte ce
    // que l'alphabet latin seul efface.
    //
    // ==La passe du vault était bloquée par ce fichier== : sans ces deux
    // lignes, `daḇar` rendrait la clé `dabar` et la lettre savante serait
    // effacée de la clé — le défaut que #353 a réparé pour le het, repris à
    // l'identique. Le §2.9 du vault interdit la conversion avant.
    //
    // Elle porte sur **2393 occurrences et 52 fiches**, dont `davar`,
    // `kavod`, `tov` et `naviʾ`.
    ('ḇ', '\u{F8FC}'), // bet spirant U+1E07  b + macron souscrit
    ('Ḇ', '\u{F8FD}'),
];

/// Vrai si le caractère est une lettre savante gardée dans la clé.
///
/// Comparée en minuscule : la boucle de `slugify` reçoit déjà le texte abaissé,
/// mais la liste porte les deux casses pour la mise à l'abri.
fn est_savante(c: char) -> bool {
    LETTRES_SAVANTES
        .iter()
        .any(|(lettre, _)| *lettre == c || lettre.to_lowercase().next() == Some(c))
}

/// Met les lettres savantes à l'abri du NFD, dans la zone à usage privé.
///
/// Un substitut de cette zone ne se décompose pas et n'est pas une marque
/// combinante : il traverse la normalisation intact, et `rendre_les_savantes`
/// le remet ensuite à sa place.
fn proteger_les_savantes(input: &str) -> String {
    let mut out = input.to_string();
    for (lettre, abri) in LETTRES_SAVANTES {
        if out.contains(lettre) {
            out = out.replace(lettre, &abri.to_string());
        }
    }
    out
}

fn rendre_les_savantes(input: &str) -> String {
    let mut out = input.to_string();
    for (lettre, abri) in LETTRES_SAVANTES {
        if out.contains(abri) {
            out = out.replace(abri, &lettre.to_string());
        }
    }
    out
}

/// La forme composée (NFC) d'un texte. Pour ce qui vient d'un **nom de
/// fichier ou de dossier** du vault, dont la forme dépend de la copie qui l'a
/// posé sur le disque — jamais pour le texte des unités : NFC réordonne les
/// points de l'hébreu biblique.
pub(crate) fn composer(input: &str) -> String {
    use unicode_normalization::UnicodeNormalization;
    input.nfc().collect()
}

fn decomposer(input: &str) -> String {
    use unicode_normalization::UnicodeNormalization;
    input.nfd().collect()
}

/// Vrai si la chaîne porte au moins un caractère d'écriture hébraïque.
pub fn has_hebrew(input: &str) -> bool {
    HEBREW_CHAR.is_match(input)
}

/// La première séquence en écriture hébraïque d'un texte.
///
/// Sert à récupérer le titre hébreu d'un terme que le §2.5 énonce en passant —
/// « les éveillés, les gardiens (עִירִין) » — quand aucune table du §3 ne le
/// donne.
pub fn extract_hebrew(input: &str) -> Option<String> {
    HEBREW_RUN.find(input).map(|m| m.as_str().to_string())
}

/// Découpe un fragment de texte nu en alternant latin et hébreu.
fn split_scripts(text: &str) -> Vec<Inline> {
    if !has_hebrew(text) {
        return if text.is_empty() {
            Vec::new()
        } else {
            vec![Inline::Text {
                v: text.to_string(),
            }]
        };
    }

    let mut out = Vec::new();
    let mut last = 0;
    for m in HEBREW_RUN.find_iter(text) {
        if m.start() > last {
            out.push(Inline::Text {
                v: text[last..m.start()].to_string(),
            });
        }
        out.push(Inline::Heb {
            v: m.as_str().to_string(),
        });
        last = m.end();
    }
    if last < text.len() {
        out.push(Inline::Text {
            v: text[last..].to_string(),
        });
    }
    out
}

/// Trouve le `]*` qui referme une glose ouverte en `*[`.
///
/// On compte la profondeur des crochets : une glose peut en contenir — renvois,
/// incises — et seul le crochet de profondeur nulle suivi d'un astérisque
/// referme réellement.
fn find_gloss_end(src: &[u8], from: usize) -> Option<usize> {
    let mut depth = 1;
    let mut i = from;
    while i < src.len() {
        match src[i] {
            b'[' => depth += 1,
            b']' => {
                depth -= 1;
                if depth == 0 {
                    return if src.get(i + 1) == Some(&b'*') {
                        Some(i)
                    } else {
                        None
                    };
                }
            }
            _ => {}
        }
        i += 1;
    }
    None
}

/// Trouve l'astérisque qui referme une italique.
///
/// Un `**` rencontré en chemin est un intraduisible imbriqué : on l'enjambe
/// plutôt que de le prendre pour la fermeture.
fn find_em_end(src: &[u8], from: usize) -> Option<usize> {
    let mut i = from;
    while i < src.len() {
        if src[i] != b'*' {
            i += 1;
            continue;
        }
        if src.get(i + 1) == Some(&b'*') {
            i += 2;
            continue;
        }
        return if i > from { Some(i) } else { None };
    }
    None
}

/// Parse une ligne de markdown ONT en arbre inline.
///
/// Le texte reçu ne doit pas contenir de saut de ligne : les blocs sont
/// recollés en amont, ce qui garantit qu'aucun marqueur n'a à franchir une
/// frontière de ligne.
pub fn parse_inline(src: &str) -> Vec<Inline> {
    let bytes = src.as_bytes();
    let mut out: Vec<Inline> = Vec::new();
    let mut buffer = String::new();
    let mut i = 0usize;

    macro_rules! flush {
        () => {
            if !buffer.is_empty() {
                out.extend(split_scripts(&buffer));
                buffer.clear();
            }
        };
    }

    while i < bytes.len() {
        let c = bytes[i];

        // 1. La glose — `*[ … ]*`
        if c == b'*' && bytes.get(i + 1) == Some(&b'[') {
            if let Some(end) = find_gloss_end(bytes, i + 2) {
                flush!();
                out.push(Inline::Gloss {
                    children: parse_inline(&src[i + 2..end]),
                });
                i = end + 2;
                continue;
            }
        }

        // 2. Le niveau 3 — `(*translittération* / hébreu)`
        if c == b'(' {
            if let Some(m) = TRANSLIT.captures(&src[i..]) {
                let second_half = m.get(2).unwrap().as_str();
                // La seconde moitié doit s'ouvrir en écriture hébraïque : c'est
                // ce qui écarte les parenthèses ordinaires porteuses d'une
                // barre oblique.
                if let Some(hebrew) = LEADING_HEBREW.find(second_half) {
                    flush!();
                    let trailing = second_half[hebrew.end()..].trim_end();
                    out.push(Inline::Translit {
                        translit: m.get(1).unwrap().as_str().trim().to_string(),
                        hebrew: hebrew.as_str().to_string(),
                        // **Le parseur ne résout pas.** Il ne sait pas quelles
                        // fiches existent, ni lesquelles sont publiées ; la
                        // construction le sait. Trancher ici obligerait à le
                        // faire sans l'information.
                        cible: None,
                        trailing: (!trailing.is_empty()).then(|| parse_inline(trailing)),
                    });
                    i += m.get(0).unwrap().len();
                    continue;
                }
            }
        }

        // 3. L'intraduisible — `** … **`
        //
        // **Trois astérisques ne sont pas un intraduisible.** `***Elohim**`
        // ouvre une emphase *puis* un intraduisible — c'est ce qu'écrivent les
        // pieds d'unité : « `- ***Elohim** / אֱלֹהִים — laissé en hébreu*` ».
        //
        // Sans cette garde, la branche mordait au **premier** astérisque,
        // cherchait le `**` suivant, et capturait `*Elohim` comme **valeur**
        // du terme. Le lemme, lui, restait juste — `slugify` écarte
        // l'astérisque —, donc la fiche s'ouvrait bien : seul l'affichage était
        // atteint. L'astérisque de fermeture de l'emphase, restée orpheline,
        // s'imprimait telle quelle en fin de ligne.
        //
        // Le défaut se voyait dans les trois consommateurs du corpus, et nulle
        // part il ne ressemblait à une panne — juste à une coquille du vault.
        //
        // On laisse donc l'emphase prendre le premier : `find_em_end` saute
        // déjà les paires `**`, il a été écrit pour ce cas.
        if c == b'*' && bytes.get(i + 1) == Some(&b'*') && bytes.get(i + 2) != Some(&b'*') {
            if let Some(rel) = src[i + 2..].find("**") {
                let end = i + 2 + rel;
                if end > i + 2 {
                    let (key, label) = split_key_and_label(&src[i + 2..end]);
                    if looks_like_term(label) && !slugify(key).is_empty() {
                        flush!();
                        out.push(Inline::Term {
                            v: label.to_string(),
                            lemma: gold_lemma(key),
                        });
                        i = end + 2;
                        continue;
                    }
                }
            }
            // Marqueur non appariable : il redevient du texte, et la suite de
            // la ligne se parse normalement.
            buffer.push_str("**");
            i += 2;
            continue;
        }

        // 3b. L'accentuation — `== … ==`
        //
        // **Après** l'intraduisible et avant l'emphase : une accentuation
        // peut contenir de l'emphase, l'inverse n'a pas de sens.
        if c == b'=' && bytes.get(i + 1) == Some(&b'=') {
            if let Some(rel) = src[i + 2..].find("==") {
                let end = i + 2 + rel;
                if end > i + 2 {
                    flush!();
                    out.push(Inline::Accentuation {
                        children: parse_inline(&src[i + 2..end]),
                    });
                    i = end + 2;
                    continue;
                }
            }
            buffer.push_str("==");
            i += 2;
            continue;
        }

        // 4a. Le Shem — `[[Nom]]`, le lien natif d'Obsidian
        //
        // ## La marque est le discriminant, pas la forme de la cible
        //
        // On aurait pu émettre un `Link` et laisser chaque liseuse reconnaître
        // un Shem à ce que son `href` n'a « ni schéma ni barre oblique ». C'est
        // une règle qui casse au premier cas particulier — et il y en a :
        // l'apostrophe de `Na'amah`, le composé de `Tuval-Qayin`, un jour un
        // renvoi interne écrit en relatif.
        //
        // Elle casserait de trois manières différentes, aussi, puisque trois
        // liseuses la referaient chacune de son côté. Mesuré avant de trancher :
        // le site classe extérieur tout `href` qui ne commence pas par son
        // adresse, et un Shem y devenait un lien souligné ouvrant un onglet neuf
        // vers une page inexistante.
        //
        // La syntaxe `[[…]]` **est** la marque du Shem. Rien à interpréter.
        //
        // ## Les vrais liens gardent la leur
        //
        // Les renvois s'écrivent `[texte](url)` — étape 4b — et le corpus n'en
        // compte que trois, tous vers l'extérieur. Les deux notations ne se
        // disputent rien.
        //
        // ## Une fiche absente ne dégrade pas
        //
        // Le Shem est émis même sans fiche. Le §2.10 veut qu'une fiche dise ce
        // qui reste à venir, et le vault porte des renvois vers des porteurs
        // pas encore écrits : ce sont des marques de travail à faire, pas des
        // erreurs. C'est au contrôle de les nommer, et il le fait — dégrader en
        // texte nu ferait disparaître la liste de ce qui manque.
        // ── `((cible|libellé))` — un renvoi d'une chuqqah vers une autre ──
        //
        // Posé **avant** le niveau 3, qui lit aussi une parenthèse ouvrante :
        // celui-ci exige de l'hébreu, un renvoi n'en a pas, donc les deux ne se
        // disputent rien. L'ordre n'est qu'une commodité de lecture.
        //
        // Détection **locale** : on ne cherche pas si la cible existe. Le vault
        // porte des renvois vers des chuqqot pas encore écrites, et les typer
        // d'après leur résolution les ferait sortir en `Shem` — la faute que la
        // marque à part existe pour éviter.
        if c == b'(' && bytes.get(i + 1) == Some(&b'(') {
            if let Some(rel) = src[i + 2..].find("))") {
                let end = i + 2 + rel;
                if end > i + 2 {
                    let brut = &src[i + 2..end];
                    let (cible, libelle) = split_key_and_label(brut.trim());
                    if !cible.is_empty() {
                        flush!();
                        out.push(Inline::Renvoi {
                            v: libelle.to_string(),
                            cible: slugify(cible),
                        });
                        i = end + 2;
                        continue;
                    }
                }
            }
        }

        if c == b'[' && bytes.get(i + 1) == Some(&b'[') {
            if let Some(rel) = src[i + 2..].find("]]") {
                let end = i + 2 + rel;
                if end > i + 2 {
                    let target = &src[i + 2..end];
                    // `[[cible|libellé]]` — la cible joint, le libellé s'affiche.
                    let (cible, libelle) = split_key_and_label(target.trim());
                    // Une cible sans lettre (`[[…]]`, une ellipse entre doubles
                    // crochets) n'est pas un nom : sa clé serait vide et son
                    // lien n'ouvrirait rien. Relevé le 17/12/26 dans les
                    // ḥuqqot ; elle reste du texte.
                    if !slugify(cible).is_empty() {
                        flush!();
                        out.push(Inline::Shem {
                            v: libelle.to_string(),
                            lemma: slugify(cible),
                        });
                        i = end + 2;
                        continue;
                    }
                }
            }
        }

        // 4b. Le lien markdown — `[texte](cible)`
        if c == b'[' {
            if let Some(m) = MD_LINK.captures(&src[i..]) {
                flush!();
                out.push(Inline::Link {
                    href: m.get(2).unwrap().as_str().to_string(),
                    children: parse_inline(m.get(1).unwrap().as_str()),
                });
                i += m.get(0).unwrap().len();
                continue;
            }
        }

        // 4c. La référence — `*Genèse* 4:25`, `Bereshit 9:8`
        //
        // **Avant l'italique, et c'est tout le point.** Dans `*Genèse* 4:25`,
        // l'italique se ferme AVANT les chiffres : le cas 5 produirait un `Em`
        // puis un texte nu, et la référence sortirait coupée en deux.
        //
        // La branche ne mord que sur une majuscule ou une astérisque, et
        // seulement si la liste blanche connaît le nom — `*Pharaon* 4:25` a
        // exactement la même forme et n'en est pas une.
        // Un chiffre de 1 à 3 aussi : il peut ouvrir « 1 Rois ».
        // `c >= 0xC0` est l'octet de tête de tout caractère hors ASCII : une
        // capitale accentuée, et aussi un caractère hébreu ou un kanji.
        if c == b'*' || c.is_ascii_uppercase() || c >= 0xC0 || (b'1'..=b'3').contains(&c) {
            if let Some(livres) = LIVRES.get() {
                if let Some(r) = detecter_une_reference(&src[i..], livres) {
                    flush!();
                    out.push(Inline::Reference {
                        // **Le texte lu, sans le balisage qui le portait.**
                        // `r.texte` est la forme de surface — « *Genèse* 4:25 » —
                        // et sa longueur sert à avancer dans la source ; mais
                        // `v` est ce que les clients affichent tel quel. Les
                        // astérisques sortaient à l'écran : 599 références du
                        // dist, relevées par le site le 10 décembre 2026. La
                        // référence a son propre habit (l'ambre, le pointillé) :
                        // l'italique du nom reçu ne lui manque pas.
                        v: r.texte.replace('*', ""),
                        livre: r.livre,
                        systeme: match r.systeme {
                            Systeme::Recu => "recu".to_string(),
                            Systeme::Ont => "ont".to_string(),
                        },
                        chapitre: r.chapitre,
                        // La détection rend deux `Option` parce qu'elle lit
                        // une forme de surface ; le schéma, lui, refuse
                        // l'état illégal. La conversion se fait ici, une fois.
                        portee: match (r.verset, r.dernier) {
                            (Some(premier), Some(dernier)) => {
                                PorteeDeLaReference::Plage { premier, dernier }
                            }
                            (Some(n), None) => PorteeDeLaReference::Verset { n },
                            _ => PorteeDeLaReference::Chapitre,
                        },
                        // **Nulle ici, et c'est le seul état possible.** La
                        // résolution demande la table des plages de tout le
                        // corpus, et l'on est en train de lire un chapitre :
                        // les autres n'existent pas encore. Elle est posée
                        // plus tard, par `renvois::resoudre_les_references`.
                        cible: None,
                        // Posé au même moment, et pour la même raison : il
                        // part de l'identifiant que l'index déduit.
                        usfm: None,
                    });
                    i += r.largeur;
                    continue;
                }
            }
        }

        // 5. L'italique ordinaire — `* … *`
        if c == b'*' {
            if let Some(end) = find_em_end(bytes, i + 1) {
                flush!();
                out.push(Inline::Em {
                    children: parse_inline(&src[i + 1..end]),
                });
                i = end + 1;
                continue;
            }
        }

        // Un caractère ordinaire. On avance d'un **caractère** entier, jamais
        // d'un octet : couper au milieu d'un caractère multi-octets
        // produirait de l'UTF-8 invalide.
        let largeur = largeur_du_caractere(bytes[i]);
        buffer.push_str(&src[i..i + largeur]);
        i += largeur;
    }

    flush!();
    out
}

// ───────────────────────────────────────────────────────────────────────────
// La référence — `*Genèse* 4:25`, `Bereshit 9:8`, `*Genèse* 1:11-12`
// ───────────────────────────────────────────────────────────────────────────

/// Laquelle des deux numérotations une référence emploie.
///
/// Décision de l'auteur du 10 septembre 2026 : **le nom du livre le dit**.
/// `Genèse 9:25` est le verset 25 du chapitre 9 de la Genèse reçue ;
/// `Bereshit 9:8` est le verset ⁸ de l'unité ONT n° 9. Ce sont le même verset,
/// et la forme double est permise.
///
/// La règle ne signale pas l'exception — **elle supprime le cas d'exception**.
/// Une notation qui repose sur le contexte se lit juste tant qu'on connaît le
/// contexte ; un nom se lit seul.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Systeme {
    /// Le nom français — la numérotation des Bibles reçues.
    Recu,
    /// Le nom ONT — l'unité et sa numérotation propre, qui repart de ¹ (§2.2).
    Ont,
}

/// Une référence repérée dans le texte, **sans aucune résolution**.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReferenceDetectee {
    /// Le syntagme entier, tel qu'il s'affiche — italiques comprises.
    pub texte: String,
    /// Le nom du livre, sans les italiques.
    pub livre: String,
    pub systeme: Systeme,
    pub chapitre: u32,
    /// Absent sur `Genèse 3`, qui ne vise pas un verset.
    pub verset: Option<u32>,
    /// Présent sur une plage — `1:11-12`.
    pub dernier: Option<u32>,
    /// Longueur consommée dans la source, en octets.
    pub largeur: usize,
}

/// Les livres que la détection reconnaît, posés une fois par construction.
///
/// ## Pourquoi un registre global, et ce qu'il coûte
///
/// `parse_inline` est récursive et appelée de partout ; y faire passer la liste
/// en paramètre la ferait rippler dans tout le fichier et chez ses appelants,
/// pour une donnée qui **ne change jamais pendant une construction** — elle est
/// lue une fois dans les répertoires du §2.6.
///
/// Le prix est réel et il faut le nommer : un état global se teste mal, et deux
/// constructions dans le même processus se partageraient le registre. C'est
/// pourquoi `detecter_une_reference` prend la liste **en paramètre** et reste
/// pure — le global ne sert qu'au branchement, et les tests ne le touchent pas.
static LIVRES: OnceLock<BTreeMap<String, Systeme>> = OnceLock::new();

/// Déclare les livres pour toute la construction. Sans appel, aucune référence
/// n'est détectée — le texte reste tel quel, ce qui est le bon défaut : mieux
/// vaut ne rien poser que poser faux.
pub fn declarer_les_livres(livres: BTreeMap<String, Systeme>) {
    let _ = LIVRES.set(livres);
}

/// **Deux écritures du même renvoi, et le vault emploie les deux.**
///
/// `Bereshit 1:4` est la forme courte. Mais la prose du corpus écrit aussi
/// « écho délibéré de *Bereshit 1*, verset 2 » — le verset en toutes lettres,
/// après une virgule, parce que la phrase le dit plutôt qu'elle ne le note.
///
/// Le motif ne connaissait que la première. Le renvoi s'arrêtait donc au
/// chapitre, et « , verset 2 » restait du texte ordinaire à côté du lien :
/// à l'écran, l'ambre couvrait « Bereshit 1 » et le doigt n'avait aucun moyen
/// d'atteindre le verset 2. Relevé par l'auteur, capture à l'appui — « ici ça
/// risque pas de pouvoir me ramener à Bereshit 1:2, c'est pas correctement
/// agencé ». Quinze renvois du corpus sont dans ce cas.
///
/// `v.` et `vv.` entrent avec, parce qu'ils paraissent dans le même corpus et
/// disent la même chose.
///
/// **Un ordinal peut précéder le nom** — « *1 Rois* 22:34 », « 1 Corinthiens
/// 13:4 ». Sans lui, le motif exigeait une majuscule en tête : la forme en
/// italique n'était jamais un renvoi, et la forme droite devenait « Rois
/// 22:34 », le 1 perdu. La liste blanche reste juge : « 3 Genèse » n'y est
/// pas, et rien ne se pose à partir du chiffre.
///
/// **L'espace peut être insécable** — U+00A0, ou l'insécable fine U+202F. La
/// typographie française la pose entre le nom et le chiffre, et le vault
/// l'écrit ainsi sous les citations : « — Jérémie 6:16 ». La classe était
/// écrite `[  ]` pour les accepter, mais ne contenait que deux espaces
/// ordinaires ; ces renvois sortaient en texte nu, sans lien ni Bible
/// externe. Relevé par l'auteur le 16 décembre 2026, capture à l'appui. Les
/// échappements `\u{…}` rendent l'intention lisible là où deux espaces
/// identiques à l'œil la cachaient.
///
/// **Un demi-anneau peut précéder la majuscule**, et un préfixe hébreu ouvrir
/// un mot du titre : *ʾIyyōv* 14:14, *ʿĀmōs* 5:24, *Divřé ha-Yāmīm* 16:9. La
/// graphie du vault les écrit ainsi (§2.9).
///
/// **Les noms des fiches traduites** (24 décembre 2026) demandent deux formes
/// de plus. Des mots de liaison en minuscules entre deux capitales — *Acts of
/// the Apostles*, *Hechos de los Apóstoles*, et le français *Actes des
/// Apôtres*, qui ne passait pas non plus. Et le point de l'ordinal allemand,
/// *1. Könige*. La liste blanche reste juge : ces formes élargissent ce que le
/// motif lit, jamais ce qu'il accepte.
///
/// **Les écritures sans capitale** — l'hébreu, le japonais, le chinois —
/// passent par une seconde branche du nom : *שמואל א׳* 10:14, *サムエル記上*
/// 10:14, *撒母耳记上* 10:14. La première exige `\p{Lu}`, que ces écritures
/// n'ont pas : leurs fiches traduites sortaient sans aucun lien. La branche
/// lit une suite de caractères de ces écritures ; seul l'hébreu sépare ses mots
/// d'une espace. Le `ー` des katakana y est nommé, parce qu'Unicode le range
/// dans l'écriture « commune ». La liste blanche reste juge, ici plus encore.
static REFERENCE: Lazy<Regex> = Lazy::new(|| {
    Regex::new(concat!(
        r"^(\*?)((?:[1-3]\.?[ \u{00A0}\u{202F}])?[ʾʿ]?[\p{Lu}][\p{L}\p{M}ʾʿ'’-]*(?: (?:(?:of|the|de|los|des|del) )*(?:h[aā]-|w[aāə]-)?[ʾʿ]?[\p{Lu}][\p{L}\p{M}ʾʿ'’-]*)*",
        r"|[\p{Hebrew}\p{Han}\p{Hiragana}\p{Katakana}ー]+(?: \p{Hebrew}+)*)",
        r"(\*?)[ \u{00A0}\u{202F}]+(\d+)",
        r"(?::(\d+)(?:\s*[-–]\s*(\d+))?",
        r"|,?[ \u{00A0}\u{202F}]*(?:versets?|vv?\.)[ \u{00A0}\u{202F}]*(\d+)(?:\s*[-–]\s*(\d+))?)?"
    ))
    .unwrap()
});

/// Repère une référence **au début** de `src`, si la liste blanche la connaît.
///
/// ## Pourquoi une liste blanche, et pas un motif
///
/// C'est la leçon que le vault a payée trois fois en une journée : un balayage
/// par exclusion — « ce qui n'est pas du français » — a failli convertir
/// *Pharaon*, *Euphrate* et *orphelin*. **On énumère ce qu'on vise ; on ne
/// soustrait pas le reste.** Et une liste blanche ne protège que de ce qu'elle
/// exclut : c'est en y faisant entrer un mauvais nom qu'une passe a fondu deux
/// **Shemot** distincts.
///
/// ## Aucune résolution
///
/// Comme `Renvoi` : on type sur place, on ne cherche pas si la cible existe.
/// La grande majorité des renvois du corpus vise des livres **pas encore
/// écrits** — les typer sur leur cible les rendrait tous inertes, et il
/// faudrait tout reprendre à chaque livre traduit.
pub fn detecter_une_reference(
    src: &str,
    livres: &BTreeMap<String, Systeme>,
) -> Option<ReferenceDetectee> {
    let c = REFERENCE.captures(src)?;
    // « 1 Rois » s'écrit aussi avec une insécable, et la liste blanche ne
    // connaît que l'espace ordinaire.
    let livre = c
        .get(2)?
        .as_str()
        .replace(['\u{00A0}', '\u{202F}'], " ")
        .trim()
        .to_string();
    let systeme = *livres.get(&livre)?;

    // Les italiques doivent s'apparier : `*Genèse 4:25` sans fermeture est une
    // emphase qui court, pas une référence — la laisser passer mangerait le
    // marqueur et déséquilibrerait la suite de la ligne.
    let ouvre = !c.get(1)?.as_str().is_empty();
    let ferme = !c.get(3)?.as_str().is_empty();
    if ouvre != ferme {
        return None;
    }

    let nombre = |n: usize| c.get(n).and_then(|m| m.as_str().parse::<u32>().ok());
    let tout = c.get(0)?;

    Some(ReferenceDetectee {
        texte: tout.as_str().to_string(),
        livre,
        systeme,
        chapitre: nombre(4)?,
        // Les deux écritures remplissent deux jeux de groupes, et une seule
        // branche du motif peut mordre : `or` les réunit sans qu'aucune
        // priorité n'ait à être décidée.
        verset: nombre(5).or_else(|| nombre(7)),
        dernier: nombre(6).or_else(|| nombre(8)),
        largeur: tout.len(),
    })
}

/// La largeur en octets d'un caractère UTF-8, lue sur son premier octet.
fn largeur_du_caractere(premier: u8) -> usize {
    match premier {
        0x00..=0x7F => 1,
        0xC0..=0xDF => 2,
        0xE0..=0xEF => 3,
        _ => 4,
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Projections — extraire une vue à plat d'un arbre inline
// ─────────────────────────────────────────────────────────────────────────────

/// Ce qu'on garde en aplatissant.
#[derive(Debug, Clone, Copy, Default)]
pub struct PlainOptions {
    /// Inclure les gloses (niveau 2). Faux par défaut — c'est la voix du projet.
    pub gloss: bool,
    /// Inclure l'hébreu et les translittérations (niveau 3). Faux par défaut.
    pub level3: bool,
}

/// Aplatit un arbre inline en texte nu.
///
/// Par défaut, ne rend que le **corps de la traduction** — le niveau 1 plus les
/// intraduisibles. C'est la vue qu'il faut pour un extrait de recherche ou un
/// partage de verset : la voix du texte, sans l'appareil.
pub fn plain_text(nodes: &[Inline], options: PlainOptions) -> String {
    let mut out = String::new();
    for node in nodes {
        match node {
            Inline::Text { v } => out.push_str(v),
            // Un Shem est du corps de texte : le nom **est** ce que la phrase
            // dit. L'éteindre laisserait un trou là où le lecteur attend un
            // sujet — au contraire de l'appareil, qu'on retire sans rien perdre.
            // Un renvoi est du corps de texte au même titre qu'un Shem : la
            // phrase le nomme, l'éteindre laisserait un trou.
            // Une référence aussi : « comme en *Genèse* 4:25 » perd son sens
            // si le syntagme disparaît de l'extrait.
            Inline::Term { v, .. }
            | Inline::Shem { v, .. }
            | Inline::Renvoi { v, .. }
            | Inline::Reference { v, .. } => out.push_str(v),
            Inline::Heb { v } => {
                if options.level3 {
                    out.push_str(v);
                }
            }
            Inline::Translit {
                translit,
                hebrew,
                trailing,
                ..
            } => {
                if options.level3 {
                    out.push('(');
                    out.push_str(translit);
                    out.push_str(" / ");
                    out.push_str(hebrew);
                    if let Some(trailing) = trailing {
                        out.push_str(&plain_text(trailing, options));
                    }
                    out.push(')');
                }
            }
            Inline::Gloss { children } => {
                if options.gloss {
                    out.push('[');
                    out.push_str(&plain_text(children, options));
                    out.push(']');
                }
            }
            Inline::Accentuation { children } | Inline::Em { children } => {
                out.push_str(&plain_text(children, options));
            }
            Inline::Link { children, .. } => out.push_str(&plain_text(children, options)),
            // Un saut de ligne sépare deux mots : sans espace, la fin d'une
            // ligne se collait au début de la suivante (« mises en place.Il
            // dit »), dans le vivier du widget comme dans l'index et le
            // partage. `tidy` resserre les espaces doublés.
            Inline::Break => out.push(' '),
        }
    }
    out
}

static ESPACES: Lazy<Regex> = Lazy::new(|| Regex::new(r"\s+").unwrap());
static AVANT_PONCTUATION: Lazy<Regex> = Lazy::new(|| Regex::new(r"\s+([,.\u{2026}])").unwrap());
static APRES_PARENTHESE: Lazy<Regex> = Lazy::new(|| Regex::new(r"\(\s+").unwrap());
static AVANT_PARENTHESE: Lazy<Regex> = Lazy::new(|| Regex::new(r"\s+\)").unwrap());
static DOUBLE_ESPACE: Lazy<Regex> = Lazy::new(|| Regex::new(r"\s{2,}").unwrap());

/// Normalise les espaces d'un texte aplati.
///
/// Retirer un niveau laisse des espaces doubles, qu'il faut resserrer. Mais on
/// ne touche **pas** à l'espace qui précède « : ; ! ? » ni au guillemet
/// fermant — la typographie française l'exige, et le corps du texte ONT le
/// porte déjà correctement. Le rabattre donnerait « la Lumière: « Jour» » au
/// lieu de « la Lumière : « Jour » ».
pub fn tidy(text: &str) -> String {
    let s = ESPACES.replace_all(text, " ");
    let s = AVANT_PONCTUATION.replace_all(&s, "$1");
    let s = APRES_PARENTHESE.replace_all(&s, "(");
    let s = AVANT_PARENTHESE.replace_all(&s, ")");
    let s = DOUBLE_ESPACE.replace_all(&s, " ");
    s.trim().to_string()
}

/// Repère les marqueurs déséquilibrés d'une ligne.
///
/// Le tokeniseur, lui, ne se plaint jamais : il rend toujours quelque chose de
/// lisible. Ce contrôle-ci existe pour que le build **signale** les coquilles du
/// vault au lieu de les absorber — un `**` orphelin fait basculer un mot
/// ordinaire dans le style « Transliteration » d'Affinity au copier-coller
/// (§2.5), et ça doit se voir.
pub fn lint_markers(line: &str) -> Vec<String> {
    let bytes = line.as_bytes();
    let (mut bold, mut gloss_open, mut gloss_close, mut em) = (0u32, 0u32, 0u32, 0u32);

    let mut i = 0usize;
    while i < bytes.len() {
        if bytes[i] != b'*' {
            i += 1;
            continue;
        }
        if bytes.get(i + 1) == Some(&b'[') {
            gloss_open += 1;
            i += 2;
        } else if bytes.get(i + 1) == Some(&b'*') {
            bold += 1;
            i += 2;
        } else if i > 0 && bytes[i - 1] == b']' {
            gloss_close += 1;
            i += 1;
        } else {
            em += 1;
            i += 1;
        }
    }

    let mut issues = Vec::new();
    if bold % 2 != 0 {
        issues.push("intraduisible `**` non refermé".to_string());
    }
    if gloss_open != gloss_close {
        issues.push("glose `*[ … ]*` non refermée".to_string());
    }
    if em % 2 != 0 {
        issues.push("italique `*` non refermée".to_string());
    }
    issues
}

/// Un intraduisible rencontré, avec le niveau où il l'a été.
#[derive(Debug, Clone, PartialEq)]
pub struct FoundTerm {
    pub v: String,
    pub lemma: String,
    pub level: TermLevel,
}

/// Collecte tous les nœuds `term` d'un arbre, dans l'ordre du texte.
pub fn collect_terms(nodes: &[Inline], level: TermLevel, into: &mut Vec<FoundTerm>) {
    for node in nodes {
        match node {
            Inline::Term { v, lemma } => into.push(FoundTerm {
                v: v.clone(),
                lemma: lemma.clone(),
                level,
            }),
            // Une glose fait basculer le niveau, et **ne revient jamais** :
            // un intraduisible cité dans une glose appartient au commentaire,
            // même s'il y est mis en emphase.
            Inline::Gloss { children } => collect_terms(children, TermLevel::Gloss, into),
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Link { children, .. } => collect_terms(children, level, into),
            _ => {}
        }
    }
}

/// Collecte tous les nœuds `shem` d'un arbre, dans l'ordre du texte.
///
/// La même règle de niveau que [`collect_terms`] : un nom propre cité dans une
/// glose appartient au commentaire. C'est ce qui permet à la fiche d'un Shem de
/// séparer « Dans le texte » de « Tout », comme celle d'un intraduisible.
pub fn collect_shemot(nodes: &[Inline], level: TermLevel, into: &mut Vec<FoundTerm>) {
    for node in nodes {
        match node {
            Inline::Shem { v, lemma } => into.push(FoundTerm {
                v: v.clone(),
                lemma: lemma.clone(),
                level,
            }),
            Inline::Gloss { children } => collect_shemot(children, TermLevel::Gloss, into),
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Link { children, .. } => collect_shemot(children, level, into),
            _ => {}
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────

#[cfg(test)]
mod tests {

    #[test]
    fn un_saut_de_ligne_separe_deux_mots_dans_le_texte_a_plat() {
        let nodes = vec![
            Inline::Text {
                v: "mises en place.".into(),
            },
            Inline::Break,
            Inline::Text { v: "Il dit".into() },
        ];
        assert_eq!(
            plain_text(&nodes, PlainOptions::default()),
            "mises en place. Il dit"
        );
    }
    use super::*;

    #[test]
    fn un_shem_cite_dans_une_glose_est_compte_en_glose() {
        let n = parse_inline("[[Qayin]] bâtit une ville *[comme [[Chanokh]] après lui]*");
        let mut trouves = Vec::new();
        collect_shemot(&n, TermLevel::Body, &mut trouves);
        let vus: Vec<(&str, TermLevel)> = trouves
            .iter()
            .map(|t| (t.lemma.as_str(), t.level))
            .collect();
        assert_eq!(
            vus,
            [("qayin", TermLevel::Body), ("chanokh", TermLevel::Gloss)]
        );
    }

    #[test]
    fn le_shem_naît_de_la_marque_obsidian() {
        let n = parse_inline("Et [[Qayin]] connut sa femme");
        assert_eq!(types(&n), ["text", "shem", "text"]);
        match &n[1] {
            Inline::Shem { v, lemma } => {
                assert_eq!(v, "Qayin");
                assert_eq!(lemma, "qayin");
            }
            autre => panic!("attendu un Shem, obtenu {autre:?}"),
        }
    }

    /// Un nom de fichier arrivé en NFD (bsdtar, certaines copies macOS) donne
    /// la même clé que sa forme NFC, et `Ḥaran` ne tombe pas sur `Haran`.
    /// Relevé le 24 décembre 2026, #1013.
    #[test]
    fn une_cle_ne_depend_pas_de_la_normalisation_du_nom() {
        for nfc in ["Ḥaran", "Ḥam", "ṭov", "Ṣiyyon", "Šim", "Ḳayin", "Řūaḥ"] {
            let nfd: String = decomposer(nfc);
            assert_ne!(nfd, nfc, "l'épreuve doit porter une vraie forme NFD");
            assert_eq!(slugify(&nfd), slugify(nfc), "{nfc}");
        }
        assert_ne!(slugify(&decomposer("Ḥaran")), slugify("Haran"));
    }

    /// La graphie du 21 décembre 2026 retrouve les clés d'avant.
    #[test]
    fn le_shva_se_lit_e_dans_une_cle() {
        assert_eq!(slugify("məlākhīm"), slugify("melakhim"));
        assert_eq!(slugify("ʾĔlohīm"), slugify("ʾElohim"));
        assert_eq!(slugify("lə-ʿōlām"), slugify("le-ʿolam"));
    }

    #[test]
    fn une_graphie_en_th_ouvre_la_fiche_en_t() {
        let known = HashMap::from([("berit".to_string(), "berit".to_string())]);
        let index = tav_index(&known);
        assert_eq!(
            index.get(&slugify("bəřīth")).map(String::as_str),
            Some("berit")
        );
    }

    #[test]
    fn ni_le_tsade_ni_le_tav_redouble_ne_s_ecrivent_th() {
        assert!(tav_spellings("tsedeq").is_empty());
        assert_eq!(tav_spellings("ḥattat"), ["ḥattath"]);
    }

    /// Deux fiches qui réclament la même graphie : le mot reste inerte plutôt
    /// que d'ouvrir celle de l'autre.
    #[test]
    fn une_graphie_disputee_reste_absente() {
        let known = HashMap::from([
            ("batat".to_string(), "un".to_string()),
            ("bathat".to_string(), "deux".to_string()),
        ]);
        let index = tav_index(&known);
        assert!(!index.contains_key("bathath"));
        assert_eq!(index.get("batath").map(String::as_str), Some("un"));
        assert!(!index.contains_key("bathat"), "déjà prise");
    }

    #[test]
    fn le_shem_garde_la_casse_et_normalise_la_clé() {
        // `v` s'affiche, `lemma` joint — et la clé passe par la même
        // normalisation que les intraduisibles : l'apostrophe tombe.
        let n = parse_inline("[[Na'amah]]");
        match &n[0] {
            Inline::Shem { v, lemma } => {
                assert_eq!(v, "Na'amah");
                assert_eq!(lemma, "naamah");
            }
            autre => panic!("attendu un Shem, obtenu {autre:?}"),
        }
    }

    #[test]
    fn le_composé_reste_distinct() {
        // `Tuval-Qayin` ne doit pas se confondre avec `Tuval` ni avec `Qayin` :
        // le tiret est porteur, comme pour `el-elyon`.
        match &parse_inline("[[Tuval-Qayin]]")[0] {
            Inline::Shem { lemma, .. } => assert_eq!(lemma, "tuval-qayin"),
            autre => panic!("attendu un Shem, obtenu {autre:?}"),
        }
    }

    /// Une ellipse entre doubles crochets n'est pas un nom propre.
    #[test]
    fn une_ellipse_entre_doubles_crochets_reste_du_texte() {
        let noeuds = parse_inline("il dit [[…]] puis se tut");
        assert!(
            !noeuds.iter().any(|n| matches!(n, Inline::Shem { .. })),
            "{noeuds:?}"
        );
    }

    #[test]
    fn le_libellé_s_affiche_et_la_cible_joint() {
        match &parse_inline("[[Qayin|son frère]]")[0] {
            Inline::Shem { v, lemma } => {
                assert_eq!(v, "son frère");
                assert_eq!(lemma, "qayin");
            }
            autre => panic!("attendu un Shem, obtenu {autre:?}"),
        }
    }

    #[test]
    fn le_renvoi_markdown_reste_un_lien() {
        // Les deux notations ne se disputent rien : `[[…]]` est un Shem,
        // `[texte](url)` est un renvoi. Le corpus en compte trois, tous
        // extérieurs.
        let n = parse_inline("voir [la source](https://example.org)");
        assert_eq!(types(&n), ["text", "link"]);
    }

    #[test]
    fn le_shem_est_du_corps_de_texte() {
        // Il ne s'éteint pas avec l'appareil : le nom **est** ce que la phrase
        // dit, et l'ôter laisserait la phrase sans sujet.
        let n = parse_inline("[[Qayin]] bâtit une ville");
        let nu = plain_text(&n, PlainOptions::default());
        assert_eq!(nu, "Qayin bâtit une ville");
    }

    /// Le type d'un nœud, en un mot — pour comparer des formes d'arbre sans
    /// écrire la structure entière.
    fn types(nodes: &[Inline]) -> Vec<&'static str> {
        nodes
            .iter()
            .map(|n| match n {
                Inline::Text { .. } => "text",
                Inline::Term { .. } => "term",
                Inline::Translit { .. } => "translit",
                Inline::Heb { .. } => "heb",
                Inline::Gloss { .. } => "gloss",
                Inline::Accentuation { .. } => "accentuation",
                Inline::Em { .. } => "em",
                Inline::Shem { .. } => "shem",
                Inline::Renvoi { .. } => "renvoi",
                Inline::Reference { .. } => "reference",
                Inline::Link { .. } => "link",
                Inline::Break => "break",
            })
            .collect()
    }

    #[test]
    fn les_trois_niveaux_sont_separes_jamais_aplatis() {
        // Bereshit 18:1, verrouillé.
        let nodes = parse_inline(
            "**YHWH** se laissa voir (*vayera elav YHWH* / וַיֵּרָא אֵלָיו יְהוָה) \
             *[niphal de *ra'ah* — l'initiative appartient à **YHWH**]* par lui.",
        );

        assert_eq!(
            types(&nodes),
            ["term", "text", "translit", "text", "gloss", "text"]
        );

        let Inline::Term { v, lemma } = &nodes[0] else {
            panic!("le premier nœud doit être un intraduisible")
        };
        assert_eq!(v, "YHWH");
        assert_eq!(lemma, "yhwh");

        let Inline::Translit {
            translit, hebrew, ..
        } = &nodes[2]
        else {
            panic!("le troisième nœud doit être un niveau 3")
        };
        assert_eq!(translit, "vayera elav YHWH");
        assert_eq!(hebrew, "וַיֵּרָא אֵלָיו יְהוָה");
    }

    /// La translittération, l'hébreu, puis la suite aplatie — `None` quand il
    /// n'y en a pas.
    fn level3_parts(src: &str) -> (String, String, Option<Vec<Inline>>) {
        let nodes = parse_inline(src);
        assert_eq!(types(&nodes), ["translit"], "{src}");
        let Some(Inline::Translit {
            translit,
            hebrew,
            trailing,
            ..
        }) = nodes.into_iter().next()
        else {
            panic!("un niveau 3")
        };
        (translit, hebrew, trailing)
    }

    /// Le champ hébreu emportait tout ce qui suit la barre (#1129).
    #[test]
    fn level_three_keeps_a_cross_reference_out_of_the_hebrew() {
        let (_, hebrew, trailing) = level3_parts("(*kisséʾ malkhūthō* / כִּסֵּא מַלְכוּתוֹ, *Esther* 1:2)");
        assert_eq!(hebrew, "כִּסֵּא מַלְכוּתוֹ");
        // Aplati, et non nœud par nœud : selon le registre des livres, qu'une
        // autre épreuve pose, le renvoi sort en italique ou en référence.
        let trailing = trailing.expect("le renvoi");
        assert_eq!(
            plain_text(&trailing, PlainOptions::default()),
            ", Esther 1:2"
        );

        let (_, hebrew, trailing) = level3_parts("(*kèthèř malkhūth* / כֶּתֶר מַלְכוּת, 1:11)");
        assert_eq!(hebrew, "כֶּתֶר מַלְכוּת");
        assert_eq!(trailing, Some(vec![Inline::Text { v: ", 1:11".into() }]));
    }

    #[test]
    fn level_three_keeps_the_greek_half_out_of_the_hebrew() {
        let (_, hebrew, trailing) = level3_parts("(*matstsāh* / מַצָּה | *azumos* / ἄζυμος)");
        assert_eq!(hebrew, "מַצָּה");
        assert_eq!(
            trailing,
            Some(vec![
                Inline::Text { v: " | ".into() },
                Inline::Em {
                    children: vec![Inline::Text { v: "azumos".into() }]
                },
                Inline::Text {
                    v: " / ἄζυμος".into()
                },
            ])
        );
    }

    #[test]
    fn level_three_keeps_a_second_hebrew_form_searchable() {
        let (_, hebrew, trailing) = level3_parts("(*Māřéshāh* / מָרֵשָׁה ; en *Josué*, מָרֵאשָׁה)");
        assert_eq!(hebrew, "מָרֵשָׁה");
        assert_eq!(
            types(&trailing.expect("la seconde forme")),
            ["text", "em", "text", "heb"]
        );
    }

    #[test]
    fn level_three_keeps_the_punctuation_of_the_quotation() {
        for quotation in ["אִם... אֶקַּח", "אִם… אֶקַּח", "בַּר־תַּלְמַי", "וַיֵּרָא אֵלָיו…"]
        {
            let (_, hebrew, trailing) = level3_parts(&format!("(*x* / {quotation})"));
            assert_eq!(hebrew, quotation);
            assert_eq!(trailing, None);
        }
    }

    #[test]
    fn level_three_flattens_with_its_trailing_part() {
        let nodes = parse_inline("(*matstsāh* / מַצָּה | *azumos* / ἄζυμος)");
        let all = PlainOptions {
            level3: true,
            ..Default::default()
        };
        assert_eq!(
            plain_text(&nodes, all),
            "(matstsāh / מַצָּה | azumos / ἄζυμος)"
        );
        assert_eq!(plain_text(&nodes, PlainOptions::default()), "");
    }

    /// Une app installée ignore un champ inconnu, et une parenthèse ordinaire
    /// ne l'écrit pas : son JSON ne bouge pas d'un octet.
    #[test]
    fn an_ordinary_level_three_does_not_write_the_field() {
        let json = serde_json::to_string(&parse_inline("(*chesed* / חֶסֶד)")).expect("du JSON");
        assert!(!json.contains("trailing"), "{json}");
    }

    #[test]
    fn une_glose_garde_ses_italiques_et_ses_intraduisibles() {
        let nodes = parse_inline("*[niphal de *ra'ah* — appartient à **YHWH**]*");
        let Inline::Gloss { children } = &nodes[0] else {
            panic!("ce doit être une glose")
        };
        assert_eq!(types(children), ["text", "em", "text", "term"]);
    }

    /// Une emphase qui **enveloppe** un intraduisible — la forme des pieds
    /// d'unité.
    ///
    /// `- ***Elohim** / … *` : trois astérisques, deux grammaires imbriquées.
    /// La branche de l'intraduisible mordait au premier, capturait `*Elohim`
    /// comme lemme, et laissait l'astérisque de fermeture orpheline en fin de
    /// ligne — visible telle quelle dans les trois consommateurs du corpus.
    #[test]
    fn une_emphase_peut_envelopper_un_intraduisible() {
        let nodes = parse_inline("***Elohim** — laissé en hébreu*");

        assert_eq!(types(&nodes), ["em"], "toute la ligne est en emphase");

        let Inline::Em { children } = &nodes[0] else {
            panic!("attendu une emphase");
        };
        assert_eq!(types(children), ["term", "text"]);

        let Inline::Term { v, lemma } = &children[0] else {
            panic!("attendu un intraduisible");
        };
        assert_eq!(
            v, "Elohim",
            "l'astérisque de l'emphase n'appartient pas au terme"
        );
        assert_eq!(lemma, "elohim");

        let rendu = plain_text(&nodes, PlainOptions::default());
        assert!(
            !rendu.contains('*'),
            "aucune astérisque ne doit survivre au rendu : {rendu}"
        );
    }

    /// Et l'intraduisible seul continue de marcher — la garde ne doit pas
    /// l'emporter avec elle.
    #[test]
    fn un_intraduisible_seul_reste_un_intraduisible() {
        let nodes = parse_inline("le **chesed** de YHWH");
        assert_eq!(types(&nodes), ["text", "term", "text"]);
    }

    #[test]
    fn un_renvoi_entre_parentheses_n_est_pas_un_niveau_3() {
        // Bereshit 18:4 — la parenthèse contient une barre oblique ET de
        // l'hébreu, mais ce n'est pas la forme `(*translit* / hébreu)`.
        let nodes = parse_inline(
            "(*Bereshit* 12:6 — de *moreh* / מֹרֶה : celui qui enseigne, l'arbre-oracle)",
        );
        assert!(!types(&nodes).contains(&"translit"), "aucun niveau 3");
        assert!(
            types(&nodes).contains(&"em"),
            "le renvoi reste une italique"
        );
        assert!(types(&nodes).contains(&"heb"), "l'hébreu isolé est repéré");
    }

    #[test]
    fn les_mots_hebreux_consecutifs_restent_une_sequence() {
        let nodes = parse_inline("voici כָּל-הָאָרֶץ שֹׁפֵט la suite");
        let hebreux: Vec<_> = nodes
            .iter()
            .filter_map(|n| match n {
                Inline::Heb { v } => Some(v.as_str()),
                _ => None,
            })
            .collect();
        assert_eq!(hebreux.len(), 1, "une seule séquence, pas un nœud par mot");
        assert_eq!(hebreux[0], "כָּל-הָאָרֶץ שֹׁפֵט");
    }

    /// Le lecteur lit le mot ; la clé, elle, ne sort nulle part.
    #[test]
    fn a_gold_word_can_name_its_own_card() {
        let nodes = parse_inline("Il dit **bat|bənōth**, puis *[le **banah|bənōth**]*.");
        let mut found = Vec::new();
        collect_terms(&nodes, TermLevel::Body, &mut found);
        let seen: Vec<(&str, &str)> = found
            .iter()
            .map(|t| (t.v.as_str(), t.lemma.as_str()))
            .collect();
        assert_eq!(seen, [("bənōth", "bat"), ("bənōth", "banah")]);
        assert!(!plain_text(&nodes, PlainOptions::default()).contains("ba"));
    }

    #[test]
    fn a_greek_gold_word_joins_the_greek_lexicon() {
        let nodes = parse_inline("Le grec écrit **grec/psukhē|psukhē**.");
        let mut found = Vec::new();
        collect_terms(&nodes, TermLevel::Body, &mut found);
        assert_eq!(found[0].v, "psukhē");
        assert_eq!(found[0].lemma, "grc-psukhe");
    }

    /// Une barre sans clé ou sans mot n'est pas un mot d'or.
    #[test]
    fn a_gold_word_needs_both_its_key_and_its_label() {
        for source in ["**|ayin**", "**ayin|**"] {
            let nodes = parse_inline(source);
            let mut found = Vec::new();
            collect_terms(&nodes, TermLevel::Body, &mut found);
            assert!(found.is_empty(), "{source} : {nodes:?}");
        }
    }

    #[test]
    fn deux_intraduisibles_accoles_restent_deux_termes() {
        // §2.5 : « s'écrit seul ou combiné : **Adonai** **YHWH** ».
        let nodes = parse_inline("**Adonai** **YHWH**");
        let mut trouves = Vec::new();
        collect_terms(&nodes, TermLevel::Body, &mut trouves);
        let lemmes: Vec<_> = trouves.iter().map(|t| t.lemma.as_str()).collect();
        assert_eq!(lemmes, ["adonai", "yhwh"]);
    }

    #[test]
    fn les_formes_se_reduisent_au_lemme_attendu() {
        // **L'apostrophe reste de la ponctuation** : droite, courbe ou
        // modificatrice, elle tombe. C'est une façon d'écrire, pas une lettre.
        assert_eq!(slugify("mal'akh"), "malakh");
        assert_eq!(slugify("She'ol"), "sheol");
        assert_eq!(slugify("tov me'od"), "tov-meod");
        assert_eq!(slugify("l'Être façonné du sol"), "letre-faconne-du-sol");

        assert_eq!(slugify("El Elyon"), "el-elyon");
        assert_eq!(slugify("ha-satan"), "ha-satan");
        assert_eq!(slugify("Elohim"), slugify("elohim"));
    }

    /// **Le het ne se fond pas dans le he.**
    ///
    /// Les trois paires que la conversion `ch` → `ḥ` ferait entrer en
    /// collision, mesurées sur les 379 fiches publiées. Chacune oppose un
    /// **he** à un **het** — exactement ce que la graphie sépare.
    ///
    /// `Haran` et `Charan` l'ont déjà vécu le 8 septembre 2026 : deux Shem
    /// sous une seule clé pendant deux jours, et les gloses verrouillées de
    /// *Bereshit* 11 se sont mises à expliquer une homonymie qui n'existait
    /// pas. ==Un artefact d'outil relu comme un fait du texte.==
    ///
    /// Cette épreuve échoue contre le code d'avant : le point souscrit y
    /// tombait avec les autres marques, et les deux membres de chaque paire
    /// rendaient la même clé.
    #[test]
    fn le_het_ne_se_confond_pas_avec_le_he() {
        for (he, het) in [
            ("Haran", "Ḥaran"), // 2039 le fils de Teraḥ · 2771a la ville
            ("Ham", "Ḥam"),     // 1990 · 2526 le fils de Noaḥ
            ("hayah", "ḥayah"), // 1961 être · 2416a les bêtes sauvages
        ] {
            assert_ne!(
                slugify(he),
                slugify(het),
                "`{he}` et `{het}` tombent sur la même clé : le point souscrit \
                 du het a été retiré, et deux fiches se percutent."
            );
        }
    }

    /// Le shin non plus, et il n'est pas encore dans le corpus.
    ///
    /// Mesuré : son arrivée coûterait une collision de plus. ==Une liste qui
    /// n'attend que ce qui est déjà là se refait à chaque graphie nouvelle.==
    /// **Le bet spirant ne se fond pas dans le bet occlusif.**
    ///
    /// `ḇ` est U+1E07 — `b` + macron **souscrit**. Même mode d'échec que le
    /// het : la marque tombe, la lettre reste, et `daḇar` rendrait `dabar`.
    ///
    /// Décision de l'auteur du 3 décembre 2026, et la passe du vault était
    /// bloquée par cette liste : 2393 occurrences, 52 fiches.
    #[test]
    fn le_bet_spirant_ne_se_confond_pas_avec_l_occlusif() {
        assert_ne!(slugify("daḇar"), slugify("dabar"));
        assert_eq!(slugify("daḇar"), "daḇar");
        assert_eq!(slugify("Ḇereshit"), "ḇereshit");
    }

    #[test]
    fn le_shin_et_le_sin_ne_se_confondent_pas_avec_le_samekh() {
        assert_ne!(slugify("šalom"), slugify("salom"));
        assert_ne!(slugify("śameaḥ"), slugify("sameah"));
    }

    /// **Un accent français tombe, le sin reste** — et les deux portent la
    /// même marque combinante.
    ///
    /// C'est la raison pour laquelle la garde nomme des **lettres** et non des
    /// marques : `é` et `ś` décomposent tous deux avec COMBINING ACUTE ACCENT.
    /// Une règle par marque ne saurait pas les séparer.
    #[test]
    fn la_garde_nomme_des_lettres_et_non_des_marques() {
        assert_eq!(slugify("hébreu"), "hebreu");
        assert_eq!(slugify("naïve"), "naive");
        assert_eq!(slugify("śin"), "śin");
    }

    /// Une lettre savante est **une lettre**, pas un séparateur.
    ///
    /// Sans sa branche dans la boucle, elle tomberait dans le cas général et
    /// deviendrait un tiret : `naḥash` rendrait `na-ash` — pire que la fusion
    /// qu'on corrige, parce qu'aucune fiche ne retrouverait cette clé.
    #[test]
    fn une_lettre_savante_ne_coupe_pas_le_mot() {
        assert_eq!(slugify("naḥash"), "naḥash");
        assert_eq!(slugify("Ḥurban"), "ḥurban");
        assert_eq!(slugify("eretz ḥadashah"), "eretz-ḥadashah");
    }

    /// **Le demi-anneau est une consonne, pas un ornement.**
    ///
    /// `ʾ` (U+02BE, l'alef) et `ʿ` (U+02BF, le ayin) ne tombent plus : deux
    /// mots que l'hébreu sépare par une lettre ne doivent pas se rejoindre sur
    /// la même clé. Décision de l'auteur du 12 septembre 2026.
    #[test]
    fn le_demi_anneau_separe_ce_que_l_hebreu_separe() {
        // Le cas qui a motivé le changement : l'envoyé et le verbe régner.
        assert_eq!(slugify("malʾakh"), "malʾakh");
        assert_eq!(slugify("malakh"), "malakh");
        assert_ne!(slugify("malʾakh"), slugify("malakh"));

        // Les cinq autres collisions mesurées dans le corpus.
        assert_ne!(slugify("raʿ"), slugify("Ra"));
        assert_ne!(slugify("ʿolam"), slugify("Olam"));
        assert_ne!(slugify("ʾadam"), slugify("Adam"));
        assert_ne!(slugify("rashaʿ"), slugify("Rasha"));
        assert_ne!(slugify("ʿarel"), slugify("Arel"));

        // **Et il ne se confond pas avec l'apostrophe**, qui lui ressemble à
        // l'œil et tombe toujours. C'est toute la difficulté du changement :
        // `ʾ` est U+02BE, `ʼ` est U+02BC, et rien à l'écran ne les distingue.
        assert_eq!(slugify("malʼakh"), "malakh");
        assert_ne!(slugify("malʾakh"), slugify("malʼakh"));
    }

    /// **Une consonne garde la charnière des composés.**
    ///
    /// Le premier jet annulait le tiret en attente au lieu de le poser, et
    /// rendait `basarʾechad` — le composé perdait sa charnière. Aucune des
    /// vingt-deux clés déplacées ne l'aurait montré sauf celle-ci : les autres
    /// portent leur demi-anneau ailleurs qu'en tête de mot.
    #[test]
    fn le_demi_anneau_en_tete_de_mot_garde_le_tiret() {
        assert_eq!(slugify("basar ʾechad"), "basar-ʾechad");
        assert_eq!(slugify("tov va-raʿ"), "tov-va-raʿ");
        assert_eq!(slugify("ʾEl ʿElyon"), "ʾel-ʿelyon");
        // Et il n'en invente pas un en tête de chaîne.
        assert_eq!(slugify("ʾechad"), "ʾechad");
    }

    #[test]
    fn le_corps_par_defaut_ne_porte_ni_glose_ni_niveau_3() {
        let nodes = parse_inline(
            "**YHWH** se laissa voir (*vayera* / וַיֵּרָא) *[niphal de *ra'ah*]* par lui.",
        );
        assert_eq!(
            tidy(&plain_text(&nodes, PlainOptions::default())),
            "YHWH se laissa voir par lui."
        );
        assert!(plain_text(
            &nodes,
            PlainOptions {
                gloss: true,
                ..Default::default()
            }
        )
        .contains("niphal"));
        assert!(plain_text(
            &nodes,
            PlainOptions {
                level3: true,
                ..Default::default()
            }
        )
        .contains("וַיֵּרָא"));
    }

    #[test]
    fn l_espacement_francais_survit_au_retrait_d_un_niveau() {
        // Bereshit 1:5. Une fois le niveau 3 retiré, il reste des espaces
        // doubles — les resserrer ne doit pas emporter l'espace avant « : »
        // ni avant « » ».
        let nodes = parse_inline(
            "Elohim nomma la Lumière (*vayiqra* / וַיִּקְרָא) : **« Jour »** (*yom* / יוֹם).",
        );
        assert_eq!(
            tidy(&plain_text(&nodes, PlainOptions::default())),
            "Elohim nomma la Lumière : « Jour »."
        );
    }

    #[test]
    fn un_marqueur_non_referme_ne_perd_aucun_mot() {
        // Un astérisque orphelin est une coquille du vault. Le contrat n'est
        // pas de deviner l'intention — c'est de rendre tout le texte lisible.
        let nodes = parse_inline("un **terme jamais refermé et *une italique ouverte");
        let rendu = plain_text(&nodes, PlainOptions::default());
        for mot in ["terme", "jamais", "refermé", "une", "italique", "ouverte"] {
            assert!(rendu.contains(mot), "« {mot} » doit survivre");
        }
    }

    #[test]
    fn les_marqueurs_desequilibres_sont_signales() {
        assert!(lint_markers("sain **terme** (*a* / א) *[glose *incise*]* fini").is_empty());
        assert!(!lint_markers("un **terme jamais refermé").is_empty());
        assert!(!lint_markers("une *[glose jamais refermée").is_empty());
    }

    #[test]
    fn un_nom_propre_se_marque_jusque_dans_une_glose() {
        // Depuis la généralisation du §2.5 bis du vault, **tout** nom propre
        // porte `==…==` — corps du texte et gloses comprises. La glose est
        // reconnue avant l'accentuation dans l'ordre du tokeniseur ; c'est sa
        // récursion sur ses enfants qui rend le marquage possible dedans, et
        // rien ne le garantissait avant ce test.
        let nodes = parse_inline("les fils de ==Noach== *[dont ==Cham==, père de ==Kena'an==]*");

        let Inline::Accentuation { children } = &nodes[1] else {
            panic!("le nom propre du corps doit être une accentuation")
        };
        assert!(matches!(children.first(), Some(Inline::Text { v }) if v == "Noach"));

        let Some(Inline::Gloss { children }) =
            nodes.iter().find(|n| matches!(n, Inline::Gloss { .. }))
        else {
            panic!("la glose doit survivre")
        };
        let dedans: Vec<&str> = children
            .iter()
            .filter_map(|n| match n {
                Inline::Accentuation { children } => match children.first() {
                    Some(Inline::Text { v }) => Some(v.as_str()),
                    _ => None,
                },
                _ => None,
            })
            .collect();
        assert_eq!(
            dedans,
            vec!["Cham", "Kena'an"],
            "les deux noms propres de la glose doivent être marqués"
        );
    }

    #[test]
    fn une_accentuation_porte_des_enfants() {
        // Il peut contenir un intraduisible : l'aplatir perdrait le lien vers
        // sa fiche, en silence.
        let nodes = parse_inline("le ==nom de **YHWH**== est saint");
        let Inline::Accentuation { children } = &nodes[1] else {
            panic!("ce doit être une accentuation")
        };
        assert!(types(children).contains(&"term"));
    }
}

#[cfg(test)]
mod triple_asterisque {
    use super::*;

    /// **Trois astérisques ne sont pas un intraduisible**, et c'est ce que les
    /// pieds d'unité écrivent :
    ///
    ///     - ***Elohim** / אֱלֹהִים — laissé en hébreu*
    ///
    /// L'emphase prend la première astérisque, l'intraduisible les deux
    /// suivantes. Sans la garde, l'analyseur mordait au premier astérisque et
    /// capturait `*Elohim` comme **valeur** du terme : le mot d'or portait
    /// l'astérisque, et celle de fermeture restait orpheline en fin de ligne.
    ///
    /// Vingt-six mots de *Bereshit* étaient dans ce cas, et le défaut ne
    /// ressemblait nulle part à une panne — juste à une coquille du vault.
    #[test]
    fn l_italique_prend_la_premiere() {
        let rendu = parse_inline("***Elohim** / hébreu*");
        let texte = format!("{rendu:?}");
        assert!(
            !texte.contains("*Elohim"),
            "le nom du terme ne doit pas porter l'astérisque : {texte}"
        );
    }

    /// **Et quand l'italique ne se referme jamais ?**
    ///
    /// C'est le cas qu'une seconde correction, restée en attente, traitait en
    /// plus — en faisant retomber l'astérisque orpheline en texte. Mesuré :
    /// la correction retenue le tient déjà, sans le nommer.
    ///
    /// L'épreuve reste, précisément parce que personne ne l'avait écrite : ce
    /// qui tient par accident tient jusqu'à la prochaine retouche.
    #[test]
    fn une_italique_jamais_refermee_ne_mange_pas_le_terme() {
        let rendu = parse_inline("***Elohim** et rien ne referme");
        let texte = format!("{rendu:?}");
        assert!(
            !texte.contains("*Elohim"),
            "l'astérisque orpheline est entrée dans le terme : {texte}"
        );
    }
    /// **Les demi-anneaux savants ne coupent pas le lemme — et depuis le 12
    /// septembre 2026, ils n'en sortent plus non plus.**
    ///
    /// `ʾ` (U+02BE, alef) et `ʿ` (U+02BF, ayin) remplacent l'apostrophe unique
    /// depuis le 8 septembre 2026 : celle-ci était visible et ambiguë — on
    /// voyait qu'il y avait une lettre sans pouvoir dire laquelle.
    ///
    /// ## Cette épreuve a rougi sur un changement voulu, et c'est bien
    ///
    /// Elle exigeait `slugify("malʾakh") == "malakh"`. C'était juste tant que
    /// le demi-anneau était tenu pour un ornement ; ça ne l'est plus depuis
    /// qu'il est tenu pour une consonne — décision de l'auteur, parce que
    /// `malʾakh` l'envoyé et `malakh` régner s'écrasaient sur la même clé et
    /// que la fiche du second ne pouvait donc pas être écrite.
    ///
    /// Elle est **réécrite, pas supprimée**. Ce qu'elle gardait de vrai reste
    /// vrai : le demi-anneau ne devient **jamais un tiret** — c'était le
    /// danger d'origine, *« tous les lemmes changés, tous les liens morts,
    /// et rien pour le dire puisque le slug reste bien formé »*. Seule
    /// change la moitié qui le faisait disparaître.
    ///
    /// Une épreuve qu'on supprime parce qu'elle gêne emporte avec elle ce
    /// qu'elle protégeait d'autre.
    #[test]
    fn les_demi_anneaux_savants_ne_coupent_pas_le_lemme() {
        // Jamais un tiret — l'invariant d'origine, intact.
        assert!(!slugify("malʾakh").contains('-'));
        assert!(!slugify("Kenaʿan").contains('-'));

        // Et désormais conservés, parce qu'ils portent une lettre.
        assert_eq!(slugify("malʾakh"), "malʾakh");
        assert_eq!(slugify("Kenaʿan"), "kenaʿan");
        assert_eq!(slugify("Gevurot ha-Neviʾim"), "gevurot-ha-neviʾim");
    }

    /// Et les trois apostrophes d'avant continuent de disparaître — sans quoi
    /// le vault, qui n'est pas converti d'un coup, produirait deux lemmes pour
    /// le même mot pendant la transition.
    #[test]
    fn les_trois_apostrophes_tiennent_toujours() {
        assert_eq!(slugify("mal'akh"), "malakh");
        assert_eq!(slugify("mal\u{2019}akh"), "malakh");
        assert_eq!(slugify("mal\u{02BC}akh"), "malakh");
    }

    /// `((cible|libellé))` — un renvoi d'une chuqqah vers une autre.
    ///
    /// La marque est à part de `[[…]]` parce que ce dernier devient un `Shem`
    /// **sans regarder la cible** : le vault porte des renvois vers des
    /// porteurs pas encore écrits, et distinguer sur la cible ferait sortir en
    /// `Shem` tout renvoi vers une chuqqah non encore écrite — le cas le plus
    /// fréquent, puisque le corpus s'écrit.
    #[test]
    fn un_renvoi_ne_devient_pas_un_shem() {
        let n = parse_inline("voir ((l-olam-est-un-regard|L'olam est un regard)) plus loin");
        let renvoi = n
            .iter()
            .find_map(|x| match x {
                Inline::Renvoi { v, cible } => Some((v.clone(), cible.clone())),
                _ => None,
            })
            .expect("un renvoi est attendu");
        assert_eq!(renvoi.0, "L'olam est un regard");
        assert_eq!(renvoi.1, "l-olam-est-un-regard");
        assert!(
            !n.iter().any(|x| matches!(x, Inline::Shem { .. })),
            "aucun Shem ne doit naître d'une double parenthèse"
        );
    }

    /// Sans barre, la cible sert de libellé — même convention que `[[…]]`.
    #[test]
    fn un_renvoi_sans_libelle_prend_sa_cible() {
        let n = parse_inline("((yhwh-ha-maqom))");
        assert!(matches!(
            n.first(),
            Some(Inline::Renvoi { v, cible })
                if v == "yhwh-ha-maqom" && cible == "yhwh-ha-maqom"
        ));
    }

    /// **Le voisinage du niveau 3, qui lit aussi une parenthèse ouvrante.**
    ///
    /// `(*translittération* / hébreu)` exige de l'hébreu ; un renvoi n'en a
    /// pas. Les deux ne se disputent rien — et cette épreuve le tient, pour que
    /// personne ne les réordonne en croyant que l'ordre n'a pas d'importance.
    #[test]
    fn le_niveau_trois_reste_intact() {
        let n = parse_inline("le mot (*davar* / דָּבָר) ici");
        assert!(
            n.iter().any(|x| matches!(x, Inline::Translit { .. })),
            "le niveau 3 doit survivre à l'arrivée des doubles parenthèses"
        );
        assert!(!n.iter().any(|x| matches!(x, Inline::Renvoi { .. })));
    }

    /// Une parenthèse simple reste du texte : la marque exige les deux.
    #[test]
    fn une_parenthese_simple_reste_du_texte() {
        let n = parse_inline("une remarque (entre parenthèses) ordinaire");
        assert!(!n.iter().any(|x| matches!(x, Inline::Renvoi { .. })));
    }
}

#[cfg(test)]
mod tests_de_la_reference {
    use super::*;

    fn livres() -> BTreeMap<String, Systeme> {
        BTreeMap::from([
            ("Genèse".to_string(), Systeme::Recu),
            ("Ésaïe".to_string(), Systeme::Recu),
            ("Bereshit".to_string(), Systeme::Ont),
            ("Sefar Gibbaraya".to_string(), Systeme::Ont),
            // Un nom numéroté, et le nom nu qu'il contient : la détection
            // doit prendre le premier tout entier, jamais le second seul.
            ("Rois".to_string(), Systeme::Recu),
            ("2 Rois".to_string(), Systeme::Recu),
        ])
    }

    #[test]
    fn le_nom_du_livre_decide_de_la_numerotation() {
        //
        // La décision de l'auteur du 10 septembre, faite code : le même
        // chiffre ne désigne pas la même chose selon le nom qui le précède.
        let l = livres();
        let recu = detecter_une_reference("*Genèse* 9:25", &l).expect("une référence");
        assert_eq!(recu.systeme, Systeme::Recu);
        assert_eq!((recu.chapitre, recu.verset), (9, Some(25)));

        let ont = detecter_une_reference("Bereshit 9:8", &l).expect("une référence");
        assert_eq!(ont.systeme, Systeme::Ont);
        assert_eq!((ont.chapitre, ont.verset), (9, Some(8)));
    }

    fn livres_numerotes() -> BTreeMap<String, Systeme> {
        BTreeMap::from([
            ("Rois".to_string(), Systeme::Recu),
            ("1 Rois".to_string(), Systeme::Recu),
            ("2 Rois".to_string(), Systeme::Recu),
            ("Genèse".to_string(), Systeme::Recu),
        ])
    }

    #[test]
    fn un_ordinal_ouvre_le_nom_du_livre() {
        let l = livres_numerotes();
        let droit = detecter_une_reference("2 Rois 3:4 et la suite", &l).expect("une référence");
        assert_eq!(droit.livre, "2 Rois");
        assert_eq!((droit.chapitre, droit.verset), (3, Some(4)));

        let italique = detecter_une_reference("*1 Rois* 22:34", &l).expect("une référence");
        assert_eq!(italique.livre, "1 Rois");
        assert_eq!((italique.chapitre, italique.verset), (22, Some(34)));
    }

    #[test]
    fn une_espace_insecable_ne_coupe_pas_la_reference() {
        let l = livres_numerotes();
        let insecable = detecter_une_reference("Genèse\u{00A0}9:25", &l).expect("une référence");
        assert_eq!(insecable.livre, "Genèse");
        assert_eq!((insecable.chapitre, insecable.verset), (9, Some(25)));

        let fine = detecter_une_reference("Genèse\u{202F}9:25", &l).expect("une référence");
        assert_eq!((fine.chapitre, fine.verset), (9, Some(25)));

        let ordinal =
            detecter_une_reference("1\u{00A0}Rois\u{00A0}22:34", &l).expect("une référence");
        assert_eq!(ordinal.livre, "1 Rois");
        assert_eq!((ordinal.chapitre, ordinal.verset), (22, Some(34)));
    }

    /// Les noms que le script de traduction écrit dans les fiches anglaises,
    /// espagnoles et allemandes : des mots de liaison en minuscules, et le
    /// point de l'ordinal allemand.
    #[test]
    fn les_noms_des_fiches_traduites_se_lisent_entiers() {
        let l: BTreeMap<String, Systeme> = crate::usfm::RECEIVED_BOOKS
            .iter()
            .flat_map(|b| b.names())
            .map(|n| (n.to_string(), Systeme::Recu))
            .collect();
        for (texte, livre, chapitre, verset) in [
            ("*Genesis* 12:3", "Genesis", 12, 3),
            ("*Acts of the Apostles* 18:2", "Acts of the Apostles", 18, 2),
            (
                "*Hechos de los Apóstoles* 18:2",
                "Hechos de los Apóstoles",
                18,
                2,
            ),
            ("*Actes des Apôtres* 18:2", "Actes des Apôtres", 18, 2),
            ("*Song of Songs* 2:1", "Song of Songs", 2, 1),
            ("*1. Könige* 22:34", "1. Könige", 22, 34),
        ] {
            let r = detecter_une_reference(texte, &l).expect(texte);
            assert_eq!(r.livre, livre);
            assert_eq!((r.chapitre, r.verset), (chapitre, Some(verset)));
            assert_eq!(r.largeur, texte.len(), "{texte}");
        }
        // Les mots de liaison n'ouvrent pas la porte à n'importe quoi : le
        // nom entier doit encore être dans la liste.
        assert!(detecter_une_reference("Book of the Dead 3:4", &l).is_none());
    }

    /// L'hébreu, le japonais et le chinois n'ont pas de capitale : le motif
    /// les lit par leur écriture. Les formes sont celles que le vault écrit
    /// sur `traductions-essai`, relevées le 24 décembre 2026.
    #[test]
    fn les_ecritures_sans_capitale_se_lisent_aussi() {
        let l = noms_recus();
        for (texte, livre, chapitre, verset) in [
            ("*שמואל א׳* 10:14", "שמואל א׳", 10, Some(14)),
            ("*שיר השירים* 2:16", "שיר השירים", 2, Some(16)),
            ("*サムエル記上* 10:14", "サムエル記上", 10, Some(14)),
            ("*雅歌* 2:16", "雅歌", 2, Some(16)),
            ("*撒母耳记上* 10:14", "撒母耳记上", 10, Some(14)),
            // Sans italique : le japonais écrit aussi « 創世記 21章 ».
            ("創世記 21", "創世記", 21, None),
        ] {
            let r = detecter_une_reference(texte, &l).expect(texte);
            assert_eq!(r.livre, livre);
            assert_eq!((r.chapitre, r.verset), (chapitre, verset));
            assert_eq!(r.largeur, texte.len(), "{texte}");
        }
        // La liste blanche reste juge : un mot hébreu ou japonais suivi d'un
        // nombre n'est pas un renvoi.
        assert!(detecter_une_reference("*דוד* 3:4", &l).is_none());
        assert!(detecter_une_reference("羊飼い 3:4", &l).is_none());
    }

    /// Chaque nom de la table doit passer le motif : un nom que le motif ne
    /// lit pas entier est une ligne morte, et rien d'autre ne le dirait.
    #[test]
    fn tout_nom_de_la_table_passe_le_motif() {
        let l = noms_recus();
        for nom in l.keys() {
            let texte = format!("*{nom}* 3:4");
            let r = detecter_une_reference(&texte, &l).unwrap_or_else(|| panic!("{nom}"));
            assert_eq!(r.livre, *nom);
        }
    }

    fn noms_recus() -> BTreeMap<String, Systeme> {
        crate::usfm::RECEIVED_BOOKS
            .iter()
            .flat_map(|b| b.names())
            .map(|n| (n.to_string(), Systeme::Recu))
            .collect()
    }

    #[test]
    fn un_ordinal_que_la_liste_ignore_ne_pose_rien() {
        assert!(detecter_une_reference("3 Genèse 1:1", &livres_numerotes()).is_none());
    }

    #[test]
    fn le_nom_numerote_n_est_plus_coupe_de_son_chiffre() {
        // Avant : la détection repartait à « Rois » et rendait « Rois 3:4 ».
        declarer_les_livres(livres());
        let noeuds = parse_inline("voir 2 Rois 3:4 ici");
        let livres_vus: Vec<String> = noeuds
            .iter()
            .filter_map(|n| match n {
                Inline::Reference { livre, .. } => Some(livre.clone()),
                _ => None,
            })
            .collect();
        assert_eq!(livres_vus, vec!["2 Rois".to_string()]);
    }

    #[test]
    fn la_reference_enjambe_la_fermeture_de_l_italique() {
        //
        // LE piège de l'étape. Dans `*Genèse* 4:25`, l'italique se ferme
        // AVANT les chiffres : le cas 5 de la grammaire produirait un `Em`
        // puis un texte nu, et la référence serait coupée en deux. La branche
        // doit donc passer avant lui, et consommer le syntagme entier.
        let r =
            detecter_une_reference("*Genèse* 4:25 — et Qayin", &livres()).expect("une référence");
        assert_eq!(r.texte, "*Genèse* 4:25");
        assert_eq!(r.largeur, "*Genèse* 4:25".len());
    }

    #[test]
    fn une_plage_et_un_chapitre_seul_se_lisent() {
        let l = livres();
        let plage = detecter_une_reference("*Genèse* 1:11-12", &l).expect("une plage");
        assert_eq!((plage.verset, plage.dernier), (Some(11), Some(12)));

        let seul = detecter_une_reference("*Genèse* 3", &l).expect("un chapitre");
        assert_eq!((seul.chapitre, seul.verset), (3, None));
    }

    #[test]
    fn un_titre_reforme_est_une_reference() {
        let l: BTreeMap<String, Systeme> = ["ʾIyyōv", "Divřé ha-Yāmīm", "Bə-řéʾshīth"]
            .into_iter()
            .map(|n| (n.to_string(), Systeme::Ont))
            .collect();
        for source in ["*ʾIyyōv* 14:14", "Divřé ha-Yāmīm 16:9", "*Bə-řéʾshīth* 9:8"] {
            assert!(detecter_une_reference(source, &l).is_some(), "{source}");
        }
    }

    #[test]
    fn un_nom_hors_liste_blanche_n_est_pas_une_reference() {
        //
        // La garde qui compte, et le vault l'a payée trois fois en un jour :
        // une passe par exclusion — « ce qui n'est pas du français » — a
        // failli convertir *Pharaon*, *Euphrate* et *orphelin*.
        //
        // `*Pharaon* 4:25` a exactement la forme d'une référence. Seule la
        // liste blanche l'en sépare.
        let l = livres();
        assert_eq!(detecter_une_reference("*Pharaon* 4:25", &l), None);
        assert_eq!(detecter_une_reference("*Euphrate* 2:14", &l), None);
        assert_eq!(detecter_une_reference("Memphis 1:1", &l), None);
    }

    #[test]
    fn un_nom_compose_se_lit_en_entier() {
        let r = detecter_une_reference("*Sefar Gibbaraya* 4:10", &livres()).expect("une référence");
        assert_eq!(r.livre, "Sefar Gibbaraya");
    }

    #[test]
    fn branchee_la_reference_sort_entiere_du_parseur() {
        //
        // Le seul test qui touche au registre global — il est posé une fois
        // pour tout le processus, donc un seul test peut le faire.
        //
        // Ce qu'il vérifie est le piège de l'étape : sans la branche 4c, le
        // cas de l'italique produirait `Em["Genèse"]` puis `Text[" 4:25"]`, et
        // la référence sortirait EN DEUX MORCEAUX.
        declarer_les_livres(livres());
        let noeuds = parse_inline("comme en *Genèse* 4:25 — et Qayin");
        let reference = noeuds.iter().find_map(|n| match n {
            Inline::Reference {
                v,
                livre,
                systeme,
                chapitre,
                portee,
                ..
            } => Some((
                v.clone(),
                livre.clone(),
                systeme.clone(),
                *chapitre,
                portee.clone(),
            )),
            _ => None,
        });
        assert_eq!(
            reference,
            Some((
                // Sans astérisques : `v` est affiché tel quel par les clients.
                "Genèse 4:25".to_string(),
                "Genèse".to_string(),
                "recu".to_string(),
                4,
                PorteeDeLaReference::Verset { n: 25 }
            ))
        );
        // Et rien n'a été mangé autour.
        let entier: String = plain_text(&noeuds, PlainOptions::default());
        assert!(entier.contains("comme en"), "« {entier} »");
        assert!(entier.contains("et Qayin"), "« {entier} »");

        // La ligne qui signe une citation : tiret, nom, insécable, chiffre.
        let signature = parse_inline("— Ésaïe\u{00A0}6:16");
        assert!(
            signature
                .iter()
                .any(|n| matches!(n, Inline::Reference { chapitre: 6, .. })),
            "{signature:?}"
        );
    }

    #[test]
    fn un_italique_depareille_n_est_pas_une_reference() {
        //
        // `*Genèse 4:25` sans fermeture est une emphase qui court. La prendre
        // mangerait le marqueur et déséquilibrerait la suite de la ligne —
        // c'est le défaut des « trois astérisques » du cas 3, une branche plus
        // haut, qui laissait une astérisque orpheline s'imprimer.
        let l = livres();
        assert_eq!(detecter_une_reference("*Genèse 4:25", &l), None);
        assert_eq!(detecter_une_reference("Genèse* 4:25", &l), None);
    }
}
