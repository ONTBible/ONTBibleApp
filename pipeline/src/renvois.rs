//! Les renvois d'un verset à un autre, rendus navigables.
//!
//! ## Le problème que ça résout, et il est propre à l'ONT
//!
//! Une glose écrit « déjà posé en *Bereshit* 1:4 ». Dans n'importe quelle
//! autre Bible, le lecteur ouvre le chapitre 1 et descend au verset 4. Ici il
//! ne le peut pas : les unités ONT ne coïncident pas avec les chapitres reçus,
//! et rien à l'écran ne dit laquelle contient 1:4.
//!
//! Le renvoi biblique est donc **la seule chose que le lecteur sait** et
//! **précisément ce qu'il ne peut pas suivre**. Le résoudre est le service que
//! seule la machine peut rendre : elle a la table des plages, lui non.
//!
//! ## Ce qu'on émet, et pourquoi ce n'est pas un nœud nouveau
//!
//! Un type de nœud inédit imposerait une montée du schéma du corpus : les
//! liseuses **lèvent** sur un tag inconnu, et toutes les versions installées
//! cesseraient de lire. On réemploie donc `Inline::Link`, que les trois
//! liseuses rendent déjà, avec une adresse **absolue** vers `ontbible.com`.
//!
//! La dégradation est alors douce dans les deux sens : une app ancienne ouvre
//! le site — ce qui marche —, une app à jour reconnaît son propre domaine et
//! navigue au-dedans.

use std::collections::{BTreeMap, BTreeSet, HashMap};

use regex::Regex;
use std::sync::LazyLock;

use crate::schema::{Block, Chapter, CibleDeLaReference, Inline, PorteeDeLaReference, Reunion};

/// Où mène un renvoi résolu.
pub struct Cible {
    pub livre: String,
    pub unite: String,
    /// Le verset **interne** visé, quand on peut l'établir sans supposer.
    ///
    /// La numérotation ONT repart de 1 à chaque unité (§2.2) : le verset
    /// biblique 9:5 est le cinquième de l'unité qui couvre 9:1-17, mais le
    /// troisième de celle qui couvre 9:18-29 ne s'appelle pas 20.
    ///
    /// **Nul dès que le compte ne confirme pas le calcul.** Voir `interne`.
    pub verset: Option<u32>,
}

/// La plage biblique que recouvre une unité.
///
/// Les bornes sont des couples `(chapitre, verset)`. Un renvoi tombe dedans
/// quand il est entre les deux, au sens de l'ordre lexicographique — ce qui
/// est exactement la façon dont on lit une Bible.
#[derive(Debug, Clone, Copy)]
struct Plage {
    debut: (u32, u32),
    fin: (u32, u32),
}

/// Lit une plage telle que le vault l'écrit.
///
/// Quatre formes, toutes présentes dans le corpus :
///
/// ```text
///     1:1 — 2:3     d'un chapitre à un autre
///     2:4-25        des versets d'un seul chapitre
///     3             un chapitre entier
///     7-8           deux chapitres entiers
/// ```
///
/// Le tiret varie — cadratin, demi-cadratin, trait d'union — parce qu'un
/// texte composé n'emploie pas le même partout. On les accepte tous plutôt que
/// d'imposer une graphie au traducteur.
fn lire_plage(source: &str) -> Option<Plage> {
    let normalise = source.replace(['—', '–'], "-");
    let (gauche, droite) = match normalise.split_once('-') {
        Some((g, d)) => (g.trim(), d.trim()),
        None => (normalise.trim(), normalise.trim()),
    };

    // À gauche : « 1:1 » est un couple, « 3 » est un chapitre entier — il
    // commence donc à son premier verset.
    let debut = match couple(gauche) {
        Some(c) => c,
        None => (gauche.parse().ok()?, 1),
    };

    // À droite, trois cas. « 2:3 » est un couple. « 25 » après un couple est
    // un **verset** du même chapitre — c'est la forme « 2:4-25 ». « 8 » après
    // un chapitre nu est un **chapitre**, qui court jusqu'à sa fin.
    let fin = match couple(droite) {
        Some(c) => c,
        None => {
            let n: u32 = droite.parse().ok()?;
            if gauche.contains(':') {
                (debut.0, n)
            } else {
                (n, u32::MAX)
            }
        }
    };
    Some(Plage { debut, fin })
}

/// « 1:4 » → `(1, 4)`. Un nombre seul n'est pas un couple.
fn couple(s: &str) -> Option<(u32, u32)> {
    let (c, v) = s.split_once(':')?;
    Some((c.trim().parse().ok()?, v.trim().parse().ok()?))
}

/// La table qui résout un renvoi vers l'unité qui le contient.
pub struct Index {
    /// Nom de livre affiché → identifiant du livre.
    livres: HashMap<String, String>,
    /// Identifiant du livre → ses unités, avec leur plage et leur nombre de
    /// versets **bibliques** — ceux que l'unité porte, plus ceux que ses
    /// réunions absorbent. Le compte sert à **vérifier** le calcul de l'indice
    /// interne.
    plages: HashMap<String, Vec<(String, Plage, u32)>>,
    /// Identifiant d'unité → ses réunions (`%% réunis : 2:11-12 %%`), là où
    /// elle en déclare. Voir `interne_reunie`.
    reunions: HashMap<String, Vec<Reunion>>,
    /// Identifiant du livre → ses unités **par numéro**, avec les versets
    /// qu'elles portent — pour les livres dont aucune unité n'a de plage reçue.
    ///
    /// Une restitution n'a pas de chapitres reçus : sa seule numérotation est
    /// celle de ses unités, et c'est elle qu'écrivent les textes qui la citent
    /// — « Livre 10:17 » y désigne l'unité 10, verset 17. Sans cette table,
    /// `resoudre` cherchait une plage qui n'existe pas, et tout renvoi vers une
    /// restitution restait du texte. Mesuré le 10 décembre 2026 : neuf renvois
    /// de l'atelier, écrits « restitution ONT », que personne ne pouvait suivre.
    unit_numbered: HashMap<String, BTreeMap<u32, (String, BTreeSet<u32>)>>,
}

impl Index {
    /// Construit la table depuis le corpus déjà assemblé.
    pub fn nouveau(corpora: &[crate::schema::Corpus]) -> Self {
        let mut livres = HashMap::new();
        let mut plages: HashMap<String, Vec<(String, Plage, u32)>> = HashMap::new();
        let mut reunions: HashMap<String, Vec<Reunion>> = HashMap::new();
        let mut unit_numbered = HashMap::new();

        for corpus in corpora {
            for mode in &corpus.modes {
                for livre in &mode.books {
                    // **Un livre entre ici deux fois, et le second nom
                    // l'emporte.**
                    //
                    // C'est la même double indexation que `build::declarer_les_livres`,
                    // sur les mêmes données — et là-bas elle porte sa raison :
                    // quatre livres du corpus, `Amos`, `Ruth`, `Esther` et
                    // `Daniel`, s'écrivent pareil dans les deux langues, et le
                    // français posé en second gagne. « Le jour où l'un d'eux
                    // sera traduit, il lui faudra une marque. »
                    //
                    // Ici, rien ne le disait. Mesuré le 16 septembre 2026 :
                    // **aucune collision** parmi les cinq livres écrits — le
                    // piège est intact, pas armé. Ce commentaire est donc tout
                    // ce qu'il y a à faire : la prochaine lecture de ce module
                    // n'aura pas à redécouvrir ce que le module voisin sait
                    // déjà.
                    livres.insert(normalize_name(&livre.title), livre.id.clone());
                    // Le pont français aussi : une glose peut écrire
                    // « Genèse 1:4 » comme « Bereshit 1:4 ».
                    if !livre.french.is_empty() {
                        livres.insert(normalize_name(&livre.french), livre.id.clone());
                    }
                    let unites: Vec<(String, Plage, u32)> = livre
                        .chapters
                        .iter()
                        .filter_map(|u| {
                            let r = u.subtitle.as_ref()?.reference.as_ref()?;
                            let versets = u
                                .blocks
                                .iter()
                                .map(|b| match b {
                                    Block::Verses { verses } => verses.len() as u32,
                                    _ => 0,
                                })
                                .sum::<u32>();
                            if !u.reunions.is_empty() {
                                reunions.insert(u.id.clone(), u.reunions.clone());
                            }
                            Some((
                                u.id.clone(),
                                lire_plage(r)?,
                                versets + absorbes(&u.reunions),
                            ))
                        })
                        .collect();
                    let no_received_numbering = livre.chapters.iter().all(|u| {
                        u.subtitle
                            .as_ref()
                            .and_then(|s| s.reference.as_ref())
                            .is_none()
                    });
                    if no_received_numbering && !livre.chapters.is_empty() {
                        unit_numbered.insert(
                            livre.id.clone(),
                            livre
                                .chapters
                                .iter()
                                .map(|u| (u.n, (u.id.clone(), verse_numbers(u))))
                                .collect::<BTreeMap<_, _>>(),
                        );
                    }
                    plages.insert(livre.id.clone(), unites);
                }
            }
        }
        Self {
            livres,
            plages,
            reunions,
            unit_numbered,
        }
    }

