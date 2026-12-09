//! Ce qu'un **compte** a le droit de voir — et le lire d'un endroit, au lieu de
//! le reposer à chaque écran.
//!
//! # Pourquoi ce module existe
//!
//! **Aucune autorisation n'existait.** `authentifier` répond « qui es-tu »
//! — *authentication* — et le backend n'avait aucune façon de répondre « qu'as-tu
//! le droit de voir » — *authorization*. Tous les comptes étaient donc égaux, et
//! toute donnée servie l'était à tous.
//!
//! Ce qui manquait avait pourtant déjà un nom dans le dépôt. `pipeline/src/config.rs`
//! l'écrit depuis le 9 septembre 2026 :
//!
//! > La distinction visée — une « liseuse d'atelier » qui verrait ce que le
//! > public ne voit pas — n'a jamais existé dans le code.
//!
//! Mesuré le 9 décembre 2026 sur le vault : **183 unités sous `in-writing/`**,
//! contre 60 publiées (35 `locked`, 25 `brouillons`). Les trois quarts du travail
//! de l'auteur ne sont dans aucune liseuse.
//!
//! # Ce qui ne pouvait pas marcher, et pourquoi
//!
//! La voie courte aurait été de publier l'atelier dans `dist/` et de le cacher
//! dans l'app. Elle ne tient pas, parce que le corpus ne passe par aucun jeton —
//! `SourcesUpdater.swift` le tire de `https://ontbible.com/`, en clair, sans
//! en-tête. Un drapeau posé dans la liseuse aurait caché **l'écran** en laissant
//! **le fichier** ouvert à qui connaît l'URL.
//!
//! C'est *security through obscurity*, et c'est précisément la forme de promesse
//! contre laquelle le même commentaire de `config.rs` prévient : « un commentaire
//! faux ne se contente pas d'être inexact : il se cite ». Le droit porte donc sur
//! **l'accès à la donnée**, et la donnée d'atelier ne sera jamais publiée.
//!
//! # Ne pas confondre avec `Capacite`
//!
//! Les deux modules se ressemblent, et répondent à deux questions distinctes :
//!
//! | | la question | qui varie |
//! |---|---|---|
//! | [`Capacite`](super::capacites::Capacite) | ce que **ce déploiement** sait faire | par environnement |
//! | [`Droit`] | ce que **ce compte** a le droit de voir | par lecteur |
//!
//! Une capacité absente est une panne d'installation ; un droit absent est l'état
//! normal de presque tous les comptes. Les mélanger ferait d'un oubli de
//! configuration une élévation de privilège.
//!
//! # Où les droits sont écrits
//!
//! Dans une variable d'environnement, `ONT_DROITS`, lue une fois au démarrage.
//! Pas dans la table, et c'est délibéré : il n'y a ni écran d'administration ni
//! route qui accorde un droit, donc **aucun chemin par lequel un droit
//! s'obtiendrait à l'exécution**. Changer un droit demande un déploiement — ce
//! qui est le bon prix pour une chose dont le seul usage connu est d'ouvrir le
//! texte non relu de l'auteur.

use std::collections::{BTreeMap, BTreeSet};

use serde::{Deserialize, Serialize};

use super::token::UserId;

/// Une chose qu'un compte a le droit de voir, nommée par une clé stable.
///
/// **La clé est le contrat**, comme pour `Capacite` : elle voyage en JSON jusqu'aux
/// trois liseuses. On renomme une variante Rust ; on ne renomme pas une clé sans
/// casser les apps déjà installées.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub enum Droit {
    /// Lire le corpus d'atelier — les unités de `in-writing/`, que `dist/` ne
    /// porte pas et ne portera pas.
    LireLAtelier,
}

