//! Deux contrôles qui mesurent **ce qui est livré**, non ce que le vault dit.
//!
//! ## Pourquoi ils existent tous les deux
//!
//! Le rapport de build savait déjà relever quatre choses — les marqueurs
//! déséquilibrés, les formes en gras hors glossaire, les mots d'or sans fiche,
//! les Shemot sans fiche. Il rendait `0` partout, et **221 liens du corpus
//! livré n'ouvraient rien**.
//!
//! La raison tient en une phrase, et c'est elle qu'il faut retenir : **le
//! rapport normalisait autrement que le consommateur.** Pour décider si
//! `**gibborim**` a bien une fiche, il traversait `forms` et retombait sur
//! `gibbor` ; le nœud livré, lui, porte `lemma: "gibborim"`, et la liseuse
//! indexe par lemme exact. Les deux avaient raison chacun de son côté, et le
//! lecteur voyait « Terme non documenté » sur un mot parfaitement documenté.
//!
//! D'où la règle que ces deux contrôles appliquent, et qui les distingue de
//! tous les précédents :
//!
//! > **On ne mesure pas la source, on mesure `dist/`.** La question n'est pas
//! > « ce terme a-t-il une fiche ? » mais « ce lemme, tel qu'il est écrit dans
//! > le fichier livré, retombe-t-il sur une entrée du **même** fichier ? »
//!
//! ## Le second contrôle, et pourquoi il est ici plutôt que dans une note
//!
//! Le §4.1 du `CLAUDE.md` impose de compter les gloses avant de clore une
//! **parashah** — *« compter avant de clore coûte une commande, et c'est le
//! seul contrôle qui ne dépende pas de ce que le traducteur a fini par trouver
//! évident »*. Une commande qu'il faut penser à lancer est une commande qu'on
//! oublie : elle l'a été le jour même où la règle a été écrite.
//!
//! Elle tourne donc à chaque build, comme les autres.

use std::collections::{BTreeMap, HashSet};

use crate::schema::{
    Block, Chapter, Chuqqah, CibleDuNiveauTrois, GlossaryEntry, Inline, ShemEntry,
};

// ─────────────────────────────────────────────────────────────────────────────
// Parcourir tout ce qui est livré, sans exception
// ─────────────────────────────────────────────────────────────────────────────

/// Applique `f` à chaque nœud d'un bloc, quel que soit le bloc.
///
/// **Le `match` est exhaustif, et c'est délibéré.** Les parcours existants du
/// pipeline ne regardent que `Heading`, `Para` et `Verses` : une liste, une
/// citation ou un tableau n'y est jamais visité. C'est la forme exacte du
/// défaut que le journal a nommé `unites(livre)` — un chemin de traversée qui
/// ne voit pas une source —, et un contrôle bâti dessus hériterait du trou
/// qu'il est censé mesurer.
///
/// Écrire `_ => {}` rendrait de plus le compilateur muet le jour où un
/// variant s'ajoute. Ici, il refusera de compiler.
pub fn pour_chaque_inline(bloc: &Block, f: &mut impl FnMut(&Inline)) {
    match bloc {
        Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
            descendre(nodes, f)
        }
        Block::Verses { verses } => {
            for v in verses {
                descendre(&v.nodes, f)
            }
        }
        Block::List { items, .. } => {
            for item in items {
                descendre(item, f)
            }
        }
        Block::Table { headers, rows } => {
            for cellule in headers {
                descendre(cellule, f)
            }
            for ligne in rows {
                for cellule in ligne {
                    descendre(cellule, f)
                }
            }
        }
        Block::Rule => {}
    }
}