    /// L'identifiant du livre que ce nom désigne — nom ONT, nom français, ou
    /// nom reçu dans la langue d'une fiche traduite (« Genesis »).
    ///
    /// Le corpus d'abord : le §2.6 du vault a le dernier mot sur les noms des
    /// livres qu'il porte. La table du pipeline ne répond qu'à défaut.
    fn livre(&self, nom: &str) -> Option<&str> {
        let nom = normalize_name(nom);
        self.livres
            .get(&nom)
            .map(String::as_str)
            .or_else(|| crate::usfm::book_id_for_received_name(&nom))
    }

    /// Vrai quand le corpus porte cette unité.
    ///
    /// Sert au système **ONT**, où le numéro écrit *est* celui de l'unité :
    /// il n'y a rien à chercher dans les plages, seulement à vérifier que
    /// l'unité existe. Sans cette vérification, « *Yovelim* 11 » rendrait
    /// `yovelim-11` — un identifiant bien formé vers un livre que personne
    /// n'a traduit.
    fn porte_l_unite(&self, livre: &str, unite: &str) -> bool {
        self.plages
            .get(livre)
            .is_some_and(|u| u.iter().any(|(id, _, _)| id == unite))
            || self
                .unit_numbered
                .get(livre)
                .is_some_and(|u| u.values().any(|(id, _)| id == unite))
    }

    /// L'unité qui contient ce renvoi, s'il en existe une.
    fn resoudre(&self, livre: &str, chapitre: u32, verset: Option<u32>) -> Option<Cible> {
        let id = self.livre(livre)?;
        if let Some(unites) = self.unit_numbered.get(id) {
            return in_unit_numbering(id, unites, chapitre, verset);
        }
        let v = verset.unwrap_or(1);
        let point = (chapitre, v);
        let (unite, plage, compte) = self
            .plages
            .get(id)?
            .iter()
            .find(|(_, p, _)| point >= p.debut && point <= p.fin)?;
        Some(Cible {
            livre: id.to_string(),
            unite: unite.clone(),
            verset: verset.and_then(|v| {
                let reunions = self.reunions.get(unite).map_or(&[][..], Vec::as_slice);
                interne_reunie(plage, *compte, reunions, chapitre, v)
            }),
        })
    }
}

/// Un renvoi vers un livre qui n'a que la numérotation de ses unités.
///
/// **Rien à traduire, tout à vérifier.** Le verset est déjà interne, mais rien
/// ne garantit que le texte qui cite emploie cette numérotation-là : un verset
/// que l'unité ne porte pas la dément. On ne pose alors **aucun** lien — pas
/// même vers l'unité, que plus rien ne confirme. C'est la différence avec une
/// plage reçue, où l'unité reste sûre quand seul l'indice interne vacille.
fn in_unit_numbering(
    livre: &str,
    unites: &BTreeMap<u32, (String, BTreeSet<u32>)>,
    chapitre: u32,
    verset: Option<u32>,
) -> Option<Cible> {
    let (unite, versets) = unites.get(&chapitre)?;
    if verset.is_some_and(|v| !versets.contains(&v)) {
        return None;
    }
    Some(Cible {
        livre: livre.to_string(),
        unite: unite.clone(),
        verset,
    })
}

/// Les numéros de verset qu'une unité porte — ceux que la liseuse ancre.
fn verse_numbers(unite: &Chapter) -> BTreeSet<u32> {
    unite
        .blocks
        .iter()
        .flat_map(|b| match b {
            Block::Verses { verses } => verses.iter().map(|v| v.n).collect(),
            _ => Vec::new(),
        })
        .collect()
}

/// Un nom de livre ramené à une seule graphie d'espace.
///
/// Le texte composé met une espace insécable entre « 1 » et « Rois » ; la
/// table, elle, est écrite à la main. Sans cette normalisation, « 1 Rois »
/// écrit des deux façons ferait deux clés, et l'une ne trouverait rien.
fn normalize_name(nom: &str) -> String {
    nom.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Un renvoi dans du texte courant — « Bereshit 1:4 », « Yeshayahu 11 ».
///
/// Le nom de livre doit commencer par une capitale et peut porter des
/// apostrophes ou des traits d'union — *Ya'aqov*, *Shir Hashirim*,
/// *Bereshit ha-Yohanan*. Le verset est facultatif : un renvoi à un chapitre
/// entier mène à l'unité qui l'ouvre.
///
/// Un chiffre peut ouvrir le nom — *1 Rois*, *2 Hénoch* — et il en fait
/// partie : « 2 Hénoch » est un autre livre que « Hénoch », jamais sa
/// variante. Sans lui, le motif ne voyait que « Rois » ou « Hénoch », et un
/// livre numéroté ne pouvait être lié par personne.
static RENVOI: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\b((?:[1-3]\s+)?[A-ZÉÈ][\p{L}'’-]*(?:\s+[a-z]{2,3}-[\p{L}'’-]+|\s+[A-ZÉÈ][\p{L}'’-]*)?)\s+(\d{1,3})(?::(\d{1,3}))?\b")
        .expect("le motif des renvois")
});

/// **Donne sa destination à chaque `Reference` d'un arbre de blocs.**
///
/// ## Pourquoi une seconde passe, à côté de `lier`
///
/// `lier` découpe du **texte nu** et le remplace par un lien absolu. Il ne
/// voit plus rien à découper depuis que `parse_inline` reconnaît la référence
/// à la lecture : le nœud existe déjà quand `lier` passe, et un nœud n'est pas
/// du texte.
///
/// Mesuré le 11 septembre 2026, et c'est ce qui a motivé cette fonction : sur
/// la branche qui introduit `Reference`, le corpus portait **915 références et
/// 0 renvoi résolu**, là où `dev` en résolvait 221. La détection avait
/// quadruplé et la navigation était tombée à zéro — un instrument plus exact
/// qui répond à une autre question que celle qu'on pose.
///
/// ## Les deux systèmes ne se résolvent pas pareil
///
/// - **`recu`** — « Genèse 7:11 » nomme un chapitre et un verset du texte
///   reçu. Il faut la table des plages pour savoir quelle unité les couvre, et
///   traduire le verset dans la numérotation de cette unité. C'est exactement
///   ce que `resoudre` fait déjà pour les renvois de texte nu.
/// - **`ont`** — « *Bereshit* 17 » nomme **l'unité elle-même**. Il n'y a rien
///   à chercher : l'identifiant se compose, et la seule question est de savoir
///   si le corpus le porte. Le passer par `resoudre` serait une faute discrète
///   — le numéro y serait lu comme un chapitre reçu, ce qui tombe juste pour
///   Bereshit à partir de la troisième unité et faux partout ailleurs.
pub fn resoudre_l_unite(unite: &mut Chapter, index: &Index) {
    // **Les trois endroits où une unité porte des nœuds**, et non le seul
    // qu'on regarde spontanément.
    //
    // `blocks` est le corps, et c'est tout ce que `lier` visite. Or 47 des
    // références de Bereshit vivent dans les **notes de pied** et 19 dans les
    // **nœuds de titre** — deux conteneurs qu'aucune passe n'avait jamais
    // ouverts. Ils ne se voient pas parce qu'une référence non résolue
    // ressemble exactement à du texte.
    resoudre_inline(&mut unite.title_nodes, index);
    resoudre_les_references(&mut unite.blocks, index);
    if let Some(footer) = &mut unite.footer {
        resoudre_les_references(&mut footer.notes, index);
    }
}

pub fn resoudre_les_references(blocs: &mut [Block], index: &Index) {
    for bloc in blocs.iter_mut() {
        // **Exhaustif, sans `_`.** `lier` s'arrête aux quatre blocs de prose
        // et laisse les listes et les tableaux, et c'est resté invisible parce
        // qu'un renvoi non lié ressemble à du texte. Relevé le 11 septembre
        // 2026 : 129 des 342 références sans destination vivaient là, dont des
        // renvois vers Bereshit 1, qui existe depuis le premier jour.
        //
        // Le jour où un bloc s'ajoute, ce `match` cesse de compiler au lieu de
        // l'oublier en silence.
        match bloc {
            Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
                resoudre_inline(nodes, index)
            }
            Block::Verses { verses } => {
                for v in verses {
                    resoudre_inline(&mut v.nodes, index);
                }
            }
            Block::List { items, .. } => {
                for item in items {
                    resoudre_inline(item, index);
                }
            }
            Block::Table { headers, rows } => {
                for cellule in headers {
                    resoudre_inline(cellule, index);
                }
                for ligne in rows {
                    for cellule in ligne {
                        resoudre_inline(cellule, index);
                    }
                }
            }
            Block::Rule => {}
        }
    }
}

