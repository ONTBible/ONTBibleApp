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

use super::nom_d_usage::NomDUsage;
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
    ReadWorkshop,

    /// Lire l'écran d'administration d'`ontbible.com` — qui porte quel droit,
    /// l'état de l'atelier, les identités rattachées.
    ///
    /// # Pourquoi « lire » et non « administrer »
    ///
    /// Le nom dit ce que le droit ouvre, et il n'ouvre que la lecture.
    /// `Administrer` promettrait d'accorder et de retirer — ce qu'aucune route
    /// ne fait, et ce qu'aucune ne fera tant que l'auteur ne l'aura pas
    /// décidé. Le jour où l'écriture viendra, elle prendra son propre droit, et
    /// celui-ci n'aura menti à personne.
    ///
    /// C'est la règle du dépôt appliquée à un nom : on répare un texte qui
    /// promet trop par la fonctionnalité, jamais par la phrase — alors on ne
    /// l'écrit pas d'abord.
    ///
    /// # Pourquoi il est distinct de [`Droit::ReadWorkshop`]
    ///
    /// Les deux n'ouvrent pas la même nature de chose :
    ///
    /// | | ce qui est exposé | à qui ça appartient |
    /// |---|---|---|
    /// | [`Droit::ReadWorkshop`] | le texte non relu | **à l'auteur** |
    /// | `LireLAdministration` | qui porte quel droit, quelles identités | **à d'autres lecteurs** |
    ///
    /// Les réunir en un seul droit ferait qu'ouvrir son propre brouillon à
    /// quelqu'un lui ouvrirait du même geste la liste des comptes. Deux
    /// portées différentes demandent deux clés — sans quoi l'une se donne en
    /// croyant donner l'autre.
    LireLAdministration,

    /// Lire le canal d'**essai** de l'atelier : un paquet que l'auteur regarde
    /// avant ses testeurs.
    ///
    /// Décision de Gloire, le 11 décembre 2026, à la place d'un second backend
    /// de staging : deux paquets dans la même Lambda, et la route choisit selon
    /// le droit. Qui porte celui-ci reçoit l'essai quand il y en a un, et le
    /// publié sinon : il n'a donc rien à perdre à le porter.
    PreviewWorkshop,
}

