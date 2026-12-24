//! Les chuqqot — les énoncés permanents, et ce qui décide qu'ils sortent.
//!
//! ## Ce qu'une chuqqah est, et pourquoi elle ne se distribue pas comme un
//! chapitre
//!
//! De *chaqaq* (חָקַק), graver dans la pierre. Une chuqqah énonce ce que
//! l'ontologie hébraïque tient pour **établi**, opposable partout — ni une
//! opinion qu'on défend, ni un commentaire qui accompagne un texte.
//!
//! Un chapitre de traduction en cours voyage avec sa mention « Brouillon — en
//! attente de validation », et c'est honnête : le lecteur sait où il met les
//! pieds, et le texte s'améliore sous ses yeux.
//!
//! **Un énoncé permanent « en attente de validation » se contredit
//! lui-même.** C'est la raison de la règle ci-dessous, et elle vient de
//! l'auteur — arbitrée le 9 septembre 2026 : *« encore pour une traduction,
//! mais pour une chuqqah je suis moins chaud »*.
//!
//! ## La garde est ici, dans la lecture, et pas ailleurs
//!
//! Elle aurait pu s'écrire comme un filtre au moment d'écrire `dist/`. Ç'aurait
//! été une garde **ajoutée**, donc une garde qu'un chemin d'émission futur peut
//! contourner sans le savoir : il suffirait d'écrire les chuqqot depuis un
//! second endroit et d'oublier le filtre.
//!
//! Ici, le brouillon **n'entre jamais dans la valeur publiée**. Il n'y a rien à
//! contourner : ce que ce module rend est déjà ce qui sort. Le reste — le
//! compte de ce qui attend — part au rapport, qui est fait pour ça.
//!
//! ## Ce que le rapport reçoit, et pourquoi il le reçoit
//!
//! Une chuqqah retenue n'est pas une anomalie, c'est du travail en cours. Mais
//! si rien ne le dit, six textes écrits restent invisibles à qui décide quoi
//! valider — et c'est exactement ce qui s'est passé : le pipeline ne lisait
//! même pas leur dossier, et l'onglet de l'app annonçait « ils ne sont pas
//! encore écrits » alors qu'ils l'étaient.

use std::path::Path;

use crate::schema::Status;
use crate::schema::{Block, Chuqqah};

/// Ce que la lecture rend : ce qui sort, et ce qui attend.
#[derive(Debug, Default)]
pub struct Lecture {
    /// Les chuqqot **validées**, dans l'ordre de lecture. C'est ce qui part.
    pub publiees: Vec<Chuqqah>,
    /// Les titres de celles qui attendent leur validation, pour le rapport.
    ///
    /// Des titres et non des textes : le rapport dit qu'elles existent et
    /// lesquelles, il ne les recopie pas. Y verser la prose ferait passer par
    /// un fichier de diagnostic ce qu'on vient de décider de ne pas publier.
    pub en_attente: Vec<String>,
    /// Ce qui ne s'accorde pas entre la liste d'ordre de l'introduction et les
    /// textes lus, pour le rapport.
    pub ecarts: Ecarts,
}

/// Les désaccords entre l'ordre déclaré et ce qui a été lu.
///
/// Ni l'un ni l'autre n'arrête la construction : un texte hors de la liste se
/// range à la fin, un item sans texte ne range rien. Mais **rien ne le
/// montrerait à l'écran** — l'ordre paraît juste tant qu'on ne compare pas —,
/// donc le rapport le dit.
#[derive(Debug, Default)]
pub struct Ecarts {
    /// Les titres des textes publiés que la liste ne nomme pas.
    pub hors_liste: Vec<String>,
    /// Les items de la liste qui ne commencent par aucun titre publié.
    pub orphelins: Vec<String>,
}