fn resoudre_inline(noeuds: &mut [Inline], index: &Index) {
    for noeud in noeuds {
        // Exhaustif ici aussi, et pour la même raison : une variante à enfants
        // qui s'ajoute doit rougir, pas se taire.
        match noeud {
            Inline::Reference {
                livre,
                systeme,
                chapitre,
                portee,
                cible,
                usfm,
                ..
            } => {
                *cible = viser(index, livre, systeme, *chapitre, portee);
                // Le numéro ONT n'a pas de correspondant reçu : seul un
                // renvoi `recu` peut viser un livre d'une autre Bible.
                // Le nom écrit d'abord : « 2 Rois » porte le numéro que
                // l'identifiant (`melakhim`) a perdu.
                *usfm = (systeme == "recu")
                    .then(|| {
                        crate::usfm::usfm_code_for_received_name(livre)
                            .or_else(|| index.livre(livre).and_then(crate::usfm::usfm_code))
                    })
                    .flatten()
                    .map(str::to_string);
            }
            Inline::Gloss { children }
            | Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Link { children, .. } => resoudre_inline(children, index),
            Inline::Translit { trailing, .. } => {
                if let Some(trailing) = trailing {
                    resoudre_inline(trailing, index);
                }
            }
            Inline::Text { .. }
            | Inline::Term { .. }
            | Inline::Shem { .. }
            | Inline::Renvoi { .. }
            | Inline::Heb { .. }
            | Inline::Break => {}
        }
    }
}

/// Ce que cette référence ouvre, ou rien.
fn viser(
    index: &Index,
    livre: &str,
    systeme: &str,
    chapitre: u32,
    portee: &PorteeDeLaReference,
) -> Option<CibleDeLaReference> {
    let id = index.livre(livre)?;

    // Le verset **écrit**, quelle que soit la portée. Une plage vise son
    // ouverture : « 11:26-32 » amène à 26, comme un renvoi ordinaire.
    let verset = match portee {
        PorteeDeLaReference::Chapitre => None,
        PorteeDeLaReference::Verset { n } => Some(*n),
        PorteeDeLaReference::Plage { premier, .. } => Some(*premier),
    };

    if systeme == "ont" {
        let unite = format!("{id}-{chapitre}");
        if !index.porte_l_unite(id, &unite) {
            return None;
        }
        // Le verset est **déjà** dans la numérotation de l'unité — le système
        // ONT ne connaît pas d'autre compte. Rien à traduire.
        return Some(CibleDeLaReference {
            livre: id.to_string(),
            unite,
            verset,
        });
    }

    let vise = index.resoudre(livre, chapitre, verset)?;
    Some(CibleDeLaReference {
        livre: vise.livre,
        unite: vise.unite,
        verset: vise.verset,
    })
}

/// Rend navigables les renvois d'un arbre de blocs.
pub fn lier(blocs: &mut Vec<Block>, index: &Index, origine: &str) {
    for bloc in blocs {
        match bloc {
            Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
                *nodes = lier_inline(std::mem::take(nodes), index, origine);
            }
            Block::Verses { verses } => {
                for v in verses {
                    v.nodes = lier_inline(std::mem::take(&mut v.nodes), index, origine);
                }
            }
            _ => {}
        }
    }
}

/// Découpe les nœuds de texte autour des renvois reconnus.
///
/// **On ne touche qu'au texte nu.** Un renvoi déjà dans un lien resterait
/// imbriqué, et un intraduisible n'est pas un renvoi. La récursion descend
/// donc dans les enfants, mais ne transforme que `Text`.
fn lier_inline(noeuds: Vec<Inline>, index: &Index, origine: &str) -> Vec<Inline> {
    let mut sortie = Vec::new();
    for noeud in noeuds {
        match noeud {
            Inline::Text { v } => decouper(&v, index, origine, &mut sortie),
            Inline::Gloss { children } => sortie.push(Inline::Gloss {
                children: lier_inline(children, index, origine),
            }),
            Inline::Em { children } => sortie.push(Inline::Em {
                children: lier_inline(children, index, origine),
            }),
            Inline::Accentuation { children } => sortie.push(Inline::Accentuation {
                children: lier_inline(children, index, origine),
            }),
            autre => sortie.push(autre),
        }
    }
    sortie
}

/// Le domaine du site, en dur et absolu.
///
/// Absolu pour que les liseuses installées, qui ne savent pas intercepter,
/// ouvrent quand même quelque chose d'utile. Une app à jour reconnaît son
/// propre domaine et navigue au-dedans.
const SITE: &str = "https://ontbible.com";

