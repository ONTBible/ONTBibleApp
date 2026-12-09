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

/// Comment une déclaration désigne un compte.
///
/// ## Pourquoi deux façons plutôt qu'une
///
/// L'identifiant interne est sûr et **illisible** : un UUID que son
/// propriétaire doit aller chercher dans un écran de réglages, copier, et
/// recopier sans faute. Demande de l'auteur, le 9 décembre 2026 :
///
/// > « ce qui serait intéressant, c'est de pouvoir utiliser le username unique
/// >   que l'user doit mettre dans son profil — comme ça c'est beaucoup plus
/// >   pratique »
///
/// Il a raison sur l'usage. Mais les deux clés n'ont pas la même nature, et
/// c'est écrit ici pour que personne ne l'oublie :
///
/// | | ce que c'est | ce qui peut arriver |
/// |---|---|---|
/// | [`Sujet::Identifiant`] | une **clé de jointure** — engendrée, immuable | rien |
/// | [`Sujet::NomDUsage`] | une **clé de recherche** — choisie, modifiable | deux comptes peuvent la porter |
///
/// > **Une clé de recherche peut collider. Une clé de jointure ne peut pas.**
///
/// Rien ne garantit aujourd'hui l'unicité du nom d'usage : aucune réservation,
/// aucune écriture conditionnelle. Deux comptes qui choisiraient le même nom
/// recevraient donc tous deux le droit — et le second l'obtiendrait **sans que
/// personne l'ait voulu**.
///
/// La forme est néanmoins offerte, parce que le risque est borné et connu :
/// un droit accordé à un nom ne vaut que pour qui porte ce nom **au moment où
/// il demande**, et la trace le dit. Le rendre sûr demande une réservation de
/// nom côté stockage — le patron du lien d'identité, conditionné par
/// `attribute_not_exists` — et c'est un chantier distinct.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord)]
pub enum Sujet {
    /// L'identifiant interne du compte, tel que `UserId::new()` l'a engendré.
    Identifiant(String),
    /// Le nom d'usage, écrit `@nom` dans la déclaration.
    ///
    /// L'arobase n'est pas décorative : sans elle, rien ne distinguerait un nom
    /// d'usage d'un identifiant mal recopié, et un UUID tronqué serait traité
    /// comme un pseudonyme — donc comparé au profil, donc jamais trouvé, et le
    /// droit manquerait sans dire pourquoi.
    NomDUsage(String),
}

impl Sujet {
    /// Lit un sujet de déclaration — `@nom` ou un identifiant.
    pub fn lire(brut: &str) -> Option<Self> {
        let brut = brut.trim();
        if let Some(nom) = brut.strip_prefix('@') {
            let nom = nom.trim();
            (!nom.is_empty()).then(|| Self::NomDUsage(nom.to_owned()))
        } else {
            (!brut.is_empty()).then(|| Self::Identifiant(brut.to_owned()))
        }
    }
}