/// Lit les arbres demandés, et ne rend publiable que ce qui doit sortir.
///
/// `vault` est la racine du vault, `corpus` celle d'où se lisent les arbres du
/// corpus (`config::corpus_root`) ; `arbres` la table de `config::arbres`, dont
/// l'ordre ne décide que d'un doublon — c'est le nom de l'état qui décide de
/// la sortie, jamais la position.
///
/// ## Les deux rangements
///
/// Depuis le 16 décembre 2026, les ḥuqqot vivent **à côté du corpus**, comme
/// lui en trois arbres : `huqqot/{locked,brouillons,in-writing}/`. Décision de
/// l'auteur : « au même niveau que corpus ». L'ancien rangement,
/// `{arbre}/chuqqot/`, reste lu pendant la transition — le vault déménage
/// avant que toutes les branches de ce dépôt ne portent ce code.
pub fn lire(vault: &Path, corpus: &Path, arbres: &[(Status, &str)]) -> Lecture {
    let mut lecture = Lecture::default();
    let mut deja_publiees = std::collections::HashSet::new();
    let mut liste_d_ordre: Option<Vec<String>> = None;

    for (status, dossier) in arbres {
        let mut fichiers: Vec<_> = [
            crate::config::dossier_d_arbre(&vault.join(crate::config::HUQQOT), dossier),
            crate::config::dossier_d_arbre(corpus, dossier).join(crate::config::CHUQQOT),
        ]
        .iter()
        .filter_map(|chemin| std::fs::read_dir(chemin).ok())
        .flat_map(|entrees| entrees.flatten().map(|e| e.path()))
        .filter(|p| p.extension().is_some_and(|x| x == "md"))
        .collect();
        // Trié : l'ordre d'un `read_dir` n'est pas un ordre, et deux builds du
        // même vault doivent rendre le même fichier.
        fichiers.sort();

        for fichier in fichiers {
            let Ok(texte) = std::fs::read_to_string(&fichier) else {
                continue;
            };
            let nom = fichier
                .file_stem()
                .map(|s| s.to_string_lossy().into_owned())
                .unwrap_or_default();
            let titre = titre_de(&texte).unwrap_or_else(|| nom.clone());

            // **Le brouillon s'arrête ici**, donc aucun chemin d'écriture ne
            // peut le reprendre par mégarde. Le verrouillé sort au public ;
            // l'atelier sort aussi, mais `in-writing` n'est lu que quand
            // l'atelier est demandé (`config::arbres`) — le paquet de l'atelier,
            // servi au droit atelier, jamais `dist/` public.
            //
            // L'atelier s'arrêtait avec le brouillon jusqu'au 16 décembre 2026.
            // Décision de l'auteur : « ce qui est en in-writing est accessible
            // à ceux qui ont l'entitlement atelier », comme le corpus.
            //
            // Un `match` et non un `!=` : en ajouter un statut ne compile pas
            // avant qu'on ait dit ce qu'il devient.
            match status {
                Status::Locked | Status::Atelier => {}
                Status::Brouillon => {
                    lecture.en_attente.push(titre);
                    continue;
                }
            }

            // Un même énoncé verrouillé et repris en atelier, ou resté dans
            // les deux rangements, ne sort qu'une fois : le premier arbre lu
            // gagne, et `TREES` met le verrouillé en tête.
            let id = crate::inline::slugify(&nom);
            if !deja_publiees.insert(id.clone()) {
                continue;
            }

            let rank = rang_de(&nom);
            if rank == 0 && liste_d_ordre.is_none() {
                liste_d_ordre = Some(liste_d_ordre_de(&texte));
            }

            lecture.publiees.push(Chuqqah {
                id,
                rank,
                title: titre,
                blocks: blocs_de(&texte),
            });
        }
    }

    if let Some(items) = liste_d_ordre.filter(|items| !items.is_empty()) {
        lecture.ecarts = ranger_selon(&mut lecture.publiees, &items);
    }

    lecture
        .publiees
        .sort_by(|a, b| a.rank.cmp(&b.rank).then(a.id.cmp(&b.id)));
    lecture.en_attente.sort();
    lecture
}