/// Remplace chaque renvoi résolu de ce texte par un lien.
///
/// ## Un échec ne consomme que son premier mot
///
/// Le motif prend jusqu'à deux mots capitalisés, pour *Shir Hashirim*. En
/// début de phrase, il prend donc aussi le mot qui précède le livre :
/// « En Genèse 2:7 » se lisait comme un livre nommé « En Genèse », que la
/// table ignore — et l'itération reprenait **après** le renvoi entier, sans
/// jamais essayer « Genèse 2:7 ». Mesuré le 10 décembre 2026 dans l'atelier.
///
/// Après un échec, on reprend donc un caractère plus loin : le motif exige
/// une frontière de mot suivie d'une capitale, et retombe sur le mot suivant.
///
/// **Sauf derrière un chiffre.** « 2 Hénoch » qui échoue ne doit jamais
/// retomber sur « Hénoch » — voir `RENVOI` : on saute alors le nom entier.
fn decouper(texte: &str, index: &Index, origine: &str, sortie: &mut Vec<Inline>) {
    let mut curseur = 0usize;
    let mut search_from = 0usize;
    while let Some(m) = RENVOI.captures_at(texte, search_from) {
        let entier = m.get(0).expect("le groupe entier");
        let nom = m.get(1).expect("le livre");
        search_from = if nom.as_str().starts_with(|c: char| c.is_ascii_digit()) {
            nom.end()
        } else {
            entier.start()
                + texte[entier.start()..]
                    .chars()
                    .next()
                    .map_or(1, char::len_utf8)
        };
        let livre = nom.as_str().trim();
        let chapitre: u32 = match m.get(2).expect("le chapitre").as_str().parse() {
            Ok(n) => n,
            Err(_) => continue,
        };
        let verset = m.get(3).and_then(|g| g.as_str().parse().ok());

        let Some(cible) = index.resoudre(livre, chapitre, verset) else {
            continue;
        };
        // **Un renvoi vers l'unité qu'on lit déjà n'est pas un renvoi.**
        // Le rendre cliquable proposerait au lecteur d'aller là où il est.
        if cible.unite == origine {
            continue;
        }

        if entier.start() > curseur {
            sortie.push(Inline::Text {
                v: texte[curseur..entier.start()].to_string(),
            });
        }
        sortie.push(Inline::Link {
            children: vec![Inline::Text {
                v: entier.as_str().to_string(),
            }],
            // `?v=` désigne le verset et `#v` l'ancre : le premier le met en
            // évidence, le second y fait défiler. Les deux existaient déjà
            // sur le site ; il n'y avait que personne pour les viser.
            href: match cible.verset {
                Some(v) => format!("{SITE}/fr/lire/{}/{}?v={v}#v{v}", cible.livre, cible.unite),
                None => format!("{SITE}/fr/lire/{}/{}", cible.livre, cible.unite),
            },
        });
        curseur = entier.end();
        search_from = entier.end();
    }
    if curseur < texte.len() {
        sortie.push(Inline::Text {
            v: texte[curseur..].to_string(),
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    // Ici plutôt qu'en tête de module : ces trois-là ne servent qu'à monter un
    // `Chapter` d'essai. Importés à la racine, ils faisaient rougir
    // `clippy --all-targets -- -D warnings` — la CI compile la bibliothèque
    // **sans** `cfg(test)`, et n'y voyait que des imports morts.
    use crate::schema::{ChapterKind, Footer, Status};

    #[test]
    fn une_plage_se_lit_sous_ses_quatre_formes() {
        assert_eq!(lire_plage("1:1 — 2:3").unwrap().debut, (1, 1));
        assert_eq!(lire_plage("1:1 — 2:3").unwrap().fin, (2, 3));
        assert_eq!(lire_plage("2:4-25").unwrap().debut, (2, 4));
        assert_eq!(lire_plage("2:4-25").unwrap().fin, (2, 25));
        assert_eq!(lire_plage("3").unwrap().debut, (3, 1));
        assert_eq!(lire_plage("3").unwrap().fin, (3, u32::MAX));
        assert_eq!(lire_plage("7-8").unwrap().debut, (7, 1));
        assert_eq!(lire_plage("7-8").unwrap().fin, (8, u32::MAX));
    }

    /// Le cas qui justifie tout le module : *Bereshit* 9:5 n'est pas dans
    /// l'unité 9 mais dans la 8, qui couvre 9:1-17. Aucun lecteur ne peut le
    /// deviner, et c'est pour ça que le renvoi doit être résolu par la machine.
    #[test]
    fn un_renvoi_tombe_dans_l_unite_qui_le_contient() {
        let plages = vec![
            ("bereshit-8".to_string(), lire_plage("9:1-17").unwrap(), 17),
            ("bereshit-9".to_string(), lire_plage("9:18-29").unwrap(), 12),
        ];
        let index = Index {
            livres: HashMap::from([("Bereshit".into(), "bereshit".into())]),
            reunions: HashMap::new(),
            plages: HashMap::from([("bereshit".to_string(), plages)]),
            unit_numbered: HashMap::new(),
        };
        assert_eq!(
            index.resoudre("Bereshit", 9, Some(5)).unwrap().unite,
            "bereshit-8"
        );
        assert_eq!(
            index.resoudre("Bereshit", 9, Some(20)).unwrap().unite,
            "bereshit-9"
        );
    }

    fn index_d_essai() -> Index {
        Index {
            livres: HashMap::from([
                ("Bereshit".into(), "bereshit".into()),
                ("Genèse".into(), "bereshit".into()),
            ]),
            reunions: HashMap::new(),
            plages: HashMap::from([(
                "bereshit".to_string(),
                vec![
                    (
                        "bereshit-1".to_string(),
                        lire_plage("1:1 — 2:3").unwrap(),
                        34,
                    ),
                    ("bereshit-2".to_string(), lire_plage("2:4-25").unwrap(), 22),
                ],
            )]),
            unit_numbered: HashMap::new(),
        }
    }

    fn reference(livre: &str, systeme: &str, chapitre: u32, portee: PorteeDeLaReference) -> Inline {
        Inline::Reference {
            v: format!("{livre} {chapitre}"),
            livre: livre.to_string(),
            systeme: systeme.to_string(),
            chapitre,
            portee,
            cible: None,
            usfm: None,
        }
    }

    // ── Le code USFM, pour ouvrir un renvoi dans une Bible externe ─────────

    /// Un index qui ne connaît que des noms, sans aucune unité : c'est le cas
    /// de l'immense majorité des renvois, vers un livre pas encore traduit.
    fn index_des_noms() -> Index {
        let noms = [
            ("Psaumes", "tehilim"),
            ("Tehilim", "tehilim"),
            ("Jubilés", "yovelim"),
            ("Rois", "melakhim"),
        ];
        Index {
            livres: noms
                .iter()
                .map(|(nom, id)| (normalize_name(nom), id.to_string()))
                .collect(),
            reunions: HashMap::new(),
            plages: HashMap::new(),
            unit_numbered: HashMap::new(),
        }
    }

    fn usfm_de(livre: &str, systeme: &str) -> Option<String> {
        let mut blocs = vec![Block::Para {
            nodes: vec![reference(
                livre,
                systeme,
                16,
                PorteeDeLaReference::Verset { n: 7 },
            )],
        }];
        resoudre_les_references(&mut blocs, &index_des_noms());
        match &blocs[0] {
            Block::Para { nodes } => match &nodes[0] {
                Inline::Reference { usfm, .. } => usfm.clone(),
                _ => panic!("pas une référence"),
            },
            _ => panic!("pas un paragraphe"),
        }
    }

    #[test]
    fn un_renvoi_recu_porte_le_code_usfm_meme_sans_cible() {
        // « Psaumes 16:7 » : le corpus ne porte pas le passage — aucune
        // cible —, mais une Bible externe sait l'ouvrir.
        assert_eq!(usfm_de("Psaumes", "recu").as_deref(), Some("PSA"));
    }

    /// La forme exacte que lisent l'iOS et Android : `usfm` en dernier champ,
    /// absent quand il ne vaut rien — jamais `null`.
    #[test]
    fn le_json_d_un_renvoi_porte_usfm_ou_rien() {
        let mut blocs = vec![Block::Para {
            nodes: vec![
                reference("Psaumes", "recu", 16, PorteeDeLaReference::Verset { n: 7 }),
                reference("Jubilés", "recu", 16, PorteeDeLaReference::Verset { n: 7 }),
            ],
        }];
        resoudre_les_references(&mut blocs, &index_des_noms());
        let Block::Para { nodes } = &blocs[0] else {
            panic!("pas un paragraphe")
        };
        let psaumes = serde_json::to_string(&nodes[0]).expect("sérialisable");
        assert_eq!(
            psaumes,
            r#"{"t":"reference","v":"Psaumes 16","livre":"Psaumes","systeme":"recu","chapitre":16,"portee":{"t":"verset","n":7},"usfm":"PSA"}"#
        );
        let jubiles = serde_json::to_string(&nodes[1]).expect("sérialisable");
        assert!(
            !jubiles.contains("usfm"),
            "un champ vide ne s'écrit pas : {jubiles}"
        );
    }

    /// **Une fiche traduite écrit le nom du livre dans sa langue.** Le corpus,
    /// lui, ne connaît que « Genèse » et « Bereshit » : « Genesis » doit
    /// quand même porter son code et ouvrir l'unité qui couvre le passage.
    #[test]
    fn un_renvoi_ecrit_dans_la_langue_de_la_fiche_se_resout() {
        let parsed = crate::inline::detecter_une_reference(
            "*Genesis* 1:3",
            &BTreeMap::from([("Genesis".to_string(), crate::inline::Systeme::Recu)]),
        )
        .expect("une référence");
        let mut blocs = vec![Block::Para {
            nodes: vec![reference(
                &parsed.livre,
                "recu",
                parsed.chapitre,
                PorteeDeLaReference::Verset { n: 3 },
            )],
        }];
        resoudre_les_references(&mut blocs, &index_d_essai());
        let Block::Para { nodes } = &blocs[0] else {
            panic!("pas un paragraphe")
        };
        let Inline::Reference { usfm, cible, .. } = &nodes[0] else {
            panic!("pas une référence")
        };
        assert_eq!(usfm.as_deref(), Some("GEN"));
        let cible = cible.as_ref().expect("Genesis 1:3 est dans le corpus");
        assert_eq!(
            (cible.livre.as_str(), cible.unite.as_str()),
            ("bereshit", "bereshit-1")
        );
        // Et hors du corpus, le code seul : « Acts of the Apostles 18:2 ».
        assert_eq!(
            usfm_de("Acts of the Apostles", "recu").as_deref(),
            Some("ACT")
        );
        assert_eq!(usfm_de("Génesis", "recu").as_deref(), Some("GEN"));
        assert_eq!(usfm_de("1 Kings", "recu").as_deref(), Some("1KI"));
    }

    #[test]
    fn un_livre_hors_canon_ne_porte_pas_de_code() {
        assert_eq!(usfm_de("Jubilés", "recu"), None);
    }

    #[test]
    fn un_nom_numerote_porte_le_code_de_sa_partie() {
        // L'index ne connaît pas « 2 Rois » : le code vient du nom seul.
        assert_eq!(usfm_de("2 Rois", "recu").as_deref(), Some("2KI"));
        assert_eq!(usfm_de("Néhémie", "recu").as_deref(), Some("NEH"));
    }

    #[test]
    fn un_livre_que_l_ont_reunit_ne_porte_pas_de_code() {
        // « Rois » couvre 1 et 2 Rois : deviner l'un enverrait au mauvais
        // livre une fois sur deux.
        assert_eq!(usfm_de("Rois", "recu"), None);
    }

    #[test]
    fn un_renvoi_ont_ne_porte_pas_de_code() {
        // « Tehilim 16 » suit la numérotation de l'ONT, que les autres Bibles
        // ne connaissent pas.
        assert_eq!(usfm_de("Tehilim", "ont"), None);
    }

    fn cible(noeud: &Inline) -> Option<CibleDeLaReference> {
        match noeud {
            Inline::Reference { cible, .. } => cible.clone(),
            _ => panic!("pas une référence"),
        }
    }

    /// **Le défaut du 11 septembre 2026, retourné en contrôle.**
    ///
    /// Les notes de pied et les nœuds de titre portaient 66 références que
    /// personne ne résolvait, parce que la passe ne visitait que `blocks`. Ce
    /// test rougit contre le code d'avant : il place la même référence dans
    /// les trois conteneurs et exige les trois.
    #[test]
    fn les_trois_conteneurs_d_une_unite_sont_visites() {
        let index = index_d_essai();
        let mut unite = Chapter {
            id: "bereshit-1".into(),
            book_id: "bereshit".into(),
            kind: ChapterKind::Chapter,
            n: 1,
            title: "Bereshit 1".into(),
            title_nodes: vec![reference(
                "Genèse",
                "recu",
                1,
                PorteeDeLaReference::Verset { n: 4 },
            )],
            subtitle: None,
            status: Status::Locked,
            blocks: vec![Block::Para {
                nodes: vec![reference(
                    "Genèse",
                    "recu",
                    1,
                    PorteeDeLaReference::Verset { n: 4 },
                )],
            }],
            footer: Some(Footer {
                version: None,
                locked: true,
                notes: vec![Block::List {
                    ordered: false,
                    items: vec![vec![reference(
                        "Genèse",
                        "recu",
                        1,
                        PorteeDeLaReference::Verset { n: 4 },
                    )]],
                }],
            }),
            verse_count: 34,
            lemmas: vec![],
            source: String::new(),
            reunions: Vec::new(),
        };

        resoudre_l_unite(&mut unite, &index);

        let titre = cible(&unite.title_nodes[0]);
        assert_eq!(
            titre.as_ref().map(|c| c.unite.as_str()),
            Some("bereshit-1"),
            "le titre"
        );

        let Block::Para { nodes } = &unite.blocks[0] else {
            panic!("pas un para")
        };
        assert_eq!(
            cible(&nodes[0]).map(|c| c.unite),
            Some("bereshit-1".into()),
            "le corps"
        );

        let Some(Block::List { items, .. }) = unite.footer.as_ref().map(|f| &f.notes[0]) else {
            panic!("pas une liste")
        };
        assert_eq!(
            cible(&items[0][0]).map(|c| c.unite),
            Some("bereshit-1".into()),
            "la note"
        );
    }

    /// **Le système ONT ne se résout pas par les plages, et le confondre est
    /// une faute discrète.**
    ///
    /// « *Bereshit* 2 » en système ONT nomme l'unité 2. Passé par `resoudre`,
    /// le 2 serait lu comme un chapitre reçu et tomberait dans `bereshit-1`,
    /// qui couvre 1:1 — 2:3. Juste par accident pour les unités tardives,
    /// faux ici.
    #[test]
    fn une_reference_ont_nomme_l_unite_pas_le_chapitre_recu() {
        let index = index_d_essai();
        let ont = viser(&index, "Bereshit", "ont", 2, &PorteeDeLaReference::Chapitre);
        assert_eq!(ont.map(|c| c.unite), Some("bereshit-2".into()));

        let recu = viser(&index, "Genèse", "recu", 2, &PorteeDeLaReference::Chapitre);
        assert_eq!(recu.map(|c| c.unite), Some("bereshit-1".into()));
    }

    /// Un livre non traduit rend `None`, et non un identifiant bien formé.
    #[test]
    fn un_livre_absent_du_corpus_ne_vise_rien() {
        let index = index_d_essai();
        assert!(viser(&index, "Ésaïe", "recu", 40, &PorteeDeLaReference::Chapitre).is_none());
        // Bien formé, mais l'unité n'existe pas : « Bereshit 41 » sur un
        // corpus qui s'arrête à la deuxième unité.
        assert!(viser(
            &index,
            "Bereshit",
            "ont",
            41,
            &PorteeDeLaReference::Chapitre
        )
        .is_none());
    }
}

#[cfg(test)]
mod essai_de_reconnaissance {
    use super::*;

    #[test]
    fn le_motif_reconnait_un_renvoi_ordinaire() {
        let c = RENVOI
            .captures(" déjà posé en Bereshit 1:4 — ici")
            .expect("un renvoi");
        assert_eq!(c.get(1).unwrap().as_str(), "Bereshit");
        assert_eq!(c.get(2).unwrap().as_str(), "1");
        assert_eq!(c.get(3).unwrap().as_str(), "4");
    }
}

/// L'indice interne d'un verset biblique dans son unité.
///
/// ## Pourquoi ce calcul refuse de conclure la moitié du temps
///
/// La numérotation ONT repart de 1 à chaque unité (§2.2). Convertir un renvoi
/// biblique en indice interne demande donc de compter depuis le début de la
/// plage — et ce compte n'est juste **que si l'unité contient exactement les
/// versets que sa plage annonce**.
///
/// Or ce n'est pas toujours le cas : l'unité 2 de *Bereshit* annonce `2:4-25`,
/// soit vingt-deux versets, et n'en porte que vingt et un — deux ont été
/// réunis, parce que le texte hébreu les tient ensemble. Le calcul y donnerait
/// un cran de décalage.
///
/// **La fonction vérifie donc son hypothèse avant de rendre un résultat**, et
/// rend `None` dès qu'elle ne tient pas. Un renvoi mène alors à l'unité, sans
/// viser de verset : mieux vaut arriver au bon endroit sans précision que
/// pointer une ligne à côté avec assurance.
fn interne(plage: &Plage, compte: u32, chapitre: u32, verset: u32) -> Option<u32> {
    // **Une plage qui enjambe deux chapitres se déduit, elle ne se devine
    // pas.**
    //
    // Le premier jet rendait `None` dès que la plage changeait de chapitre, au
    // motif qu'il aurait fallu connaître la longueur du premier. La garde
    // était juste dans son raisonnement et bien trop large dans sa portée :
    // `bereshit-1` couvre `1:1 — 2:3`, et **tous** les renvois vers elle
    // perdaient leur verset — 437 des 707 cibles résolues du corpus arrivaient
    // sans rien à désigner. Relevé par l'auteur, l'app en main : « j'ai tapé
    // sur Genèse 1:27, ça m'a ramené au Bereshit 1 sans selected le verset ».
    //
    // Or la longueur du premier chapitre **est** déterminée par ce que l'unité
    // porte déjà. Une plage `d:a — f:b` sur deux chapitres adjacents contient
    // la fin du premier et le début du second :
    //
    //     compte = (longueur(d) - a + 1) + b
    //     donc  longueur(d) = compte - b + a - 1
    //
    // Pour `bereshit-1` : 34 − 3 + 1 − 1 = **31**, la longueur de Genèse 1.
    // Rien n'est deviné — c'est une soustraction sur des nombres que l'index
    // tient déjà.
    //
    // Au-delà de deux chapitres, le système est sous-déterminé : deux
    // longueurs inconnues pour une équation. On rend `None`, comme avant.
    //
    // **La déduction elle-même vit dans `longueur_du_premier`**, et non ici,
    // parce qu'elle est la seule chose de cette fonction qu'un contrôle peut
    // confronter au corpus source. Voir `eprouver_les_deductions`.
    if plage.debut.0 != plage.fin.0 {
        let premier = longueur_du_premier(plage, compte)?;
        let debut = plage.debut.1;

        if chapitre == plage.debut.0 {
            // Dans le premier chapitre : l'indice se compte depuis l'ouverture
            // de la plage, et le verset doit exister dans ce chapitre-là.
            if verset < debut || verset > premier {
                return None;
            }
            return Some(verset - debut + 1);
        }
        if chapitre == plage.fin.0 {
            // Dans le second : on a d'abord traversé la fin du premier.
            if verset < 1 || verset > plage.fin.1 {
                return None;
            }
            return Some(premier - debut + 1 + verset);
        }
        return None;
    }
    if chapitre != plage.debut.0 {
        return None;
    }

    let debut = plage.debut.1;
    if verset < debut {
        return None;
    }

    // Un chapitre entier : la plage ne borne pas la fin, seul le compte le
    // fait. Sinon, la plage annonce un nombre de versets — et il doit tomber
    // juste, sans quoi l'unité a réuni ou séparé quelque chose.
    if plage.fin.1 != u32::MAX {
        let annonces = plage.fin.1.checked_sub(debut)? + 1;
        if annonces != compte {
            return None;
        }
    }

    let indice = verset - debut + 1;
    (indice <= compte).then_some(indice)
}

/// Le nombre de versets bibliques que des réunions absorbent : `2:11-12`
/// porte deux versets dans un seul, donc en absorbe un.
fn absorbes(reunions: &[Reunion]) -> u32 {
    reunions.iter().map(|r| r.dernier - r.premier).sum()
}

/// L'indice interne d'un verset biblique, dans une unité qui peut en réunir.
///
/// `compte_biblique` compte les versets **bibliques** de l'unité. `interne`
/// rend donc la position du verset dans la plage dépliée, qu'on ramène ensuite
/// au verset ONT : chaque réunion placée avant retire ce qu'elle absorbe, et
/// un verset pris dans une réunion rejoint son premier verset. Dans
/// `bereshit-2` (2:4-25, 2:11-12 réunis), 2:11 et 2:12 mènent au verset 8,
/// 2:13 au verset 9.
fn interne_reunie(
    plage: &Plage,
    compte_biblique: u32,
    reunions: &[Reunion],
    chapitre: u32,
    verset: u32,
) -> Option<u32> {
    let i = interne(plage, compte_biblique, chapitre, verset)?;
    let mut retrait = 0;
    for r in reunions {
        let debut = interne(plage, compte_biblique, r.chapitre, r.premier)?;
        let absorbes = r.dernier - r.premier;
        if i > debut + absorbes {
            retrait += absorbes;
        } else if i > debut {
            retrait += i - debut;
        }
    }
    Some(i - retrait)
}

/// La longueur **déduite** du premier chapitre d'une plage à cheval.
///
/// Une plage `d:a — f:b` avec `f = d+1` contient la fin du chapitre `d` puis
/// le début du chapitre `f` :
///
/// ```text
///     compte = (longueur(d) - a + 1) + b
///     donc  longueur(d) = compte - b + a - 1
/// ```
///
/// **C'est une déduction, pas une lecture.** Elle part du compte des versets
/// de l'unité, et tient donc pour acquis que l'unité porte un verset par
/// verset biblique. Le jour où une unité à cheval en **réunit** deux — ce que
/// le §2.2 autorise et que *Bereshit* 2 fait déjà —, la longueur rendue ici
/// est trop petite d'autant, et `interne` décale tous les renvois qui visent
/// un verset situé après la réunion.
///
/// C'est précisément ce que la fonction d'à côté détecte pour une plage d'un
/// seul chapitre (`annonces != compte`) et ne peut pas détecter ici : la
/// grandeur qui trahirait la réunion est justement celle qu'on déduit.
/// `eprouver_les_deductions` bouche ce trou, depuis l'extérieur.
///
/// Rend `None` quand le système n'est pas résoluble : même chapitre des deux
/// côtés, saut de plus d'un chapitre — deux inconnues pour une équation —, ou
/// fin ouverte (« 7-8 »), qui ne borne rien.
fn longueur_du_premier(plage: &Plage, compte: u32) -> Option<u32> {
    if plage.fin.0 != plage.debut.0 + 1 || plage.fin.1 == u32::MAX {
        return None;
    }
    compte
        .checked_sub(plage.fin.1)?
        .checked_add(plage.debut.1)?
        .checked_sub(1)
}

// ──────────────────── l'épreuve de la déduction ───────────────────────────

/// Ce que l'épreuve a trouvé, en **trois** états et non deux.
///
/// Le troisième — « non mesuré » — est le seul qui demande une explication :
/// les langues sources sont facultatives (tous les livres n'ont pas de
/// témoin), et une longueur indisponible n'est pas une faute. Mais elle n'est
/// pas non plus un succès, et les confondre serait rendre vert faute d'avoir
/// regardé. On les compte donc séparément, et le build les dit.
pub struct ConstatDesDeductions {
    /// Les plages à cheval confrontées au corpus source, et qui tombent juste.
    pub mesurees: Vec<String>,
    /// Celles dont aucun témoin n'établit la longueur réelle.
    ///
    /// Trois causes, toutes légitimes : le livre n'a pas de témoin ; les
    /// témoins se contredisent — l'Apocalypse 12 porte 18 versets au SBLGNT
    /// et 17 au byzantin ; ou le livre ONT réunit deux livres reçus dont les
    /// chapitres portent les mêmes numéros — `melakhim` couvre 1 et 2 Rois,
    /// et leurs chapitres 1 ne sont pas le même chapitre.
    pub non_mesurees: Vec<String>,
    /// Celles où la déduction et le corpus source ne disent pas la même chose.
    /// Une seule suffit à faire rougir le build.
    pub discordances: Vec<String>,
}

/// **Confronte la longueur déduite à celle que le corpus source porte.**
///
/// ## Ce que ça mesure, et ce que ça ne mesure pas
///
/// Pour chaque unité dont le sous-titre annonce une plage à cheval sur deux
/// chapitres, on refait la déduction — *par la même fonction que `interne`*,
/// jamais par une formule recopiée, sinon le contrôle mesurerait sa propre
/// copie — et on la compare au dernier verset que le témoin porte pour ce
/// chapitre-là.
///
/// L'égalité `déduite == réelle` équivaut exactement à « l'unité porte autant
/// de versets que sa plage en annonce ». Elle tombe donc en défaut au moment
/// précis où l'unité réunit ou sépare un verset — l'angle mort de `interne`.
///
/// Elle ne dit rien du **contenu** : deux textes peuvent avoir le même nombre
/// de versets et ne pas être le même passage.
///
/// ## Pourquoi ce contrôle n'est pas redondant avec la garde de jointure
///
/// `sources::preparer` refuse déjà une unité dont le compte ne tombe pas sur
/// sa plage — c'est arithmétiquement la même condition. Mais elle ne refuse
/// que les unités **verrouillées** : un brouillon qui diverge est écarté de la
/// couche des sources, et le build continue, « pour ne pas punir l'auteur
/// d'écrire ».
///
/// Ce raisonnement ne se transpose pas ici. L'émission des sources peut se
/// *retenir* pour une unité : ne rien publier est un état sûr. Un renvoi
/// résolu, lui, est **déjà dans le corps publié** au moment où l'on s'en
/// aperçoit — et il y est aussi depuis des unités verrouillées qui pointent
/// *vers* le brouillon fautif. Il n'y a pas de « ne rien faire » disponible :
/// soit le verset visé est juste, soit le lecteur atterrit une ligne à côté.
///
/// Donc : fatal, brouillon compris. C'est aussi ce qui rend ce contrôle
/// atteignable — sur une unité verrouillée, `preparer` aurait rendu `Err`
/// avant même qu'on arrive ici.
pub fn eprouver_les_deductions(
    unites: &[Chapter],
    longueurs: &BTreeMap<(String, u32), u32>,
) -> ConstatDesDeductions {
    let mut constat = ConstatDesDeductions {
        mesurees: Vec::new(),
        non_mesurees: Vec::new(),
        discordances: Vec::new(),
    };

    for u in unites {
        // Une introduction ne recouvre aucun verset : pas de plage, rien à
        // éprouver.
        let Some(reference) = u.subtitle.as_ref().and_then(|s| s.reference.as_deref()) else {
            continue;
        };
        let Some(plage) = lire_plage(reference) else {
            continue;
        };
        // Seules les plages où `interne` déduit vraiment quelque chose. Une
        // plage d'un seul chapitre se vérifie toute seule, et une plage
        // indéductible rend déjà `None` — dans les deux cas, il n'y a aucune
        // affirmation à confronter.
        let Some(deduite) = longueur_du_premier(&plage, u.verse_count + absorbes(&u.reunions))
        else {
            continue;
        };

        let chapitre = plage.debut.0;
        let dit = format!("{} — « {reference} », {} versets", u.id, u.verse_count);
        let Some(&reelle) = longueurs.get(&(u.book_id.clone(), chapitre)) else {
            constat.non_mesurees.push(dit);
            continue;
        };
        if deduite == reelle {
            constat.mesurees.push(dit);
        } else {
            constat.discordances.push(format!(
                "{} annonce « {reference} » et porte {} versets : la déduction \
                 donne {deduite} versets au chapitre {chapitre} de {}, le témoin \
                 en compte {reelle}",
                u.id, u.verse_count, u.book_id
            ));
        }
    }

    constat
}

#[cfg(test)]
mod tests_du_verset {
    use super::*;

    fn plage(s: &str) -> Plage {
        lire_plage(s).expect("une plage lisible")
    }

    /// Le cas courant : la plage annonce ce que l'unité contient.
    #[test]
    fn un_verset_se_situe_quand_le_compte_tombe_juste() {
        assert_eq!(interne(&plage("9:1-17"), 17, 9, 5), Some(5));
        assert_eq!(interne(&plage("9:18-29"), 12, 9, 20), Some(3));
        assert_eq!(interne(&plage("3"), 24, 3, 7), Some(7));
    }

    /// **Le test qui compte.** L'unité 2 de *Bereshit* annonce `2:4-25` —
    /// vingt-deux versets — et n'en porte que vingt et un : deux ont été
    /// réunis. Le calcul donnerait un cran de décalage, donc il refuse.
    #[test]
    fn un_verset_ne_se_situe_pas_quand_l_unite_a_reuni() {
        assert_eq!(interne(&plage("2:4-25"), 21, 2, 10), None);

        // Déclarée, la réunion rend le calcul juste au lieu de le refuser :
        // 2:11 et 2:12 mènent au verset 8, 2:13 au verset 9.
        let reunis = [Reunion {
            chapitre: 2,
            premier: 11,
            dernier: 12,
        }];
        let p = plage("2:4-25");
        let compte = 21 + absorbes(&reunis);
        let cible = |v| interne_reunie(&p, compte, &reunis, 2, v);
        assert_eq!(cible(4), Some(1));
        assert_eq!(cible(10), Some(7));
        assert_eq!(cible(11), Some(8));
        assert_eq!(cible(12), Some(8));
        assert_eq!(cible(13), Some(9));
        assert_eq!(cible(25), Some(21));
        assert_eq!(cible(26), None);
    }

    /// **Une plage à cheval sur deux chapitres se déduit.**
    ///
    /// Ce test disait l'inverse — `None` — et il avait raison pour la raison
    /// qu'il donnait : il faut la longueur du premier chapitre. Il se trompait
    /// en concluant qu'elle est indevinable. Elle se déduit de ce que l'unité
    /// porte déjà : `bereshit-1` annonce `1:1 — 2:3` et compte 34 versets,
    /// donc Genèse 1 en a 34 − 3 + 1 − 1 = **31**. C'est exact, et vérifié
    /// contre la source hébraïque.
    ///
    /// L'ancienne règle coûtait **145 renvois** : tous ceux qui visent
    /// `bereshit-1` arrivaient sans rien à désigner.
    #[test]
    fn un_verset_se_situe_a_cheval_sur_deux_chapitres() {
        // Dans le premier chapitre : l'indice est le rang depuis l'ouverture.
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 1, 4), Some(4));
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 1, 27), Some(27));
        // Le dernier verset du premier chapitre.
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 1, 31), Some(31));
        // Au-delà, il n'est pas dans l'unité.
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 1, 32), None);
        // Dans le second : on a d'abord traversé la fin du premier.
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 2, 1), Some(32));
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 2, 3), Some(34));
        assert_eq!(interne(&plage("1:1 — 2:3"), 34, 2, 4), None);
    }

    /// Au-delà de deux chapitres, le système est sous-déterminé : deux
    /// longueurs inconnues pour une équation. Et une plage ouverte — « 7-8 »,
    /// qui ne borne pas sa fin — ne donne pas non plus de quoi la résoudre.
    #[test]
    fn trois_chapitres_ou_une_fin_ouverte_ne_se_deduisent_pas() {
        assert_eq!(interne(&plage("1:1 — 3:5"), 80, 1, 4), None);
        assert_eq!(interne(&plage("7-8"), 40, 7, 4), None);
    }
}