impl Droit {
    /// La clé qui voyage. Le `match` est exhaustif à dessein : une variante
    /// neuve ne compile pas tant qu'elle n'a pas sa clé.
    pub const fn cle(self) -> &'static str {
        match self {
            Self::LireLAtelier => "atelier",
        }
    }

    /// Tous les droits, pour qu'une épreuve puisse les parcourir sans en
    /// recopier la liste — une liste recopiée vieillit en silence.
    pub const CONNUS: [Self; 1] = [Self::LireLAtelier];

    /// Le droit que nomme cette clé, ou `None` si aucune ne correspond.
    ///
    /// Rend `None` plutôt que de deviner : une clé mal orthographiée dans la
    /// configuration doit se voir, pas se taire. C'est [`Registre::lire`] qui
    /// la remonte.
    pub fn depuis_la_cle(cle: &str) -> Option<Self> {
        Self::CONNUS.into_iter().find(|d| d.cle() == cle)
    }
}

/// Qui porte quoi — lu une fois au démarrage, puis seulement consulté.
///
/// Un compte **absent du registre n'a aucun droit**, et c'est l'invariant central :
/// le défaut est « rien », jamais « tout ». Une erreur de configuration retire
/// donc un accès au lieu d'en ouvrir un.
#[derive(Debug, Clone, Default)]
pub struct Registre(BTreeMap<String, BTreeSet<Droit>>);

impl Registre {
    /// Lit la déclaration `sujet=droit,droit;sujet=droit`.
    ///
    /// Le `sujet` est le `sub` du jeton — l'identifiant rendu par le fournisseur
    /// d'identité, et **le seul identifiant stable**. Pas le courriel : Apple
    /// sait rendre un relais (*Hide My Email*) que le lecteur peut révoquer, et
    /// un droit accroché à une adresse révocable disparaîtrait sans prévenir.
    ///
    /// Rend aussi **les anomalies**, et c'est le point qui compte : un parseur
    /// qui ignore ce qu'il ne comprend pas rend un registre vide d'où aucun
    /// message ne sort. Une clé au pluriel — `ateliers` — coûterait alors une
    /// heure de recherche sur un comportement correct.
    pub fn lire(declaration: &str) -> (Self, Vec<String>) {
        let mut table: BTreeMap<String, BTreeSet<Droit>> = BTreeMap::new();
        let mut anomalies = Vec::new();

        for entree in declaration
            .split(';')
            .map(str::trim)
            .filter(|e| !e.is_empty())
        {
            let Some((sujet, cles)) = entree.split_once('=') else {
                anomalies.push(format!("entrée sans « = » : {entree:?}"));
                continue;
            };

            let sujet = sujet.trim();
            if sujet.is_empty() {
                anomalies.push(format!("sujet vide : {entree:?}"));
                continue;
            }

            for cle in cles.split(',').map(str::trim).filter(|c| !c.is_empty()) {
                match Droit::depuis_la_cle(cle) {
                    Some(droit) => {
                        table.entry(sujet.to_owned()).or_default().insert(droit);
                    }
                    None => anomalies.push(format!("droit inconnu : {cle:?} (sujet {sujet:?})")),
                }
            }
        }

        (Self(table), anomalies)
    }

    /// Les droits de ce compte — l'ensemble vide s'il n'en porte aucun.
    pub fn de(&self, user: &UserId) -> BTreeSet<Droit> {
        self.0.get(&user.0).cloned().unwrap_or_default()
    }

    /// Ce compte porte-t-il ce droit ?
    pub fn porte(&self, user: &UserId, droit: Droit) -> bool {
        self.0.get(&user.0).is_some_and(|d| d.contains(&droit))
    }