/// Le titre, lu de la première ligne `# `.
///
/// Et non du nom de fichier : `les-quatre-modes-de-presence` n'est pas « Les
/// quatre modes de présence d'ʾAdonai dans l'ʿolam ». Le même défaut a été
/// corrigé pour la feuille de prononciation, dont le titre venait du stem.
fn titre_de(texte: &str) -> Option<String> {
    texte
        .lines()
        .find_map(|l| l.trim().strip_prefix("# "))
        .map(|t| t.trim().to_string())
}

/// Le rang tiré du nom : seule l'introduction en porte un.
///
/// `chuqqot-0-intro` ouvre la série. Les autres ne portent aucun numéro, et
/// c'est délibéré : leur rang est déclaré par la liste d'ordre de
/// l'introduction (`ranger_selon`), et un ordre écrit à la fois dans un nom de
/// fichier et dans une liste finirait par diverger.
fn rang_de(nom: &str) -> u32 {
    nom.strip_prefix("chuqqot-")
        .and_then(|reste| reste.split('-').next())
        .and_then(|n| n.parse().ok())
        .unwrap_or(u32::MAX)
}

/// La liste d'ordre : la **première liste numérotée** de l'introduction.
///
/// Repérée par sa forme et non par le titre de sa section. Le titre est de la
/// prose de l'auteur, il peut se reformuler sans que l'ordre change ; un
/// pipeline qui le chercherait se tairait le jour de la retouche. Les autres
/// listes de l'introduction sont à puces.
///
/// Les items sont rendus **bruts**, balisage compris : on les compare aux
/// lignes `# ` telles qu'elles sont écrites, sans rien interpréter.
fn liste_d_ordre_de(texte: &str) -> Vec<String> {
    let mut items = Vec::new();
    for ligne in texte.lines() {
        match item_numerote(ligne) {
            Some(item) => items.push(item.to_string()),
            None if items.is_empty() => {}
            // Une ligne blanche ou une suite d'item ne ferme pas la liste ;
            // un paragraphe qui reprend à gauche, si.
            None if ligne.trim().is_empty() || ligne.starts_with(' ') => {}
            None => break,
        }
    }
    items
}

/// `12. Le texte` → `Le texte`.
fn item_numerote(ligne: &str) -> Option<&str> {
    let reste = ligne.trim_start();
    let chiffres = reste.len() - reste.trim_start_matches(|c: char| c.is_ascii_digit()).len();
    if chiffres == 0 {
        return None;
    }
    let apres = &reste[chiffres..];
    let apres = apres
        .strip_prefix('.')
        .or_else(|| apres.strip_prefix(')'))?;
    let texte = apres.strip_prefix(' ')?;
    Some(texte.trim())
}

/// Donne à chaque texte le rang de l'item qui commence par son titre.
///
/// **Un préfixe, et le plus long gagne.** Un item est le titre suivi de ce que
/// la liste en dit ; un séparateur ne suffirait pas à les couper, puisqu'un
/// titre peut porter lui-même un tiret ou un point. Et si deux titres
/// commencent pareil, c'est le plus long qui décrit l'item.
///
/// Le préfixe doit s'arrêter à une frontière de mot : sans cela, « Second »
/// prendrait l'item « Secondaire… ».
///
/// L'introduction garde son rang 0. Ce que la liste ne nomme pas passe à la
/// fin, par ordre alphabétique, et le rapport le dit.
fn ranger_selon(publiees: &mut [Chuqqah], items: &[String]) -> Ecarts {
    let mut ecarts = Ecarts::default();
    let mut rang_par_index: Vec<Option<u32>> = vec![None; publiees.len()];

    for (position, item) in items.iter().enumerate() {
        let elu = publiees
            .iter()
            .enumerate()
            .filter(|(_, c)| c.rank != 0 && commence_par_le_titre(item, &c.title))
            .max_by_key(|(_, c)| c.title.len())
            .map(|(index, _)| index);
        match elu {
            Some(index) => {
                // Un texte nommé deux fois garde sa première place.
                let rang = &mut rang_par_index[index];
                if rang.is_none() {
                    *rang = Some(u32::try_from(position + 1).unwrap_or(u32::MAX - 1));
                }
            }
            None => ecarts.orphelins.push(item.clone()),
        }
    }

    for (chuqqah, rang) in publiees.iter_mut().zip(rang_par_index) {
        if chuqqah.rank == 0 {
            continue;
        }
        match rang {
            Some(r) => chuqqah.rank = r,
            None => {
                chuqqah.rank = u32::MAX;
                ecarts.hors_liste.push(chuqqah.title.clone());
            }
        }
    }
    ecarts.hors_liste.sort();
    ecarts
}