#[cfg(test)]
mod essai_de_l_epreuve {
    use super::*;
    use crate::schema::{ChapterKind, Status, Subtitle};

    /// Une unité à cheval, réduite à ce que l'épreuve regarde : son livre, sa
    /// plage annoncée, et le nombre de versets qu'elle porte vraiment.
    fn unite(id: &str, reference: &str, verse_count: u32) -> Chapter {
        Chapter {
            id: id.into(),
            book_id: "bereshit".into(),
            kind: ChapterKind::Chapter,
            n: 1,
            title: id.into(),
            title_nodes: vec![],
            subtitle: Some(Subtitle {
                french: "Genèse".into(),
                hebrew: "בְּרֵאשִׁית".into(),
                reference: Some(reference.into()),
            }),
            status: Status::Locked,
            blocks: vec![],
            footer: None,
            verse_count,
            lemmas: vec![],
            source: String::new(),
            reunions: Vec::new(),
        }
    }

    /// Genèse 1 porte 31 versets, Genèse 2 en porte 25 — relevés dans
    /// `sources/he-wlc/Gen.jsonl`.
    fn longueurs() -> BTreeMap<(String, u32), u32> {
        BTreeMap::from([
            (("bereshit".to_string(), 1), 31),
            (("bereshit".to_string(), 2), 25),
        ])
    }