    /// Combien de comptes portent au moins un droit — pour la trace de démarrage.
    ///
    /// Un compte, pas un droit : c'est le nombre qu'on veut voir à zéro quand on
    /// croit avoir configuré quelque chose et que rien ne marche.
    pub fn comptes(&self) -> usize {
        self.0.len()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn qui(sujet: &str) -> UserId {
        UserId(sujet.to_owned())
    }

    #[test]
    fn une_declaration_accorde_le_droit_nomme() {
        let (registre, anomalies) = Registre::lire("gloire=atelier");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(registre.porte(&qui("gloire"), Droit::LireLAtelier));
    }

    /// **L'invariant central.** Le défaut est « rien », jamais « tout ».
    ///
    /// Si cette épreuve rougissait, une erreur de configuration **ouvrirait** un
    /// accès au lieu d'en fermer un — et le texte non relu de l'auteur partirait
    /// à qui passait par là.
    #[test]
    fn un_compte_absent_ne_porte_aucun_droit() {
        let (registre, _) = Registre::lire("gloire=atelier");
        let etranger = qui("quelqu-un-d-autre");

        assert!(!registre.porte(&etranger, Droit::LireLAtelier));
        assert!(registre.de(&etranger).is_empty());

        for droit in Droit::CONNUS {
            assert!(
                !registre.porte(&etranger, droit),
                "un inconnu porte {} — le défaut n'est plus « rien »",
                droit.cle()
            );
        }
    }

    /// Un registre vide est l'état normal, pas une panne.
    #[test]
    fn aucune_declaration_ne_donne_aucun_droit_et_aucune_anomalie() {
        let (registre, anomalies) = Registre::lire("");
        assert_eq!(registre.comptes(), 0);
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(!registre.porte(&qui("gloire"), Droit::LireLAtelier));
    }

    /// ## Ce que le silence coûterait
    ///
    /// Une clé au pluriel est l'erreur qu'on fait vraiment. Sans remontée, le
    /// registre est vide, la route répond `403`, et **rien dans les traces ne
    /// distingue ce cas d'un compte légitimement sans droit** : on cherche dans
    /// le jeton, dans la route, dans l'app, et le défaut est dans un `s`.
    #[test]
    fn une_cle_inconnue_est_remontee_au_lieu_d_etre_ignoree() {
        let (registre, anomalies) = Registre::lire("gloire=ateliers");

        assert_eq!(registre.comptes(), 0, "un droit inventé a été accordé");
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
        assert!(anomalies[0].contains("ateliers"), "{}", anomalies[0]);
        assert!(anomalies[0].contains("gloire"), "{}", anomalies[0]);
    }

    #[test]
    fn une_entree_sans_egal_est_remontee() {
        let (registre, anomalies) = Registre::lire("atelier");
        assert_eq!(registre.comptes(), 0);
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
    }

    /// Un sujet vide accorderait un droit à personne — ou, si la comparaison
    /// glissait un jour, à tout jeton dont le `sub` serait vide.
    #[test]
    fn un_sujet_vide_est_refuse() {
        let (registre, anomalies) = Registre::lire("=atelier");
        assert_eq!(registre.comptes(), 0);
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
        assert!(!registre.porte(&qui(""), Droit::LireLAtelier));
    }

    /// Une anomalie n'annule pas ce qui était valide dans la même déclaration.
    ///
    /// L'inverse — tout jeter au premier défaut — ferait d'une faute de frappe
    /// une extinction silencieuse de tous les droits.
    #[test]
    fn une_anomalie_ne_jette_pas_les_entrees_valides() {
        let (registre, anomalies) = Registre::lire("gloire=atelier; cassee ; autre=atelier");
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
        assert!(registre.porte(&qui("gloire"), Droit::LireLAtelier));
        assert!(registre.porte(&qui("autre"), Droit::LireLAtelier));
    }

    #[test]
    fn les_espaces_et_les_separateurs_ne_changent_rien() {
        let (registre, anomalies) = Registre::lire("  gloire = atelier , atelier ;  ");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert_eq!(registre.de(&qui("gloire")).len(), 1, "doublon non réduit");
    }

    /// Deux droits ne doivent pas partager une clé : la clé est le contrat, et
    /// deux variantes derrière la même clé en rendraient une inatteignable.
    #[test]
    fn chaque_droit_a_une_cle_distincte_et_non_vide() {
        let cles: BTreeSet<&str> = Droit::CONNUS.iter().map(|d| d.cle()).collect();
        assert_eq!(cles.len(), Droit::CONNUS.len(), "deux droits, une clé");
        assert!(cles.iter().all(|c| !c.is_empty()));
    }

    /// Chaque clé doit se relire. Une clé qui ne se retrouve pas par
    /// `depuis_la_cle` serait impossible à accorder par configuration.
    #[test]
    fn chaque_cle_se_relit() {
        for droit in Droit::CONNUS {
            assert_eq!(Droit::depuis_la_cle(droit.cle()), Some(droit));
        }
        assert_eq!(Droit::depuis_la_cle("rien-de-tel"), None);
    }
}