fn commence_par_le_titre(item: &str, titre: &str) -> bool {
    if titre.is_empty() {
        return false;
    }
    item.strip_prefix(titre)
        .is_some_and(|reste| !reste.starts_with(char::is_alphanumeric))
}

/// Le corps, découpé en blocs comme une fiche de lexique.
///
/// Les chuqqot emploient exactement le même vocabulaire que le reste du
/// corpus — titres, `**intraduisibles**`, `==accentuations==`, niveau 3. Leur
/// écrire un analyseur à elles donnerait deux grammaires pour une seule langue,
/// et elles divergeraient à la première correction.
fn blocs_de(texte: &str) -> Vec<Block> {
    crate::reference::blocs_de_prose(texte)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Un dossier temporaire qui se range tout seul.
    ///
    /// **Sans dépendance neuve.** Ce dépôt n'a aucune `dev-dependency`, et
    /// l'espace disque y est un sujet qui a déjà coûté une journée — un
    /// `tempfile` de plus dans l'arbre des paquets pour six épreuves ne se
    /// paie pas. Le `Drop` fait le ménage ; si l'épreuve panique, il passe
    /// quand même.
    struct Dossier(std::path::PathBuf);

    impl Dossier {
        fn neuf() -> Self {
            use std::sync::atomic::{AtomicU32, Ordering};
            static SUIVANT: AtomicU32 = AtomicU32::new(0);
            let chemin = std::env::temp_dir().join(format!(
                "ont-chuqqot-{}-{}",
                std::process::id(),
                SUIVANT.fetch_add(1, Ordering::Relaxed)
            ));
            let _ = std::fs::remove_dir_all(&chemin);
            std::fs::create_dir_all(&chemin).expect("le dossier temporaire");
            Self(chemin)
        }

        fn path(&self) -> &std::path::Path {
            &self.0
        }
    }

    impl Drop for Dossier {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    /// Un vault de papier : deux arbres, et ce qu'on veut y mettre.
    fn vault(locked: &[(&str, &str)], brouillons: &[(&str, &str)]) -> Dossier {
        let racine = Dossier::neuf();
        for (arbre, fichiers) in [("locked", locked), ("brouillons", brouillons)] {
            let dossier = racine.path().join(arbre).join("chuqqot");
            std::fs::create_dir_all(&dossier).expect("le dossier");
            for (nom, contenu) in fichiers {
                std::fs::write(dossier.join(format!("{nom}.md")), contenu).expect("le fichier");
            }
        }
        racine
    }

    const ARBRES: [(Status, &str); 2] = [
        (Status::Locked, "locked"),
        (Status::Brouillon, "brouillons"),
    ];

    /// Les trois arbres, pour éprouver que l'atelier reste en attente.
    const AVEC_ATELIER: [(Status, &str); 3] = [
        (Status::Locked, "locked"),
        (Status::Brouillon, "brouillons"),
        (Status::Atelier, "in-writing"),
    ];

    /// Un vault de papier qui porte aussi un atelier.
    fn vault_avec_atelier(atelier: &[(&str, &str)]) -> Dossier {
        let racine = vault(&[], &[]);
        let dossier = racine.path().join("in-writing").join("chuqqot");
        std::fs::create_dir_all(&dossier).expect("le dossier");
        for (nom, contenu) in atelier {
            std::fs::write(dossier.join(format!("{nom}.md")), contenu).expect("le fichier");
        }
        racine
    }

    /// **Une ḥuqqah d'atelier sort, quand l'atelier est demandé.**
    ///
    /// Renversée le 16 décembre 2026, sur décision de l'auteur : l'in-writing
    /// des ḥuqqot est servi au droit atelier, comme celui du corpus. Elle
    /// disait avant « l'atelier ne sort pas davantage qu'un brouillon ».
    #[test]
    fn une_chuqqah_d_atelier_sort_quand_l_atelier_est_demande() {
        let v = vault_avec_atelier(&[("en-cours", "# En cours\n\nPas encore.\n")]);
        let lu = lire(v.path(), v.path(), &AVEC_ATELIER);

        let titres: Vec<_> = lu.publiees.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(titres, ["En cours"]);
        assert!(lu.en_attente.is_empty(), "{:?}", lu.en_attente);
    }

    /// Et l'atelier n'est **pas même lu** quand on ne le demande pas.
    ///
    /// Distinct de l'épreuve précédente : celle-là dit « lu, et refusé » ; celle-ci
    /// dit « pas dans la liste, donc jamais ouvert ». Les deux comptent, parce
    /// qu'elles tombent pour des raisons différentes — l'une si le `match`
    /// change, l'autre si `arbres()` se met à inclure l'atelier par défaut.
    #[test]
    fn sans_l_atelier_dans_la_liste_il_n_est_pas_lu() {
        let v = vault_avec_atelier(&[("en-cours", "# En cours\n\nPas encore.\n")]);
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert!(lu.publiees.is_empty(), "{:?}", lu.publiees);
        assert!(
            lu.en_attente.is_empty(),
            "l'atelier a été lu alors qu'il n'était pas demandé : {:?}",
            lu.en_attente
        );
    }

    /// **Le cœur de la garde.** Une chuqqah en brouillon ne devient jamais un
    /// `Chuqqah` : il n'y a rien à filtrer plus loin, donc rien à oublier de
    /// filtrer.
    #[test]
    fn une_chuqqah_en_brouillon_ne_sort_pas() {
        let v = vault(
            &[],
            &[("les-quatre-modes", "# Les quatre modes\n\nL'énoncé.\n")],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert!(lu.publiees.is_empty(), "{:?}", lu.publiees);
        assert_eq!(lu.en_attente, ["Les quatre modes"]);
    }

    /// Et l'épreuve qui rend la précédente utile : validée, elle sort. Sans
    /// celle-ci, un lecteur qui ne rendrait **jamais** rien passerait aussi.
    #[test]
    fn une_chuqqah_validee_sort() {
        let v = vault(&[("yhwh-ha-maqom", "# YHWH ha-Maqom\n\nLe lieu.\n")], &[]);
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(lu.publiees.len(), 1);
        assert_eq!(lu.publiees[0].id, "yhwh-ha-maqom");
        assert_eq!(lu.publiees[0].title, "YHWH ha-Maqom");
        assert!(lu.en_attente.is_empty());
    }

    /// **Le même nom des deux côtés.** Le vault miroite ses arbres : une
    /// chuqqah en cours de validation existe aux deux endroits le temps du
    /// passage. C'est la validée qui sort, et une seule fois.
    #[test]
    fn le_meme_nom_des_deux_cotes_ne_sort_qu_une_fois() {
        let v = vault(
            &[("yhwh-ha-maqom", "# La version validée\n\nA.\n")],
            &[("yhwh-ha-maqom", "# La version en cours\n\nB.\n")],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(lu.publiees.len(), 1);
        assert_eq!(lu.publiees[0].title, "La version validée");
        assert_eq!(lu.en_attente, ["La version en cours"]);
    }

    /// Le titre vient de la ligne `# `, jamais du nom de fichier.
    ///
    /// `les-quatre-modes-de-presence` n'est pas « Les quatre modes de présence
    /// d'ʾAdonai dans l'ʿolam ». Le même défaut a été corrigé pour la feuille
    /// de prononciation, dont le titre venait du stem.
    #[test]
    fn le_titre_vient_du_texte() {
        let v = vault(
            &[(
                "les-quatre-modes-de-presence",
                "# Les quatre modes de présence d'**ʾAdonai**\n\nL'énoncé.\n",
            )],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            lu.publiees[0].title,
            "Les quatre modes de présence d'**ʾAdonai**"
        );
    }

    /// L'introduction ouvre la série, les autres suivent.
    #[test]
    fn l_introduction_passe_devant() {
        let v = vault(
            &[
                ("aaa-premiere-alphabetiquement", "# A\n\nx\n"),
                ("chuqqot-0-intro", "# L'introduction\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(lu.publiees[0].title, "L'introduction");
    }

    /// Une introduction de papier, dont la liste d'ordre nomme `items`.
    ///
    /// Entourée d'une liste à puces et de prose : seule la première liste
    /// **numérotée** compte.
    fn introduction(items: &[&str]) -> String {
        let mut texte =
            String::from("# Introduction\n\n- une puce\n- une autre\n\nDe la prose.\n\n");
        for (i, item) in items.iter().enumerate() {
            texte.push_str(&format!("{}. {item}\n", i + 1));
        }
        texte.push_str("\nLa suite.\n\n1. Une seconde liste, qui ne range rien.\n");
        texte
    }

    fn titres(lu: &Lecture) -> Vec<&str> {
        lu.publiees.iter().map(|c| c.title.as_str()).collect()
    }

    /// **L'ordre vient de la liste de l'introduction**, non de l'alphabet.
    #[test]
    fn la_liste_de_l_introduction_decide_l_ordre() {
        let intro = introduction(&[
            "Zéro alphabétiquement dernier. *Ce qu'il ajoute.*",
            "Alpha premier par l'alphabet. *Ce qu'il ajoute.*",
        ]);
        let v = vault(
            &[
                ("chuqqot-0-intro", &intro),
                ("a", "# Alpha premier par l'alphabet\n\nx\n"),
                ("z", "# Zéro alphabétiquement dernier\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            titres(&lu),
            [
                "Introduction",
                "Zéro alphabétiquement dernier",
                "Alpha premier par l'alphabet"
            ]
        );
        assert!(lu.ecarts.hors_liste.is_empty(), "{:?}", lu.ecarts);
        assert!(lu.ecarts.orphelins.is_empty(), "{:?}", lu.ecarts);
    }

    /// Un titre qui porte lui-même un tiret se reconnaît quand même : on
    /// compare un préfixe, on ne coupe pas sur un séparateur.
    #[test]
    fn un_titre_avec_un_tiret_se_reconnait() {
        let intro = introduction(&[
            "Second titre. *Vient en premier.*",
            "Premier titre — avec un tiret. *Vient ensuite — lui aussi a un tiret.*",
        ]);
        let v = vault(
            &[
                ("chuqqot-0-intro", &intro),
                ("p", "# Premier titre — avec un tiret\n\nx\n"),
                ("s", "# Second titre\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            titres(&lu),
            [
                "Introduction",
                "Second titre",
                "Premier titre — avec un tiret"
            ]
        );
    }

    /// **Deux titres préfixes l'un de l'autre : le plus long gagne.**
    #[test]
    fn le_plus_long_prefixe_gagne() {
        let intro = introduction(&[
            "Titre commun et sa suite. *La version longue.*",
            "Titre commun. *La version courte.*",
        ]);
        let v = vault(
            &[
                ("chuqqot-0-intro", &intro),
                ("court", "# Titre commun\n\nx\n"),
                ("long", "# Titre commun et sa suite\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            titres(&lu),
            ["Introduction", "Titre commun et sa suite", "Titre commun"]
        );
        assert!(lu.ecarts.orphelins.is_empty(), "{:?}", lu.ecarts);
    }

    /// Le balisage se compare tel qu'il est écrit, des deux côtés.
    #[test]
    fn le_balisage_se_compare_brut() {
        let intro = introduction(&[
            "Un **mot** en gras. *Premier.*",
            "Un *mot* en italique. *Second.*",
        ]);
        let v = vault(
            &[
                ("chuqqot-0-intro", &intro),
                ("a", "# Un *mot* en italique\n\nx\n"),
                ("b", "# Un **mot** en gras\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            titres(&lu),
            ["Introduction", "Un **mot** en gras", "Un *mot* en italique"]
        );
    }

    /// Un préfixe s'arrête à une frontière de mot : « Second » ne prend pas
    /// l'item « Secondaire ».
    #[test]
    fn un_prefixe_s_arrete_a_un_mot() {
        let intro = introduction(&["Secondaire. *Un autre texte.*"]);
        let v = vault(
            &[("chuqqot-0-intro", &intro), ("s", "# Second\n\nx\n")],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(lu.ecarts.hors_liste, ["Second"]);
        assert_eq!(lu.ecarts.orphelins, ["Secondaire. *Un autre texte.*"]);
    }

    /// **Ce que la liste ne nomme pas passe à la fin, par l'alphabet, et se
    /// signale** ; un item sans texte se signale aussi.
    #[test]
    fn les_ecarts_se_rangent_a_la_fin_et_se_signalent() {
        let intro = introduction(&[
            "Nommé. *Dans la liste.*",
            "Absent du vault. *Aucun texte ne lui répond.*",
        ]);
        let v = vault(
            &[
                ("chuqqot-0-intro", &intro),
                ("n", "# Nommé\n\nx\n"),
                ("y", "# Oublié second\n\nx\n"),
                ("x", "# Oublié premier\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(
            titres(&lu),
            ["Introduction", "Nommé", "Oublié premier", "Oublié second"]
        );
        assert_eq!(lu.ecarts.hors_liste, ["Oublié premier", "Oublié second"]);
        assert_eq!(
            lu.ecarts.orphelins,
            ["Absent du vault. *Aucun texte ne lui répond.*"]
        );
    }

    /// Sans liste numérotée dans l'introduction, rien ne change : l'alphabet,
    /// et aucun écart à signaler.
    #[test]
    fn sans_liste_l_alphabet_reste() {
        let v = vault(
            &[
                ("chuqqot-0-intro", "# Introduction\n\n- une puce\n"),
                ("b", "# Bravo\n\nx\n"),
                ("a", "# Alpha\n\nx\n"),
            ],
            &[],
        );
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert_eq!(titres(&lu), ["Introduction", "Alpha", "Bravo"]);
        assert!(lu.ecarts.hors_liste.is_empty());
        assert!(lu.ecarts.orphelins.is_empty());
    }

    /// Un dossier absent n'est pas une panne : un vault sans chuqqot est un
    /// vault, pas une erreur.
    #[test]
    fn un_vault_sans_chuqqot_se_lit() {
        let racine = Dossier::neuf();
        let lu = lire(racine.path(), racine.path(), &ARBRES);

        assert!(lu.publiees.is_empty());
        assert!(lu.en_attente.is_empty());
    }

    /// Un vault rangé comme le décide le 16 décembre 2026 : `huqqot/` à la
    /// racine, à côté de `corpus/`, avec ses trois arbres.
    fn vault_range(arbres: &[(&str, &str, &str)]) -> Dossier {
        let racine = Dossier::neuf();
        for (arbre, nom, contenu) in arbres {
            let dossier = racine.path().join("huqqot").join(arbre);
            std::fs::create_dir_all(&dossier).expect("le dossier");
            std::fs::write(dossier.join(format!("{nom}.md")), contenu).expect("le fichier");
        }
        racine
    }

    /// Le nouveau rangement se lit — et la règle du 9 septembre y tient : le
    /// verrouillé sort, le brouillon attend.
    #[test]
    fn huqqot_a_cote_du_corpus_se_lit() {
        let v = vault_range(&[
            ("locked", "validee", "# Validée\n\nA.\n"),
            ("brouillons", "en-cours", "# En cours\n\nB.\n"),
        ]);
        let corpus = v.path().join("corpus");
        let lu = lire(v.path(), &corpus, &ARBRES);

        let titres: Vec<_> = lu.publiees.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(titres, ["Validée"]);
        assert_eq!(lu.en_attente, ["En cours"]);
    }

    /// `huqqot/in-writing/` n'est **jamais lu** pour le public.
    ///
    /// C'est la garde qui compte : `dist/` public est servi en clair, sans
    /// jeton. Une ḥuqqah en cours d'écriture n'y entre que si `arbres()` se
    /// met à inclure l'atelier par défaut — et cette épreuve rougit alors.
    #[test]
    fn huqqot_in_writing_ne_sort_pas_au_public() {
        let v = vault_range(&[("in-writing", "en-cours", "# En cours\n\nC.\n")]);
        let lu = lire(v.path(), v.path(), &ARBRES);

        assert!(lu.publiees.is_empty(), "{:?}", lu.publiees);
        assert!(lu.en_attente.is_empty(), "{:?}", lu.en_attente);
    }

    /// Et sort au paquet de l'atelier.
    #[test]
    fn huqqot_in_writing_sort_a_l_atelier() {
        let v = vault_range(&[("in-writing", "en-cours", "# En cours\n\nC.\n")]);
        let lu = lire(v.path(), v.path(), &AVEC_ATELIER);

        let titres: Vec<_> = lu.publiees.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(titres, ["En cours"]);
    }

    /// Un énoncé verrouillé et repris en atelier ne sort qu'une fois, et c'est
    /// le verrouillé : le lecteur de l'atelier ne voit pas deux fois la même
    /// adresse `/fr/chuqqot/{id}`.
    #[test]
    fn verrouillee_et_reprise_en_atelier_ne_sort_qu_une_fois() {
        let v = vault_range(&[
            ("locked", "meme-nom", "# La version validée\n\nA.\n"),
            ("in-writing", "meme-nom", "# La version reprise\n\nB.\n"),
        ]);
        let lu = lire(v.path(), v.path(), &AVEC_ATELIER);

        let titres: Vec<_> = lu.publiees.iter().map(|c| c.title.as_str()).collect();
        assert_eq!(titres, ["La version validée"]);
    }

    /// Les ḥuqqot en attente se lisent sous `drafts/`, et encore sous
    /// `brouillons/` tant que le vault n'a pas changé le nom.
    #[test]
    fn les_huqqot_en_attente_se_lisent_sous_les_deux_noms() {
        let arbres = [(Status::Locked, "locked"), (Status::Brouillon, "drafts")];
        for ancien_ou_nouveau in ["drafts", "brouillons"] {
            let v = vault_range(&[(ancien_ou_nouveau, "en-cours", "# En cours\n\nB.\n")]);
            let lu = lire(v.path(), v.path(), &arbres);

            assert!(lu.publiees.is_empty(), "{:?}", lu.publiees);
            assert_eq!(lu.en_attente, ["En cours"], "sous {ancien_ou_nouveau}/");
        }
    }

    /// Pendant la transition, l'ancien et le nouveau rangement se lisent
    /// ensemble ; un fichier resté des deux côtés ne sort qu'une fois.
    #[test]
    fn les_deux_rangements_se_lisent_ensemble() {
        let v = vault_range(&[("locked", "nouvelle", "# Nouvelle\n\nA.\n")]);
        let ancien = v.path().join("locked").join("chuqqot");
        std::fs::create_dir_all(&ancien).expect("le dossier");
        std::fs::write(ancien.join("ancienne.md"), "# Ancienne\n\nB.\n").expect("le fichier");
        std::fs::write(ancien.join("nouvelle.md"), "# Nouvelle\n\nA.\n").expect("le fichier");
        let lu = lire(v.path(), v.path(), &ARBRES);

        let mut titres: Vec<_> = lu.publiees.iter().map(|c| c.title.as_str()).collect();
        titres.sort();
        assert_eq!(titres, ["Ancienne", "Nouvelle"]);
    }
}