/// Descend dans un arbre d'inline. Même exigence d'exhaustivité que ci-dessus.
fn descendre(nodes: &[Inline], f: &mut impl FnMut(&Inline)) {
    for n in nodes {
        f(n);
        match n {
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => descendre(children, f),
            Inline::Translit { trailing, .. } => {
                if let Some(trailing) = trailing {
                    descendre(trailing, f);
                }
            }
            Inline::Text { .. }
            | Inline::Term { .. }
            | Inline::Shem { .. }
            // Un renvoi est une feuille : il porte son libellé, pas d'enfants.
            | Inline::Renvoi { .. }
            // Une référence aussi : elle porte le syntagme affiché.
            | Inline::Reference { .. }
            | Inline::Heb { .. }
            | Inline::Break => {}
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Rendre le lemme canonique — ce que le contrôle 1 mesurait
// ─────────────────────────────────────────────────────────────────────────────

/// Réécrit chaque `Term` pour qu'il porte **le lemme de son entrée**.
///
/// ## Le défaut, et pourquoi il était invisible
///
/// Le tokeniseur émet `lemma: slugify(v)` — le slug de la forme **affichée**.
/// `**gibborim**` sortait donc en `lemma: "gibborim"`, quand l'entrée s'appelle
/// `gibbor` et déclare `gibborim` parmi ses formes.
///
/// La résolution existait déjà, mais **seulement pour compter les occurrences**
/// (`build.rs`, `index_occurrences`) : elle n'était jamais réécrite dans le
/// nœud livré. Le rapport traversait `forms` et disait « 0 mot d'or sans
/// fiche » ; la liseuse indexe par lemme exact et affichait « Terme non
/// documenté » sur un mot documenté. ==Deux normalisations pour une seule
/// donnée, et celle qui parlait au lecteur était la muette.==
///
/// ## Pourquoi ici, et pas dans le tokeniseur
///
/// `inline.rs` ne connaît pas le glossaire, et c'est une bonne chose : lui
/// passer la table le ferait dépendre de ce qu'il sert à produire. La
/// résolution se fait donc **après coup**, là où la table existe déjà.
///
/// ## Pourquoi pas chez les consommateurs
///
/// Parce qu'il faudrait trois implémentations de `slugify` — `forms` garde le
/// texte brut du §2.5, `mal'akhim` avec son apostrophe, quand le lemme est
/// slugifié en `malakhim`. ==Deux normalisations écrites séparément divergent==,
/// et le défaut deviendrait intermittent au lieu d'être systématique.
pub fn canoniser(blocs: &mut [Block], formes: &BTreeMap<String, String>) {
    for bloc in blocs {
        pour_chaque_inline_mut(bloc, &mut |n| {
            if let Inline::Term { lemma, .. } = n {
                if let Some(vrai) = formes.get(lemma.as_str()) {
                    *lemma = vrai.clone();
                }
            }
        });
    }
}

/// Le pendant mutable de [`pour_chaque_inline`]. Même exigence d'exhaustivité.
pub fn pour_chaque_inline_mut(bloc: &mut Block, f: &mut impl FnMut(&mut Inline)) {
    match bloc {
        Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
            descendre_mut(nodes, f)
        }
        Block::Verses { verses } => {
            for v in verses {
                descendre_mut(&mut v.nodes, f)
            }
        }
        Block::List { items, .. } => {
            for item in items {
                descendre_mut(item, f)
            }
        }
        Block::Table { headers, rows } => {
            for c in headers {
                descendre_mut(c, f)
            }
            for l in rows {
                for c in l {
                    descendre_mut(c, f)
                }
            }
        }
        Block::Rule => {}
    }
}

fn descendre_mut(nodes: &mut [Inline], f: &mut impl FnMut(&mut Inline)) {
    for n in nodes {
        f(n);
        match n {
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => descendre_mut(children, f),
            Inline::Translit { trailing, .. } => {
                if let Some(trailing) = trailing {
                    descendre_mut(trailing, f);
                }
            }
            Inline::Text { .. }
            | Inline::Term { .. }
            | Inline::Shem { .. }
            // Un renvoi est une feuille : il porte son libellé, pas d'enfants.
            | Inline::Renvoi { .. }
            // Une référence aussi : elle porte le syntagme affiché.
            | Inline::Reference { .. }
            | Inline::Heb { .. }
            | Inline::Break => {}
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Contrôle 1 — chaque lemme émis retombe-t-il sur une entrée du même dist/ ?
// ─────────────────────────────────────────────────────────────────────────────

/// Un lien livré qui n'ouvre rien.
pub struct LienMort {
    /// `term` ou `shem` — les deux couches touchables.
    pub couche: &'static str,
    /// Ce que le lecteur voit, casse comprise : `mal'akhim`.
    pub forme: String,
    /// Ce que le nœud porte, et que la liseuse cherchera : `malakhim`.
    pub lemme: String,
    pub occurrences: usize,
    /// Où on l'a rencontré la première fois — `bereshit-16`, `lexique/gibbor`.
    pub ou: String,
    /// L'entrée qui *déclare* cette forme, quand il y en a une.
    ///
    /// C'est ce champ qui sépare les deux populations et qui rend la section
    /// actionnable : avec une piste, l'entrée existe et la liseuse ment au
    /// lecteur ; sans piste, la fiche est réellement à écrire.
    pub entree_reelle: Option<String>,
}

/// Applique `f` à chaque nœud **livré** d'une unité — titre, corps et pied.
///
/// **Le pied compte, et l'oublier était le premier défaut de ce contrôle.**
/// Écrit d'abord sur `blocks` seuls, il rendait le même nombre après qu'on eut
/// ajouté un lien mort dans le vault : le texte était atterri dans les notes de
/// bas de section, que `blocks` ne contient pas. Or `bereshit.json` livre à lui
/// seul **170 nœuds `term` dans ses pieds** — l'apparat critique du §2.7 est
/// dense en intraduisibles, et il est rendu, et il est touchable.
///
/// Trouvé parce qu'une session voisine avait dit d'éprouver chaque contrôle
/// contre un cas dont on connaît la réponse. Sans cette épreuve, le compte
/// aurait paru juste : il l'était pour tout ce qu'il regardait.
pub fn pour_chaque_inline_livre(unite: &Chapter, f: &mut impl FnMut(&Inline)) {
    descendre(&unite.title_nodes, f);
    for bloc in &unite.blocks {
        pour_chaque_inline(bloc, f);
    }
    if let Some(pied) = &unite.footer {
        for bloc in &pied.notes {
            pour_chaque_inline(bloc, f);
        }
    }
}

/// Relève tous les liens livrés qui ne retombent sur aucune entrée livrée.
///
/// `unites` et `fiches` sont parcourus tous les deux : une fiche de lexique est
/// livrée au même titre qu'un chapitre, ses `[[…]]` et ses `**…**` sont rendus
/// touchables, et ses liens morts atteignent donc le lecteur exactement comme
/// ceux d'un verset.
pub fn liens_morts(
    unites: &[&Chapter],
    glossaire: &[GlossaryEntry],
    shemot: &[ShemEntry],
    chuqqot: &[Chuqqah],
    greek_keys: &HashSet<String>,
) -> Vec<LienMort> {
    let lemmes_gl: HashSet<&str> = glossaire
        .iter()
        .map(|e| e.lemma.as_str())
        .chain(greek_keys.iter().map(String::as_str))
        .collect();
    let lemmes_sh: HashSet<&str> = shemot.iter().map(|e| e.lemma.as_str()).collect();

    // La table qui donne la piste : forme déclarée, slugifiée comme le nœud
    // l'est, vers le lemme qui la déclare. C'est **exactement** la
    // normalisation que le rapport faisait en silence et que le fichier livré
    // ne fait pas ; l'écrire ici la rend visible au lieu de la rendre implicite.
    let mut declarants: BTreeMap<String, &str> = BTreeMap::new();
    for e in glossaire {
        for f in &e.forms {
            declarants.insert(crate::inline::slugify(f), e.lemma.as_str());
        }
    }

    // Clé : la couche et le lemme émis. Deux formes qui slugifient pareil sont
    // le même lien mort du point de vue de la liseuse, qui ne voit que le lemme.
    let mut vus: BTreeMap<(&'static str, String), LienMort> = BTreeMap::new();
    let mut relever = |couche: &'static str, v: &str, lemme: &str, ou: &str| {
        let vivant = match couche {
            "shem" => lemmes_sh.contains(lemme),
            _ => lemmes_gl.contains(lemme),
        };
        if vivant {
            return;
        }
        vus.entry((couche, lemme.to_string()))
            .and_modify(|l| l.occurrences += 1)
            .or_insert_with(|| LienMort {
                couche,
                forme: v.to_string(),
                lemme: lemme.to_string(),
                occurrences: 1,
                ou: ou.to_string(),
                entree_reelle: declarants.get(lemme).map(|s| s.to_string()),
            });
    };

    // **La cible du niveau 3 entre ici**, et pas seulement les `**…**` du corps.
    //
    // Elle tient par construction : `niveau_trois` monte son index sur les
    // entrées *livrées*, donc il ne peut pas écrire un lemme absent du fichier.
    // Mais « ça tient par construction » est une propriété du code d'aujourd'hui,
    // pas du fichier livré, et ce contrôle-ci pose la question de la liseuse :
    // *le lemme écrit dans le nœud est-il une clé de l'index livré ?* Un jour où
    // l'index se monterait sur les fiches lues plutôt que sur les publiées, le
    // lien serait mort et rien ne le dirait — le mot serait doré, touchable, et
    // n'ouvrirait rien.
    let cible = |n: &Inline| match n {
        Inline::Translit {
            translit, cible, ..
        } => match cible {
            Some(CibleDuNiveauTrois::Term { lemma }) => {
                Some(("term", translit.clone(), lemma.clone()))
            }
            Some(CibleDuNiveauTrois::Shem { lemma }) => {
                Some(("shem", translit.clone(), lemma.clone()))
            }
            None => None,
        },
        _ => None,
    };

    for unite in unites {
        pour_chaque_inline_livre(unite, &mut |n| {
            match n {
                Inline::Term { v, lemma } => relever("term", v, lemma, &unite.id),
                Inline::Shem { v, lemma } => relever("shem", v, lemma, &unite.id),
                _ => {}
            }
            if let Some((couche, forme, lemme)) = cible(n) {
                relever(couche, &forme, &lemme, &unite.id);
            }
        });
    }
    for e in glossaire {
        let ou = format!("lexique/{}", e.lemma);
        for blocs in [e.definition.as_ref(), e.tagging_note.as_ref()]
            .into_iter()
            .flatten()
        {
            for bloc in blocs {
                pour_chaque_inline(bloc, &mut |n| {
                    match n {
                        Inline::Term { v, lemma } => relever("term", v, lemma, &ou),
                        Inline::Shem { v, lemma } => relever("shem", v, lemma, &ou),
                        _ => {}
                    }
                    if let Some((couche, forme, lemme)) = cible(n) {
                        relever(couche, &forme, &lemme, &ou);
                    }
                });
            }
        }
    }
    for e in shemot {
        let ou = format!("lexique/{}", e.lemma);
        for bloc in &e.definition {
            pour_chaque_inline(bloc, &mut |n| {
                match n {
                    Inline::Term { v, lemma } => relever("term", v, lemma, &ou),
                    Inline::Shem { v, lemma } => relever("shem", v, lemma, &ou),
                    _ => {}
                }
                if let Some((couche, forme, lemme)) = cible(n) {
                    relever(couche, &forme, &lemme, &ou);
                }
            });
        }
    }
    for c in chuqqot {
        let ou = format!("huqqot/{}", c.id);
        for bloc in &c.blocks {
            pour_chaque_inline(bloc, &mut |n| {
                match n {
                    Inline::Term { v, lemma } => relever("term", v, lemma, &ou),
                    Inline::Shem { v, lemma } => relever("shem", v, lemma, &ou),
                    _ => {}
                }
                if let Some((couche, forme, lemme)) = cible(n) {
                    relever(couche, &forme, &lemme, &ou);
                }
            });
        }
    }

    let mut morts: Vec<LienMort> = vus.into_values().collect();
    // Les plus fréquents d'abord : c'est l'ordre dans lequel on les corrige.
    morts.sort_by(|a, b| {
        b.occurrences
            .cmp(&a.occurrences)
            .then_with(|| a.lemme.cmp(&b.lemme))
    });
    morts
}

/// Le cliquet : au-dessus de ce compte, le build échoue.
///
/// **Ce n'est pas une cible, c'est un plafond.** Le nombre est celui qui a été
/// *mesuré* le jour où le contrôle a été écrit, non zéro : le poser à zéro
/// aurait fait rougir la CI tout de suite, sur un défaut dont la correction
/// appartient à l'auteur et engage les trois plateformes. Il aurait donc fallu
/// désactiver le mécanisme, et un contrôle qu'on branchera « le jour où » ne se
/// branche jamais — le jour venu, personne ne sait plus où le seuil devait
/// aller.
///
/// À cette valeur il protège **immédiatement** contre la seule chose qu'un
/// rapport nu ne voit pas : l'aggravation. Un `**gibborim**` de plus dans une
/// **parashah** neuve fait rougir la CI, et c'est ce qu'on veut — le corpus ne
/// doit pas continuer d'accumuler des liens que le lecteur touchera en vain.
///
/// **Il est à zéro depuis le 7 septembre 2026, et c'est le jour annoncé.**
/// L'émission rend le lemme canonique, l'inclusion suit les fiches publiées :
/// plus un seul lien livré ne manque sa cible. Le cliquet cesse d'être un
/// plafond toléré et devient ce qu'un contrôle doit être — *aucun lien mort*.
///
/// Le mécanisme n'a pas changé d'une ligne pour y arriver. C'était un chiffre à
/// changer, pas un mécanisme à écrire : posé à `237` il protégeait déjà contre
/// l'aggravation, et il n'a jamais fallu le « brancher le jour où ».
///
/// **Un cliquet se resserre dès que le compte baisse, sinon il cesse de
/// cliqueter.** Laissé au-dessus du réel, il autorise en silence le retour de
/// ce qu'on vient de corriger — et c'est le pire état, puisqu'il reste vert.
///
/// La valeur a bougé deux fois, et les deux méritent d'être dites :
///
/// - `206` d'abord, qui a fait échouer le build **du même vault** dès que le
///   parcours a cessé d'oublier les pieds de section. Ce n'était pas un
///   plafond, c'était la mesure d'un instrument borgne ;
/// - puis `237`, descendu à `224` quand les dix-neuf gras d'emphase du
///   `CLAUDE.md` ont été retirés — treize liens de moins, dans les notes de
///   balisage que le contrôle venait de rendre visibles.
pub const PLAFOND_LIENS_MORTS: usize = 0;

/// **Le plafond effectif**, desserrable pour l'atelier seulement.
///
/// Décision de Gloire, 16 décembre 2026 : des unités de l'atelier rendent
/// touchables des noms dont la fiche n'est pas encore écrite, et il a choisi
/// de les garder touchables dans son essai plutôt que de les délier, le temps
/// que le vault écrive les fiches. `ONT_PLAFOND_LIENS_MORTS` porte alors un **nombre**,
/// écrit dans la commande qui empaquette.
///
/// Le corpus public n'est jamais desserré : la variable posée hors de
/// l'atelier est une erreur, pas un réglage ignoré, parce qu'une valeur
/// oubliée dans un terminal ne doit pas desserrer en silence le corpus
/// publié. Vide vaut absente.
pub fn plafond_liens_morts(workshop: bool, demande: Option<&str>) -> Result<usize, String> {
    let demande = demande.map(str::trim).filter(|v| !v.is_empty());
    match (workshop, demande) {
        (_, None) => Ok(PLAFOND_LIENS_MORTS),
        (false, Some(_)) => Err(
            "ONT_PLAFOND_LIENS_MORTS ne vaut que pour l'atelier (ONT_WORKSHOP=1) : \
             le corpus public garde son plafond"
                .to_string(),
        ),
        (true, Some(v)) => v
            .parse::<usize>()
            .map_err(|_| format!("ONT_PLAFOND_LIENS_MORTS doit être un nombre, pas « {v} »")),
    }
}

/// Ce que les parcours restreints du pipeline ne voient pas.
///
/// **Mesurer, non corriger.** `collect_shem_lemmes` et
/// `collect_shemot_sans_fiche` ne lisent que `Heading`, `Para` et `Verses` de
/// `blocks` : ni pied de section, ni liste, ni citation, ni tableau. Leur
/// verdict est peut-être juste — mais un `0` qui vaut zéro parce que le corpus
/// est sain et un `0` qui vaut zéro parce que l'instrument est borgne
/// **s'écrivent pareil**, et c'est le premier qu'on lit.
///
/// Cette fonction ne répare rien et ne juge rien : elle dit combien de nœuds
/// touchables vivent hors de leur portée. Si le nombre est nul, leur zéro est
/// un zéro. S'il ne l'est pas, il reste à vérifier — et on saura qu'il faut.
/// Un nœud qui répond au doigt.
///
/// **Le niveau 3 en fait partie depuis qu'il ouvre sa fiche**, et l'y ajouter
/// n'est pas cosmétique : ce compte mesure ce que les parcours restreints ne
/// visitent pas — un titre d'unité, les notes d'un pied. Sans cette ligne, une
/// translittération touchable oubliée par un tel parcours resterait inerte sans
/// qu'aucun nombre ne bouge, et le contrôle aurait continué de rendre une mesure
/// exacte pour une question qui a changé sous lui.
///
/// Une translittération **sans** cible n'y entre pas : elle ne promet rien, donc
/// aucun parcours ne peut lui manquer quelque chose.
fn est_touchable(n: &Inline) -> bool {
    match n {
        Inline::Term { .. } | Inline::Shem { .. } => true,
        Inline::Translit { cible, .. } => cible.is_some(),
        _ => false,
    }
}

pub fn hors_de_portee(unites: &[&Chapter]) -> usize {
    let mut total = 0usize;
    let mut restreint = 0usize;
    for u in unites {
        pour_chaque_inline_livre(u, &mut |n| {
            if est_touchable(n) {
                total += 1;
            }
        });
        for bloc in &u.blocks {
            if matches!(
                bloc,
                Block::Heading { .. } | Block::Para { .. } | Block::Verses { .. }
            ) {
                pour_chaque_inline(bloc, &mut |n| {
                    if est_touchable(n) {
                        restreint += 1;
                    }
                });
            }
        }
    }
    total.saturating_sub(restreint)
}

/// Les formes qu'une seule entrée devrait déclarer et que deux revendiquent.
///
/// Le §2.5 cite `**El Elyon**` dans la puce d'`**El**` pour l'en *écarter* ;
/// l'extraction ne lit que les formes entre accents graves et ne distingue pas
/// une citation d'une déclaration. Aujourd'hui sans conséquence — la forme sort
/// avec le lemme de sa propre entrée. **Le jour où l'ordre de lecture
/// changera, elle sortira avec l'autre, et plus personne ne saura pourquoi.**
///
/// Un avertissement qui ne coûte rien tant qu'il ne se produit pas.
pub fn formes_a_deux_proprietaires(glossaire: &[GlossaryEntry]) -> Vec<(String, Vec<String>)> {
    let mut qui: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for e in glossaire {
        for f in &e.forms {
            qui.entry(f.clone()).or_default().push(e.lemma.clone());
        }
    }
    qui.into_iter().filter(|(_, l)| l.len() > 1).collect()
}

/// Un lemme que `glossary.json` **et** `shemot.json` portent tous les deux.
///
/// ## Le défaut que ce contrôle tient
///
/// Les deux couches se construisent par deux critères distincts sur la **même**
/// table de fiches : une entrée du glossaire est un intraduisible du §2.5, un
/// Shem est un nom propre employé dans le corpus et doté d'une fiche. Rien
/// n'interdit à une fiche de satisfaire les deux — et rien ne le disait.
///
/// Relevé le 10 décembre 2026 par la session du site, qui comparait ses deux
/// fichiers : `moreh` est dans les deux, avec les **mêmes 63 blocs**. Sa fiche
/// déclare `strong = "4175 + 4176"` — deux numéros, donc deux mots : מוֹרֶה
/// « celui qui enseigne » (4175) et Moreh, le lieu d'Elon Moreh (4176). Le
/// vault a délibérément réuni les deux sur une fiche.
///
/// ## Ce qui est bénin et ce qui ne l'est pas
///
/// Le recouvrement en soi ne trompe personne : les deux couches rendent le même
/// corps, donc le lecteur lit la même chose par les deux chemins. Seul le titre
/// diverge — `moreh` au glossaire, `Moreh` chez les Shemot —, et cette
/// divergence est **juste** : la majuscule distingue le lieu du concept.
///
/// Le cas dangereux est l'autre : **deux fiches de sens différents sur un même
/// slug**. Le lecteur ouvrirait alors une définition qui n'est pas celle du mot
/// qu'il a touché, et rien ne rougirait — `liens_morts` demande « ce lemme a-t-il
/// une entrée ? », jamais « a-t-il **la bonne** ? ».
///
///   Un contrôle qui vérifie chaque élément contre l'ensemble ne voit jamais
///   deux éléments qui se percutent entre eux.
///
/// D'où la forme de ce contrôle : il **rapporte** un recouvrement de contenu
/// identique, et le build **refuse** un recouvrement de contenus différents.
/// Un refus sur le cas bénin aurait arrêté le corpus d'aujourd'hui sur une
/// décision du vault qui se tient ; un simple rapport sur le cas dangereux
/// l'aurait laissé passer.
///
/// ## Ce qu'il ne décide pas
///
/// Quelle couche gagne. C'est déjà tranché, deux fois et dans le même sens :
/// `niveau_trois::Index::cible` essaie le glossaire avant les Shemot, et le
/// site dédoublonne en gardant le glossaire. Ce contrôle garde la cohérence
/// **du contenu** ; l'arbitrage de la cible vit là où il est déjà éprouvé.
#[derive(Debug, PartialEq, Eq)]
pub struct LemmeDesDeuxCouches {
    pub lemme: String,
    pub titre_au_glossaire: String,
    pub titre_chez_les_shemot: String,
    /// Faux quand les deux couches rendent un corps différent — le cas qui
    /// arrête le build, parce qu'alors un seul des deux sens atteint le lecteur.
    pub memes_blocs: bool,
}

pub fn lemmes_des_deux_couches(
    glossaire: &[GlossaryEntry],
    shemot: &[ShemEntry],
) -> Vec<LemmeDesDeuxCouches> {
    let par_shem: BTreeMap<&str, &ShemEntry> =
        shemot.iter().map(|s| (s.lemma.as_str(), s)).collect();
    let mut trouves: Vec<LemmeDesDeuxCouches> = glossaire
        .iter()
        .filter_map(|g| {
            let s = par_shem.get(g.lemma.as_str())?;
            Some(LemmeDesDeuxCouches {
                lemme: g.lemma.clone(),
                titre_au_glossaire: g.title.clone(),
                titre_chez_les_shemot: s.title.clone(),
                // Une entrée de glossaire sans définition ne porte pas le même
                // corps qu'une fiche de Shem qui en a une : l'absence compte
                // comme une différence, et c'est voulu — un intraduisible du §3
                // est traduit dans le corps, le Shem s'ouvre.
                memes_blocs: g.definition.as_deref() == Some(s.definition.as_slice()),
            })
        })
        .collect();
    trouves.sort_by(|a, b| a.lemme.cmp(&b.lemme));
    trouves
}

// ─────────────────────────────────────────────────────────────────────────────
// Contrôle 2 — la densité de glose, §4.1
// ─────────────────────────────────────────────────────────────────────────────

/// L'unité que le §4.1 nomme comme référence.
pub const REFERENCE: &str = "bereshit-4";

/// Ce qu'une unité porte comme apparat, mesuré sur ce qui est livré.
pub struct Densite {
    pub unite: String,
    /// Le livre dont l'unité relève — la question de régime se pose par livre,
    /// non par chapitre.
    pub livre: String,
    pub versets: u32,
    pub gloses: usize,
    /// Les mots du corps seul — gloses, translittérations et hébreu retirés.
    pub mots_corps: usize,
    /// Les mots qui sont *dans* une glose.
    pub mots_gloses: usize,
    /// La plus longue glose de l'unité, en mots.
    pub plus_longue: usize,
}

impl Densite {
    /// Gloses pour mille mots de corps.
    ///
    /// **C'est cette mesure-là qui compare, et non les gloses par verset.** Un
    /// verset ONT n'a pas de longueur fixe : le *Chazon Avraham* découpe une
    /// phrase de témoin en plusieurs versets courts là où *Bereshit* suit le
    /// verset biblique. Rapporter à un dénominateur variable fait dire au ratio
    /// ce qu'on a décidé du découpage, pas ce qu'on a écrit d'apparat.
    pub fn pour_mille(&self) -> f64 {
        if self.mots_corps == 0 {
            return 0.0;
        }
        1000.0 * self.gloses as f64 / self.mots_corps as f64
    }

    /// Mots d'explication par mot de corps — le **volume**, non la fréquence.
    ///
    /// Les deux se séparent, et il faut les deux : une unité peut porter tout
    /// le volume attendu en quelques blocs énormes. Le volume dit si l'implicite
    /// a été explicité ; la fréquence dit s'il l'a été *là où il se trouve*.
    pub fn volume(&self) -> f64 {
        if self.mots_corps == 0 {
            return 0.0;
        }
        self.mots_gloses as f64 / self.mots_corps as f64
    }
}

/// Compte les mots d'une chaîne — tout ce qui n'est ni espace ni ponctuation.
fn mots(s: &str) -> usize {
    s.split(|c: char| !(c.is_alphanumeric() || c == '\'' || c == '\u{2019}' || c == '-'))
        .filter(|m| !m.is_empty())
        .count()
}

/// Les mots portés par un arbre d'inline, gloses **exclues**.
fn mots_hors_glose(nodes: &[Inline], total: &mut usize) {
    for n in nodes {
        match n {
            Inline::Text { v }
            | Inline::Term { v, .. }
            | Inline::Shem { v, .. }
            // Un renvoi porte du texte que le lecteur lit : il compte.
            | Inline::Renvoi { v, .. }
            // Une référence aussi — « *Genèse* 4:25 » se lit dans la phrase.
            | Inline::Reference { v, .. } => {
                *total += mots(v)
            }
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Link { children, .. } => mots_hors_glose(children, total),
            // La glose est ce qu'on mesure *contre* le corps : elle n'en fait
            // pas partie.
            Inline::Gloss { .. } => {}
            // Le niveau 3 et l'hébreu ne sont pas de la prose française et
            // fausseraient le dénominateur — un verset dense en niveau 3
            // paraîtrait moins glosé qu'il ne l'est.
            Inline::Translit { .. } | Inline::Heb { .. } | Inline::Break => {}
        }
    }
}

/// Les mots portés par un arbre d'inline, sans distinction — pour l'intérieur
/// d'une glose.
fn mots_tout(nodes: &[Inline], total: &mut usize) {
    for n in nodes {
        match n {
            Inline::Text { v }
            | Inline::Term { v, .. }
            | Inline::Shem { v, .. }
            // Un renvoi porte du texte que le lecteur lit : il compte.
            | Inline::Renvoi { v, .. }
            // Une référence aussi — « *Genèse* 4:25 » se lit dans la phrase.
            | Inline::Reference { v, .. } => {
                *total += mots(v)
            }
            Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Gloss { children }
            | Inline::Link { children, .. } => mots_tout(children, total),
            Inline::Translit { .. } | Inline::Heb { .. } | Inline::Break => {}
        }
    }
}

/// Mesure une unité.
///
/// **Le corps seul, pas les notes de bas de section.** L'apparat détaillé vit
/// dans le pied (§2.7), et il est légitime qu'il soit dense ; le §4.1 parle de
/// ce que le lecteur rencontre *en lisant le verset*. Compter le pied ferait
/// passer pour glosée une unité dont le corps est muet.
pub fn densite(unite: &Chapter) -> Densite {
    let mut mots_corps = 0usize;
    let mut mots_gloses = 0usize;
    let mut gloses = 0usize;
    let mut plus_longue = 0usize;

    for bloc in &unite.blocks {
        pour_chaque_inline(bloc, &mut |n| {
            if let Inline::Gloss { children } = n {
                gloses += 1;
                let mut m = 0usize;
                mots_tout(children, &mut m);
                mots_gloses += m;
                plus_longue = plus_longue.max(m);
            }
        });
        // Le corps se compte bloc par bloc, sans descendre dans les gloses.
        match bloc {
            Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
                mots_hors_glose(nodes, &mut mots_corps)
            }
            Block::Verses { verses } => {
                for v in verses {
                    mots_hors_glose(&v.nodes, &mut mots_corps)
                }
            }
            Block::List { items, .. } => {
                for item in items {
                    mots_hors_glose(item, &mut mots_corps)
                }
            }
            Block::Table { headers, rows } => {
                for c in headers {
                    mots_hors_glose(c, &mut mots_corps)
                }
                for l in rows {
                    for c in l {
                        mots_hors_glose(c, &mut mots_corps)
                    }
                }
            }
            Block::Rule => {}
        }
    }

    Densite {
        unite: unite.id.clone(),
        livre: unite.book_id.clone(),
        versets: unite.verse_count,
        gloses,
        mots_corps,
        mots_gloses,
        plus_longue,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schema::{ChapterKind, Footer, Status, Verse};

    /// Le corpus public n'est jamais desserré : la variable hors de l'atelier
    /// est une erreur, pas un réglage ignoré.
    #[test]
    fn le_plafond_public_ne_se_desserre_pas() {
        assert_eq!(plafond_liens_morts(false, None), Ok(PLAFOND_LIENS_MORTS));
        assert_eq!(
            plafond_liens_morts(false, Some("")),
            Ok(PLAFOND_LIENS_MORTS)
        );
        assert!(plafond_liens_morts(false, Some("1000")).is_err());
    }

    #[test]
    fn workshop_ceiling_loosens_by_a_number() {
        assert_eq!(plafond_liens_morts(true, None), Ok(PLAFOND_LIENS_MORTS));
        assert_eq!(plafond_liens_morts(true, Some(" 1000 ")), Ok(1000));
        assert!(plafond_liens_morts(true, Some("tout")).is_err());
    }

    fn entree(lemma: &str, title: &str, forms: &[&str]) -> GlossaryEntry {
        GlossaryEntry {
            lemma: lemma.into(),
            title: title.into(),
            tagged: true,
            forms: forms.iter().map(|f| (*f).into()).collect(),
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

    /// Une ḥuqqah est livrée et touchable : son lien mort se compte, et la
    /// forme qu'une fiche déclare retombe sur cette fiche.
    #[test]
    fn a_chuqqah_word_opens_or_counts_as_dead() {
        let mut chuqqah = Chuqqah {
            id: "une-chuqqah".into(),
            title: "Une ḥuqqah".into(),
            rank: 1,
            blocks: vec![Block::Para {
                nodes: vec![Inline::Term {
                    v: "ḥasdo".into(),
                    lemma: "ḥasdo".into(),
                }],
            }],
        };
        let glossary = [entree("ḥesed", "ḥesed", &["ḥasdo"])];

        let dead = liens_morts(
            &[],
            &glossary,
            &[],
            std::slice::from_ref(&chuqqah),
            &HashSet::new(),
        );
        assert_eq!(dead.len(), 1);
        assert_eq!(dead[0].ou, "huqqot/une-chuqqah");

        let forms = BTreeMap::from([("ḥasdo".to_string(), "ḥesed".to_string())]);
        canoniser(&mut chuqqah.blocks, &forms);
        assert!(liens_morts(&[], &glossary, &[], &[chuqqah], &HashSet::new()).is_empty());
    }

    /// Le lexique grec est livré à côté du glossaire : sa clé compte, et une
    /// clé grecque sans fiche reste un lien mort.
    #[test]
    fn a_greek_gold_word_lives_only_with_its_card() {
        let chuqqah = Chuqqah {
            id: "une-chuqqah".into(),
            title: "Une ḥuqqah".into(),
            rank: 1,
            blocks: vec![Block::Para {
                nodes: crate::inline::parse_inline("**grec/psukhē|psukhē**"),
            }],
        };
        let dead = |greek_keys: &HashSet<String>| {
            liens_morts(&[], &[], &[], std::slice::from_ref(&chuqqah), greek_keys).len()
        };
        assert_eq!(dead(&HashSet::new()), 1);
        assert_eq!(dead(&HashSet::from(["grc-psukhe".to_string()])), 0);
    }

    fn texte(s: &str) -> Inline {
        Inline::Text { v: s.into() }
    }

    fn shem(lemma: &str, title: &str, definition: Vec<Block>) -> ShemEntry {
        ShemEntry {
            lemma: lemma.into(),
            title: title.into(),
            definition,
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

    fn para(s: &str) -> Block {
        Block::Para {
            nodes: vec![texte(s)],
        }
    }

    // ── Le recouvrement des deux couches ────────────────────────────────────

    #[test]
    fn un_lemme_des_deux_couches_au_meme_corps_est_rapporte_sans_divergence() {
        // Le cas réel de `moreh` : le vault réunit deux Strongs sur une fiche,
        // les deux couches rendent le même corps, et seul le titre distingue le
        // nom propre du concept. Ça se rapporte, ça n'arrête rien.
        let corps = vec![para("celui qui enseigne")];
        let mut g = entree("moreh", "moreh", &[]);
        g.definition = Some(corps.clone());
        let trouves = lemmes_des_deux_couches(&[g], &[shem("moreh", "Moreh", corps)]);
        assert_eq!(trouves.len(), 1);
        assert_eq!(trouves[0].titre_au_glossaire, "moreh");
        assert_eq!(trouves[0].titre_chez_les_shemot, "Moreh");
        assert!(
            trouves[0].memes_blocs,
            "des corps identiques ne doivent pas arrêter le build"
        );
    }

    #[test]
    fn deux_corps_differents_sur_un_lemme_sont_signales_comme_divergents() {
        // Le cas dangereux : le lecteur touche un mot et reçoit l'autre sens.
        let mut g = entree("qeren", "qeren", &[]);
        g.definition = Some(vec![para("la corne, la puissance")]);
        let trouves = lemmes_des_deux_couches(
            &[g],
            &[shem("qeren", "Qeren", vec![para("une ville de Moab")])],
        );
        assert_eq!(trouves.len(), 1);
        assert!(
            !trouves[0].memes_blocs,
            "deux corps différents doivent être signalés : c'est ce qui arrête le build"
        );
    }

    #[test]
    fn une_entree_sans_definition_ne_porte_pas_le_corps_du_shem() {
        // Un intraduisible du §3 est traduit dans le corps et n'a pas de
        // définition livrée. Son absence n'est pas « le même corps » : le
        // lecteur qui touche le nom propre reçoit la fiche du Shem, et rien ne
        // dit que c'est le bon sens.
        let trouves = lemmes_des_deux_couches(
            &[entree("bara", "bara", &[])],
            &[shem("bara", "Bara", vec![para("un roi de Sodome")])],
        );
        assert_eq!(trouves.len(), 1);
        assert!(!trouves[0].memes_blocs);
    }

    #[test]
    fn sans_recouvrement_le_controle_ne_rend_rien() {
        // Le témoin négatif : sans lui, les trois épreuves ci-dessus passeraient
        // avec un contrôle qui signale tout lemme du glossaire.
        let trouves = lemmes_des_deux_couches(
            &[entree("chesed", "chesed", &[])],
            &[shem("qayin", "Qayin", vec![para("le premier né")])],
        );
        assert!(trouves.is_empty());
    }

    fn unite(blocks: Vec<Block>) -> Chapter {
        Chapter {
            id: "essai-1".into(),
            book_id: "essai".into(),
            kind: ChapterKind::Chapter,
            n: 1,
            title: "Essai 1".into(),
            title_nodes: vec![],
            subtitle: None,
            status: Status::Brouillon,
            blocks,
            footer: None,
            verse_count: 1,
            lemmas: vec![],
            source: "essai.md".into(),
            reunions: Vec::new(),
        }
    }

    /// **Le contrôle doit voir une liste, une citation et un tableau.**
    ///
    /// C'est sa raison d'être : les parcours existants n'inspectent que
    /// `Heading`, `Para` et `Verses`. Une fiche de lexique écrite en liste — et
    /// le §2.5 ter les autorise depuis le 30 août — y serait invisible, et le
    /// contrôle rendrait `0` sur un corpus plein de liens morts.
    #[test]
    fn les_blocs_que_les_autres_parcours_oublient_sont_visites() {
        let mort = |l: &str| Inline::Term {
            v: l.into(),
            lemma: l.into(),
        };
        let u = unite(vec![
            Block::List {
                ordered: false,
                items: vec![vec![mort("dans-une-liste")]],
            },
            Block::Quote {
                nodes: vec![mort("dans-une-citation")],
            },
            Block::Table {
                headers: vec![vec![mort("dans-un-en-tete")]],
                rows: vec![vec![vec![mort("dans-une-cellule")]]],
            },
        ]);
        let morts = liens_morts(&[&u], &[], &[], &[], &HashSet::new());
        let lemmes: Vec<&str> = morts.iter().map(|m| m.lemme.as_str()).collect();
        assert_eq!(
            lemmes,
            [
                "dans-un-en-tete",
                "dans-une-cellule",
                "dans-une-citation",
                "dans-une-liste"
            ]
        );
    }

    /// **Le lemme canonique est écrit dans le nœud, pas seulement calculé.**
    ///
    /// C'est le défaut que tout ce module a servi à mesurer : la résolution
    /// existait pour compter les occurrences et n'atteignait jamais le nœud
    /// livré. Ce test verrouille l'écriture.
    #[test]
    fn une_forme_flechie_recoit_le_lemme_de_son_entree() {
        let mut blocs = vec![Block::Para {
            nodes: vec![Inline::Term {
                v: "gibborim".into(),
                lemma: "gibborim".into(),
            }],
        }];
        let formes = BTreeMap::from([("gibborim".to_string(), "gibbor".to_string())]);
        canoniser(&mut blocs, &formes);
        let Block::Para { nodes } = &blocs[0] else {
            unreachable!()
        };
        let Inline::Term { v, lemma } = &nodes[0] else {
            unreachable!()
        };
        assert_eq!(lemma, "gibbor", "le lemme doit être canonique");
        assert_eq!(v, "gibborim", "l'affichage ne doit pas bouger");
    }

    /// La canonisation descend dans les gloses et les pieds comme le reste :
    /// un intraduisible expliqué dans une glose est touchable lui aussi.
    #[test]
    fn la_canonisation_descend_dans_les_gloses() {
        let mut blocs = vec![Block::Para {
            nodes: vec![Inline::Gloss {
                children: vec![Inline::Term {
                    v: "mal'akhim".into(),
                    lemma: "malakhim".into(),
                }],
            }],
        }];
        canoniser(
            &mut blocs,
            &BTreeMap::from([("malakhim".into(), "malakh".into())]),
        );
        let Block::Para { nodes } = &blocs[0] else {
            unreachable!()
        };
        let Inline::Gloss { children } = &nodes[0] else {
            unreachable!()
        };
        let Inline::Term { lemma, .. } = &children[0] else {
            unreachable!()
        };
        assert_eq!(lemma, "malakh");
    }

    /// **Le pied de section est livré, donc il est mesuré.**
    ///
    /// Ce test verrouille le défaut qui a failli passer : le contrôle ne
    /// regardait que `blocks`, et un lien mort écrit dans les notes de bas de
    /// section restait invisible. `bereshit.json` en porte 170 par ses seuls
    /// pieds.
    #[test]
    fn le_pied_de_section_est_mesure_comme_le_corps() {
        let mut u = unite(vec![]);
        u.footer = Some(Footer {
            version: None,
            locked: false,
            notes: vec![Block::Para {
                nodes: vec![Inline::Term {
                    v: "dans-le-pied".into(),
                    lemma: "dans-le-pied".into(),
                }],
            }],
        });
        let morts = liens_morts(&[&u], &[], &[], &[], &HashSet::new());
        assert_eq!(morts.len(), 1);
        assert_eq!(morts[0].lemme, "dans-le-pied");
    }

    /// **Éprouvé sur un cas dont on connaît la réponse.** Un lemme vivant ne
    /// doit rien produire — sans quoi le contrôle crierait toujours, et une
    /// garde qui crie toujours ne garde plus rien.
    #[test]
    fn un_lemme_vivant_ne_produit_aucun_signalement() {
        let u = unite(vec![Block::Verses {
            verses: vec![Verse {
                n: 1,
                nodes: vec![Inline::Term {
                    v: "chesed".into(),
                    lemma: "chesed".into(),
                }],
            }],
        }]);
        let entree = entree("chesed", "chesed", &["chesed"]);
        assert!(liens_morts(&[&u], &[entree], &[], &[], &HashSet::new()).is_empty());
    }

    /// Le cœur du défaut : la forme fléchie est **déclarée**, donc l'entrée
    /// existe, et le lien meurt quand même parce que le lemme émis est la
    /// forme et non le lemme canonique. La piste doit le dire.
    #[test]
    fn une_forme_declaree_qui_meurt_porte_son_entree_reelle() {
        let u = unite(vec![Block::Para {
            nodes: vec![Inline::Term {
                v: "gibborim".into(),
                lemma: "gibborim".into(),
            }],
        }]);
        let entree = entree("gibbor", "gibbor", &["gibbor", "gibborim", "gibor"]);
        let morts = liens_morts(&[&u], &[entree], &[], &[], &HashSet::new());
        assert_eq!(morts.len(), 1);
        assert_eq!(morts[0].entree_reelle.as_deref(), Some("gibbor"));
    }

    /// L'apostrophe est le cas qu'aucune traversée de `forms` ne rattraperait :
    /// `forms` garde `mal'akhim`, le nœud porte `malakhim`. La piste doit le
    /// retrouver quand même, parce qu'on slugifie **les deux côtés**.
    #[test]
    fn la_piste_slugifie_aussi_la_forme_declaree() {
        let u = unite(vec![Block::Para {
            nodes: vec![Inline::Term {
                v: "mal'akhim".into(),
                lemma: "malakhim".into(),
            }],
        }]);
        let entree = entree("malakh", "mal'akh", &["mal'akh", "mal'akhim"]);
        let morts = liens_morts(&[&u], &[entree], &[], &[], &HashSet::new());
        assert_eq!(morts[0].entree_reelle.as_deref(), Some("malakh"));
    }

    /// Une glose ne compte pas dans le corps, et le corps ne compte pas dans la
    /// glose : c'est tout le sens d'un rapport entre les deux.
    #[test]
    fn la_glose_ne_se_compte_pas_dans_le_corps() {
        let u = unite(vec![Block::Verses {
            verses: vec![Verse {
                n: 1,
                nodes: vec![
                    texte("un deux trois"),
                    Inline::Gloss {
                        children: vec![texte("quatre cinq")],
                    },
                ],
            }],
        }]);
        let d = densite(&u);
        assert_eq!(d.mots_corps, 3);
        assert_eq!(d.mots_gloses, 2);
        assert_eq!(d.gloses, 1);
        assert_eq!(d.plus_longue, 2);
    }

    /// **Le piège du zéro, éprouvé de front.**
    ///
    /// Un compteur de liens morts qui rend `0` parce que son entrée est vide se
    /// lit exactement comme un corpus sain — et un zéro est ce qu'on vérifie le
    /// moins, puisqu'il ressemble à une absence et qu'une absence ne se relit
    /// pas. Le contrôle doit donc rendre `0` sur du vide **et** rendre autre
    /// chose dès qu'il y a quelque chose à trouver, sans quoi il ne mesure rien.
    #[test]
    fn un_corpus_vide_et_un_corpus_fautif_ne_rendent_pas_le_meme_zero() {
        assert!(liens_morts(&[], &[], &[], &[], &HashSet::new()).is_empty());

        let u = unite(vec![Block::Para {
            nodes: vec![Inline::Term {
                v: "inconnu".into(),
                lemma: "inconnu".into(),
            }],
        }]);
        assert_eq!(liens_morts(&[&u], &[], &[], &[], &HashSet::new()).len(), 1);
    }

    /// **Le contrôle de densité, retourné contre un cas connu.**
    ///
    /// Une unité qui porte la moitié de la fréquence de la référence doit
    /// passer ; une unité qui n'en porte que le quart doit être signalée. Sans
    /// cette épreuve, un seuil mal branché laisserait tout passer en silence —
    /// et c'est le cas exact où l'on ne le verrait jamais, puisque le rapport
    /// dirait « aucune unité signalée ».
    #[test]
    fn le_seuil_de_densite_separe_bien_les_deux_cotes() {
        // Une unité de 100 mots de corps, avec n gloses d'un mot.
        let fabrique = |id: &str, n: usize| {
            let mut nodes = vec![texte(&"mot ".repeat(100))];
            for _ in 0..n {
                nodes.push(Inline::Gloss {
                    children: vec![texte("glose")],
                });
            }
            let mut u = unite(vec![Block::Para { nodes }]);
            u.id = id.into();
            u
        };
        let reference = densite(&fabrique(REFERENCE, 8)); // 80 pour mille
        let moitie = densite(&fabrique("moitie", 5)); // 50 — au-dessus du seuil
        let quart = densite(&fabrique("quart", 2)); // 20 — en dessous
        assert_eq!(reference.pour_mille().round(), 80.0);
        assert_eq!(moitie.pour_mille().round(), 50.0);
        assert_eq!(quart.pour_mille().round(), 20.0);
        // Le seuil vit dans `build.rs` ; on éprouve ici la grandeur sur
        // laquelle il s'appuie, qui est la seule chose que ce module possède.
        assert!(moitie.pour_mille() > reference.pour_mille() / 2.0);
        assert!(quart.pour_mille() < reference.pour_mille() / 2.0);
    }

    /// Le niveau 3 est hors du dénominateur : sinon une unité dense en
    /// translittérations paraîtrait moins glosée qu'elle ne l'est.
    #[test]
    fn le_niveau_trois_ne_gonfle_pas_le_denominateur() {
        let u = unite(vec![Block::Para {
            nodes: vec![
                texte("un deux"),
                Inline::Translit {
                    translit: "chesed".into(),
                    hebrew: "חֶסֶד".into(),
                    cible: None,
                    trailing: None,
                },
            ],
        }]);
        assert_eq!(densite(&u).mots_corps, 2);
    }
}

#[cfg(test)]
mod epreuves_du_niveau_trois {
    use super::*;
    use crate::schema::{ChapterKind, Status, Verse};

    fn translit(cible: Option<CibleDuNiveauTrois>) -> Inline {
        Inline::Translit {
            translit: "chesed".into(),
            hebrew: "חֶסֶד".into(),
            cible,
            trailing: None,
        }
    }

    fn unite(noeuds_du_titre: Vec<Inline>, corps: Vec<Inline>) -> Chapter {
        Chapter {
            id: "bereshit-1".into(),
            book_id: "bereshit".into(),
            kind: ChapterKind::Chapter,
            n: 1,
            title: "Bereshit 1".into(),
            title_nodes: noeuds_du_titre,
            subtitle: None,
            status: Status::Locked,
            blocks: vec![Block::Verses {
                verses: vec![Verse { n: 1, nodes: corps }],
            }],
            footer: None,
            verse_count: 1,
            lemmas: vec![],
            source: "bereshit-1.md".into(),
            reunions: Vec::new(),
        }
    }

    /// **Le contrôle doit pouvoir rougir sur la cible.**
    ///
    /// Aujourd'hui l'invariant tient par construction : `niveau_trois` monte son
    /// index sur les entrées *livrées*, donc il ne peut pas écrire un lemme
    /// absent du fichier. Mais c'est une propriété du code d'aujourd'hui, pas du
    /// fichier livré — et un contrôle qui ne mesure que ce qui ne peut pas
    /// arriver ne mesure rien. Celui-ci pose la question de la liseuse.
    #[test]
    fn une_cible_absente_de_l_index_livre_est_un_lien_mort() {
        let u = unite(
            vec![],
            vec![translit(Some(CibleDuNiveauTrois::Term {
                lemma: "chesed".into(),
            }))],
        );
        let morts = liens_morts(&[&u], &[], &[], &[], &HashSet::new());

        assert_eq!(morts.len(), 1);
        assert_eq!(morts[0].lemme, "chesed");
        assert_eq!(morts[0].couche, "term");
    }

    /// Et une translittération inerte n'est pas un lien mort : elle ne promet
    /// rien. Confondre les deux ferait rougir le build sur 1257 nœuds corrects.
    #[test]
    fn une_translitteration_sans_cible_n_est_pas_un_lien_mort() {
        let u = unite(vec![], vec![translit(None)]);
        assert!(liens_morts(&[&u], &[], &[], &[], &HashSet::new()).is_empty());
    }

    /// **Le titre d'une unité est livré comme son corps.** Un parcours restreint
    /// qui l'oublierait laisserait le niveau 3 inerte là et touchable ailleurs,
    /// sans qu'aucun nombre ne bouge — la forme silencieuse de l'oubli.
    #[test]
    fn une_cible_dans_le_titre_compte_hors_de_portee() {
        let u = unite(
            vec![translit(Some(CibleDuNiveauTrois::Shem {
                lemma: "noach".into(),
            }))],
            vec![],
        );
        assert_eq!(hors_de_portee(&[&u]), 1);
    }
}