impl Droit {
    /// La clé qui voyage. Le `match` est exhaustif à dessein : une variante
    /// neuve ne compile pas tant qu'elle n'a pas sa clé.
    ///
    /// # Pourquoi elle dit encore « atelier »
    ///
    /// Le code dit « workshop » depuis le renommage (#929), mais cette clé est
    /// celle qu'**émet** le serveur — dans `/droits`, l'administration, le
    /// journal et la base. Les apps d'avant le renommage, iOS, Android et le
    /// site, la comparent comme une chaîne littérale : émettre `workshop` leur
    /// retirerait l'atelier sans un message. On n'émettra le nom neuf qu'une
    /// fois toutes les versions installées capables de lire les deux — et
    /// c'est une décision de Gloire, pas un nettoyage.
    ///
    /// En attendant, le nom neuf est **accepté en entrée** :
    /// [`Droit::renamed_key`].
    pub const fn cle(self) -> &'static str {
        match self {
            Self::ReadWorkshop => "atelier",
            Self::LireLAdministration => "administration",
            Self::PreviewWorkshop => "atelier-essai",
        }
    }

    /// Tous les droits, pour qu'une épreuve puisse les parcourir sans en
    /// recopier la liste — une liste recopiée vieillit en silence.
    pub const CONNUS: [Self; 3] = [
        Self::ReadWorkshop,
        Self::LireLAdministration,
        Self::PreviewWorkshop,
    ];

    /// Le nom que la clé prend depuis le renommage atelier → workshop (#929),
    /// accepté partout où une clé entre : `ONT_DROITS`,
    /// `PUT /administration/droits` et la relecture de la base.
    ///
    /// Il n'est jamais émis — voir [`Droit::cle`].
    pub const fn renamed_key(self) -> Option<&'static str> {
        match self {
            Self::ReadWorkshop => Some("workshop"),
            Self::LireLAdministration => None,
            Self::PreviewWorkshop => Some("workshop-preview"),
        }
    }

    /// Le droit que nomme cette clé, ou `None` si aucune ne correspond.
    ///
    /// L'ancien nom et le nouveau désignent le même droit : une déclaration
    /// écrite avant le renommage reste valable, et une écrite après aussi.
    ///
    /// Rend `None` plutôt que de deviner : une clé mal orthographiée dans la
    /// configuration doit se voir, pas se taire. C'est [`Registre::lire`] qui
    /// la remonte.
    pub fn depuis_la_cle(cle: &str) -> Option<Self> {
        Self::CONNUS
            .into_iter()
            .find(|d| d.cle() == cle || d.renamed_key() == Some(cle))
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
/// | [`Sujet::NomDUsage`] | une **clé de recherche** — choisie, **reprenable** | un autre compte peut le porter plus tard |
///
/// > **Une clé de recherche peut changer de porteur. Une clé de jointure ne
/// > peut pas.**
///
/// ## Ce que la réservation a fermé, et ce qu'elle n'a pas fermé
///
/// Ce paragraphe disait, jusqu'au 9 décembre 2026 : « Rien ne garantit
/// aujourd'hui l'unicité du nom d'usage : aucune réservation, aucune écriture
/// conditionnelle. » C'était vrai le matin et faux le soir —
/// [`super::nom_d_usage`] est fusionné, et `reserver_le_nom` écrit sous
/// condition.
///
/// Mais la réservation ferme **la collision**, pas **la succession** :
///
/// | | fermé ? | par quoi |
/// |---|---|---|
/// | deux comptes portent le même nom au même instant | **oui** | l'écriture conditionnée de `reserver_le_nom` |
/// | un nom libéré est repris par un autre compte | **non** | la libération est *voulue*, pas oubliée |
///
/// Garder les anciens noms ferait de chaque compte un collectionneur : chaque
/// renommage retirerait un nom du monde sans que personne ne le porte. La
/// libération est donc juste. Mais elle a une conséquence qui ne se lit nulle
/// part ailleurs, et qui appartient à ce module-ci :
///
/// > ==Un droit accordé à `@nom` suit le nom, pas la personne.== Si son
/// > porteur se renomme, le droit attend au même endroit **celui qui
/// > reprendra l'ancien nom**.
///
/// Le risque est donc borné et connu — pas supprimé. Pour un droit qui n'ouvre
/// que le texte de l'auteur, le nom se défend : il se tape, et l'auteur est
/// seul à s'en servir. Pour un droit qui ouvre les données **d'autres
/// comptes** — [`Droit::LireLAdministration`] —, l'identifiant est le bon
/// choix, et sa laideur est le prix de son immuabilité.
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
    /// Comment ce sujet désigne — « nom » ou « identifiant ».
    ///
    /// Rendu tel quel à l'écran d'administration. C'est une **clé stable**, au
    /// même titre que [`Droit::cle`] : elle voyage en JSON, donc on ne la
    /// renomme pas sans casser ce qui la lit.
    pub const fn nature(&self) -> &'static str {
        match self {
            Self::Identifiant(_) => "identifiant",
            Self::NomDUsage(_) => "nom",
        }
    }

    /// Ce que la déclaration portait, **sans l'arobase**.
    ///
    /// L'arobase appartient à l'écriture de `ONT_DROITS`, pas au nom : c'est
    /// elle qui distingue les deux natures à la lecture, et [`Self::nature`]
    /// porte déjà cette information. La recoller ici obligerait qui affiche à
    /// la retirer pour comparer.
    pub fn valeur(&self) -> &str {
        match self {
            Self::Identifiant(v) | Self::NomDUsage(v) => v,
        }
    }

    /// Le sujet tel qu'on l'écrirait dans `ONT_DROITS` — `@nom`, ou
    /// l'identifiant nu.
    pub fn ecriture(&self) -> String {
        match self {
            Self::Identifiant(id) => id.clone(),
            Self::NomDUsage(nom) => format!("@{nom}"),
        }
    }

    /// Lit un sujet **saisi dans une app**, plus strictement que la déclaration.
    ///
    /// ## Pourquoi deux lectures
    ///
    /// [`Self::lire`] reste tolérante, parce qu'elle lit `ONT_DROITS` au
    /// démarrage : une faute y devient une anomalie tracée, jamais un arrêt.
    /// Une saisie, elle, a quelqu'un en face pour la corriger. Laisser passer
    /// `@gl` ou un identifiant tronqué poserait un droit qui ne désigne
    /// personne — le registre afficherait « non », mais le droit serait écrit.
    /// Refuser tout de suite coûte une phrase ; accepter coûte une enquête.
    ///
    /// ## Et la forme rangée est la forme **normalisée**
    ///
    /// Un nom passe par [`NomDUsage::lire`] et se range sous sa **clé** — en
    /// minuscules —, un identifiant doit être un UUID et se range en minuscules
    /// aussi. Sans quoi `@Gloiiire_` et `@gloiiire_` feraient deux lignes du
    /// registre pour un même compte, et retirer l'une laisserait l'autre.
    pub fn lire_une_saisie(brut: &str) -> Result<Self, String> {
        let brut = brut.trim();
        if let Some(nom) = brut.strip_prefix('@') {
            return NomDUsage::lire(nom)
                .map(|nom| Self::NomDUsage(nom.cle().to_owned()))
                .map_err(|refus| format!("nom d'usage refusé : {}", refus.phrase()));
        }
        uuid::Uuid::parse_str(brut)
            .map(|id| Self::Identifiant(id.to_string()))
            .map_err(|_| {
                "un sujet est un nom d'usage précédé de « @ », ou l'identifiant \
                 complet d'un compte"
                    .to_owned()
            })
    }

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