    /// Le cas d'aujourd'hui : `bereshit-1` annonce `1:1 — 2:3` et porte 34
    /// versets. La déduction donne 34 − 3 + 1 − 1 = 31, et Genèse 1 en a 31.
    #[test]
    fn une_deduction_juste_est_mesuree_et_verte() {
        let constat =
            eprouver_les_deductions(&[unite("bereshit-1", "1:1 — 2:3", 34)], &longueurs());
        assert_eq!(constat.mesurees.len(), 1);
        assert!(constat.non_mesurees.is_empty());
        assert!(constat.discordances.is_empty());
    }

    /// **Le test qui compte, et la raison d'être de tout ce module.**
    ///
    /// La même unité, mais deux versets réunis : elle en porte 33 au lieu de
    /// 34. La déduction rend alors 30 pour Genèse 1, qui en a 31 — et
    /// `interne` enverrait tout renvoi vers 2:1 sur le trente-et-unième verset
    /// de l'unité, c'est-à-dire sur Genèse 1:31. Une ligne à côté, en silence.
    ///
    /// C'est l'angle mort exact que `interne` sait détecter sur une plage d'un
    /// seul chapitre et ne peut pas détecter sur une plage à cheval.
    #[test]
    fn une_reunion_de_versets_fait_rougir_l_epreuve() {
        let constat =
            eprouver_les_deductions(&[unite("bereshit-1", "1:1 — 2:3", 33)], &longueurs());
        assert!(constat.mesurees.is_empty());
        assert_eq!(constat.discordances.len(), 1, "{:?}", constat.discordances);
        assert!(
            constat.discordances[0].contains("donne 30 versets au chapitre 1"),
            "le message doit nommer les deux longueurs : {}",
            constat.discordances[0]
        );
    }