/// Qui porte quoi — lu une fois au démarrage, puis seulement consulté.
///
/// Un compte **absent du registre n'a aucun droit**, et c'est l'invariant central :
/// le défaut est « rien », jamais « tout ». Une erreur de configuration retire
/// donc un accès au lieu d'en ouvrir un.
#[derive(Debug, Clone, Default)]
pub struct Registre(BTreeMap<Sujet, BTreeSet<Droit>>);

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
        let mut table: BTreeMap<Sujet, BTreeSet<Droit>> = BTreeMap::new();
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

            let Some(sujet) = Sujet::lire(sujet) else {
                anomalies.push(format!("sujet vide : {entree:?}"));
                continue;
            };

            for cle in cles.split(',').map(str::trim).filter(|c| !c.is_empty()) {
                match Droit::depuis_la_cle(cle) {
                    Some(droit) => {
                        table.entry(sujet.clone()).or_default().insert(droit);
                    }
                    None => anomalies.push(format!("droit inconnu : {cle:?} (sujet {sujet:?})")),
                }
            }
        }

        (Self(table), anomalies)
    }

    /// Les droits de ce compte, identifiant **et** nom d'usage pris ensemble.
    ///
    /// Le nom est `None` quand on ne l'a pas sous la main — au démarrage, ou
    /// pour un appel qui n'a pas lu le profil. On rend alors seulement ce que
    /// l'identifiant accorde, jamais plus.
    ///
    /// ## L'union, et non l'un ou l'autre
    ///
    /// Un compte désigné des deux façons dans la déclaration porte la réunion
    /// de ses droits. Choisir l'une et ignorer l'autre ferait disparaître un
    /// droit selon l'ordre d'écriture — et personne ne verrait pourquoi.
    pub fn de(&self, user: &UserId, nom_d_usage: Option<&str>) -> BTreeSet<Droit> {
        let mut droits = self
            .0
            .get(&Sujet::Identifiant(user.0.clone()))
            .cloned()
            .unwrap_or_default();

        if let Some(nom) = nom_d_usage.map(str::trim).filter(|n| !n.is_empty()) {
            if let Some(par_nom) = self.0.get(&Sujet::NomDUsage(nom.to_owned())) {
                droits.extend(par_nom.iter().copied());
            }
        }
        droits
    }

    /// Ce compte porte-t-il ce droit ?
    pub fn porte(&self, user: &UserId, nom_d_usage: Option<&str>, droit: Droit) -> bool {
        self.de(user, nom_d_usage).contains(&droit)
    }

    /// La déclaration désigne-t-elle au moins un compte par son nom d'usage ?
    ///
    /// Sert à la trace de démarrage : un déploiement qui n'accorde que par
    /// identifiant n'a jamais besoin de lire un profil, et le dire évite de
    /// chercher pourquoi une requête en lit un.
    pub fn designe_par_nom(&self) -> bool {
        self.0.keys().any(|s| matches!(s, Sujet::NomDUsage(_)))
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

    // ── La désignation par nom d'usage ──────────────────────────────────

    /// **La forme que l'auteur a demandée.** `@nom` plutôt qu'un UUID.
    ///
    /// Un identifiant interne est sûr et illisible : il faut aller le chercher
    /// dans un écran, le copier, le recoller sans faute. Le nom d'usage se
    /// tape.
    #[test]
    fn un_nom_d_usage_accorde_le_droit() {
        let (registre, anomalies) = Registre::lire("@gloiiire=atelier");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(registre.porte(&qui("peu-importe"), Some("gloiiire"), Droit::LireLAtelier));
    }

    /// **L'arobase n'est pas décorative.**
    ///
    /// Sans elle, rien ne distinguerait un nom d'usage d'un identifiant mal
    /// recopié — et un UUID tronqué serait comparé au profil, donc jamais
    /// trouvé, et le droit manquerait sans dire pourquoi.
    #[test]
    fn un_nom_sans_arobase_est_un_identifiant() {
        let (registre, _) = Registre::lire("gloiiire=atelier");
        assert!(
            !registre.porte(&qui("autre"), Some("gloiiire"), Droit::LireLAtelier),
            "un sujet sans arobase a été comparé au nom d'usage"
        );
        assert!(registre.porte(&qui("gloiiire"), None, Droit::LireLAtelier));
    }

    /// Un compte sans nom ne rencontre jamais un `@`, et **les espaces ne
    /// changent rien**.
    ///
    /// ## Ce que mesurait mon premier jet, et qui ne mesurait rien
    ///
    /// L'épreuve ne cherchait que le nom vide. Mais `Sujet::lire` refuse déjà
    /// `@` seul : le registre **ne peut pas** porter un nom vide, et retirer le
    /// `is_empty()` de la comparaison ne faisait rougir personne.
    ///
    /// ==Un garde-fou qui ne garde rien est pire que son absence : on cesse de
    /// vérifier.== Le `trim`, lui, garde quelque chose de réel — un profil dont
    /// le nom porte des espaces doit rencontrer sa déclaration.
    #[test]
    fn les_espaces_du_nom_ne_changent_rien() {
        let (registre, anomalies) = Registre::lire("@gloiiire=atelier");
        assert!(anomalies.is_empty(), "{anomalies:?}");

        // Un nom entouré d'espaces reconnaît sa déclaration.
        for espace in ["  gloiiire", "gloiiire  ", "  gloiiire  "] {
            assert!(
                registre.porte(&qui("u-1"), Some(espace), Droit::LireLAtelier),
                "un nom entouré d'espaces n'a pas été reconnu : {espace:?}"
            );
        }

        // Et un profil vide ne rencontre rien.
        for absent in [None, Some(""), Some("   ")] {
            assert!(
                !registre.porte(&qui("u-1"), absent, Droit::LireLAtelier),
                "un nom vide a reçu le droit : {absent:?}"
            );
        }
    }

    /// Un `@` seul n'est pas un sujet.
    #[test]
    fn une_arobase_seule_est_refusee() {
        let (registre, anomalies) = Registre::lire("@=atelier");
        assert_eq!(registre.comptes(), 0);
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
    }

    /// **L'union, et non l'un ou l'autre.**
    ///
    /// Un compte désigné des deux façons porte la réunion de ses droits.
    /// Choisir l'une et ignorer l'autre ferait disparaître un droit selon
    /// l'ordre d'écriture.
    #[test]
    fn les_deux_designations_s_additionnent() {
        let (registre, _) = Registre::lire("u-1=atelier; @gloiiire=atelier");
        // Par l'identifiant seul.
        assert!(registre.porte(&qui("u-1"), None, Droit::LireLAtelier));
        // Par le nom seul.
        assert!(registre.porte(&qui("u-2"), Some("gloiiire"), Droit::LireLAtelier));
        // Par les deux.
        assert!(registre.porte(&qui("u-1"), Some("gloiiire"), Droit::LireLAtelier));
    }

    /// **Le défaut reste « rien », même avec un nom.**
    ///
    /// L'invariant central ne doit pas s'affaiblir en gagnant une forme.
    #[test]
    fn un_nom_etranger_ne_porte_aucun_droit() {
        let (registre, _) = Registre::lire("@gloiiire=atelier");
        assert!(!registre.porte(&qui("u-1"), Some("quelqu-un-d-autre"), Droit::LireLAtelier));
        assert!(registre.de(&qui("u-1"), Some("autre")).is_empty());
    }

    /// `designe_par_nom` dit s'il faut lire un profil.
    ///
    /// Sert à ne pas payer un aller-retour à la table sur tout déploiement qui
    /// n'accorde que par identifiant — c'est-à-dire presque tous.
    #[test]
    fn on_ne_lit_un_profil_que_si_un_nom_est_declare() {
        assert!(!Registre::lire("u-1=atelier").0.designe_par_nom());
        assert!(!Registre::lire("").0.designe_par_nom());
        assert!(Registre::lire("@gloiiire=atelier").0.designe_par_nom());
        assert!(Registre::lire("u-1=atelier; @g=atelier")
            .0
            .designe_par_nom());
    }

    #[test]
    fn une_declaration_accorde_le_droit_nomme() {
        let (registre, anomalies) = Registre::lire("gloire=atelier");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(registre.porte(&qui("gloire"), None, Droit::LireLAtelier));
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

        assert!(!registre.porte(&etranger, None, Droit::LireLAtelier));
        assert!(registre.de(&etranger, None).is_empty());

        for droit in Droit::CONNUS {
            assert!(
                !registre.porte(&etranger, None, droit),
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
        assert!(!registre.porte(&qui("gloire"), None, Droit::LireLAtelier));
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
        assert!(!registre.porte(&qui(""), None, Droit::LireLAtelier));
    }

    /// Une anomalie n'annule pas ce qui était valide dans la même déclaration.
    ///
    /// L'inverse — tout jeter au premier défaut — ferait d'une faute de frappe
    /// une extinction silencieuse de tous les droits.
    #[test]
    fn une_anomalie_ne_jette_pas_les_entrees_valides() {
        let (registre, anomalies) = Registre::lire("gloire=atelier; cassee ; autre=atelier");
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
        assert!(registre.porte(&qui("gloire"), None, Droit::LireLAtelier));
        assert!(registre.porte(&qui("autre"), None, Droit::LireLAtelier));
    }

    #[test]
    fn les_espaces_et_les_separateurs_ne_changent_rien() {
        let (registre, anomalies) = Registre::lire("  gloire = atelier , atelier ;  ");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert_eq!(
            registre.de(&qui("gloire"), None).len(),
            1,
            "doublon non réduit"
        );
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