/// Un changement des droits accordés — une ligne du journal.
///
/// **Ce qui était et ce qui est**, pas seulement le geste : « a retiré
/// `atelier` » ne dit rien si l'on ne sait pas ce que le sujet portait avant.
/// Et `par` est le compte qui a fait le changement, résolu par son jeton —
/// jamais ce que le corps de la requête prétendrait.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChangementDeDroits {
    pub quand: time::OffsetDateTime,
    pub par: UserId,
    pub sujet: Sujet,
    pub avant: BTreeSet<Droit>,
    pub apres: BTreeSet<Droit>,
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

        // **Par la clé normalisée, et non par l'écriture.** La comparaison
        // était une égalité de chaînes : `@Gloiiire_` dans la déclaration ne
        // rencontrait pas le profil `gloiiire_` — alors que l'écran du registre,
        // qui résout par `NomDUsage::lire(…).cle()`, affichait « désigne un
        // compte : oui ». Le registre disait oui, le droit disait non. Relevé le
        // 10 décembre 2026 en ouvrant la gestion des droits depuis les apps, où
        // une saisie à la main rendrait l'écart courant.
        if let Some(cle) = nom_d_usage
            .and_then(|nom| NomDUsage::lire(nom).ok())
            .map(|nom| nom.cle().to_owned())
        {
            for (sujet, par_nom) in &self.0 {
                if let Sujet::NomDUsage(declare) = sujet {
                    let meme = NomDUsage::lire(declare)
                        .map(|d| d.cle() == cle)
                        .unwrap_or(false);
                    if meme {
                        droits.extend(par_nom.iter().copied());
                    }
                }
            }
        }
        droits
    }

    /// Un registre fait de paires déjà lues — ce que rend le stockage.
    ///
    /// Un sujet sans droit n'entre pas : une ligne vide dans le registre
    /// afficherait un sujet qui ne porte rien, et le retirer ne changerait
    /// rien de visible.
    pub fn depuis(paires: impl IntoIterator<Item = (Sujet, BTreeSet<Droit>)>) -> Self {
        Self(
            paires
                .into_iter()
                .filter(|(_, droits)| !droits.is_empty())
                .collect(),
        )
    }

    /// Ce que ce sujet porte, **tel qu'écrit** — sans résoudre de compte.
    pub fn du_sujet(&self, sujet: &Sujet) -> BTreeSet<Droit> {
        self.0.get(sujet).cloned().unwrap_or_default()
    }

    /// La réunion de deux registres : le socle de `ONT_DROITS`, et ce que
    /// l'administration a accordé depuis les apps.
    ///
    /// **Une réunion, jamais un remplacement.** Ce qui est accordé ne peut
    /// qu'ajouter au socle : aucune écriture depuis une app ne retire un droit
    /// que `ONT_DROITS` donne. C'est ce qui rend impossible de s'enfermer
    /// dehors — le dernier administrateur du socle le reste, quoi que fasse
    /// l'écran.
    pub fn reunion(&self, autre: &Registre) -> Registre {
        let mut table = self.0.clone();
        for (sujet, droits) in &autre.0 {
            table
                .entry(sujet.clone())
                .or_default()
                .extend(droits.iter().copied());
        }
        Self(table)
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

    /// Chaque sujet déclaré et ce qu'il porte, dans l'ordre de la table.
    ///
    /// ## Pourquoi un itérateur et non le `BTreeMap`
    ///
    /// Rendre la table rendrait son type modifiable de l'extérieur, et surtout
    /// il deviendrait un contrat : passer un jour à une autre structure
    /// casserait l'appelant. Un itérateur ne promet qu'un parcours.
    ///
    /// L'ordre est celui de `BTreeMap`, donc **déterministe** — deux lectures
    /// successives rendent la même liste. Un écran qui réordonnerait ses lignes
    /// à chaque rafraîchissement serait illisible, et personne ne saurait si
    /// quelque chose a changé.
    pub fn sujets(&self) -> impl Iterator<Item = (&Sujet, &BTreeSet<Droit>)> {
        self.0.iter()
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
        assert!(registre.porte(&qui("peu-importe"), Some("gloiiire"), Droit::ReadWorkshop));
    }

    /// **La casse ne sépare pas un nom de son compte.**
    ///
    /// La comparaison était une égalité de chaînes : `@Gloiiire_` déclaré ne
    /// rencontrait pas le profil `gloiiire_`, alors que l'écran du registre —
    /// qui résout par la clé normalisée — affichait « désigne un compte : oui ».
    /// Cette épreuve rougit contre l'ancienne comparaison.
    #[test]
    fn un_nom_declare_en_majuscules_accorde_le_droit_au_compte() {
        let (registre, _) = Registre::lire("@Gloiiire_=atelier");
        assert!(registre.porte(&qui("peu-importe"), Some("gloiiire_"), Droit::ReadWorkshop));
        // Et l'inverse : le compte écrit avec des majuscules, la déclaration non.
        let (registre, _) = Registre::lire("@gloiiire_=atelier");
        assert!(registre.porte(&qui("peu-importe"), Some("Gloiiire_"), Droit::ReadWorkshop));
    }

    /// Le témoin négatif de la précédente : la normalisation ne fait pas
    /// rencontrer deux noms **différents**.
    #[test]
    fn deux_noms_differents_ne_se_rencontrent_pas() {
        let (registre, _) = Registre::lire("@gloiiire_=atelier");
        assert!(!registre.porte(&qui("peu-importe"), Some("gloiiire"), Droit::ReadWorkshop));
    }

    /// Ce qui est accordé **ajoute** au socle, sans jamais rien lui retirer.
    #[test]
    fn la_reunion_ajoute_sans_retirer() {
        let (socle, _) = Registre::lire("a=administration");
        let accordes = Registre::depuis([
            (
                Sujet::Identifiant("a".into()),
                BTreeSet::from([Droit::ReadWorkshop]),
            ),
            (
                Sujet::Identifiant("b".into()),
                BTreeSet::from([Droit::ReadWorkshop]),
            ),
        ]);
        let effectif = socle.reunion(&accordes);
        assert_eq!(
            effectif.de(&qui("a"), None),
            BTreeSet::from([Droit::LireLAdministration, Droit::ReadWorkshop])
        );
        assert!(effectif.porte(&qui("b"), None, Droit::ReadWorkshop));
        // Une ligne accordée vide n'entre même pas au registre.
        let vide = Registre::depuis([(Sujet::Identifiant("c".into()), BTreeSet::new())]);
        assert_eq!(vide.comptes(), 0);
    }

    /// Une saisie depuis une app est lue **plus strictement** que la
    /// déclaration, et rangée sous sa forme normalisée.
    #[test]
    fn une_saisie_se_lit_strictement_et_se_range_normalisee() {
        assert_eq!(
            Sujet::lire_une_saisie(" @Gloiiire_ "),
            Ok(Sujet::NomDUsage("gloiiire_".into()))
        );
        assert_eq!(
            Sujet::lire_une_saisie("EDCD7CB1-C715-4007-9CF5-E678B7B8B6B0"),
            Ok(Sujet::Identifiant(
                "edcd7cb1-c715-4007-9cf5-e678b7b8b6b0".into()
            ))
        );
        // Sans arobase, ce doit être un identifiant complet : un nom tapé sans
        // son « @ » n'est pas pris pour un identifiant qui ne désignerait
        // personne.
        assert!(Sujet::lire_une_saisie("gloiiire_").is_err());
        assert!(Sujet::lire_une_saisie("edcd7cb1-c715").is_err());
        // Et un nom que la réservation refuserait est refusé ici aussi.
        assert!(Sujet::lire_une_saisie("@g").is_err());
        assert!(Sujet::lire_une_saisie("@").is_err());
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
            !registre.porte(&qui("autre"), Some("gloiiire"), Droit::ReadWorkshop),
            "un sujet sans arobase a été comparé au nom d'usage"
        );
        assert!(registre.porte(&qui("gloiiire"), None, Droit::ReadWorkshop));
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
                registre.porte(&qui("u-1"), Some(espace), Droit::ReadWorkshop),
                "un nom entouré d'espaces n'a pas été reconnu : {espace:?}"
            );
        }

        // Et un profil vide ne rencontre rien.
        for absent in [None, Some(""), Some("   ")] {
            assert!(
                !registre.porte(&qui("u-1"), absent, Droit::ReadWorkshop),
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
        assert!(registre.porte(&qui("u-1"), None, Droit::ReadWorkshop));
        // Par le nom seul.
        assert!(registre.porte(&qui("u-2"), Some("gloiiire"), Droit::ReadWorkshop));
        // Par les deux.
        assert!(registre.porte(&qui("u-1"), Some("gloiiire"), Droit::ReadWorkshop));
    }

    /// **Le défaut reste « rien », même avec un nom.**
    ///
    /// L'invariant central ne doit pas s'affaiblir en gagnant une forme.
    #[test]
    fn un_nom_etranger_ne_porte_aucun_droit() {
        let (registre, _) = Registre::lire("@gloiiire=atelier");
        assert!(!registre.porte(&qui("u-1"), Some("quelqu-un-d-autre"), Droit::ReadWorkshop));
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
        assert!(registre.porte(&qui("gloire"), None, Droit::ReadWorkshop));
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

        assert!(!registre.porte(&etranger, None, Droit::ReadWorkshop));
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
        assert!(!registre.porte(&qui("gloire"), None, Droit::ReadWorkshop));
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
        assert!(!registre.porte(&qui(""), None, Droit::ReadWorkshop));
    }

    /// Une anomalie n'annule pas ce qui était valide dans la même déclaration.
    ///
    /// L'inverse — tout jeter au premier défaut — ferait d'une faute de frappe
    /// une extinction silencieuse de tous les droits.
    #[test]
    fn une_anomalie_ne_jette_pas_les_entrees_valides() {
        let (registre, anomalies) = Registre::lire("gloire=atelier; cassee ; autre=atelier");
        assert_eq!(anomalies.len(), 1, "{anomalies:?}");
        assert!(registre.porte(&qui("gloire"), None, Droit::ReadWorkshop));
        assert!(registre.porte(&qui("autre"), None, Droit::ReadWorkshop));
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

    /// **Accorder l'un n'accorde pas l'autre.**
    ///
    /// C'est l'invariant qui justifie que `ReadWorkshop` et
    /// `LireLAdministration` soient deux droits et non un seul. Ils n'exposent
    /// pas la même nature de chose : le premier ouvre le texte de l'auteur, le
    /// second la liste des comptes qui portent un droit — donc des données qui
    /// concernent **d'autres personnes**.
    ///
    /// Sans cette épreuve, quelqu'un pourrait un jour « simplifier » en
    /// renvoyant les deux à la même clé, et ouvrir la liste des comptes à qui
    /// l'on voulait seulement montrer un brouillon. Le rouge arriverait ici.
    #[test]
    fn un_droit_n_en_accorde_jamais_un_autre() {
        let gloire = qui("u-1");

        let (workshop_only, anomalies) = Registre::lire("u-1=atelier");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(workshop_only.porte(&gloire, None, Droit::ReadWorkshop));
        assert!(
            !workshop_only.porte(&gloire, None, Droit::LireLAdministration),
            "le droit d'atelier a ouvert l'administration"
        );

        let (administration_seule, anomalies) = Registre::lire("u-1=administration");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(administration_seule.porte(&gloire, None, Droit::LireLAdministration));
        assert!(
            !administration_seule.porte(&gloire, None, Droit::ReadWorkshop),
            "le droit d'administration a ouvert l'atelier"
        );

        // Et les deux ensemble se cumulent, puisque la déclaration les sépare
        // par une virgule — sans quoi la forme documentée ne marcherait pas.
        let (les_deux, anomalies) = Registre::lire("u-1=atelier,administration");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        // Deux déclarés, deux portés. Ce n'est plus `CONNUS.len()` : depuis
        // `atelier-essai`, il y a trois droits, et l'épreuve dit ce qu'elle
        // déclare, pas ce qui existe.
        assert_eq!(les_deux.de(&gloire, None).len(), 2);

        // Le droit d'essai n'ouvre ni l'administration ni, par lui-même, le
        // canal publié : c'est la route de l'atelier qui décide de ce qu'il
        // reçoit, pas le registre qui l'étend.
        let (essai_seul, anomalies) = Registre::lire("u-1=atelier-essai");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(essai_seul.porte(&gloire, None, Droit::PreviewWorkshop));
        assert!(
            !essai_seul.porte(&gloire, None, Droit::LireLAdministration),
            "le droit d'essai a ouvert l'administration"
        );
        assert!(
            !essai_seul.porte(&gloire, None, Droit::ReadWorkshop),
            "le droit d'essai s'est fait passer pour le droit d'atelier"
        );
    }

    /// **Un nom libéré emporte-t-il le droit ?** Oui, et c'est écrit.
    ///
    /// Le registre ne connaît que des chaînes : il ne sait pas qu'un nom a
    /// changé de porteur, et rien dans ce module ne peut l'apprendre. Cette
    /// épreuve ne corrige donc pas le comportement — elle le **fixe**, pour
    /// qu'on ne découvre pas un jour par surprise ce que la documentation
    /// annonce.
    ///
    /// La parade n'est pas dans le code mais dans la façon d'écrire
    /// `ONT_DROITS` : un droit qui expose d'autres comptes se donne à un
    /// identifiant, jamais à un `@nom`.
    #[test]
    fn un_droit_accorde_a_un_nom_suit_le_nom_et_non_la_personne() {
        let (registre, _) = Registre::lire("@gloiiire_=administration");

        let auteur = qui("u-auteur");
        let quelqu_un_d_autre = qui("u-inconnu");

        assert!(registre.porte(&auteur, Some("gloiiire_"), Droit::LireLAdministration));

        // Le même nom, porté par un autre compte, emporte le même droit.
        assert!(
            registre.porte(
                &quelqu_un_d_autre,
                Some("gloiiire_"),
                Droit::LireLAdministration
            ),
            "le registre a distingué deux porteurs du même nom — il ne le peut pas, \
             et si cette épreuve rougit, c'est la documentation qu'il faut relire"
        );

        // Et l'auteur renommé, lui, ne porte plus rien.
        assert!(!registre.porte(&auteur, Some("autre-nom"), Droit::LireLAdministration));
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

    /// Le nom neuf désigne le même droit que l'ancien, et c'est l'ancien qui
    /// sort. Si quelqu'un « finit » le renommage en changeant `cle()`, les
    /// apps d'avant #929 perdent l'atelier : cette épreuve rougit d'abord.
    #[test]
    fn le_nom_neuf_entre_et_l_ancien_sort() {
        assert_eq!(Droit::depuis_la_cle("workshop"), Some(Droit::ReadWorkshop));
        assert_eq!(
            Droit::depuis_la_cle("workshop-preview"),
            Some(Droit::PreviewWorkshop)
        );
        assert_eq!(Droit::ReadWorkshop.cle(), "atelier");
        assert_eq!(Droit::PreviewWorkshop.cle(), "atelier-essai");

        let (registre, anomalies) = Registre::lire("u-1=workshop; u-2=workshop-preview");
        assert!(anomalies.is_empty(), "{anomalies:?}");
        assert!(registre.porte(&qui("u-1"), None, Droit::ReadWorkshop));
        assert!(registre.porte(&qui("u-2"), None, Droit::PreviewWorkshop));
    }

    /// Aucun nom neuf ne doit tomber sur la clé d'un **autre** droit : il
    /// ouvrirait en silence ce qu'on n'a pas accordé.
    #[test]
    fn aucun_nom_neuf_ne_recouvre_une_autre_cle() {
        for droit in Droit::CONNUS {
            if let Some(neuf) = droit.renamed_key() {
                assert_eq!(Droit::depuis_la_cle(neuf), Some(droit), "{neuf}");
                assert!(Droit::CONNUS.iter().all(|d| d.cle() != neuf), "{neuf}");
            }
        }
    }
}