    /// **« Non mesuré » n'est ni vert ni rouge.** Les langues sources sont
    /// facultatives : sans témoin pour ce livre, la longueur réelle n'existe
    /// nulle part, et l'épreuve doit le dire au lieu de conclure.
    #[test]
    fn sans_temoin_la_plage_est_non_mesuree_et_non_verte() {
        let constat =
            eprouver_les_deductions(&[unite("bereshit-1", "1:1 — 2:3", 34)], &BTreeMap::new());
        assert!(
            constat.mesurees.is_empty(),
            "surtout pas comptée comme juste"
        );
        assert!(
            constat.discordances.is_empty(),
            "et surtout pas comme fausse"
        );
        assert_eq!(constat.non_mesurees.len(), 1);
    }

    /// Ce que l'épreuve laisse passer sans rien dire, et il faut que ça se
    /// voie : là où `interne` ne déduit rien, il n'y a aucune affirmation à
    /// confronter. Une plage d'un seul chapitre se vérifie toute seule, une
    /// fin ouverte et un saut de plus d'un chapitre rendent déjà `None`.
    #[test]
    fn une_plage_sans_deduction_n_est_pas_du_ressort_de_l_epreuve() {
        let constat = eprouver_les_deductions(
            &[
                unite("bereshit-2", "2:4-25", 21),
                unite("bereshit-7", "7-8", 40),
                unite("ailleurs", "1:1 — 3:5", 80),
            ],
            &longueurs(),
        );
        assert!(constat.mesurees.is_empty());
        assert!(constat.non_mesurees.is_empty());
        assert!(constat.discordances.is_empty());
    }
}

/// Les renvois du texte courant que `decouper` manquait, mesurés le
/// 10 décembre 2026 dans l'atelier : une restitution, un mot de phrase devant
/// le livre, un nom qui commence par un chiffre.
///
/// Les livres sont fictifs ou publics — jamais un titre de l'atelier.
#[cfg(test)]
mod essai_des_renvois_du_texte {
    use super::*;

    fn index() -> Index {
        Index {
            livres: HashMap::from([
                ("Genèse".into(), "bereshit".into()),
                ("Sefer ha-Dugma".into(), "sefer-ha-dugma".into()),
                ("1 Rois".into(), "melakhim-alef".into()),
                ("Hénoch".into(), "chanokh".into()),
            ]),
            reunions: HashMap::new(),
            plages: HashMap::from([
                (
                    "bereshit".to_string(),
                    vec![("bereshit-2".to_string(), lire_plage("2:4-25").unwrap(), 22)],
                ),
                (
                    "melakhim-alef".to_string(),
                    vec![(
                        "melakhim-alef-22".to_string(),
                        lire_plage("22").unwrap(),
                        53,
                    )],
                ),
                (
                    "chanokh".to_string(),
                    vec![("chanokh-6".to_string(), lire_plage("6").unwrap(), 8)],
                ),
            ]),
            unit_numbered: HashMap::from([(
                "sefer-ha-dugma".to_string(),
                BTreeMap::from([
                    (1, ("sefer-ha-dugma-1".to_string(), (1..=18).collect())),
                    (2, ("sefer-ha-dugma-2".to_string(), (1..=20).collect())),
                ]),
            )]),
        }
    }

    /// Les liens que `decouper` pose dans ce texte : (texte lié, adresse).
    fn liens(texte: &str) -> Vec<(String, String)> {
        let mut sortie = Vec::new();
        decouper(texte, &index(), "ailleurs-1", &mut sortie);
        sortie
            .into_iter()
            .filter_map(|noeud| match noeud {
                Inline::Link { children, href } => match children.as_slice() {
                    [Inline::Text { v }] => Some((v.clone(), href)),
                    _ => None,
                },
                _ => None,
            })
            .collect()
    }

    #[test]
    fn une_restitution_se_lit_dans_la_numerotation_de_ses_unites() {
        assert_eq!(
            liens("(Sefer ha-Dugma 2:17-19, restitution)"),
            vec![(
                "Sefer ha-Dugma 2:17".to_string(),
                format!("{SITE}/fr/lire/sefer-ha-dugma/sefer-ha-dugma-2?v=17#v17")
            )]
        );
        assert_eq!(
            liens("Sefer ha-Dugma 1"),
            vec![(
                "Sefer ha-Dugma 1".to_string(),
                format!("{SITE}/fr/lire/sefer-ha-dugma/sefer-ha-dugma-1")
            )]
        );
    }

    #[test]
    fn une_restitution_ne_lie_que_ce_qu_elle_porte() {
        // Un verset que l'unité ne porte pas dément la numérotation : l'unité
        // n'est plus confirmée, et aucun lien ne vaut mieux qu'un lien faux.
        assert!(liens("Sefer ha-Dugma 2:21").is_empty());
        assert!(liens("Sefer ha-Dugma 2:0").is_empty());
        assert!(liens("Sefer ha-Dugma 3:1").is_empty());
    }

    #[test]
    fn un_mot_de_phrase_ne_cache_pas_le_livre_qui_le_suit() {
        let mut sortie = Vec::new();
        decouper(
            "En Genèse 2:7, la poussière",
            &index(),
            "ailleurs-1",
            &mut sortie,
        );
        assert!(matches!(sortie.as_slice(), [
            Inline::Text { v: avant },
            Inline::Link { href, .. },
            Inline::Text { v: apres },
        ] if avant == "En "
            && href == &format!("{SITE}/fr/lire/bereshit/bereshit-2?v=4#v4")
            && apres == ", la poussière"));
        assert_eq!(liens("Et Genèse 2:7").len(), 1);
    }

    #[test]
    fn un_ouvrage_qui_porte_le_nom_d_un_livre_ne_s_y_lie_pas() {
        // Le midrash n'est pas le livre qu'il commente : le repli abandonne le
        // premier mot, jamais le second.
        assert!(liens("Genèse Rabba 68:9").is_empty());
    }

    #[test]
    fn un_chiffre_fait_partie_du_nom() {
        assert_eq!(liens("(1 Rois 22:21)").len(), 1);
        assert_eq!(
            liens("1\u{a0}Rois\u{a0}22:21").len(),
            1,
            "l'insécable du texte composé"
        );
        // « 2 Hénoch » est un autre livre que « Hénoch » : jamais de repli.
        assert!(liens("2 Hénoch 6:1").is_empty());
        assert_eq!(liens("Hénoch 6:1").len(), 1);
    }
}
