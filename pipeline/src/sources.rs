//! La couche des langues sources — `dist/sources/`.
//!
//! Le vault porte, sous `sources/`, le texte de chaque livre dans sa langue :
//! l'hébreu de la Kenesset, deux témoins grecs pour la Berit Hadashah, le
//! guèze de *Chanokh*, le latin du *Chazon Ezra*. Ce module les joint aux
//! unités ONT et les émet pour la liseuse.
//!
//! ```text
//! dist/sources/manifeste.json          les témoins, leurs licences, les empreintes
//! dist/sources/<témoin>/<livre>.json   un fichier par livre et par témoin
//! ```
//!
//! ## La jointure, et pourquoi elle est ici plutôt qu'à l'exécution
//!
//! Les fichiers du vault sont classés **par référence biblique** — `Gen.3.1` —
//! parce que c'est la clé native des éditions critiques. La liseuse, elle,
//! numérote **par unité ONT**, en repartant de ¹ à chaque **parashah** (§2.2).
//! Les deux ne se recouvrent pas, et faire la jointure à l'exécution
//! obligerait chaque plateforme à la refaire — trois fois, avec trois façons
//! de se tromper.
//!
//! Elle est donc faite ici, une fois. Le sous-titre de chaque unité porte la
//! plage — `*(Genèse / בְּרֵאשִׁית 9:18-29)*` — et c'est de là qu'elle se lit.
//!
//! ## `n` n'est pas une clé
//!
//! Le tableau des versets est **positionnel** : la liseuse parcourt ses
//! propres versets dans l'ordre et prend le nième. Le champ `n` est le numéro
//! **à afficher**, et il peut se répéter dans une même unité — *Bereshit* 7
//! couvre deux chapitres bibliques et porte donc deux fois un verset « 1 »,
//! comme le §2.2 le prescrit.
//!
//! Une implémentation qui indexerait par `n` écraserait vingt-deux versets sur
//! cette unité-là et marcherait partout ailleurs. C'est pourquoi `n` est émis :
//! il sert de ==garde== côté client, non de clé.
//!
//! ## Ce que ce module n'émet pas, et c'est délibéré
//!
//! **Aucune analyse morphologique.** Les étiquettes de MorphGNT sont sous
//! CC BY-SA, et celles d'OSHB sous CC BY. Les tenir hors de `dist/` règle la
//! question ==par construction== plutôt que par discipline : il n'y a rien à
//! cloisonner dans un fichier qui ne les porte pas. Le jour où la liseuse
//! voudra les lemmes, un fichier frère les portera, et la question se posera
//! là, isolée.

use crate::schema::{Block, Chapter, CibleDuNiveauTrois, Inline, Reunion};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::path::Path;

/// Le dossier des sources dans le vault.
///
/// `config::SOURCES` le redit, et c'est voulu : ce module se compile sans les
/// analyseurs (le site le prend en `default-features = false`), `config` non.
/// Le contrôle des chemins surveillés du vault ne lit que `config.rs` ; une
/// épreuve de `config` garde les deux égaux.
pub const SOURCES: &str = "sources";

// ───────────────────────── ce qu'on lit dans le vault ─────────────────────

#[derive(Debug, Deserialize)]
struct ManifesteVault {
    sources: BTreeMap<String, TemoinVault>,
}

#[derive(Debug, Deserialize)]
struct TemoinVault {
    nom: String,
    langue: String,
    attribution: String,
    #[serde(default)]
    temoin: Option<String>,
    livres: BTreeMap<String, LivreVault>,
}

#[derive(Debug, Deserialize)]
struct LivreVault {
    // `ont` est dans le manifeste du vault mais ne sert pas ici : la
    // correspondance numéro → slug vient du squelette, qui couvre aussi les
    // livres sans témoin. Le champ reste déclaré pour que la lecture échoue
    // si le vault cesse de l'écrire.
    #[allow(dead_code)]
    ont: u32,
    slug: String,
}

/// Une ligne de `<témoin>/<livre>-apparat.jsonl`.
///
/// ## Pourquoi ce fichier ne s'appelle pas « apparat » en aval
///
/// « Apparat critique » fait attendre des ==manuscrits== — le Sinaiticus, le
/// Vaticanus. Celui du SBLGNT n'en montre aucun : il compare **quatre
/// éditions imprimées** entre 1857 et 2012. Le mot tromperait le lecteur, et
/// il tromperait aussi la session qui lira ce code dans six mois. Le champ
/// émis s'appelle donc `editions` — il dit ce que le fichier compare, et rien
/// d'autre. Décision de la session iOS, et elle va plus loin que la mienne.
#[derive(Debug, Deserialize)]
struct EntreeApparat {
    c: u32,
    v: u32,
    lecon: String,
    editions: Vec<String>,
    #[serde(default)]
    crochets: Vec<String>,
    variantes: Vec<VarianteApparat>,
}

#[derive(Debug, Deserialize, Serialize, Clone)]
pub struct VarianteApparat {
    pub t: String,
    pub editions: Vec<String>,
    /// Les éditions qui impriment la leçon ==tout en la tenant pour douteuse==
    /// — la notation ⟦ ⟧ de Westcott-Hort. Séparé d'`editions` parce qu'une
    /// distinction aplatie à l'émission serait irrécupérable à l'écran, et
    /// qu'elle tombe sur les passages les plus connus : la sueur de sang de
    /// Luc 22, la finale longue de Marc, la femme adultère.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub crochets: Vec<String>,
}

/// Ce qui est émis pour une unité : les endroits où les éditeurs divergent.
#[derive(Debug, Clone, Serialize)]
pub struct DivergencePubliee {
    /// La **position** dans le tableau des versets de l'unité. C'est la clé.
    pub i: usize,
    /// Le numéro affiché, pour que la liseuse vérifie qu'elle n'a pas glissé.
    /// Il se répète dans une unité à deux chapitres — voir l'en-tête.
    pub n: u32,
    pub lecon: String,
    pub editions: Vec<String>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub crochets: Vec<String>,
    pub variantes: Vec<VarianteApparat>,
}

#[derive(Debug, Clone, Serialize)]
pub struct EditionsComparees {
    pub temoin: String,
    pub unites: BTreeMap<String, Vec<DivergencePubliee>>,
}

/// Une ligne de `<témoin>/<livre>.jsonl`.
#[derive(Debug, Deserialize)]
struct VersetSource {
    c: u32,
    v: u32,
    /// Où lire ce bloc, quand un numéro de chapitre ne le dit pas —
    /// « 1Q23, fragment 3 ».
    #[serde(default)]
    label: Option<String>,
    w: Vec<MotSource>,
}

#[derive(Debug, Deserialize)]
struct MotSource {
    t: String,
    /// L'étiquetage **OSHB**, quand le témoin le porte.
    ///
    /// Il était lu et jeté : seul `t` survivait, et le verset sortait joint en
    /// une seule chaîne. C'est ce qui rendait impossible la seule chose que le
    /// lecteur demande devant un verset hébreu — toucher **un mot**.
    #[serde(default)]
    oshb: Option<OshbSource>,
}

#[derive(Debug, Deserialize)]
struct OshbSource {
    /// Le numéro de Strong, éventuellement préfixé — « 121 », « b/7225 ».
    lem: String,
    /// Le code morphologique — « HNp », « HVqp3ms ».
    morph: String,
}

// ───────────────────────────── ce qu'on émet ──────────────────────────────

#[derive(Debug, Clone, Serialize)]
pub struct ManifesteSources {
    pub schema: u32,
    /// **De quand date cette génération**, au même format et par la même
    /// fonction que le manifeste du corpus.
    ///
    /// ## Ce qui manquait, et ce que ça bloquait
    ///
    /// Le manifeste des sources ne portait aucune date. Relevé par la session
    /// macOS en ouvrant le chantier de `SourcesUpdater` : ses deux gardes
    /// d'âge — refuser une génération plus vieille, purger au lancement ce qui
    /// est antérieur au bundle — sont **indélivrables** sans estampille.
    ///
    /// Le corpus en portait une depuis toujours ; les sources sont nées sans,
    /// et personne ne l'a vu tant que personne n'a eu à comparer deux
    /// générations.
    ///
    /// ## Vide plutôt que fausse
    ///
    /// `config::genere` rend une chaîne **vide** quand `ONT_GENERE` manque ou
    /// n'a pas la forme exacte. C'est la doctrine du corpus, et elle vaut ici
    /// pour la même raison : les liseuses comparent ces chaînes, et une date
    /// voisine mais mal formée s'ordonne n'importe comment. Un dossier figé se
    /// voit et se répare ; un dossier silencieusement remplacé par du plus
    /// ancien ne se voit pas.
    ///
    /// ## Une seule estampille pour la génération entière
    ///
    /// Pas une par témoin. L'invariant que la session macOS a posé et que
    /// j'adopte : **une génération = un dossier atomique = une estampille ; le
    /// bundle est le plancher ; sous le plancher on purge, on ne fusionne
    /// jamais.**
    ///
    /// Il dissout la crainte que j'avais formulée — une génération plus neuve
    /// pour le grec et plus vieille pour l'hébreu. Elle ne peut pas exister si
    /// l'on ne bascule jamais un témoin seul.
    pub genere: String,
    pub temoins: BTreeMap<String, TemoinPublie>,
    pub livres: BTreeMap<String, LivrePublie>,
}

#[derive(Debug, Clone, Serialize)]
pub struct TemoinPublie {
    pub nom: String,
    pub langue: String,
    /// La phrase exacte à afficher sous le texte. Jamais recomposée par l'app.
    pub attribution: String,
    /// Ce que ce témoin est dans la chaîne — second degré, traduction, etc.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub degre: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct LivrePublie {
    /// Vide quand aucun témoin n'existe — et alors `transmission` doit parler.
    pub temoins: BTreeMap<String, FichierPublie>,
    /// Ce que le lecteur lit quand il n'y a pas de source. Écrit dans le
    /// vault, jamais composé par l'app.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub transmission: Option<String>,
    /// Là où les **éditions imprimées** divergent — jamais les manuscrits.
    /// À côté de `temoins`, jamais dedans : `temoins` répond à « que porte ce
    /// témoin ici », celui-ci à « où les éditeurs se sont-ils séparés ». Deux
    /// questions, deux fichiers ; les mêler ferait passer un désaccord
    /// d'éditeur pour un témoin textuel.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub editions: Option<FichierPublie>,
    /// `temoin` — le texte est perdu ; `fichier` — il existe mais aucune
    /// édition n'en est réutilisable. Quatre des six livres sans source
    /// recevront la leur : un rendu qui dirait « jamais » les trahirait.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cause: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct FichierPublie {
    pub chemin: String,
    pub octets: usize,
    pub sha256: String,
}

/// **Relisible, et pas seulement écrivable.**
///
/// `Deserialize` sert `bin/departager`, qui reprend ce que le pipeline vient
/// d'écrire pour présenter les mots qu'il n'a pas su départager. Un format
/// publié qu'on ne sait pas relire est un format qu'on ne peut pas vérifier —
/// et l'outil ne réécrit pas la lecture, il emploie la structure même.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LivreSources {
    pub temoin: String,
    pub unites: BTreeMap<String, Vec<VersetPublie>>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VersetPublie {
    /// Le numéro **à afficher**. Pas une clé — voir l'en-tête du module.
    pub n: u32,
    pub t: String,
    /// Le verset **mot à mot**, quand le témoin est étiqueté.
    ///
    /// `t` reste, et ce n'est pas une redondance : il porte la ponctuation et
    /// les espaces que la liste de mots perd, et c'est lui qu'on copie ou
    /// qu'on lit à voix haute. La liste, elle, est ce qu'on touche.
    ///
    /// Vide quand le témoin n'étiquette pas — le guèze de Dillmann, par
    /// exemple. La liseuse rend alors le verset sans mots touchables, ce qui
    /// est exact : il n'y a rien à ouvrir.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub mots: Vec<MotPublie>,
    /// **Le bloc du témoin que ce verset montre**, quand le témoin n'a pas de
    /// versets à mettre en face — un chapitre grec entier, « 12 ».
    ///
    /// Absent partout ailleurs, et c'est ce qui garde la forme lisible par les
    /// apps déjà installées : elles ignorent le champ et montrent `t`. Présent,
    /// il dit à la liseuse que `t` est **plus large** que le verset ONT, et
    /// qu'elle doit l'annoncer au lieu de le laisser passer pour un vis-à-vis.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bloc: Option<String>,
    /// **Où lire ce bloc**, quand le vault le nomme autrement que par un
    /// chapitre : un fragment de Qumrân n'est pas « le chapitre 3 ». Les apps
    /// déjà installées l'ignorent et disent le numéro.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label: Option<String>,
}

/// Un mot du texte source, et la fiche qu'il ouvre quand il en ouvre une.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MotPublie {
    /// La forme telle qu'elle est écrite, voyelles et cantillation comprises.
    pub t: String,
    /// Le numéro de Strong, tel que le témoin l'écrit.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lem: Option<String>,
    /// Le code morphologique du témoin.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub morph: Option<String>,
    /// La translittération de ce mot, **telle que le vault l'a écrite**.
    ///
    /// ## Elle n'est pas calculée, et elle ne le sera pas
    ///
    /// Translittérer l'hébreu vocalisé est une affaire de règles — shewa mobile
    /// ou quiescent, daguesh fort ou doux, spirantisation des *begadkefat* — et
    /// chacune a ses exceptions. Une règle qui se trompe ici ne rend pas le mot
    /// muet : elle **affiche** une forme fausse, sous le mot, avec l'aplomb
    /// d'un fait. Le lecteur n'a rien pour la démentir.
    ///
    /// Le vault, lui, en a déjà écrit un millier à la main dans ses nœuds
    /// `translit` du niveau 3. On les **récolte**, on ne les invente pas — voir
    /// [`Translitterations`].
    ///
    /// ## Absente est l'état ordinaire
    ///
    /// Deux mots sur trois n'en ont pas, et l'absence doit rester distincte
    /// d'une chaîne vide : la liseuse ne dessine alors rien sous le mot, au
    /// lieu de dessiner une ligne vide qui ferait croire à une lacune du
    /// vault.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub translit: Option<String>,
    /// **La personne que ce mot nomme** : la clé de sa fiche dans
    /// `shemot.json`, telle que la carte des personnes du vault la donne —
    /// `sources/personnes/<témoin>/<livre>.json`.
    ///
    /// Absente sur la plupart des mots, comme `translit` : un mot qui ne
    /// nomme personne n'écrit pas la clé. `default` en plus de
    /// `skip_serializing_if`, pour que `bin/departager` relise un fichier
    /// d'avant la carte sans échouer.
    ///
    /// Quand elle est là, `cible` est la même fiche de Shem : la carte a été
    /// faite verset par verset, le numéro de Strong ne sépare pas deux
    /// homonymes, et c'est elle qui l'emporte. Le champ reste distinct de
    /// `cible` parce qu'il dit autre chose — « ce mot désigne ce porteur-là »,
    /// un fait établi par le vault, et non « ce mot ouvre cette fiche », une
    /// jointure que le pipeline a pu déduire de la forme.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub person: Option<String>,
    /// La fiche ONT que ce mot ouvre — absente quand aucune ne lui correspond.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cible: Option<CibleDuNiveauTrois>,
}

// ─────────────────────── la jointure d'un mot à sa fiche ───────────────────

/// **Ce qui relie un mot hébreu à une fiche du glossaire.**
///
/// ## Pourquoi pas le numéro de Strong, qui serait pourtant la bonne clé
///
/// Parce que les fiches ONT n'en portent pas. Elles portent leur forme
/// hébraïque — `adam` → `אָדָם` —, et c'est tout ce qu'on a. Inventer une table
/// Strong → lemme reviendrait à introduire une donnée que personne ne
/// maintient, pour un gain qu'on ne saurait pas vérifier.
///
/// ## Deux épreuves, dans cet ordre, et la seconde peut refuser
///
/// 1. **La forme vocalisée**, cantillation ôtée. `אָדָ֥ם` devient `אָדָם` et
///    tombe exactement sur la fiche. Aucune ambiguïté possible : mesuré sur la
///    Genèse, 548 mots, zéro collision.
/// 2. **Le squelette consonantique**, voyelles ôtées en plus. C'est lui qui
///    ramasse les formes fléchies — `בְּרֹ֤א`, `בָּרָ֣א` et `בָּרָ֥א` mènent tous
///    à `bara`. Il porte 1 355 mots au lieu de 548.
///
/// La seconde épreuve **coûte l'ambiguïté**, et le corpus la nomme : trois
/// squelettes sur cent trente en portent deux — `דבר` est *davar* et *dibber*,
/// `קדש` est *qadash* et *qodesh*, `ראה` est *roeh* et *raah*. Une voyelle les
/// sépare, et le squelette l'a perdue.
///
/// ## Une quatrième ambiguïté, et elle n'est pas encore arrivée
///
/// La session des langues sources l'a relevée le 11 septembre 2026 : `אֵת`
/// (Strong 853, la particule d'accusatif) et `אֶת` (854, la préposition
/// « avec ») **partagent leur squelette**. Une voyelle les sépare.
///
/// Aujourd'hui aucune fiche ne porte ce squelette, donc rien n'est mal lié.
/// Mais `אֵת` est **le mot le plus fréquent du corpus sans fiche** — 328
/// occurrences sur Genèse 1-19 —, et c'est celui que tout le monde désigne
/// comme le plus rentable à écrire. Le jour où il en aura une, les 15
/// occurrences de `אֶת` ouvriront la sienne, et personne ne le verra.
///
/// **Ce qui a été essayé et écarté** : refuser tout squelette que le témoin
/// voit porter plusieurs numéros de Strong. Mesuré, ça retire 187 jointures
/// sur 478 — et à tort, parce que `אדם` porte 120 (l'humain) et 121 (Adam)
/// qui sont légitimement la même fiche. Une garde qui refuse un tiers du juste
/// pour attraper quinze fautes n'est pas une garde, c'est un renoncement.
///
/// Le vrai remède est ailleurs et il est simple : **que la fiche porte son
/// propre numéro de Strong**, écrit dans le vault à côté de son hébreu. La
/// jointure devient alors exacte et vérifiable, au lieu d'être déduite. C'est
/// une question de convention de vault, posée à son auteur.
///
/// **Ces trois-là ne mènent nulle part.** C'est la règle que le niveau 3 a déjà
/// payée : une jointure qui se trompe ne rend pas le mot inerte, elle le rend
/// touchable **vers la mauvaise fiche** — et le lecteur ne peut pas le voir. Un
/// mot sans fiche se lit comme un mot sans fiche ; un mot qui ouvre la fiche
/// d'un autre se lit comme la vérité.
pub struct LiaisonDesMots {
    /// **Le numéro de Strong déclaré par la fiche**, et c'est la seule épreuve
    /// vérifiable des trois.
    ///
    /// Les deux autres déduisent : elles rapprochent deux formes hébraïques et
    /// pallient ce que la vocalisation perd. Celle-ci compare ce que la fiche
    /// **dit** à ce que le témoin **dit** — deux affirmations, pas deux
    /// apparences.
    ///
    /// D'où sa place en tête : là où elle répond, les autres n'ont pas à
    /// deviner. Et là où elle se trompe, le témoin la contredit — un squelette
    /// qui se trompe, lui, est silencieux.
    strongs: HashMap<String, CibleDuNiveauTrois>,
    /// Le chemin inverse : le lemme d'une fiche → le numéro qu'elle déclare.
    ///
    /// Sert au veto, jamais à joindre. Voir `cible`.
    strong_de: HashMap<String, Vec<String>>,
    /// **Le numéro qu'une fiche ne déclare pas, mais que le témoin lui donne.**
    ///
    /// Quand une fiche porte `אֵל` et que le témoin n'attribue qu'un seul
    /// numéro à cette forme exacte, ce numéro **est** celui de la fiche — la
    /// chaîne est attestée de bout en bout, rien n'est supposé.
    ///
    /// Ça ne sert pas à joindre davantage : ça sert à **refuser**. Sans lui,
    /// `אֶל` la préposition ouvrait la fiche de `ʾEl` le nom divin, quatre-vingt-
    /// dix fois, parce que leur squelette est le même et qu'aucune des deux ne
    /// déclarait de numéro.
    ///
    /// Rempli par `apprendre_du_temoin`, une fois par livre.
    strong_atteste: HashMap<String, String>,
    vocalisees: HashMap<String, CibleDuNiveauTrois>,
    /// Squelette → fiche, **seulement quand il n'en désigne qu'une**.
    consonantiques: HashMap<String, CibleDuNiveauTrois>,

    /// **Les clés que plusieurs fiches revendiquent, avec leurs prétendants.**
    ///
    /// Elles étaient jetées, et pire : sur deux des trois tables elles ne
    /// l'étaient même pas — un `insert` nu laissait la dernière fiche lue
    /// écraser la précédente, et le mot ouvrait celle que l'ordre du glossaire
    /// avait mise en dernier. Mesuré sur Bereshit : **146 mots** tombaient
    /// ainsi sur quatre paires, et ouvraient une fiche tirée au sort.
    ///
    /// Les garder permet de les départager par ce que le témoin montre — voir
    /// `arbitrer`. Ce qu'on ne peut pas départager reste inerte, ce qui est la
    /// règle de la maison : un mot sans fiche se lit comme un mot sans fiche,
    /// un mot qui ouvre la fiche d'un autre se lit comme la vérité.
    disputes: HashMap<Cle, Vec<String>>,
    /// **Ce que chaque fiche déclare : sa forme vocalisée, et son squelette.**
    ///
    /// Les deux, parce que l'arbitrage a besoin des deux étages. `qadash`
    /// déclare `קָדַשׁ` et `qodesh` déclare `קֹדֶשׁ` : mêmes consonnes, voyelles
    /// différentes. Un arbitre qui ne regarde que le squelette les tient pour
    /// indiscernables et les laisse tous deux inertes — alors que le témoin
    /// vocalise, et que la réponse est écrite des deux côtés.
    hebreu_de: HashMap<String, (String, String)>,
    /// **Les fiches de mots courants** (#967), par clé interne.
    ///
    /// Elles cèdent leur mot à un construit voisin : voir
    /// `rendre_aux_construits`. Vide tant que `build` ne la remplit pas — les
    /// épreuves de la jointure construisent comme avant.
    courants: HashSet<String>,
}

/// Par quelle table une clé disputée est arrivée.
///
/// Le type existe pour que les trois disputes vivent dans **une** table sans se
/// confondre : `430` le numéro de Strong et `430` une forme hébraïque n'ont
/// aucune raison de se rencontrer, et une clé nue les mêlerait.
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
enum Cle {
    Strong(String),
    Vocalisee(String),
    Consonantique(String),
}

/// Ce que la jointure a fait des mots que plusieurs fiches revendiquaient.
#[derive(Debug, Default, Clone, Copy)]
pub struct BilanDesDisputes {
    /// Mots tombant sur une clé que plusieurs fiches revendiquent.
    pub disputes: u32,
    /// Ceux qu'une forme déclarée de part et d'autre a départagés.
    pub tranches: u32,
}

impl BilanDesDisputes {
    /// Ceux qu'on a laissés inertes faute de pouvoir trancher.
    pub fn inertes(&self) -> u32 {
        self.disputes.saturating_sub(self.tranches)
    }
}

/// Ce qu'une fiche déclare d'elle-même, pour la jointure.
pub struct FichePourLaJointure<'a> {
    pub lemme: &'a str,
    /// L'hébreu du §3, quand le terme y a une entrée.
    pub hebreu: Option<&'a str>,
    /// Le numéro de Strong que la fiche déclare — `559`, `1254 a`.
    pub strong: Option<&'a str>,
    /// **Une fiche de Shem, et non une entrée de glossaire.**
    ///
    /// Les deux couches se joignent par le même chemin — le témoin ne sait pas
    /// qu'un mot est un concept ou un porteur, il dit un numéro et une forme —
    /// mais elles n'ouvrent pas la même feuille : `ont://term/<lemma>` d'un
    /// côté, `ont://shem/<lemma>` de l'autre.
    ///
    /// Et un lemme peut exister **des deux côtés** : `moreh` est un terme et un
    /// lieu. Sans ce drapeau, la table les confondrait en une seule clé, et la
    /// fiche qui gagnerait serait celle que l'ordre du fichier a mise en
    /// dernier — le défaut même que cette couche a fermé le 16 septembre.
    pub shem: bool,
}

impl LiaisonDesMots {
    pub fn nouvelle<'a>(fiches: impl IntoIterator<Item = FichePourLaJointure<'a>>) -> Self {
        let mut par_strong: HashMap<String, Vec<String>> = HashMap::new();
        let mut par_vocalisee: HashMap<String, Vec<String>> = HashMap::new();
        let mut par_squelette: HashMap<String, Vec<String>> = HashMap::new();
        let mut seuls_par_numero: HashMap<String, Vec<String>> = HashMap::new();
        let mut strong_de: HashMap<String, Vec<String>> = HashMap::new();
        let mut hebreu_de: HashMap<String, (String, String)> = HashMap::new();

        for fiche in fiches {
            let lemme = cle_de(fiche.shem, fiche.lemme);
            if let Some(strong) = fiche.strong {
                // **Un construit déclare deux numéros, joints par un `+`.**
                //
                // `tov varaʿ` porte `2896 b + 7451 b`, `ʾEl ʿElyon` porte
                // `410 + 5945 b` — huit fiches du vault, sur décision de
                // l'auteur : un construit hébreu est **deux mots** que le
                // témoin segmente, et lui donner un seul numéro serait en
                // taire un.
                let numeros: Vec<String> = strong.split('+').map(numero_nu).collect();
                for nu in &numeros {
                    pretendre(&mut par_strong, nu.clone(), &lemme);
                    // **Et l'on retient qui le déclare *seul*.** Voir
                    // `departager_par_l_arite` : c'est ce qui sépare `tov`, qui
                    // est ce numéro, de `tov meʾod`, qui le contient.
                    if numeros.len() == 1 {
                        pretendre(&mut seuls_par_numero, nu.clone(), &lemme);
                    }
                }
                strong_de.insert(lemme.clone(), numeros);
            }
            let Some(hebreu) = fiche.hebreu else { continue };
            let vocalisee = sans_cantillation(hebreu);
            if vocalisee.is_empty() {
                continue;
            }
            hebreu_de.insert(lemme.clone(), (vocalisee.clone(), consonnes(&vocalisee)));
            pretendre(&mut par_squelette, consonnes(&vocalisee), &lemme);
            pretendre(&mut par_vocalisee, vocalisee, &lemme);
        }

        // **Les trois tables passent par la même porte.**
        //
        // Avant, elles en avaient trois : `consonantiques` accumulait pour
        // pouvoir refuser, `strongs` et `vocalisees` écrasaient. La garde était
        // écrite une fois et posée sur un seul étage — et sur celui que 1 529
        // mots sur 1 530 ne franchissent jamais, puisque le numéro de Strong
        // répond en premier.
        //
        // C'est la leçon de `table_sure`, à laquelle ce code n'avait pas été
        // soumis : deux écritures de la même garde finissent par diverger.
        let mut disputes = HashMap::new();
        let mut strongs = trier(par_strong, Cle::Strong, &mut disputes);
        departager_par_l_arite(&mut strongs, &mut disputes, &seuls_par_numero);
        let vocalisees = trier(par_vocalisee, Cle::Vocalisee, &mut disputes);
        let consonantiques = trier(par_squelette, Cle::Consonantique, &mut disputes);

        Self {
            strongs,
            strong_de,
            strong_atteste: HashMap::new(),
            vocalisees,
            consonantiques,
            disputes,
            hebreu_de,
            courants: HashSet::new(),
        }
    }

    /// Désigne les fiches de mots courants, qui cèdent leur mot à un
    /// construit voisin.
    pub fn mots_courants<'a>(&mut self, lemmes: impl IntoIterator<Item = &'a str>) {
        self.courants = lemmes.into_iter().map(|l| cle_de(false, l)).collect();
    }

    /// **Un mot courant rend sa place au construit dont il est la moitié.**
    ///
    /// `tov meʾod` déclare `2896 a + 3966`, et `Reḥovot-ʿIr` `7344 + 5892 b`.
    /// Tant que `meʾod` et `ʿir` n'avaient pas de fiche, leur numéro n'avait
    /// qu'un prétendant — le construit — et Gn 1:31, Gn 10:11 l'ouvraient. Les
    /// publier comme mots courants (#967) leur donnait le numéro **seul**, et la
    /// règle d'arité les faisait gagner partout, y compris dans le construit.
    ///
    /// Ici, deux mots **voisins** dont les numéros sont, dans l'ordre, ceux
    /// d'un construit, l'ouvrent ensemble — mais seulement à la place d'une
    /// fiche de mot courant ou d'aucune. Une entrée du document de référence
    /// garde son mot (`tov` en Gn 1:31, `ʾelohim` dans *YHWH ʾElohim*) : c'est
    /// la préséance de `yield_to_reference_entries`, au niveau du mot.
    /// Validé par le Vault le 25 décembre 2026.
    fn rendre_aux_construits(&self, mots: &mut [MotPublie]) {
        if self.courants.is_empty() {
            return;
        }
        let mut par_paire: HashMap<(&str, &str), Option<&str>> = HashMap::new();
        for (cle, numeros) in &self.strong_de {
            if let [a, b] = numeros.as_slice() {
                par_paire
                    .entry((a.as_str(), b.as_str()))
                    .and_modify(|seul| *seul = None)
                    .or_insert(Some(cle.as_str()));
            }
        }
        let numeros: Vec<Option<String>> = mots
            .iter()
            .map(|m| m.lem.as_deref().map(numero_nu))
            .collect();
        for i in 1..mots.len() {
            let (Some(a), Some(b)) = (&numeros[i - 1], &numeros[i]) else {
                continue;
            };
            let Some(Some(construit)) = par_paire.get(&(a.as_str(), b.as_str())) else {
                continue;
            };
            for mot in &mut mots[i - 1..=i] {
                let cede = match &mot.cible {
                    None => true,
                    Some(c) => self.courants.contains(&cle_de_la_cible(c)),
                };
                if cede {
                    mot.cible = Some(cible_de(construit));
                }
            }
        }
    }

    /// **Fait dire au témoin le numéro que la fiche tait.**
    ///
    /// Pour chaque forme hébraïque qu'une fiche porte, on regarde quel numéro
    /// le témoin donne à cette forme **exacte**, vocalisation comprise. S'il
    /// n'en donne qu'un, il est attesté et sert de veto ; s'il en donne
    /// plusieurs, on ne conclut pas.
    ///
    /// Appelée une fois par livre, avant la jointure de ses mots.
    fn apprendre_du_temoin(&mut self, mots: impl IntoIterator<Item = (String, String)>) {
        let mut vus: HashMap<String, Option<String>> = HashMap::new();
        for (forme, lem) in mots {
            let f = sans_cantillation(&forme);
            if !self.vocalisees.contains_key(&f) {
                continue;
            }
            let n = numero_nu(&lem);
            match vus.get(&f) {
                None => {
                    vus.insert(f, Some(n));
                }
                Some(Some(deja)) if *deja != n => {
                    vus.insert(f, None);
                }
                _ => {}
            }
        }
        for (forme, numero) in vus {
            let Some(numero) = numero else { continue };
            if let Some(cible) = self.vocalisees.get(&forme) {
                // Ne recouvre jamais ce que la fiche déclare elle-même.
                self.strong_atteste
                    .entry(cle_de_la_cible(cible))
                    .or_insert_with(|| numero.clone());
            }
        }
    }

    /// **Départager deux fiches qui revendiquent la même clé, sans rien
    /// deviner.**
    ///
    /// Les deux côtés déclarent une forme hébraïque : la fiche dans son §3, le
    /// témoin dans son texte. Quand une seule des candidates déclare celle que
    /// le mot porte, c'est elle — et ce n'est pas une déduction, c'est une
    /// coïncidence attestée de part et d'autre.
    ///
    /// **Mesuré sur Bereshit :** des 146 mots tombant sur une paire disputée,
    /// 79 se tranchent ainsi. Les 66 autres sont des formes fléchies —
    /// `וַיַּרְא` ne ressemble ni à `רָאָה` ni à `רֹאֶה` —, et les départager
    /// demanderait de savoir laquelle des deux fiches est un verbe et laquelle
    /// est un nom. **Rien ne le déclare.** Une règle morphologique inventée ici
    /// rendrait le mot touchable vers la mauvaise fiche, et le lecteur ne
    /// pourrait pas le voir : c'est exactement le défaut qu'on répare.
    ///
    /// Ceux-là restent inertes, et `bin/departager` les présente au vault pour
    /// qu'il tranche **une fois**, au lieu que le pipeline devine à chaque
    /// build.
    fn arbitrer(
        &self,
        cle: &Cle,
        vocalisee: &str,
        lem: Option<&str>,
    ) -> Option<CibleDuNiveauTrois> {
        let pretendants = self.disputes.get(cle)?;
        let squelette = consonnes(vocalisee);
        // **Le témoin déclare ses préfixes ; on ne les devine pas.**
        //
        // `l/3068` dit « un lamed, puis le mot 3068 ». La forme du mot est
        // alors `לַיהוָה`, qui ne ressemble à aucune forme citée — et
        // `יְהוָה` restait inerte sous préfixe alors qu'il se tranchait nu.
        //
        // Comparer la **fin** du squelette est donc licite ici, et seulement
        // ici : la segmentation vient du témoin, pas d'une règle. Sans cette
        // condition, `ראה` se dirait la fin de `מראה` et l'on inventerait une
        // morphologie.
        let prefixe_declare = lem.is_some_and(|l| l.contains('/'));
        // **La vocalisée d'abord, le squelette ensuite.** Le premier étage
        // sépare ce que le second confond — `קָדַשׁ` de `קֹדֶשׁ` —, et le second
        // rattrape les formes que la cantillation seule distinguait.
        seul(pretendants, |l| {
            self.hebreu_de.get(l).is_some_and(|(v, _)| v == vocalisee)
        })
        .or_else(|| {
            seul(pretendants, |l| {
                self.hebreu_de.get(l).is_some_and(|(_, c)| *c == squelette)
            })
        })
        .or_else(|| {
            prefixe_declare.then(|| {
                seul(pretendants, |l| {
                    self.hebreu_de
                        .get(l)
                        .is_some_and(|(_, c)| !c.is_empty() && squelette.ends_with(c.as_str()))
                })
            })?
        })
        .map(|cle| cible_de(&cle))
    }

    /// **Les fiches qui se disputaient ce mot, quand il est resté inerte.**
    ///
    /// Sert `bin/departager` et rien d'autre. Rendre les prétendants plutôt que
    /// la table entière garde `Cle` privée : l'outil n'a pas à savoir par
    /// quelle porte la dispute est arrivée, seulement qui se disputait.
    ///
    /// Vide quand le mot n'est disputé par personne — un mot sans fiche est le
    /// cas ordinaire, pas un cas à examiner.
    pub fn pretendants(&self, mot: &str, lem: Option<&str>) -> &[String] {
        let vocalisee = sans_cantillation(mot);
        let cles = [
            lem.map(|l| Cle::Strong(numero_nu(l))),
            Some(Cle::Vocalisee(vocalisee.clone())),
            Some(Cle::Consonantique(consonnes(&vocalisee))),
        ];
        for cle in cles.into_iter().flatten() {
            if let Some(p) = self.disputes.get(&cle) {
                return p;
            }
        }
        &[]
    }

    /// La forme hébraïque qu'une fiche déclare — pour la montrer à côté du mot.
    pub fn hebreu_declare(&self, lemme: &str) -> Option<&str> {
        self.hebreu_de.get(lemme).map(|(v, _)| v.as_str())
    }
    /// **Ici vivait une règle du participe, et elle était fausse.**
    ///
    /// Elle rangeait « participe → la fiche du nom `roʿeh`, le reste → le verbe
    /// `raʾah` », sur la foi d'une mesure qui disait le témoin n'employant
    /// jamais 7203, le numéro du voyant.
    ///
    /// **La mesure portait sur Bereshit seul.** Le témoin emploie 7203 six fois
    /// dans le WLC — quatre en 1 Samuel 9, une en Ésaïe 28 —, et ce sont
    /// exactement les versets où le voyant paraît, dont celui que le §2.5 cite
    /// pour fonder la fiche. Le bon dénominateur disait le contraire du mauvais.
    ///
    /// Et la règle se trompait aussi de sens : **un participe de *raʾah* reste
    /// le verbe.** Les trois qu'elle a rangés sont « la terre que tu vois »,
    /// « qui me voit », et un **niphal** — *nirʾah*, « qui lui apparut ». Trois
    /// sur trois vers la mauvaise fiche, et plausibles puisque c'est la même
    /// racine : le défaut même qu'on venait de fermer.
    ///
    /// La distinction n'a pas besoin d'une règle : elle est **déjà dans le
    /// témoin**, sous forme de deux numéros. C'est à la fiche `roʿeh` de
    /// déclarer 7203, et la dispute disparaît sans qu'on arbitre rien.
    ///
    /// Relevé par la session du vault, qui a mesuré sur tout le WLC là où je
    /// n'avais regardé qu'un livre.
    fn cible(&self, mot: &str, lem: Option<&str>) -> Option<CibleDuNiveauTrois> {
        let numero = lem.map(numero_nu);

        let vocalisee = sans_cantillation(mot);

        // **Le numéro d'abord**, parce qu'il est le seul vérifiable.
        if let Some(c) = numero.as_ref().and_then(|n| self.strongs.get(n)) {
            return Some(c.clone());
        }
        // Et s'il est disputé, on demande au témoin de trancher.
        if let Some(c) = numero
            .as_ref()
            .and_then(|n| self.arbitrer(&Cle::Strong(n.clone()), &vocalisee, lem))
        {
            return Some(c);
        }

        let par_la_forme = self
            .vocalisees
            .get(&vocalisee)
            .or_else(|| self.consonantiques.get(&consonnes(&vocalisee)))
            .cloned()
            .or_else(|| self.arbitrer(&Cle::Vocalisee(vocalisee.clone()), &vocalisee, lem))
            .or_else(|| {
                self.arbitrer(&Cle::Consonantique(consonnes(&vocalisee)), &vocalisee, lem)
            })?;

        // **Et le numéro a aussi un droit de veto.**
        //
        // C'est là qu'il rapporte le plus, et ce n'est pas là qu'on l'attend.
        // Mesuré à l'écran au premier build qui l'employait :
        //
        //   - `shem` déclare `8034`, « le nom » — et soixante-cinq mots
        //     portant `8035`, qui est *Shem fils de Noach*, s'y joignaient par
        //     la forme ;
        //   - `אֶל` (413, la préposition « vers ») joignait la fiche `el`
        //     quatre-vingt-dix fois.
        //
        // Les deux formes sont identiques, et seule la fonction du mot les
        // sépare. Aucune normalisation de l'hébreu ne peut le voir — c'est
        // précisément ce que « un squelette qui se trompe est silencieux »
        // décrit.
        //
        // Donc : quand la fiche dit son numéro **et** que le témoin en dit un
        // autre, on ne joint pas. Deux affirmations qui se contredisent ne
        // valent pas mieux qu'une absence ; elles valent moins, parce qu'une
        // absence se voit.
        //
        // Une fiche qui ne déclare rien ne peut rien contredire : la jointure
        // par la forme passe alors comme avant, avec sa part de risque, et
        // c'est un argument de plus pour écrire la Source partout.
        if let Some(n) = &numero {
            // **Le veto vaut pour les deux espèces.** Un Shem joint par la
            // forme se fait contredire par le témoin comme une entrée de
            // glossaire — `moreh` le lieu et `moreh` le terme partagent la
            // graphie, et seul le numéro les sépare.
            let lemma = &cle_de_la_cible(&par_la_forme);
            // **Le veto tombe si le mot porte l'un des numéros déclarés.**
            //
            // Un construit en déclare deux ; un mot du témoin n'en porte qu'un,
            // celui de sa moitié. Exiger l'égalité avec la liste entière
            // refuserait les deux moitiés d'un composé que la fiche revendique
            // pourtant.
            let declares: Option<Vec<&String>> = self
                .strong_de
                .get(lemma)
                .map(|v| v.iter().collect())
                .or_else(|| self.strong_atteste.get(lemma).map(|x| vec![x]));
            if let Some(declares) = declares {
                if !declares.contains(&n) {
                    return None;
                }
            }
        }
        Some(par_la_forme)
    }
}

/// Le numéro de Strong **nu**, sans le préfixe de segmentation du témoin.
///
/// Le WLC écrit `c/853` — conjonction plus 853 —, `d/776`, `b/7225`. Le
/// préfixe appartient à **l'occurrence** : il dit qu'un waw ou un article a
/// été soudé devant le mot dans ce verset-là. Le lemme, lui, est le nombre.
///
/// La lettre qui suit, en revanche, reste : `1254 a` et `1254 b` sont deux
/// mots que Strong distingue, et les confondre rouvrirait le défaut qu'on
/// ferme.
fn numero_nu(lem: &str) -> String {
    lem.rsplit('/').next().unwrap_or(lem).trim().to_string()
}

/// Ôte les signes de cantillation et le maqaf, garde les voyelles.
///
/// La cantillation est une notation **musicale** : elle dit comment chanter le
/// verset, jamais quel mot c'est. Deux occurrences du même mot en portent des
/// différentes selon leur place dans la phrase — c'est ce qui fait que `אֱלֹהִ֑ים`
/// et `אֱלֹהִ֖ים` sont le même mot et ne se comparent pas tels quels.
fn sans_cantillation(s: &str) -> String {
    s.chars()
        .filter(|c| {
            !matches!(
                *c,
                '\u{0591}'
                    ..='\u{05AF}'
                        | '\u{05BD}'
                        | '\u{05BE}'
                        | '\u{05BF}'
                        | '\u{05C0}'
                        | '\u{05C3}'
                        | '\u{05C6}'
            )
        })
        .collect::<String>()
        .trim()
        .to_string()
}

/// Ôte les voyelles en plus — il ne reste que les consonnes.
fn consonnes(s: &str) -> String {
    s.chars()
        .filter(|c| {
            !matches!(
                *c,
                '\u{05B0}'..='\u{05BC}' | '\u{05C1}' | '\u{05C2}' | '\u{05C7}'
            )
        })
        .collect()
}

// ───────────────── la translittération, récoltée et jamais inventée ───────

/// **Ce qui donne à un mot source sa translittération** — et refuse quand le
/// vault n'est pas d'accord avec lui-même.
///
/// ## Pourquoi une récolte plutôt qu'un translittérateur
///
/// Passer de l'hébreu vocalisé à des lettres latines demande une chaîne de
/// règles : shewa mobile ou quiescent, daguesh fort ou doux, spirantisation
/// des *begadkefat*, gutturales qui refusent le redoublement. Elles se codent.
/// Ce n'est pas la difficulté qui arrête, c'est le **mode d'échec** : une
/// jointure fausse rend un mot touchable vers la mauvaise fiche, et le lecteur
/// peut au moins s'en apercevoir en arrivant ; une translittération fausse
/// **s'affiche sous le mot** et ressemble en tout point à un fait. Rien, dans
/// sa graphie, ne dit qu'elle a été devinée.
///
/// Le vault en a déjà écrit un millier de sa main, dans les apparats du
/// niveau 3 — `(*bereshit* / בְּרֵאשִׁית)`. Chacun est un couple vérifié par
/// quelqu'un qui lit l'hébreu. On les relève, et l'on s'arrête là.
///
/// ## Deux épreuves, dans cet ordre, et la première porte le sens
///
/// 1. **Le verset.** Les couples du niveau 3 de l'unité et de la **position**
///    où le mot se trouve. C'est l'exact.
/// 2. **Le corpus entier**, pour les mots qu'aucun apparat de leur propre
///    verset ne glose. Une forme que le corpus translittère de deux façons
///    n'en reçoit alors aucune — c'est la règle de [`LiaisonDesMots`] : **un
///    seul prétendant, sinon rien.**
///
/// ## Pourquoi le verset d'abord, et pourquoi ce n'est pas un raffinement
///
/// La première version de ce type n'avait que la seconde épreuve. Elle refusait
/// `אֱלֹהִים` — écrit `ʾElohim` à un endroit, `ʾelohim` à un autre — et le
/// relevé disait « désaccord de casse ». L'auteur a répondu, le 11 septembre
/// 2026, que ce n'en était pas un :
///
/// > « On garde les deux, et on utilise `ʾElohim` quand c'est pour parler de
/// > YHWH, et `ʾelohim` quand c'est pour parler des autres `ʾeloah`/`ʾelohim`
/// > autres que le seul et le vrai YHWH. »
///
/// La distinction n'est donc pas typographique, elle est **sémantique** : la
/// même forme hébraïque se translittère selon **qui elle désigne dans ce
/// verset-là**. Une table qui va de la forme à la translittération ne peut pas
/// la porter — elle a jeté le référent avant même d'arriver à la garde.
///
/// La garde n'avait pas tort : elle refusait pour la bonne raison. C'est la
/// **clé** qui était trop grossière, et replier la casse aurait effacé la
/// distinction au lieu de la servir — en la faisant passer pour du bruit.
///
/// Le vault a déjà tranché, occurrence par occurrence, dans le verset même.
/// Il n'y a rien à arbitrer ici : seulement à ne plus perdre l'information en
/// aplatissant.
///
/// ## Le verset se désigne par sa **position**, jamais par son numéro
///
/// Même clé que [`attacher`], et pour la même raison : quand une **parashah**
/// couvre deux chapitres bibliques, la numérotation repart de ¹ (§2.2) et
/// *Bereshit* 7 porte deux versets « 1 ». Une table indexée par numéro
/// donnerait à l'un la translittération de l'autre — sur cette unité-là
/// seulement, et sans rien dire.
///
/// ## La cantillation ôtée des deux côtés, les voyelles gardées
///
/// La cantillation est une notation musicale : `בָּרָ֣א` et `בָּרָ֥א` sont le même
/// mot, et le vault n'écrit pas ses apparats avec les te'amim du verset. On
/// compare donc les formes dévêtues de leurs accents — voir
/// [`sans_cantillation`].
///
/// Les voyelles, **non**. Le squelette `דבר` porte *davar* et *dibber* : c'est
/// exactement la voyelle qui les sépare, et c'est exactement ce que la
/// translittération est là pour montrer. L'ôter ici reviendrait à jeter la
/// réponse pour élargir la question.
#[derive(Debug, Default)]
pub struct Translitterations {
    /// Forme hébraïque sans cantillation → sa translittération, **seulement
    /// quand le corpus n'en donne qu'une**.
    par_forme: HashMap<String, String>,
    /// Combien de formes la garde a refusées.
    ///
    /// **Gardé, et dit.** Une garde qui refuse en silence ne se distingue pas
    /// d'une récolte qui n'a rien trouvé : le jour où le parcours cesserait de
    /// descendre dans les gloses, la couverture tomberait sans qu'aucun compte
    /// ne bouge.
    refusees: usize,
    /// Unité → position du verset → ses propres couples.
    ///
    /// La table qui porte la décision de l'auteur. Consultée **avant**
    /// `par_forme`, et c'est tout l'objet de la reprise du 11 septembre 2026.
    par_verset: HashMap<String, BTreeMap<usize, HashMap<String, String>>>,
}

/// Ce que la jointure a donné, mot à mot — et surtout ce qu'elle aurait donné
/// sans le verset.
///
/// ## `discordants` est le seul chiffre qui prouve quelque chose
///
/// Les trois premiers disent la couverture, qui se serait mesurée aussi bien
/// avant la reprise. Le quatrième compte les mots que les deux méthodes
/// translittèrent **différemment** : c'est exactement la distinction que
/// l'aplatissement perdait. À zéro, la reprise n'aurait rien changé en
/// pratique, et il faudrait le dire plutôt que de croire avoir corrigé
/// quelque chose.
#[derive(Debug, Default, Clone, Copy)]
pub struct BilanDesTranslitterations {
    /// Mots translittérés par le niveau 3 de leur **propre verset**.
    pub par_le_verset: u32,
    /// Mots que la table du vault translittère, faute de niveau 3 dans leur
    /// verset.
    pub par_la_table: u32,
    /// Mots que seul le corpus entier a su translittérer.
    pub par_le_corpus: u32,
    /// Mots dont le verset et le corpus ne disent **pas la même chose**. Le
    /// verset l'emporte ; ce compte dit ce que la table plate se trompait de
    /// donner.
    pub discordants: u32,
    /// Mots que le corpus **refusait** — deux translittérations hors contexte —
    /// et que leur propre verset tranche.
    ///
    /// C'est le cas d'`אֱלֹהִים`, et c'est la raison d'être de la reprise :
    /// l'ancienne table ne les contournait pas, elle les effaçait.
    pub recuperes: u32,
    /// Mots laissés sans translittération.
    pub sans: u32,
}

impl BilanDesTranslitterations {
    pub fn couverts(&self) -> u32 {
        self.par_le_verset + self.par_la_table + self.par_le_corpus
    }

    pub fn total(&self) -> u32 {
        self.couverts() + self.sans
    }
}

/// Le seul prétendant qui satisfait le critère — ou rien.
///
/// Deux fiches qui déclarent la **même** forme ne se départagent pas davantage
/// que deux qui n'en déclarent aucune. La règle ne change pas d'un étage à
/// l'autre, et elle s'écrit donc une seule fois.
fn seul(pretendants: &[String], convient: impl Fn(&str) -> bool) -> Option<String> {
    let mut gagnants = pretendants.iter().filter(|l| convient(l));
    let premier = gagnants.next()?;
    if gagnants.next().is_some() {
        return None;
    }
    Some(premier.clone())
}

/// Inscrit un prétendant, sans doublon.
/// **La clé interne d'une fiche — son espèce et son lemme.**
///
/// `moreh` est un terme *et* un lieu : deux fiches, deux feuilles, un seul
/// lemme. Les tables de jointure les confondraient en une clé unique, et la
/// gagnante serait celle que l'ordre du fichier a mise en dernier — le défaut
/// que cette couche a fermé le 16 septembre, qui reviendrait par la porte des
/// Shemot.
///
/// Le séparateur est `U+0001`, qu'aucun lemme ne porte. Il ne sort jamais :
/// `cible_de` le retire avant de rendre la cible.
fn cle_de(shem: bool, lemme: &str) -> String {
    format!("{}\u{1}{lemme}", if shem { 's' } else { 't' })
}

/// La cible que le lecteur ouvrira, reconstruite depuis la clé interne.
fn cible_de(cle: &str) -> CibleDuNiveauTrois {
    match cle.split_once('\u{1}') {
        Some(("s", lemma)) => CibleDuNiveauTrois::Shem {
            lemma: lemma.to_string(),
        },
        Some((_, lemma)) => CibleDuNiveauTrois::Term {
            lemma: lemma.to_string(),
        },
        // Une clé sans espèce ne devrait pas exister ; la traiter en terme
        // plutôt que de paniquer, et laisser le lemme intact.
        None => CibleDuNiveauTrois::Term {
            lemma: cle.to_string(),
        },
    }
}

/// Le chemin inverse — la clé interne d'une cible déjà formée.
fn cle_de_la_cible(cible: &CibleDuNiveauTrois) -> String {
    match cible {
        CibleDuNiveauTrois::Shem { lemma } => cle_de(true, lemma),
        CibleDuNiveauTrois::Term { lemma } => cle_de(false, lemma),
    }
}

fn pretendre(table: &mut HashMap<String, Vec<String>>, cle: String, lemme: &str) {
    let e = table.entry(cle).or_default();
    if !e.iter().any(|l| l == lemme) {
        e.push(lemme.to_string());
    }
}

/// Sépare ce qui est sûr de ce qui est disputé.
///
/// **La différence avec `table_sure` tient en un mot : celle-ci ne jette pas.**
/// Une clé que deux fiches revendiquent n'est pas perdue, elle est mise de côté
/// avec ses prétendants — c'est ce qui permet de la départager plus tard par ce
/// que le témoin montre, au lieu de la trancher au hasard ou de l'abandonner.
fn trier(
    brut: HashMap<String, Vec<String>>,
    quelle: fn(String) -> Cle,
    disputes: &mut HashMap<Cle, Vec<String>>,
) -> HashMap<String, CibleDuNiveauTrois> {
    let mut surs = HashMap::new();
    for (cle, mut lemmes) in brut {
        if lemmes.len() == 1 {
            surs.insert(cle, cible_de(&lemmes.remove(0)));
        } else {
            lemmes.sort();
            disputes.insert(quelle(cle), lemmes);
        }
    }
    surs
}

/// **Un numéro que deux fiches revendiquent, quand l'une est un construit.**
///
/// Cinq numéros du glossaire sont revendiqués deux fois, et les cinq opposent
/// une fiche simple à un construit qui la contient :
///
/// ```text
/// 136      ʾadonai        contre  ʾadonai-yhwh
/// 2896 a   tov            contre  tov-meʾod
/// 3068     yhwh           contre  yhwh-elohim
/// 410      ʾel            contre  ʾel-roi, ʾel-shaddai, ʾel-ʿelyon
/// 430      ʾelohim        contre  yhwh-elohim
/// ```
///
/// **Ce n'est pas un arbitrage, c'est une lecture de ce que les deux
/// déclarent.** Un mot du témoin porte **un** numéro, parce qu'il est **un**
/// mot — le témoin segmente lui-même les construits. Une fiche qui déclare
/// `2896 a` décrit ce mot ; une fiche qui déclare `2896 a + 3966` décrit une
/// **paire**, dont ce mot n'est que la moitié. Les deux affirmations ne portent
/// pas sur la même chose, et la première seule répond à la question posée.
///
/// Le construit ne perd rien : il reste joignable par son autre numéro, celui
/// qui le distingue — `7706` pour `ʾel-shaddai`, `3966` pour `tov-meʾod`. C'est
/// d'ailleurs la moitié qui le nomme.
///
/// **Ce que ça rend, mesuré** : les cinq derniers mots inertes de *Bereshit*,
/// qui n'ouvraient rien. Avant cette règle, toucher `טֹבֹת` — « elles étaient
/// belles » — ne menait nulle part parce que `tov meʾod` revendiquait le même
/// numéro que `tov`.
///
/// **Et ce qu'elle ne fait pas.** Quand aucun prétendant ne déclare le numéro
/// seul, ou quand plusieurs le font, la dispute reste entière : on ne choisit
/// toujours pas. La règle ne s'applique qu'au cas où la déclaration désigne
/// elle-même un vainqueur.
fn departager_par_l_arite(
    strongs: &mut HashMap<String, CibleDuNiveauTrois>,
    disputes: &mut HashMap<Cle, Vec<String>>,
    seuls_par_numero: &HashMap<String, Vec<String>>,
) {
    let tranchees: Vec<(Cle, String)> = disputes
        .iter()
        .filter_map(|(cle, pretendants)| {
            let Cle::Strong(numero) = cle else {
                return None;
            };
            let seuls = seuls_par_numero.get(numero)?;
            let mut candidats = pretendants.iter().filter(|l| seuls.contains(l));
            let gagnant = candidats.next()?;
            // Exactement un, sinon rien — la règle de la maison.
            candidats
                .next()
                .is_none()
                .then(|| (cle.clone(), gagnant.clone()))
        })
        .collect();
    for (cle, lemma) in tranchees {
        disputes.remove(&cle);
        if let Cle::Strong(numero) = cle {
            strongs.insert(numero, cible_de(&lemma));
        }
    }
}

/// La règle « un seul prétendant, sinon rien », appliquée à une liste.
///
/// Sert aux deux étages — le corpus entier et un verset seul —, et c'est
/// voulu : deux écritures de la même garde finiraient par diverger, et rien ne
/// dirait laquelle croire.
fn table_sure<'a>(
    couples: impl IntoIterator<Item = (&'a str, &'a str)>,
) -> (HashMap<String, String>, usize) {
    let mut vues: HashMap<String, Option<String>> = HashMap::new();
    for (translit, hebreu) in couples {
        let forme = sans_cantillation(hebreu);
        let dit = translit.trim().to_string();
        if forme.is_empty() || dit.is_empty() {
            continue;
        }
        match vues.get(&forme) {
            // Déjà vue, et la même : rien ne change.
            Some(Some(deja)) if *deja == dit => {}
            // Déjà vue, et une autre : la forme ne dit plus rien.
            Some(_) => {
                vues.insert(forme, None);
            }
            None => {
                vues.insert(forme, Some(dit));
            }
        }
    }
    let refusees = vues.values().filter(|d| d.is_none()).count();
    (
        vues.into_iter()
            .filter_map(|(forme, dit)| dit.map(|d| (forme, d)))
            .collect(),
        refusees,
    )
}

impl Translitterations {
    /// Récolte des couples `(translit, hébreu)` déjà relevés.
    ///
    /// Séparée du parcours du corpus pour une raison d'épreuve : c'est ici
    /// qu'est la décision — accepter, refuser —, et une épreuve doit pouvoir
    /// l'atteindre sans monter un corpus entier.
    pub fn recoltee<'a>(couples: impl IntoIterator<Item = (&'a str, &'a str)>) -> Self {
        let (par_forme, refusees) = table_sure(couples);
        Self {
            par_forme,
            refusees,
            par_verset: HashMap::new(),
        }
    }

    /// Range les couples d'**un** verset, désigné par son unité et sa position.
    ///
    /// La même garde qu'au corpus, et elle ne sert presque jamais ici : il
    /// faudrait qu'un seul verset translittère deux fois la même forme de deux
    /// façons. Si ça arrive, le verset se tait et le corpus répond — c'est-à-
    /// dire qu'il se tait aussi, puisqu'il a vu les deux.
    pub fn ajouter_le_verset(
        &mut self,
        unite: &str,
        position: usize,
        couples: &[(String, String)],
    ) {
        let (table, _) = table_sure(couples.iter().map(|(t, h)| (t.as_str(), h.as_str())));
        if table.is_empty() {
            return;
        }
        self.par_verset
            .entry(unite.to_string())
            .or_default()
            .insert(position, table);
    }

    /// Ce que le niveau 3 de **ce verset-là** dit de ce mot.
    fn dans_le_verset(&self, unite: &str, position: usize, mot: &str) -> Option<String> {
        self.par_verset
            .get(unite)?
            .get(&position)?
            .get(&sans_cantillation(mot))
            .cloned()
    }

    /// La translittération de ce mot, si le corpus en donne une et une seule.
    fn pour(&self, mot: &str) -> Option<String> {
        self.par_forme.get(&sans_cantillation(mot)).cloned()
    }

    /// **La jointure telle qu'elle est publiée** — le verset, puis la table du
    /// vault, puis le corpus.
    ///
    /// `de_la_table` est ce que la table dit du mot **à sa place** :
    /// - `None` : la table ne connaît pas ce verset — le corpus répond ;
    /// - `Some(None)` : elle le connaît, et ce mot n'a pas de lecture (un
    ///   *ketiv* sans points). Rien ne s'affiche, et le corpus n'est pas
    ///   consulté : il ne connaît que la forme, la table connaît le mot.
    ///
    /// Rend aussi ce qu'il faut pour le bilan : le verset l'emporte, et l'on
    /// sait dire quand il contredit le corpus.
    fn a_l_occurrence(
        &self,
        unite: &str,
        position: usize,
        mot: &str,
        de_la_table: Option<Option<&str>>,
        bilan: &mut BilanDesTranslitterations,
    ) -> Option<String> {
        let du_corpus = self.pour(mot);
        match self.dans_le_verset(unite, position, mot) {
            Some(du_verset) => {
                match du_corpus.as_deref() {
                    // Le corpus disait autre chose : la table plate donnait le
                    // mauvais mot, et rien ne l'aurait montré.
                    Some(autre) if autre != du_verset => bilan.discordants += 1,
                    Some(_) => {}
                    // Le corpus se taisait, faute d'avoir su choisir. Le verset,
                    // lui, sait — parce que l'auteur y a déjà tranché.
                    None => bilan.recuperes += 1,
                }
                bilan.par_le_verset += 1;
                Some(du_verset)
            }
            None => match (de_la_table, du_corpus) {
                (Some(Some(lue)), _) => {
                    bilan.par_la_table += 1;
                    Some(lue.to_string())
                }
                (Some(None), _) | (None, None) => {
                    bilan.sans += 1;
                    None
                }
                (None, Some(d)) => {
                    bilan.par_le_corpus += 1;
                    Some(d)
                }
            },
        }
    }

    /// Combien de formes sont retenues — pour le relevé, rien d'autre.
    pub fn retenues(&self) -> usize {
        self.par_forme.len()
    }

    /// Combien la garde en a refusées pour ambiguïté.
    pub fn refusees(&self) -> usize {
        self.refusees
    }
}

/// Relève les couples `(translit, hébreu)` d'une suite de blocs.
///
/// **La descente passe par les gloses**, parce que c'est là que le niveau 3
/// vit : `(*chesed* / חֶסֶד)` s'écrit le plus souvent dans un commentaire. Un
/// parcours de surface en manquerait la majorité sans rien dire — il
/// récolterait simplement moins, et la couverture serait basse sans cause
/// visible.
fn couples_des_blocs(blocs: &[Block], dans: &mut Vec<(String, String)>) {
    for bloc in blocs {
        match bloc {
            Block::Heading { nodes, .. } | Block::Para { nodes } | Block::Quote { nodes } => {
                couples_des_noeuds(nodes, dans)
            }
            Block::Verses { verses } => {
                for v in verses {
                    couples_des_noeuds(&v.nodes, dans);
                }
            }
            Block::List { items, .. } => {
                for item in items {
                    couples_des_noeuds(item, dans);
                }
            }
            Block::Table { headers, rows } => {
                for cellule in headers.iter().chain(rows.iter().flatten()) {
                    couples_des_noeuds(cellule, dans);
                }
            }
            Block::Rule => {}
        }
    }
}

fn couples_des_noeuds(noeuds: &[Inline], dans: &mut Vec<(String, String)>) {
    for noeud in noeuds {
        match noeud {
            Inline::Translit {
                translit, hebrew, ..
            } => dans.push((translit.clone(), hebrew.clone())),
            Inline::Gloss { children }
            | Inline::Em { children }
            | Inline::Accentuation { children }
            | Inline::Link { children, .. } => couples_des_noeuds(children, dans),
            _ => {}
        }
    }
}

/// Récolte la table sur les unités **publiées**.
///
/// ## L'unité entière, titre et pied compris
///
/// C'est la leçon que `niveau_trois::resoudre_l_unite` a déjà payée : un titre
/// d'unité et les notes d'un pied de page sont livrés comme le reste, et un
/// parcours qui s'arrêterait à `blocks` y laisserait des couples au sol. Ici
/// l'oubli serait muet — moins de mots translittérés, sans qu'aucun compte ne
/// bouge.
///
/// ## Le publié, et non le vault
///
/// On récolte sur ce que le lecteur reçoit. Un apparat écrit dans une unité
/// non publiée ne fait pas autorité sur un mot que le lecteur voit aujourd'hui
/// — et il pourrait, à lui seul, rendre une forme ambiguë et l'effacer de la
/// table.
pub fn translitterations(unites: &[Chapter]) -> Translitterations {
    // ── Le corpus entier, d'abord ────────────────────────────────────────
    let mut couples: Vec<(String, String)> = Vec::new();
    for unite in unites {
        couples_des_noeuds(&unite.title_nodes, &mut couples);
        couples_des_blocs(&unite.blocks, &mut couples);
        if let Some(pied) = &unite.footer {
            couples_des_blocs(&pied.notes, &mut couples);
        }
    }
    let mut table =
        Translitterations::recoltee(couples.iter().map(|(t, h)| (t.as_str(), h.as_str())));

    // ── Puis chaque verset, à sa position ────────────────────────────────
    //
    // **La position se compte exactement comme `preparer` la comptera** : les
    // `Block::Verses` à plat, dans l'ordre, et rien d'autre — elle court donc
    // *à travers* les paragraphes, et ne repart pas avec eux. Deux façons de
    // numéroter les mêmes versets finiraient par diverger d'un cran, et un
    // décalage d'un cran produit un fichier bien formé que rien ne distingue
    // d'un fichier juste.
    for unite in unites {
        let mut position = 0usize;
        for bloc in &unite.blocks {
            let Block::Verses { verses } = bloc else {
                continue;
            };
            for v in verses {
                let mut du_verset = Vec::new();
                couples_des_noeuds(&v.nodes, &mut du_verset);
                if !du_verset.is_empty() {
                    table.ajouter_le_verset(&unite.id, position, &du_verset);
                }
                position += 1;
            }
        }
    }
    table
}

// ───────────────────────────── la plage biblique ──────────────────────────

/// Une plage de versets bibliques, dépliée en couples ordonnés.
///
/// Quatre formes traversent le corpus, et il faut les quatre :
///
/// ```text
/// 3            un chapitre entier
/// 7-8          une plage de chapitres
/// 9:18-29      une plage de versets dans un chapitre
/// 1:1 — 2:3    d'un chapitre à l'autre
/// ```
///
/// Le tiret peut être court, demi-cadratin ou cadratin — le corpus emploie les
/// trois, et n'en distinguer qu'un ferait échouer une unité sur quatre sans
/// que rien ne le dise.
fn deplier(reference: &str, versets_par_chapitre: &BTreeMap<u32, u32>) -> Option<Vec<(u32, u32)>> {
    let r = reference.trim();
    let tiret = |s: &str| s.replace(['—', '–'], "-");
    let r = tiret(r);

    let nombre = |s: &str| s.trim().parse::<u32>().ok();
    let tout = |c: u32| -> Option<Vec<(u32, u32)>> {
        let n = *versets_par_chapitre.get(&c)?;
        Some((1..=n).map(|v| (c, v)).collect())
    };

    // « 1:1 - 2:3 »
    if let Some((g, d)) = r.split_once('-') {
        if let (Some((c1, v1)), Some((c2, v2))) = (g.split_once(':'), d.split_once(':')) {
            let (c1, v1) = (nombre(c1)?, nombre(v1)?);
            let (c2, v2) = (nombre(c2)?, nombre(v2)?);
            let mut out = Vec::new();
            for c in c1..=c2 {
                let dernier = *versets_par_chapitre.get(&c)?;
                let debut = if c == c1 { v1 } else { 1 };
                let fin = if c == c2 { v2 } else { dernier };
                out.extend((debut..=fin).map(|v| (c, v)));
            }
            return Some(out);
        }
        // « 9:18-29 »
        if let Some((c, v1)) = g.split_once(':') {
            let (c, v1, v2) = (nombre(c)?, nombre(v1)?, nombre(d)?);
            return Some((v1..=v2).map(|v| (c, v)).collect());
        }
        // « 7-8 »
        let (c1, c2) = (nombre(g)?, nombre(d)?);
        let mut out = Vec::new();
        for c in c1..=c2 {
            out.extend(tout(c)?);
        }
        return Some(out);
    }

    // « 3 »
    tout(nombre(&r)?)
}

/// Replie une plage biblique dépliée selon les réunions de l'unité.
///
/// Chaque élément rendu est **un verset ONT**, et porte les versets bibliques
/// qu'il couvre — un seul d'ordinaire, plusieurs là où l'unité en réunit. La
/// jointure reste positionnelle : la position `i` du résultat est le verset
/// `i` de l'unité.
///
/// Refuse plutôt que deviner : une réunion hors de la plage, ou qui en
/// chevauche une autre, donnerait une jointure décalée que rien ne trahit.
pub fn replier(plage: &[(u32, u32)], reunions: &[Reunion]) -> Result<Vec<Vec<(u32, u32)>>, String> {
    let mut triees = reunions.to_vec();
    triees.sort_by_key(|r| (r.chapitre, r.premier));
    for paire in triees.windows(2) {
        let (a, b) = (paire[0], paire[1]);
        if a.chapitre == b.chapitre && b.premier <= a.dernier {
            return Err(format!(
                "les réunions {}:{}-{} et {}:{}-{} se chevauchent",
                a.chapitre, a.premier, a.dernier, b.chapitre, b.premier, b.dernier
            ));
        }
    }

    let mut groupes: Vec<Vec<(u32, u32)>> = plage.iter().map(|r| vec![*r]).collect();
    // À rebours : replier une réunion ne déplace que ce qui la suit, donc les
    // positions des réunions encore à traiter restent justes.
    for r in triees.iter().rev() {
        let hors_plage = || {
            format!(
                "la réunion {}:{}-{} sort de la plage de l'unité",
                r.chapitre, r.premier, r.dernier
            )
        };
        let debut = plage
            .iter()
            .position(|&x| x == (r.chapitre, r.premier))
            .ok_or_else(hors_plage)?;
        let fin = debut + (r.dernier - r.premier) as usize;
        if plage.get(fin) != Some(&(r.chapitre, r.dernier)) {
            return Err(hors_plage());
        }
        let reunis = plage[debut..=fin].to_vec();
        groupes.splice(debut..=fin, [reunis]);
    }
    Ok(groupes)
}

// ───────────────────────────────── l'émission ─────────────────────────────

/// Ce que la préparation rend : de quoi écrire, et de quoi parler.
///
/// Une structure nommée plutôt qu'un quadruplet — clippy le demandait, et il
/// avait raison sur le fond : `Result<Option<(A, Vec<(String, B)>, Vec<String>,
/// Vec<String>)>>` oblige à relire la signature pour savoir lequel des deux
/// `Vec<String>` porte les écarts et lequel porte les relevés.
pub struct Preparation {
    pub manifeste: ManifesteSources,
    /// **Le bilan des mots que deux fiches se disputaient.**
    ///
    /// Il voyage jusqu'à `stdout` parce qu'un compte sans son dénominateur ne
    /// dit rien : « 144 inertes » se lit comme une panne, « 144 inertes sur
    /// 1 600 disputés, 87 tranchés » se lit comme un état du lexique.
    ///
    /// `bin/departager` en donne le détail ; cette ligne dit seulement s'il y a
    /// lieu de le lancer.
    pub disputes: BilanDesDisputes,
    /// `(chemin relatif, contenu)` pour chaque livre × témoin.
    pub fichiers: Vec<(String, LivreSources)>,
    /// Les fichiers frères des divergences d'éditions.
    pub fichiers_editions: Vec<(String, EditionsComparees)>,
    /// Les unités écartées faute de jointure sûre. Rien de faux n'est émis.
    pub ecartees: Vec<String>,
    /// Ce qui mérite l'œil de l'auteur sans rien empêcher.
    pub releves: Vec<String>,
    /// **La longueur réelle de chaque chapitre biblique** — `(livre ONT,
    /// chapitre) → son dernier verset`, telle que les témoins la portent.
    ///
    /// ## À quoi ça sert ailleurs, puisque la jointure n'en a pas besoin
    ///
    /// `renvois::interne` doit connaître la longueur du premier chapitre d'une
    /// plage à cheval, et il la **déduit** du nombre de versets de l'unité. La
    /// déduction est juste tant que l'unité porte un verset par verset
    /// biblique — et elle ne peut pas s'apercevoir qu'une unité en a réuni
    /// deux, puisque c'est de ce compte-là qu'elle part.
    ///
    /// Ce module est le seul endroit du pipeline qui lise la longueur vraie :
    /// elle est dans les `.jsonl` du vault, nulle part ailleurs. On la sort
    /// donc ici pour que `renvois::eprouver_les_deductions` puisse confronter
    /// l'affirmation à la mesure.
    ///
    /// ## Ce qui n'y figure pas, et pourquoi l'absence est un état
    ///
    /// Un chapitre n'entre ici que si **tous** les fichiers sources qui le
    /// couvrent lui donnent la même longueur. Deux cas l'en font sortir, et
    /// aucun des deux n'est une panne :
    ///
    /// - **les témoins se contredisent** — l'Apocalypse 12 porte 18 versets au
    ///   SBLGNT et 17 au byzantin. La longueur « réelle » n'est alors pas un
    ///   fait unique, et prendre l'une des deux serait choisir sans le dire ;
    /// - **deux livres reçus partagent un livre ONT** — `melakhim` couvre 1 et
    ///   2 Rois, dont les chapitres 1 portent le même numéro sans être le même
    ///   chapitre. La clé `(melakhim, 1)` ne désigne alors rien de précis.
    ///
    /// L'absence vaut donc **non mesuré**, et le contrôle en aval la traite
    /// comme telle — jamais comme un succès. Un contrôle qui rend vert faute
    /// d'avoir regardé est pire qu'un contrôle absent.
    pub longueurs_de_chapitre: BTreeMap<(String, u32), u32>,
    /// Ce que la jointure des translittérations a donné — voir
    /// [`BilanDesTranslitterations`].
    pub translitterations: BilanDesTranslitterations,
    /// Les mots émis qui nomment une personne de la carte.
    pub person_words: u32,
}

/// Accroche les divergences d'éditions aux positions d'une unité.
///
/// ## Pourquoi par position et non par numéro de verset
///
/// Le numéro affiché ==n'est pas unique dans une unité== : quand une
/// **parashah** couvre deux chapitres bibliques, la numérotation repart de ¹
/// au second (§2.2 du vault). *Bereshit* 7 porte ainsi deux versets « 1 ».
///
/// Un apparat accroché par numéro s'attacherait donc aux deux — sur cette
/// unité-là seulement, et sans rien dire. C'est le défaut qui passe tous les
/// essais sauf un, et l'essai qui le trouve n'est écrit que par quelqu'un qui
/// connaissait déjà le piège.
///
/// La position, elle, est unique par construction.
fn attacher(
    plage: &[Vec<(u32, u32)>],
    versets: &[VersetPublie],
    par_ref: &BTreeMap<(u32, u32), Vec<EntreeApparat>>,
) -> Vec<DivergencePubliee> {
    let mut out = Vec::new();
    for (i, refs) in plage.iter().enumerate() {
        for e in refs
            .iter()
            .flat_map(|r| par_ref.get(r).into_iter().flatten())
        {
            out.push(DivergencePubliee {
                i,
                n: versets[i].n,
                lecon: e.lecon.clone(),
                editions: e.editions.clone(),
                crochets: e.crochets.clone(),
                variantes: e.variantes.clone(),
            });
        }
    }
    out
}

/// Lit `sources/` et rend ce qu'il faut écrire — ou l'erreur qui arrête tout.
///
/// Un vault sans `sources/` rend `Ok(None)` : la couche est facultative, et
/// son absence n'est pas une panne.
/// La table des translittérations d'un livre, tenue par le vault :
/// `sources/translitterations/<témoin>/<livre>.json`, de la forme
/// `{"Gen.5.1": ["zèh", "séfèř", …]}`.
///
/// **La clé est la place du mot**, alignée sur `w` dans le `.jsonl` du témoin
/// — pas sa forme : l'accent change parfois la lecture d'une même graphie. Le
/// vault l'engendre de ses règles depuis les points, et c'est lui qui en
/// répond ; on la lit, on ne la corrige pas.
///
/// Absente, elle rend une table vide : un livre sans table garde la récolte
/// du niveau 3. Présente mais illisible, elle arrête tout — se taire ferait
/// disparaître des milliers de translittérations sans qu'aucun compte ne le
/// dise autrement qu'en baisse.
fn lire_la_table_des_lectures(
    dossier: &Path,
    temoin: &str,
    livre: &str,
) -> Result<HashMap<String, Vec<Option<String>>>, String> {
    read_word_table(dossier, "translitterations", temoin, livre)
}

/// **La carte des personnes d'un livre**, tenue par le vault :
/// `sources/personnes/<témoin>/<livre>.json`, de la même forme que la table
/// des translittérations — par verset, une liste alignée sur `w`, qui porte la
/// clé d'une fiche de `lexique/` ou `null`. Les versets sans personne sont
/// absents. Voir [`attach_persons`] pour ce qu'on en fait, et ce qu'on refuse.
fn read_person_map(
    dossier: &Path,
    temoin: &str,
    livre: &str,
) -> Result<HashMap<String, Vec<Option<String>>>, String> {
    read_word_table(dossier, PERSONS, temoin, livre)
}

/// Le dossier de `sources/` qui porte la carte des personnes.
const PERSONS: &str = "personnes";

/// Une table du vault **alignée sur les mots** d'un témoin :
/// `sources/<couche>/<témoin>/<livre>.json`. Absente, elle est vide ;
/// présente mais illisible, elle arrête tout.
fn read_word_table(
    dossier: &Path,
    layer: &str,
    temoin: &str,
    livre: &str,
) -> Result<HashMap<String, Vec<Option<String>>>, String> {
    let chemin = dossier
        .join(layer)
        .join(temoin)
        .join(format!("{livre}.json"));
    if !chemin.is_file() {
        return Ok(HashMap::new());
    }
    let brut =
        fs::read_to_string(&chemin).map_err(|e| format!("lecture de {}: {e}", chemin.display()))?;
    serde_json::from_str(&brut).map_err(|e| format!("{} illisible : {e}", chemin.display()))
}

/// **Les personnes d'un verset**, alignées sur les mots que le témoin
/// étiquette — ceux que [`MotPublie`] émet.
///
/// `words` est le verset entier, `w` du témoin : sa forme, et s'il est
/// étiqueté. `keys` est la ligne de la carte pour ce verset, alignée sur
/// `w`. `resolve_person` rend la clé de la fiche **livrée** que la clé de la
/// carte désigne, ou rien.
///
/// ## Trois refus, et tous arrêtent la construction
///
/// La table des translittérations se contente d'un relevé quand elle ne
/// s'aligne pas : le verset s'en passe, et rien de faux ne s'affiche. Une
/// personne, si : rattacher un nom au mauvais mot, c'est faire toucher au
/// lecteur un porteur qui n'est pas celui du texte. Et une clé qui ne mène à
/// aucune fiche ouvrirait une feuille vide. Le vault engendre la carte ; une
/// carte fausse est un défaut du vault, et il se dit avec le livre, le verset
/// et le mot.
///
/// - **une clé sans fiche livrée** ;
/// - **une ligne qui ne compte pas autant de mots que le verset** ;
/// - **une clé posée sur un mot que le témoin n'étiquette pas** : ce mot
///   n'est pas émis, la personne serait perdue en silence.
fn attach_persons(
    reference: &str,
    words: &[(&str, bool)],
    keys: &[Option<String>],
    resolve_person: &dyn Fn(&str) -> Option<String>,
) -> Result<Vec<Option<String>>, String> {
    if keys.len() != words.len() {
        return Err(format!(
            "{reference} : la carte des personnes porte {} mots, le témoin {} — \
             elle ne s'aligne plus sur le verset",
            keys.len(),
            words.len()
        ));
    }
    let mut persons = Vec::new();
    for (position, ((form, tagged), key)) in words.iter().zip(keys).enumerate() {
        let person = match key {
            Some(key) => {
                let Some(lemma) = resolve_person(key) else {
                    return Err(format!(
                        "{reference}, mot {} ({form}) : la carte des personnes désigne \
                         « {key} », qui n'est aucune fiche livrée",
                        position + 1
                    ));
                };
                if !tagged {
                    return Err(format!(
                        "{reference}, mot {} ({form}) : la carte des personnes y place \
                         « {key} », mais le témoin n'étiquette pas ce mot — il n'est pas \
                         émis, et la personne serait perdue",
                        position + 1
                    ));
                }
                Some(lemma)
            }
            None => None,
        };
        if *tagged {
            persons.push(person);
        }
    }
    Ok(persons)
}

/// **La carte l'emporte sur le numéro de Strong.** Le numéro ne sépare pas
/// deux porteurs du même nom ; la carte, faite verset par verset, sait lequel
/// le texte désigne. Mesuré sur la copie d'essai du vault du 23 décembre
/// 2026 : sur 522 mots rattachés, 86 ouvraient une autre fiche par le numéro —
/// `Ḥawilah` le pays là où *Bereshit* 10:7 nomme `Ḥawilah`, fils de Kush.
fn apply_persons(mots: &mut [MotPublie], persons: Vec<Option<String>>) {
    for (mot, person) in mots.iter_mut().zip(persons) {
        if let Some(lemma) = person {
            mot.cible = Some(CibleDuNiveauTrois::Shem {
                lemma: lemma.clone(),
            });
            mot.person = Some(lemma);
        }
    }
}

/// Le dossier des tables de vis-à-vis, sous `sources/`.
const ALIGNMENTS: &str = "vis-a-vis";

/// **La table de vis-à-vis d'un livre**, tenue par le vault :
/// `sources/vis-a-vis/<témoin>/<livre ONT>.json`, de la forme
/// `{"<unité>": ["12", null, "12", "13"]}` — une entrée par verset ONT, dans
/// l'ordre de l'unité, qui nomme le chapitre du témoin à montrer en face, ou
/// `null` quand le témoin n'a rien pour ce verset.
///
/// Elle sert les livres dont le témoin **n'a pas la numérotation de l'ONT** :
/// un texte découpé en chapitres seulement ne peut pas se joindre par plage,
/// et c'est le vault qui sait quel chapitre répond à quel verset.
///
/// Nommée par le livre **ONT** et non par le livre du témoin : ses clés sont
/// des unités ONT, et c'est à elles qu'elle appartient.
///
/// Absente, elle rend une table vide. Illisible, elle arrête tout.
fn read_alignment_table(
    dossier: &Path,
    temoin: &str,
    livre: &str,
) -> Result<BTreeMap<String, Vec<Option<String>>>, String> {
    let chemin = dossier
        .join(ALIGNMENTS)
        .join(temoin)
        .join(format!("{livre}.json"));
    if !chemin.is_file() {
        return Ok(BTreeMap::new());
    }
    let brut =
        fs::read_to_string(&chemin).map_err(|e| format!("lecture de {}: {e}", chemin.display()))?;
    serde_json::from_str(&brut).map_err(|e| format!("{} illisible : {e}", chemin.display()))
}

/// Un chapitre du témoin, joint d'un seul tenant.
struct WitnessChapter {
    text: String,
    label: Option<String>,
    words: Vec<MotPublie>,
}

/// Réunit les versets d'un témoin en chapitres, dans l'ordre des versets.
fn witness_chapters(
    texts: &BTreeMap<(u32, u32), String>,
    words: &BTreeMap<(u32, u32), Vec<MotPublie>>,
    labels: &BTreeMap<u32, String>,
) -> BTreeMap<u32, WitnessChapter> {
    let mut chapters: BTreeMap<u32, WitnessChapter> = BTreeMap::new();
    // `BTreeMap` rend les clés triées : (chapitre, verset) croissants.
    for (reference, text) in texts {
        let chapter = chapters.entry(reference.0).or_insert(WitnessChapter {
            text: String::new(),
            label: labels.get(&reference.0).cloned(),
            words: Vec::new(),
        });
        if !chapter.text.is_empty() {
            chapter.text.push(' ');
        }
        chapter.text.push_str(text);
        chapter
            .words
            .extend(words.get(reference).cloned().unwrap_or_default());
    }
    chapters
}

/// Pourquoi une ligne de la table ne se déplie pas.
#[derive(Debug)]
enum AlignmentRefusal {
    /// Le compte ne tombe pas sur l'unité. C'est le sort d'un brouillon qui
    /// vient de gagner un verset : il suit la garde de jointure, qui saute
    /// l'unité et le dit, et n'arrête que sur une unité validée.
    Count(String),
    /// La table nomme un chapitre que le témoin ne porte pas. Aucun brouillon
    /// n'explique ça : la table affirme une chose fausse du témoin, et la
    /// construction s'arrête.
    UnknownChapter(String),
}

/// **Déplie une ligne de la table de vis-à-vis en versets publiés.**
///
/// Une entrée par verset ONT, **à son rang** : la jointure reste
/// positionnelle, comme partout dans ce module. Un `null` garde sa place avec
/// un texte vide — le retirer décalerait tous les versets qui le suivent, et
/// un décalage produit un fichier bien formé que rien ne distingue d'un juste.
///
/// Le chapitre est **répété** sur chaque verset qui le nomme. C'est le prix
/// d'une forme que les apps installées lisent déjà : elles prennent le verset
/// à son rang et montrent `t`.
///
/// Refuse plutôt que deviner, et de deux façons qui ne se valent pas — voir
/// [`AlignmentRefusal`].
fn unfold_alignment(
    numbers: &[u32],
    row: &[Option<String>],
    chapters: &BTreeMap<u32, WitnessChapter>,
) -> Result<Vec<VersetPublie>, AlignmentRefusal> {
    if row.len() != numbers.len() {
        return Err(AlignmentRefusal::Count(format!(
            "la table de vis-à-vis porte {} entrées, l'unité {} versets",
            row.len(),
            numbers.len()
        )));
    }
    numbers
        .iter()
        .zip(row)
        .map(|(&n, entry)| {
            let Some(name) = entry else {
                return Ok(VersetPublie {
                    n,
                    t: String::new(),
                    mots: Vec::new(),
                    bloc: None,
                    label: None,
                });
            };
            let chapter = name
                .trim()
                .parse::<u32>()
                .ok()
                .and_then(|c| chapters.get(&c))
                .ok_or_else(|| {
                    AlignmentRefusal::UnknownChapter(format!(
                        "le verset {n} réclame le chapitre « {name} », que le témoin ne porte pas"
                    ))
                })?;
            Ok(VersetPublie {
                n,
                t: chapter.text.clone(),
                mots: chapter.words.clone(),
                bloc: Some(name.trim().to_string()),
                label: chapter.label.clone(),
            })
        })
        .collect()
}

/// **Ce que `preparer` pose sur chaque mot émis**, et qu'il reçoit de
/// `build` parce que c'est là que les fiches existent : la fiche qu'il ouvre,
/// sa translittération, la personne qu'il nomme.
pub struct WordAnnotations<'a> {
    pub liaison: &'a mut LiaisonDesMots,
    pub translitterations: &'a Translitterations,
    /// **La fiche livrée qu'une clé de la carte des personnes désigne.**
    ///
    /// Passée, et non calculée ici : la clé d'une fiche est son nom de
    /// fichier passé par `inline::slugify`, et `inline` vit derrière
    /// `parsers`, comme `config`. C'est `build` qui sait quelles fiches
    /// partent.
    pub resolve_person: &'a dyn Fn(&str) -> Option<String>,
}

pub fn preparer(
    racine: &Path,
    unites: &[Chapter],
    transmissions: &BTreeMap<u32, (String, String)>,
    numero_vers_slug: &BTreeMap<u32, String>,
    annotations: WordAnnotations<'_>,
    // **L'estampille de cette génération, passée et non cherchée.**
    //
    // `config` vit derrière le jeu de fonctionnalités `parsers` ; ce module-ci
    // est compilé **toujours**, parce que le site le lit sans rien analyser.
    // Aller chercher `crate::config::genere()` d'ici compilait en local et
    // cassait la CI, qui construit aussi en `--no-default-features`. Le
    // compilateur d'ici ne voyait rien : le module manquant n'existe que dans
    // l'autre jeu.
    //
    // Le recevoir est de toute façon plus juste : ce module ne décide pas de
    // quand une génération date, il l'inscrit.
    genere: &str,
) -> Result<Option<Preparation>, String> {
    let WordAnnotations {
        liaison,
        translitterations,
        resolve_person,
    } = annotations;
    let dossier = racine.join(SOURCES);
    let manifeste = dossier.join("MANIFEST.json");
    if !manifeste.is_file() {
        return Ok(None);
    }
    let brut = fs::read_to_string(&manifeste)
        .map_err(|e| format!("lecture de {}: {e}", manifeste.display()))?;
    let vault: ManifesteVault = serde_json::from_str(&brut)
        .map_err(|e| format!("{} illisible : {e}", manifeste.display()))?;

    let mut temoins = BTreeMap::new();
    // Les unités écartées faute de jointure sûre — dites au rapport, jamais
    // émises de travers.
    let mut sautees: Vec<String> = Vec::new();
    // Ce qui mérite l'œil de l'auteur sans rien empêcher.
    let mut releves: Vec<String> = Vec::new();
    let mut disputes = BilanDesDisputes::default();
    let mut editions_par_livre: BTreeMap<String, FichierPublie> = BTreeMap::new();
    let mut fichiers_editions: Vec<(String, EditionsComparees)> = Vec::new();
    let mut livres: BTreeMap<String, LivrePublie> = BTreeMap::new();
    let mut fichiers = Vec::new();
    // La longueur de chaque chapitre biblique pendant qu'on l'établit.
    //
    // `Some(n)` : tous les fichiers sources vus jusqu'ici disent `n`. `None` :
    // ils se contredisent — et une longueur contestée n'est pas une longueur.
    // Voir `Preparation::longueurs_de_chapitre` pour les deux façons dont ça
    // arrive, et pour ce que l'absence signifie en aval.
    let mut longueurs: BTreeMap<(String, u32), Option<u32>> = BTreeMap::new();
    // Ce que la jointure des translittérations aura donné, pour le relevé.
    let mut bilan = BilanDesTranslitterations::default();
    // Les mots émis qu'une personne de la carte a reçus — comptés à
    // l'émission, pour la même raison que les disputes.
    let mut person_words: u32 = 0;

    for (cle, t) in &vault.sources {
        temoins.insert(
            cle.clone(),
            TemoinPublie {
                nom: t.nom.clone(),
                langue: t.langue.clone(),
                attribution: t.attribution.clone(),
                degre: t.temoin.clone(),
            },
        );

        for (livre_source, meta) in &t.livres {
            let chemin = dossier.join(cle).join(format!("{livre_source}.jsonl"));
            let contenu = fs::read_to_string(&chemin)
                .map_err(|e| format!("lecture de {}: {e}", chemin.display()))?;

            // **Une passe d'apprentissage avant la jointure.**
            //
            // Le témoin porte, pour chaque forme, le numéro que le lexique
            // tait. On le lui demande une fois par livre, avant de joindre quoi
            // que ce soit — voir `apprendre_du_temoin`.
            //
            // Deux passes sur le même contenu plutôt qu'une : la seconde a
            // besoin de ce que la première établit, et joindre au fil de la
            // lecture reviendrait à décider avant de savoir.
            liaison.apprendre_du_temoin(
                contenu
                    .lines()
                    .filter_map(|l| {
                        let v: VersetSource = serde_json::from_str(l).ok()?;
                        Some(
                            v.w.into_iter()
                                .filter_map(|m| m.oshb.map(|o| (m.t, o.lem)))
                                .collect::<Vec<_>>(),
                        )
                    })
                    .flatten(),
            );

            let table = lire_la_table_des_lectures(&dossier, cle, livre_source)?;
            let person_map = read_person_map(&dossier, cle, livre_source)?;
            // Les versets de la carte que le témoin a bien portés ; ceux qui
            // restent après la lecture désignent un verset qui n'existe pas.
            let mut mapped_verses: Vec<&str> = Vec::new();
            // (chapitre, verset) → la lecture de chaque mot étiqueté, alignée
            // sur `mots_par_ref` ; absent quand la table ne connaît pas le
            // verset.
            let mut lectures_par_ref: BTreeMap<(u32, u32), Vec<Option<String>>> = BTreeMap::new();
            // (chapitre, verset) → texte joint
            let mut par_ref: BTreeMap<(u32, u32), String> = BTreeMap::new();
            // (chapitre, verset) → les mots, quand le témoin les étiquette.
            let mut mots_par_ref: BTreeMap<(u32, u32), Vec<MotPublie>> = BTreeMap::new();
            let mut par_chapitre: BTreeMap<u32, u32> = BTreeMap::new();
            let mut block_labels: BTreeMap<u32, String> = BTreeMap::new();
            for ligne in contenu.lines().filter(|l| !l.trim().is_empty()) {
                let v: VersetSource = serde_json::from_str(ligne)
                    .map_err(|e| format!("{} : ligne illisible — {e}", chemin.display()))?;
                let texte =
                    v.w.iter()
                        .map(|m| m.t.as_str())
                        .collect::<Vec<_>>()
                        .join(" ");
                let mut mots: Vec<MotPublie> =
                    v.w.iter()
                        .filter(|m| m.oshb.is_some())
                        .map(|m| {
                            let o = m.oshb.as_ref().expect("filtré juste au-dessus");
                            MotPublie {
                                cible: liaison.cible(&m.t, Some(&o.lem)),
                                // **Pas ici.** À cette ligne on lit un `.jsonl`
                                // classé par référence biblique : on ne sait pas
                                // encore dans quelle unité ni à quelle position
                                // ce verset tombera, et c'est précisément ce qui
                                // décide de la translittération. Elle est posée
                                // plus bas, quand la jointure est faite.
                                translit: None,
                                // Posée juste après, depuis la carte.
                                person: None,
                                t: m.t.clone(),
                                lem: Some(o.lem.clone()),
                                morph: Some(o.morph.clone()),
                            }
                        })
                        .collect();
                liaison.rendre_aux_construits(&mut mots);
                // **La table est lue par la place du mot dans `w`**, avant le
                // filtre des mots étiquetés : c'est sur `w` entier qu'elle est
                // alignée. Une longueur qui ne concorde pas ne s'aligne pas au
                // hasard — le verset est relevé et se passe de la table.
                let reference = format!("{livre_source}.{}.{}", v.c, v.v);
                if let Some((mapped, keys)) = person_map.get_key_value(&reference) {
                    let words: Vec<(&str, bool)> =
                        v.w.iter()
                            .map(|m| (m.t.as_str(), m.oshb.is_some()))
                            .collect();
                    let persons = attach_persons(&reference, &words, keys, resolve_person)?;
                    apply_persons(&mut mots, persons);
                    mapped_verses.push(mapped);
                }
                match table.get(&reference) {
                    Some(lectures) if lectures.len() == v.w.len() => {
                        let alignees: Vec<Option<String>> =
                            v.w.iter()
                                .zip(lectures)
                                .filter(|(m, _)| m.oshb.is_some())
                                .map(|(_, l)| l.clone())
                                .collect();
                        if !mots.is_empty() {
                            lectures_par_ref.insert((v.c, v.v), alignees);
                        }
                    }
                    Some(lectures) => releves.push(format!(
                        "{reference} : la table des translittérations porte {} mots, le témoin {} \
                         — le verset s'en passe",
                        lectures.len(),
                        v.w.len()
                    )),
                    None => {}
                }
                if !mots.is_empty() {
                    mots_par_ref.insert((v.c, v.v), mots);
                }
                par_ref.insert((v.c, v.v), texte);
                if let Some(label) = v.label {
                    block_labels.entry(v.c).or_insert(label);
                }
                let e = par_chapitre.entry(v.c).or_insert(0);
                *e = (*e).max(v.v);
            }

            if mapped_verses.len() != person_map.len() {
                let mut absent: Vec<&str> = person_map
                    .keys()
                    .map(String::as_str)
                    .filter(|r| !mapped_verses.contains(r))
                    .collect();
                absent.sort();
                return Err(format!(
                    "{livre_source} : la carte des personnes désigne des versets que le \
                     témoin {cle} ne porte pas — {}",
                    absent.join(", ")
                ));
            }

            // **Le versement au relevé des longueurs, ici et pas plus bas.**
            //
            // `par_chapitre` est complet dès cette ligne, et il le reste quoi
            // qu'il advienne des unités : la garde de jointure qui suit peut
            // sauter une unité — un brouillon divergent —, mais la longueur du
            // chapitre, elle, est un fait du témoin, pas de l'unité. La
            // mesurer avant est ce qui permet au contrôle d'aval d'attraper
            // précisément les brouillons que la garde laisse passer.
            // Un témoin découpé en chapitres seulement écrit `v: 0` — « bloc
            // sans verset ». Ce n'est pas une longueur de zéro, c'est
            // l'absence de versets : ces chapitres ne se mesurent pas.
            for (&c, &dernier) in par_chapitre.iter().filter(|(_, &dernier)| dernier > 0) {
                longueurs
                    .entry((meta.slug.clone(), c))
                    .and_modify(|acquis| {
                        if *acquis != Some(dernier) {
                            *acquis = None;
                        }
                    })
                    .or_insert(Some(dernier));
            }

            let mut unites_publiees: BTreeMap<String, Vec<VersetPublie>> = BTreeMap::new();
            // La plage biblique de chaque unité, gardée pour l'apparat : il
            // s'accroche aux mêmes positions que les versets.
            let mut plages: BTreeMap<String, Vec<Vec<(u32, u32)>>> = BTreeMap::new();
            // La table de vis-à-vis, pour les unités sans plage biblique.
            let alignment = read_alignment_table(&dossier, cle, &meta.slug)?;
            let chapters = witness_chapters(&par_ref, &mots_par_ref, &block_labels);
            if let Some(unknown) = alignment.keys().find(|id| {
                !unites
                    .iter()
                    .any(|u| u.book_id == meta.slug && &u.id == *id)
            }) {
                return Err(format!(
                    "{cle} : la table de vis-à-vis de {} nomme l'unité « {unknown} », \
                     que le livre ne porte pas.",
                    meta.slug
                ));
            }
            for u in unites.iter().filter(|u| u.book_id == meta.slug) {
                let reference = u
                    .subtitle
                    .as_ref()
                    .and_then(|s| s.reference.as_deref())
                    .filter(|_| !alignment.contains_key(&u.id));
                let Some(reference) = reference else {
                    // Sans plage, seule la table du vault peut dire ce qui
                    // répond à l'unité. Sans table non plus, c'est une
                    // introduction : elle ne recouvre aucun verset.
                    let Some(row) = alignment.get(&u.id) else {
                        continue;
                    };
                    let numbers: Vec<u32> = u
                        .blocks
                        .iter()
                        .flat_map(|b| match b {
                            Block::Verses { verses } => verses.iter().map(|v| v.n).collect(),
                            _ => Vec::new(),
                        })
                        .collect();
                    match unfold_alignment(&numbers, row, &chapters) {
                        Ok(verses) => {
                            unites_publiees.insert(u.id.clone(), verses);
                        }
                        Err(AlignmentRefusal::UnknownChapter(reason)) => {
                            return Err(format!("{} : {} — {reason}", cle, u.id));
                        }
                        Err(AlignmentRefusal::Count(reason)) => {
                            let said = format!("{} : {} — {reason}", cle, u.id);
                            // Même partage que la garde de jointure : une unité
                            // validée engage, un brouillon se saute et se dit.
                            if u.footer.as_ref().is_some_and(|f| f.locked) {
                                return Err(said);
                            }
                            sautees.push(said);
                        }
                    }
                    continue;
                };
                let Some(plage) = deplier(reference, &par_chapitre) else {
                    return Err(format!(
                        "{} : la plage « {reference} » de {} n'a pas été comprise. \
                         Quatre formes sont admises — `3`, `7-8`, `9:18-29`, `1:1 — 2:3`.",
                        cle, u.id
                    ));
                };
                let bibliques = plage.len();
                let verrouillee = u.footer.as_ref().is_some_and(|f| f.locked);

                // ── Les réunions du §2.2 ──────────────────────────────────
                //
                // Un verset ONT peut porter deux versets bibliques que le
                // texte hébreu tient ensemble. L'unité le déclare ; la plage
                // se replie, et chaque position porte alors tous les versets
                // qu'elle couvre. Une déclaration qui ne tombe pas dans la
                // plage suit le sort d'un compte discordant.
                let plage = match replier(&plage, &u.reunions) {
                    Ok(groupes) => groupes,
                    Err(raison) => {
                        let dit = format!("{} : {} — {raison}", cle, u.id);
                        if verrouillee {
                            return Err(dit);
                        }
                        sautees.push(dit);
                        continue;
                    }
                };

                // ── La garde de jointure ──────────────────────────────────
                //
                // Si le compte des versets ONT ne tombe pas sur la plage
                // déclarée, la jointure glisserait d'un cran sur toute
                // l'unité — et un décalage produit un fichier bien formé que
                // rien ne distingue d'un fichier juste. On s'arrête.
                if plage.len() != u.verse_count as usize {
                    let reunis = if plage.len() == bibliques {
                        String::new()
                    } else {
                        format!(", {} une fois les réunions repliées", plage.len())
                    };
                    let dit = format!(
                        "{} : {} annonce « {reference} » — {bibliques} versets bibliques{reunis} — \
                         mais en porte {}. Soit le sous-titre est faux, soit l'unité \
                         est incomplète, soit une réunion n'est pas déclarée \
                         (`%% réunis : 2:11-12 %%`) ; dans tous les cas la jointure \
                         serait fausse.",
                        cle,
                        u.id,
                        u.verse_count
                    );
                    // Une unité **verrouillée** qui diverge est un défaut : elle a
                    // été validée, donc son sous-titre engage. On s'arrête.
                    //
                    // Un **brouillon** qui diverge est un chantier en cours, et
                    // arrêter tout le corpus pour ça punirait l'auteur d'écrire.
                    // On saute l'unité — mieux vaut pas de source qu'une source
                    // décalée d'un cran — et on le dit au rapport.
                    if verrouillee {
                        return Err(dit);
                    }
                    sautees.push(dit);
                    continue;
                }

                let numeros: Vec<u32> = u
                    .blocks
                    .iter()
                    .flat_map(|b| match b {
                        Block::Verses { verses } => verses.iter().map(|v| v.n).collect(),
                        _ => Vec::new(),
                    })
                    .collect();

                // ── La rupture de numérotation, vérifiée et non redéclarée ──
                //
                // Le §2.2 du vault fait repartir la numérotation à ¹ quand un
                // nouveau chapitre biblique s'ouvre au milieu d'une parashah.
                // La rupture est donc **déjà dans la donnée** — le passage de
                // 24 à 1 dans la suite des `n`.
                //
                // On aurait pu la déclarer au manifeste. On ne le fait pas :
                // ce serait écrire une seconde fois un fait que le tableau
                // porte, et deux écritures du même fait finissent par se
                // contredire — sans que rien ne dise laquelle croire.
                //
                // ## Et pourquoi ce n'est qu'un relevé, non une garde
                //
                // La première version arrêtait la construction quand la
                // rupture ne tombait pas sur le changement de chapitre. Elle a
                // mordu au premier essai — sur `bereshit-1`, qui est
                // ==légitime== : l'unité couvre Gn 1:1—2:3 et numérote 1 à 34
                // sans repartir, parce que le §2.3 tient 2:1-3 pour le
                // couronnement du même récit. `bereshit-7`, lui, repart entre
                // Gn 7 et 8, qui sont deux mouvements.
                //
                // La règle du §2.2 n'est donc pas mécanique, elle est
                // ==fonctionnelle== : elle suit ce que l'unité accomplit, pas
                // le découpage de Langton. Une garde ne peut pas trancher ça.
                //
                // Et surtout : ==la jointure n'en dépend pas==. Elle est
                // positionnelle — 34 versets ONT contre 34 versets bibliques,
                // dans l'ordre — et le fait que la numérotation reparte ou non
                // ne déplace aucun verset. On relève donc l'écart pour
                // l'auteur, et on n'arrête rien.
                let ruptures: Vec<usize> = (1..numeros.len())
                    .filter(|&i| numeros[i] < numeros[i - 1])
                    .collect();
                let changements: Vec<usize> = (1..plage.len())
                    .filter(|&i| plage[i][0].0 != plage[i - 1][0].0)
                    .collect();
                if ruptures != changements {
                    releves.push(format!(
                        "{} : la numérotation repart à ¹ aux positions {:?} quand \
                         « {reference} » change de chapitre aux positions {:?} \
                         (§2.2 — la jointure reste juste, elle est positionnelle)",
                        u.id, ruptures, changements
                    ));
                }

                let mut sortie = Vec::with_capacity(plage.len());
                for (i, refs) in plage.iter().enumerate() {
                    let mut textes = Vec::with_capacity(refs.len());
                    for cle_ref in refs {
                        let Some(texte) = par_ref.get(cle_ref) else {
                            return Err(format!(
                                "{} : {}:{} manque au témoin, réclamé par {}.",
                                cle, cle_ref.0, cle_ref.1, u.id
                            ));
                        };
                        textes.push(texte.as_str());
                    }
                    let texte = textes.join(" ");
                    // ── La translittération, à l'occurrence ──────────────
                    //
                    // `i` est la position dans l'unité, la même clé que
                    // `attacher` : le niveau 3 de **ce verset-là** répond
                    // d'abord, le corpus entier ensuite. Voir
                    // `Translitterations`.
                    let mut mots: Vec<MotPublie> = refs
                        .iter()
                        .flat_map(|r| mots_par_ref.get(r).cloned().unwrap_or_default())
                        .collect();
                    // La table se lit par référence biblique, donc avant tout
                    // repli : un verset ONT qui en réunit deux enchaîne leurs
                    // lectures dans l'ordre de leurs mots.
                    let lectures: Vec<Option<Option<String>>> = refs
                        .iter()
                        .flat_map(|r| match lectures_par_ref.get(r) {
                            Some(l) => l.iter().cloned().map(Some).collect::<Vec<_>>(),
                            None => vec![None; mots_par_ref.get(r).map_or(0, Vec::len)],
                        })
                        .collect();
                    for (mot, lecture) in mots.iter_mut().zip(&lectures) {
                        mot.translit = translitterations.a_l_occurrence(
                            &u.id,
                            i,
                            &mot.t,
                            lecture.as_ref().map(Option::as_deref),
                            &mut bilan,
                        );
                    }
                    // **On compte à l'émission, pas à la lecture.**
                    //
                    // Le `.jsonl` d'un témoin porte tout le livre biblique ;
                    // les unités ONT n'en reprennent qu'une part. Compter au
                    // moment de lire donnait 12 114 mots disputés sur un corpus
                    // qui n'en publie que 6 185 — un dénominateur qui n'est
                    // celui de personne, et un chiffre que le lecteur ne peut
                    // pas rapprocher de ce qu'il a sous les yeux.
                    for m in refs
                        .iter()
                        .flat_map(|r| mots_par_ref.get(r).into_iter().flatten())
                    {
                        if !liaison.pretendants(&m.t, m.lem.as_deref()).is_empty() {
                            disputes.disputes += 1;
                            if m.cible.is_some() {
                                disputes.tranches += 1;
                            }
                        }
                    }
                    person_words += mots.iter().filter(|m| m.person.is_some()).count() as u32;
                    sortie.push(VersetPublie {
                        n: numeros.get(i).copied().unwrap_or((i + 1) as u32),
                        t: texte,
                        mots,
                        bloc: None,
                        label: None,
                    });
                }
                plages.insert(u.id.clone(), plage);
                unites_publiees.insert(u.id.clone(), sortie);
            }

            if unites_publiees.is_empty() {
                continue; // le livre n'a pas encore d'unité écrite
            }

            // ── Les divergences d'éditions, s'il y en a ───────────────────
            //
            // Même clé que les témoins — unité ONT et position — et pour la
            // même raison : un apparat joint par (livre, chapitre, verset)
            // s'accrocherait à ==deux endroits== dans une unité qui couvre
            // deux chapitres bibliques, puisque le numéro de verset y repasse
            // par ¹. Bereshit 7 le ferait ; les autres non. C'est le défaut
            // qui passe tous les essais sauf un.
            let chemin_app = dossier
                .join(cle)
                .join(format!("{livre_source}-apparat.jsonl"));
            if chemin_app.is_file() {
                let brut_app = fs::read_to_string(&chemin_app)
                    .map_err(|e| format!("lecture de {}: {e}", chemin_app.display()))?;
                let mut par_ref_app: BTreeMap<(u32, u32), Vec<EntreeApparat>> = BTreeMap::new();
                for ligne in brut_app.lines().filter(|l| !l.trim().is_empty()) {
                    let e: EntreeApparat = serde_json::from_str(ligne).map_err(|err| {
                        format!("{} : ligne illisible — {err}", chemin_app.display())
                    })?;
                    par_ref_app.entry((e.c, e.v)).or_default().push(e);
                }

                let mut divergences: BTreeMap<String, Vec<DivergencePubliee>> = BTreeMap::new();
                for (id_unite, versets) in &unites_publiees {
                    let Some(plage) = plages.get(id_unite) else {
                        continue;
                    };
                    let pour_l_unite = attacher(plage, versets, &par_ref_app);
                    if !pour_l_unite.is_empty() {
                        divergences.insert(id_unite.clone(), pour_l_unite);
                    }
                }

                if !divergences.is_empty() {
                    let rendu_app = EditionsComparees {
                        temoin: cle.clone(),
                        unites: divergences,
                    };
                    let corps_app = corps_json(&rendu_app).map_err(|e| e.to_string())?;
                    let relatif_app = format!("sources/{cle}/{}-editions.json", meta.slug);
                    editions_par_livre.insert(
                        meta.slug.clone(),
                        FichierPublie {
                            octets: corps_app.len(),
                            sha256: sha256(corps_app.as_bytes()),
                            chemin: relatif_app.clone(),
                        },
                    );
                    fichiers_editions.push((relatif_app, rendu_app));
                }
            }

            let rendu = LivreSources {
                temoin: cle.clone(),
                unites: unites_publiees,
            };
            // Les mêmes octets que `write_json` posera sur le disque.
            let corps = corps_json(&rendu).map_err(|e| e.to_string())?;
            let relatif = format!("sources/{cle}/{}.json", meta.slug);
            livres
                .entry(meta.slug.clone())
                .or_insert_with(|| LivrePublie {
                    temoins: BTreeMap::new(),
                    editions: None,
                    transmission: None,
                    cause: None,
                })
                .temoins
                .insert(
                    cle.clone(),
                    FichierPublie {
                        octets: corps.len(),
                        sha256: sha256(corps.as_bytes()),
                        chemin: relatif.clone(),
                    },
                );
            fichiers.push((relatif, rendu));
        }
    }

    // ── Les livres sans témoin ────────────────────────────────────────────
    //
    // Un `temoins: {}` sans phrase serait un aveuglement, pas un fait : le
    // lecteur verrait un vide sans savoir pourquoi. La phrase vient du vault
    // — l'app ne la compose jamais — et son absence arrête la construction.
    for (numero, (phrase, cause)) in transmissions {
        let Some(slug) = numero_vers_slug.get(numero) else {
            return Err(format!(
                "corpus-order.md déclare le livre {numero} sans texte source, \
                 mais aucun slot de ce numéro n'existe dans le vault."
            ));
        };
        let e = livres.entry(slug.clone()).or_insert_with(|| LivrePublie {
            temoins: BTreeMap::new(),
            editions: None,
            transmission: None,
            cause: None,
        });
        e.transmission = Some(phrase.clone());
        e.cause = Some(cause.clone());
    }

    // Les divergences d'éditions rejoignent leur livre au manifeste.
    for (slug, fichier) in editions_par_livre {
        if let Some(l) = livres.get_mut(&slug) {
            l.editions = Some(fichier);
        }
    }

    Ok(Some(Preparation {
        disputes,
        manifeste: ManifesteSources {
            schema: 1,
            genere: genere.to_string(),
            temoins,
            livres,
        },
        fichiers,
        fichiers_editions,
        ecartees: sautees,
        releves,
        // Seules les longueurs **unanimes** sortent. Une longueur contestée
        // est retirée plutôt que tranchée : en aval, son absence se lira
        // « non mesuré », ce qui est exactement ce qu'elle est.
        longueurs_de_chapitre: longueurs
            .into_iter()
            .filter_map(|(cle, n)| n.map(|n| (cle, n)))
            .collect(),
        translitterations: bilan,
        person_words,
    }))
}

/// **Ce que le manifeste affirme de `dist/`, demandé à `dist/`.**
///
/// Le manifeste promet à chaque client une taille et une empreinte par
/// fichier. Rien ne les confrontait aux fichiers réellement écrits : `sha256`
/// n'était appelé qu'au moment de *composer* la promesse, jamais pour la
/// vérifier. Un manifeste ne pouvait donc mentir qu'en silence.
///
/// C'est la forme que ce dépôt retire partout — **une affirmation sur une
/// chose, jamais confrontée à la chose**. Elle est la même que la fiche du
/// vault qui déclarait un numéro absent du témoin, et que le contrôle qui
/// comparait chaque élément à l'ensemble sans jamais comparer deux éléments
/// entre eux.
///
/// Le cas qui l'a fait écrire est `ONT_PRETTY`, désormais impossible par
/// construction. Ce contrôle ne le vise pas : il vise **tout ce qui écrira un
/// fichier après que le manifeste a parlé de lui** — une réécriture, une
/// troncature, une seconde passe. Le remède d'aujourd'hui ferme une cause ;
/// celui-ci ferme la famille.
///
/// Rend les écarts, un par ligne. Le silence est la seule sortie acceptable.
pub fn confronter_le_manifeste(manifeste: &ManifesteSources, sortie: &Path) -> Vec<String> {
    let mut ecarts = Vec::new();
    let mut verifier = |f: &FichierPublie| {
        let chemin = sortie.join(&f.chemin);
        match fs::read(&chemin) {
            Err(e) => ecarts.push(format!(
                "{} — annoncé par le manifeste, illisible sur le disque : {e}",
                f.chemin
            )),
            Ok(octets) => {
                // **La taille d'abord, parce qu'elle nomme la cause.**
                //
                // Annoncés bien plus petits que reçus, c'est une sortie
                // indentée ; bien plus grands, une écriture tronquée. L'écart
                // tranche entre les deux, là où l'empreinte seule dirait
                // seulement « ce n'est pas le même fichier ». La session macOS
                // a bâti son diagnostic de `SourcesUpdater` sur exactement
                // cette distinction.
                if octets.len() != f.octets {
                    ecarts.push(format!(
                        "{} — le manifeste annonce {} octets, le fichier en porte {}",
                        f.chemin,
                        f.octets,
                        octets.len()
                    ));
                }
                let reelle = sha256(&octets);
                if reelle != f.sha256 {
                    ecarts.push(format!(
                        "{} — empreinte annoncée {}, empreinte réelle {}",
                        f.chemin, f.sha256, reelle
                    ));
                }
            }
        }
    };
    for livre in manifeste.livres.values() {
        for f in livre.temoins.values() {
            verifier(f);
        }
        if let Some(f) = &livre.editions {
            verifier(f);
        }
    }
    ecarts
}

/// **Les octets d'un fichier publié — une seule écriture pour deux lecteurs.**
///
/// Compact par défaut : ces fichiers sont embarqués dans un binaire d'app, pas
/// lus par un humain. `search.json` seul gagne 40 % à ne pas être indenté.
/// `ONT_PRETTY=1` les rend lisibles, pour l'inspection à la main — c'est la
/// seule façon de regarder un arbre d'inline sans passer par `jq`.
///
/// **Pourquoi une fonction et non deux appels à `serde_json`.** Le manifeste
/// des sources calculait sa taille et son empreinte avec `to_string`, donc
/// toujours compact, pendant que le fichier partait par `write_json`, qui
/// honore `ONT_PRETTY`. Sous ce réglage, le manifeste annonçait une taille et
/// une empreinte **compactes pour un fichier indenté** — les deux fausses
/// ensemble, et d'accord entre elles, ce qui est la pire des combinaisons.
///
/// Le commentaire qui vivait ici disait déjà « la sortie indentée ne doit
/// jamais être livrée ». Il interdisait, et rien n'empêchait : c'est la forme
/// qu'on retire du dépôt depuis dix jours. Une seule source d'octets rend la
/// divergence impossible au lieu de la déconseiller — le même geste que
/// `Translitterations::table_sure` et que la garde des fiches qui se disputent
/// un mot.
///
/// Relevé par la session macOS, dont le `SourcesUpdater` refusait la
/// génération entière sans que rien ne dise pourquoi côté publication.
///
/// **Ici et non dans `build`, qui serait pourtant sa place.** `build` vit
/// derrière la feature `parsers` ; `sources` n'y est pas, et c'est lui qui
/// doit hacher exactement les octets écrits. Posée là-bas, la fonction
/// rendait `sources` incompilable sans la feature — vert en local, rouge en
/// CI, parce que les deux ne compilent pas la même chose. Le dépôt connaît
/// déjà cette forme sous « le vert local ne prédit pas la CI » ; elle vaut
/// aussi entre deux jeux de features du même paquet.
pub fn corps_json<T: Serialize>(data: &T) -> Result<String, serde_json::Error> {
    if std::env::var("ONT_PRETTY").is_ok_and(|v| v != "0" && !v.is_empty()) {
        serde_json::to_string_pretty(data)
    } else {
        serde_json::to_string(data)
    }
}

/// L'empreinte, en hexadécimal minuscule — la forme que vérifient les clients.
fn sha256(octets: &[u8]) -> String {
    let mut h = Sha256::new();
    h.update(octets);
    h.finalize().iter().map(|o| format!("{o:02x}")).collect()
}

/// Lit la table de `corpus-order.md` : les livres sans texte en langue source.
///
/// Rend `numéro ONT → (phrase, cause)`. La phrase est ce que le lecteur lit ;
/// la cause vaut `temoin` — le livre ne survit dans aucun manuscrit de sa
/// langue — ou `fichier` — le témoin existe mais aucune édition n'en est
/// réutilisable. ==La distinction n'est pas cosmétique== : quatre de ces six
/// livres recevront leur source, et un rendu qui dirait « perdu » les
/// trahirait.
///
/// Les marques `==…==` de l'apparat du vault sont retirées : elles servent au
/// traducteur, pas au lecteur.
pub fn lire_transmissions(racine: &Path) -> Result<BTreeMap<u32, (String, String)>, String> {
    // `config::CORPUS_ORDER` : ce module ne peut pas le lire, il se compile
    // sans les analyseurs.
    let chemin = racine.join("corpus-order.md");
    let texte =
        fs::read_to_string(&chemin).map_err(|e| format!("lecture de {}: {e}", chemin.display()))?;
    let Some(debut) = texte.find("## Les livres sans texte en langue source") else {
        return Ok(BTreeMap::new());
    };
    let section = &texte[debut..];
    let fin = section[3..]
        .find("\n## ")
        .map(|i| i + 3)
        .unwrap_or(section.len());

    let mut out = BTreeMap::new();
    for ligne in section[..fin].lines() {
        let l = ligne.trim();
        if !l.starts_with('|') {
            continue;
        }
        let cases: Vec<&str> = l.trim_matches('|').split('|').map(str::trim).collect();
        if cases.len() < 4 {
            continue;
        }
        let Ok(numero) = cases[0].parse::<u32>() else {
            continue; // l'en-tête et le filet
        };
        let nettoyer = |s: &str| s.replace("==", "").trim().to_string();
        let phrase = nettoyer(cases[2]);
        // « fichier ==À confirmer par l'auteur== » → « fichier »
        let cause = nettoyer(cases[3])
            .split_whitespace()
            .next()
            .unwrap_or_default()
            .to_string();
        if phrase.is_empty() || cause.is_empty() {
            return Err(format!(
                "corpus-order.md : le livre {numero} est déclaré sans texte source \
                 mais sa phrase ou sa cause manque."
            ));
        }
        out.insert(numero, (phrase, cause));
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entree(c: u32, v: u32, lecon: &str) -> EntreeApparat {
        EntreeApparat {
            c,
            v,
            lecon: lecon.into(),
            editions: vec!["WH".into()],
            crochets: Vec::new(),
            variantes: vec![VarianteApparat {
                t: "autre".into(),
                editions: vec!["RP".into()],
                crochets: Vec::new(),
            }],
        }
    }

    /// **La jointure d'un mot à sa fiche, et son refus.**
    ///
    fn genese_2_4_25() -> Vec<(u32, u32)> {
        (4..=25).map(|v| (2, v)).collect()
    }

    /// `bereshit-2` : 22 versets bibliques, 21 versets ONT. Le verset 8 porte
    /// 2:11 et 2:12, le verset 9 porte 2:13 — sans la réunion, la garde voit
    /// 22 contre 21 et l'unité perd tout son texte source.
    #[test]
    fn une_reunion_replie_deux_versets_bibliques_en_un_verset_ont() {
        let reunion = Reunion {
            chapitre: 2,
            premier: 11,
            dernier: 12,
        };
        let groupes = replier(&genese_2_4_25(), &[reunion]).expect("une réunion dans la plage");
        assert_eq!(groupes.len(), 21);
        assert_eq!(groupes[6], [(2, 10)]);
        assert_eq!(groupes[7], [(2, 11), (2, 12)]);
        assert_eq!(groupes[8], [(2, 13)]);
        assert_eq!(groupes[20], [(2, 25)]);

        let sans = replier(&genese_2_4_25(), &[]).expect("sans réunion");
        assert_eq!(sans.len(), 22, "sans déclaration, rien ne se replie");
    }

    #[test]
    fn deux_reunions_se_replient_chacune_a_sa_place() {
        let groupes = replier(
            &genese_2_4_25(),
            &[
                Reunion {
                    chapitre: 2,
                    premier: 20,
                    dernier: 22,
                },
                Reunion {
                    chapitre: 2,
                    premier: 5,
                    dernier: 6,
                },
            ],
        )
        .expect("deux réunions");
        assert_eq!(groupes.len(), 22 - 1 - 2);
        assert_eq!(groupes[1], [(2, 5), (2, 6)]);
        assert_eq!(groupes[15], [(2, 20), (2, 21), (2, 22)]);
        assert_eq!(groupes[16], [(2, 23)]);
    }

    #[test]
    fn une_reunion_hors_plage_ou_qui_chevauche_refuse() {
        let plage = genese_2_4_25();
        let hors = |c, p, d| Reunion {
            chapitre: c,
            premier: p,
            dernier: d,
        };
        assert!(
            replier(&plage, &[hors(2, 24, 26)]).is_err(),
            "déborde la fin"
        );
        assert!(replier(&plage, &[hors(2, 2, 5)]).is_err(), "commence avant");
        assert!(replier(&plage, &[hors(3, 1, 2)]).is_err(), "autre chapitre");
        assert!(
            replier(&plage, &[hors(2, 10, 12), hors(2, 12, 13)]).is_err(),
            "se chevauchent"
        );
    }

    /// Les trois cas qui décident, et le troisième est le seul qui compte :
    /// une jointure qui se trompe est invisible au lecteur.
    #[test]
    fn un_mot_ouvre_sa_fiche_quand_elle_est_seule() {
        fn fiche<'a>(l: &'a str, h: &'a str, st: Option<&'a str>) -> FichePourLaJointure<'a> {
            FichePourLaJointure {
                lemme: l,
                hebreu: Some(h),
                strong: st,
                shem: false,
            }
        }
        let liaison = LiaisonDesMots::nouvelle([
            fiche("elohim", "אֱלֹהִים", Some("430")),
            fiche("bara", "בָּרָא", None),
            // Les deux qu'un squelette confond : une voyelle les sépare.
            fiche("davar", "דָּבָר", Some("1697")),
            fiche("dibber", "דִּבֵּר", Some("1696")),
        ]);

        // Vocalisé, cantillation ôtée — le cas exact.
        assert_eq!(
            liaison.cible("אֱלֹהִ֑ים", None),
            Some(CibleDuNiveauTrois::Term {
                lemma: "elohim".into()
            })
        );
        // Fléchi : seul le squelette tombe juste, et il est seul à le porter.
        assert_eq!(
            liaison.cible("בְּרֹ֤א", None),
            Some(CibleDuNiveauTrois::Term {
                lemma: "bara".into()
            })
        );
        // **Ambigu : rien.** `דבר` est *davar* et *dibber* ; la forme
        // vocalisée du texte ne coïncide avec aucune des deux fiches, et le
        // squelette en désigne deux. Ouvrir l'une des deux serait mentir.
        assert_eq!(liaison.cible("וַיְדַבֵּ֥ר", None), None);
        // Un mot qu'aucune fiche ne nomme.
        assert_eq!(liaison.cible("אֵ֥ת", None), None);
    }

    /// **La récolte des translittérations, et son refus.**
    ///
    /// Trois cas, et le deuxième est le seul qui coûte : une translittération
    /// fausse ne rend pas le mot muet, elle s'affiche dessous avec l'aplomb
    /// d'un fait.
    #[test]
    fn une_forme_rend_sa_translitteration_quand_elle_est_seule() {
        let table = Translitterations::recoltee([
            // Écrit deux fois, à l'identique : une seule voix, ça passe.
            ("bereshit", "בְּרֵאשִׁית"),
            ("bereshit", "בְּרֵאשִׁית"),
            // Le vault hésite : `ʾElohim` quand il nomme, `ʾelohim` quand il
            // désigne. Deux voix, donc aucune.
            ("ʾElohim", "אֱלֹהִים"),
            ("ʾelohim", "אֱלֹהִים"),
            // Ce que la voyelle sépare reste séparé : on n'ôte pas le niqqud.
            ("davar", "דָּבָר"),
            ("dibber", "דִּבֵּר"),
        ]);

        // Le couple sûr passe — et la cantillation du témoin ne l'empêche
        // pas : le vault écrit ses apparats sans les te'amim du verset.
        assert_eq!(
            table.pour("בְּרֵאשִׁ֖ית"),
            Some("bereshit".to_string()),
            "la cantillation est une notation musicale, jamais un autre mot"
        );
        // **Le couple ambigu ne rend rien.** C'est toute la garde.
        assert_eq!(
            table.pour("אֱלֹהִ֑ים"),
            None,
            "deux translittérations pour une forme : afficher l'une des deux \
             serait trancher à la place de l'auteur, et sans le dire"
        );
        // Les voyelles ne sont pas ôtées : `דבר` ne ramasse pas les deux.
        assert_eq!(table.pour("דָּבָ֥ר"), Some("davar".to_string()));
        assert_eq!(
            table.pour("דִּבֶּ֥ר"),
            None,
            "une forme fléchie n'est pas la fiche"
        );
        // Un mot dont le corpus ne parle pas.
        assert_eq!(table.pour("אֵ֥ת"), None);

        // Et les comptes, pour que le relevé du build dise vrai.
        assert_eq!(table.retenues(), 3, "bereshit, davar, dibber");
        assert_eq!(table.refusees(), 1, "אֱלֹהִים, et elle seule");
    }

    /// **La distinction que l'aplatissement perdait.**
    ///
    /// `אֱלֹהִים` est `ʾElohim` quand il désigne YHWH et `ʾelohim` quand il
    /// désigne les autres. Hors contexte, la forme ne dit donc rien — et c'est
    /// juste. Dans son verset, elle dit ce que l'auteur y a écrit.
    #[test]
    fn une_forme_recoit_la_translitteration_de_son_propre_verset() {
        let mut table = Translitterations::recoltee([
            ("ʾElohim", "אֱלֹהִים"),
            ("ʾelohim", "אֱלֹהִים"),
            ("bara", "בָּרָא"),
        ]);
        // Hors contexte, la garde tient : la forme porte deux translittérations.
        assert_eq!(table.pour("אֱלֹהִ֑ים"), None);

        let couple = |t: &str, h: &str| vec![(t.to_string(), h.to_string())];
        table.ajouter_le_verset("bereshit-1", 0, &couple("ʾElohim", "אֱלֹהִים"));
        table.ajouter_le_verset("bereshit-1", 30, &couple("ʾelohim", "אֱלֹהִים"));

        let mut bilan = BilanDesTranslitterations::default();
        // **Le même mot, deux versets, deux translittérations** — et aucune
        // des deux n'a été devinée.
        assert_eq!(
            table.a_l_occurrence("bereshit-1", 0, "אֱלֹהִ֑ים", None, &mut bilan),
            Some("ʾElohim".to_string()),
            "au verset où l'auteur parle de YHWH"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-1", 30, "אֱלֹהִ֖ים", None, &mut bilan),
            Some("ʾelohim".to_string()),
            "au verset où il parle des autres"
        );
        // Un mot qu'aucun apparat de son verset ne glose retombe sur le corpus.
        assert_eq!(
            table.a_l_occurrence("bereshit-1", 5, "בְּרֹ֤א", None, &mut bilan),
            None,
            "le corpus ne connaît que la forme exacte, pas le squelette"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-1", 5, "בָּרָ֣א", None, &mut bilan),
            Some("bara".to_string())
        );
        // Et là où aucun verset ne tranche, l'ambiguïté vaut toujours silence.
        assert_eq!(
            table.a_l_occurrence("bereshit-1", 5, "אֱלֹהִ֑ים", None, &mut bilan),
            None,
            "hors d'un verset qui le dise, choisir serait trancher"
        );

        assert_eq!(bilan.par_le_verset, 2);
        assert_eq!(bilan.par_le_corpus, 1);
        assert_eq!(bilan.recuperes, 2, "deux mots que la table plate effaçait");
        assert_eq!(bilan.sans, 2);
    }

    /// **Le verset l'emporte, et le désaccord se compte.**
    ///
    /// Sans ce compte, une reprise qui ne changerait rien en pratique
    /// ressemblerait trait pour trait à une reprise qui corrige.
    #[test]
    fn le_verset_l_emporte_sur_le_corpus_et_le_desaccord_se_dit() {
        let mut table = Translitterations::recoltee([("vayiqach", "וַיִּקַּח")]);
        table.ajouter_le_verset(
            "bereshit-3",
            2,
            &[("vayiqqach".to_string(), "וַיִּקַּח".to_string())],
        );

        let mut bilan = BilanDesTranslitterations::default();
        assert_eq!(
            table.a_l_occurrence("bereshit-3", 2, "וַיִּקַּ֥ח", None, &mut bilan),
            Some("vayiqqach".to_string()),
            "ce que dit le verset, non ce que dit la moyenne du corpus"
        );
        assert_eq!(bilan.discordants, 1);
        // Ailleurs, le corpus reste la réponse.
        assert_eq!(
            table.a_l_occurrence("bereshit-3", 9, "וַיִּקַּ֖ח", None, &mut bilan),
            Some("vayiqach".to_string())
        );
        assert_eq!(bilan.discordants, 1, "un désaccord, pas deux");
        assert_eq!(bilan.par_le_corpus, 1);
    }

    /// **Le verset, puis la table du vault, puis le corpus** — et une lecture
    /// absente de la table fait taire le corpus.
    #[test]
    fn la_table_du_vault_passe_apres_le_verset_et_avant_le_corpus() {
        let mut table = Translitterations::recoltee([("vayiqach", "וַיִּקַּח")]);
        table.ajouter_le_verset(
            "bereshit-3",
            2,
            &[("vayiqqach".to_string(), "וַיִּקַּח".to_string())],
        );
        let mut bilan = BilanDesTranslitterations::default();

        assert_eq!(
            table.a_l_occurrence("bereshit-3", 2, "וַיִּקַּ֥ח", Some(Some("wa-yiqqaḥ")), &mut bilan),
            Some("vayiqqach".to_string()),
            "le niveau 3 du verset reste la décision de l'auteur"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-3", 9, "וַיִּקַּ֖ח", Some(Some("wa-yiqqaḥ")), &mut bilan),
            Some("wa-yiqqaḥ".to_string()),
            "la table connaît le mot à sa place ; le corpus n'en connaît que la forme"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-3", 9, "וַיִּקַּ֖ח", Some(None), &mut bilan),
            None,
            "un mot sans lecture dans la table ne retombe pas sur le corpus"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-3", 9, "וַיִּקַּ֖ח", None, &mut bilan),
            Some("vayiqach".to_string()),
            "sans table pour ce verset, la récolte répond comme avant"
        );
        assert_eq!(
            (
                bilan.par_le_verset,
                bilan.par_la_table,
                bilan.par_le_corpus,
                bilan.sans
            ),
            (1, 1, 1, 1)
        );
    }

    /// **La position, et non le numéro affiché.**
    ///
    /// Une unité qui couvre deux chapitres bibliques porte deux versets « 1 »
    /// (§2.2). Une table indexée par numéro donnerait au second la
    /// translittération du premier — sur cette unité-là seulement, et sans
    /// rien dire. C'est le défaut qui passe tous les essais sauf celui-ci.
    #[test]
    fn deux_versets_numero_un_recoivent_chacun_le_sien() {
        fn translit(t: &str, h: &str) -> Inline {
            Inline::Translit {
                translit: t.into(),
                hebrew: h.into(),
                cible: None,
                trailing: None,
            }
        }
        fn v(n: u32, noeud: Inline) -> crate::schema::Verse {
            crate::schema::Verse {
                n,
                nodes: vec![noeud],
            }
        }

        let unite = Chapter {
            id: "bereshit-7".into(),
            book_id: "bereshit".into(),
            kind: crate::schema::ChapterKind::Chapter,
            n: 7,
            title: "Bereshit 7".into(),
            title_nodes: Vec::new(),
            subtitle: None,
            status: crate::schema::Status::Brouillon,
            // Deux paragraphes : la position court **à travers** les blocs.
            blocks: vec![
                Block::Verses {
                    verses: vec![
                        v(1, translit("ʾElohim", "אֱלֹהִים")),
                        v(2, translit("bara", "בָּרָא")),
                    ],
                },
                Block::Verses {
                    // Gn 8 s'ouvre : la numérotation repart à ¹.
                    verses: vec![v(1, translit("ʾelohim", "אֱלֹהִים"))],
                },
            ],
            footer: None,
            verse_count: 3,
            lemmas: Vec::new(),
            source: String::new(),
            reunions: Vec::new(),
        };

        let table = translitterations(std::slice::from_ref(&unite));
        let mut bilan = BilanDesTranslitterations::default();
        assert_eq!(
            table.a_l_occurrence("bereshit-7", 0, "אֱלֹהִ֑ים", None, &mut bilan),
            Some("ʾElohim".to_string()),
            "position 0 — le premier verset « 1 »"
        );
        assert_eq!(
            table.a_l_occurrence("bereshit-7", 2, "אֱלֹהִ֖ים", None, &mut bilan),
            Some("ʾelohim".to_string()),
            "position 2 — le second verset « 1 », dans le bloc suivant"
        );
        assert_eq!(
            bilan.recuperes, 2,
            "les deux seraient muets sans leur verset"
        );
    }

    /// **Le parcours descend dans les gloses**, et ça se mesure.
    ///
    /// `(*chesed* / חֶסֶד)` s'écrit le plus souvent *dans* un commentaire. Un
    /// parcours de surface récolterait simplement moins, sans rien dire — la
    /// couverture tomberait, et rien n'en nommerait la cause.
    #[test]
    fn la_recolte_descend_dans_la_glose_et_le_pied_de_page() {
        fn translit(t: &str, h: &str) -> Inline {
            Inline::Translit {
                translit: t.into(),
                hebrew: h.into(),
                cible: None,
                trailing: None,
            }
        }

        let blocs = vec![
            Block::Verses {
                verses: vec![crate::schema::Verse {
                    n: 1,
                    nodes: vec![Inline::Gloss {
                        children: vec![Inline::Em {
                            children: vec![translit("chesed", "חֶסֶד")],
                        }],
                    }],
                }],
            },
            Block::Para {
                nodes: vec![translit("bereshit", "בְּרֵאשִׁית")],
            },
        ];

        let mut couples = Vec::new();
        couples_des_blocs(&blocs, &mut couples);
        assert_eq!(couples.len(), 2, "la glose emboîtée compte comme le reste");

        let table =
            Translitterations::recoltee(couples.iter().map(|(t, h)| (t.as_str(), h.as_str())));
        assert_eq!(table.pour("חֶ֥סֶד"), Some("chesed".to_string()));
    }

    /// **Le veto du numéro, et les deux chemins par lesquels il arrive.**
    ///
    /// C'est l'épreuve du défaut qui était vivant dans le corpus le
    /// 11 septembre 2026 : `אֶל`, la préposition « vers » (413), ouvrait la
    /// fiche de `ʾEl` le nom divin (410) — **quatre-vingt-dix fois**, parce que
    /// leur squelette consonantique est le même et qu'aucune des deux fiches ne
    /// déclarait son numéro.
    #[test]
    fn le_numero_refuse_ce_que_la_forme_confond() {
        // `shem` déclare le sien : le veto part de la fiche.
        let liaison = LiaisonDesMots::nouvelle([FichePourLaJointure {
            lemme: "shem",
            hebreu: Some("שֵׁם"),
            strong: Some("8034"),
            shem: false,
        }]);
        assert_eq!(
            liaison.cible("שֵׁ֣ם", Some("8034")),
            Some(CibleDuNiveauTrois::Term {
                lemma: "shem".into()
            })
        );
        // Même forme, autre numéro — *Shem fils de Noach*. On ne joint pas.
        assert_eq!(liaison.cible("שֵׁ֖ם", Some("8035")), None);

        // `el` ne déclare rien : le veto doit venir du témoin.
        let mut liaison = LiaisonDesMots::nouvelle([FichePourLaJointure {
            lemme: "el",
            hebreu: Some("אֵל"),
            strong: None,
            shem: false,
        }]);
        // Sans apprentissage, le squelette confond — et c'est le code d'avant.
        assert_eq!(
            liaison.cible("אֶל", Some("413")),
            Some(CibleDuNiveauTrois::Term { lemma: "el".into() })
        );
        // Le témoin dit que `אֵל` porte 410, et rien d'autre.
        liaison.apprendre_du_temoin([
            ("אֵ֣ל".to_string(), "410".to_string()),
            ("אֵל".to_string(), "410".to_string()),
        ]);
        assert_eq!(liaison.cible("אֶל", Some("413")), None);
        assert_eq!(
            liaison.cible("אֵ֣ל", Some("410")),
            Some(CibleDuNiveauTrois::Term { lemma: "el".into() })
        );
    }

    /// **Un construit déclare deux numéros, et ses deux moitiés se joignent.**
    ///
    /// Huit fiches du vault portent un `+` — `tov varaʿ` est `2896 b + 7451 b`,
    /// `ʾEl ʿElyon` est `410 + 5945 b`. Un construit hébreu est deux mots que
    /// le témoin segmente, et lui donner un seul numéro en tairait un.
    ///
    /// Sans cette lecture, la chaîne entière servait de clé et ne
    /// correspondait à rien : le mot n'était pas mal joint, il n'était jamais
    /// joint. Un échec silencieux de plus.
    #[test]
    fn un_construit_joint_ses_deux_moities() {
        let liaison = LiaisonDesMots::nouvelle([FichePourLaJointure {
            lemme: "tov-vara",
            hebreu: Some("טוֹב וָרָע"),
            strong: Some("2896 b + 7451 b"),
            shem: false,
        }]);
        let cible = CibleDuNiveauTrois::Term {
            lemma: "tov-vara".into(),
        };
        // Chaque moitié ouvre la fiche du construit.
        assert_eq!(liaison.cible("ט֥וֹב", Some("2896 b")), Some(cible.clone()));
        assert_eq!(liaison.cible("וָרָ֖ע", Some("c/7451 b")), Some(cible));
        // Et le veto tient toujours pour ce que la fiche ne déclare pas.
        assert_eq!(liaison.cible("ט֥וֹב", Some("2897")), None);
    }

    /// **Deux fiches au même numéro ne se tranchent pas au hasard.**
    ///
    /// Le défaut que cette épreuve garde : `strongs` et `vocalisees` étaient
    /// des `insert` nus, et la seconde fiche lue écrasait la première. Le mot
    /// ouvrait celle que l'ordre du glossaire avait mise en dernier — mesuré
    /// sur Bereshit, **231 mots** tombaient ainsi sur quatre paires.
    ///
    /// Contre le code d'avant, cette épreuve rougit deux fois : `roeh`
    /// écraserait `raah`, et les deux mots ouvriraient `roeh`.
    /// **Le contrôle du manifeste rougit — éprouvé contre les trois écarts.**
    ///
    /// Un contrôle qu'on n'a pas vu échouer ne mesure rien. Celui-ci est
    /// retourné contre les trois états qu'il doit refuser : un fichier absent,
    /// une taille qui ment, une empreinte qui ment. Et contre celui qu'il doit
    /// laisser passer, sans quoi il barrerait tous les builds.
    #[test]
    fn le_manifeste_est_confronte_a_ce_qui_est_ecrit() {
        let dossier = std::env::temp_dir().join(format!(
            "ont-manifeste-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_nanos())
                .unwrap_or(0)
        ));
        fs::create_dir_all(dossier.join("sources/he-wlc")).expect("dossier d'épreuve");
        let corps = br#"{"temoin":"he-wlc","unites":{}}"#;
        let relatif = "sources/he-wlc/bereshit.json";
        fs::write(dossier.join(relatif), corps).expect("écriture d'épreuve");

        let manifeste = |f: FichierPublie| ManifesteSources {
            schema: 1,
            genere: "2026-09-18T00:00:00Z".into(),
            temoins: BTreeMap::new(),
            livres: BTreeMap::from([(
                "bereshit".to_string(),
                LivrePublie {
                    temoins: BTreeMap::from([("he-wlc".to_string(), f)]),
                    transmission: None,
                    editions: None,
                    cause: None,
                },
            )]),
        };
        let juste = FichierPublie {
            chemin: relatif.into(),
            octets: corps.len(),
            sha256: sha256(corps),
        };

        // Ce qui doit passer, et qui doit passer **en silence**.
        assert!(confronter_le_manifeste(&manifeste(juste.clone()), &dossier).is_empty());

        // Une taille qui ment. L'écart doit nommer les deux nombres : c'est
        // leur sens qui tranche entre « sortie indentée » et « écriture
        // tronquée », et un contrôle qui dirait seulement « faux » enverrait
        // chercher au mauvais endroit.
        let taille = FichierPublie {
            octets: juste.octets + 40,
            ..juste.clone()
        };
        let ecarts = confronter_le_manifeste(&manifeste(taille), &dossier);
        assert_eq!(ecarts.len(), 1, "{ecarts:?}");
        assert!(ecarts[0].contains("octets"), "{}", ecarts[0]);

        // Une empreinte qui ment, la taille restant juste — le cas qu'aucune
        // comparaison de longueur ne peut voir.
        let empreinte = FichierPublie {
            sha256: "0".repeat(64),
            ..juste.clone()
        };
        let ecarts = confronter_le_manifeste(&manifeste(empreinte), &dossier);
        assert_eq!(ecarts.len(), 1, "{ecarts:?}");
        assert!(ecarts[0].contains("empreinte"), "{}", ecarts[0]);

        // Un fichier annoncé qui n'existe pas. Le manifeste promet alors un
        // téléchargement que le client ne pourra pas faire.
        let absent = FichierPublie {
            chemin: "sources/he-wlc/nulle-part.json".into(),
            ..juste
        };
        let ecarts = confronter_le_manifeste(&manifeste(absent), &dossier);
        assert_eq!(ecarts.len(), 1, "{ecarts:?}");
        assert!(ecarts[0].contains("illisible"), "{}", ecarts[0]);

        fs::remove_dir_all(&dossier).ok();
    }

    /// **Le construit ne prend pas le numéro de sa moitié — et ne perd rien.**
    ///
    /// L'épreuve est retournée contre les deux états qu'elle doit distinguer :
    /// celui où la déclaration désigne un vainqueur, et celui où elle n'en
    /// désigne aucun, où la dispute doit rester entière.
    #[test]
    fn un_construit_ne_revendique_pas_le_numero_de_sa_moitie() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "tov",
                hebreu: Some("טוֹב"),
                strong: Some("2896 a"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "tov-meod",
                hebreu: Some("טוֹב מְאֹד"),
                strong: Some("2896 a + 3966"),
                shem: false,
            },
        ]);
        let tov = Some(CibleDuNiveauTrois::Term {
            lemma: "tov".into(),
        });
        let construit = Some(CibleDuNiveauTrois::Term {
            lemma: "tov-meod".into(),
        });

        // **Une forme fléchie que rien ne rapproche d'aucune des deux fiches.**
        // Avant la règle elle restait inerte : `tov meʾod` revendiquait `2896 a`
        // comme `tov`, et l'arbitrage par la forme échouait des deux côtés.
        assert_eq!(liaison.cible("טֹבֹ֖ת", Some("2896 a")), tov);
        assert_eq!(liaison.cible("טוֹבָֽה", Some("2896 a")), tov);

        // **Et le construit reste joignable par la moitié qui le nomme.**
        assert_eq!(liaison.cible("מְאֹ֑ד", Some("3966")), construit);

        // **Deux fiches simples sur le même numéro ne se départagent pas ainsi.**
        // Elles le déclarent toutes les deux seules : la déclaration ne dit
        // rien, et la dispute doit rester entière.
        let deux_simples = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "raah",
                hebreu: Some("רָאָה"),
                strong: Some("7200"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "roeh",
                hebreu: Some("רֹאֶה"),
                strong: Some("7200"),
                shem: false,
            },
        ]);
        assert_eq!(deux_simples.cible("וַיַּ֥רְא", Some("7200")), None);
    }

    /// **Un Shem se joint comme un terme, et ouvre une autre feuille.**
    ///
    /// Le témoin ne sait pas qu'un mot est un concept ou un porteur : il dit un
    /// numéro et une forme. La jointure n'a donc qu'un chemin — seule la cible
    /// diffère.
    ///
    /// Et l'épreuve porte surtout le cas qui rendait la chose dangereuse :
    /// **`moreh` est un terme *et* un lieu.** Un lemme, deux fiches, deux
    /// feuilles. Sans clé qualifiée, les tables les confondraient et la
    /// gagnante serait celle que l'ordre du fichier a mise en dernier.
    #[test]
    fn un_shem_se_joint_sans_se_confondre_avec_le_terme_du_meme_nom() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "noach",
                hebreu: Some("נֹחַ"),
                strong: Some("5146"),
                shem: true,
            },
            // Le même lemme des deux côtés, avec deux numéros différents.
            FichePourLaJointure {
                lemme: "moreh",
                hebreu: Some("מוֹרֶה"),
                strong: Some("4175"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "moreh",
                hebreu: Some("מוֹרֶה"),
                strong: Some("4176"),
                shem: true,
            },
        ]);

        // **Un nom propre ouvre sa feuille de Shem**, et non une fiche de
        // glossaire qui promettrait un concept là où il y a un porteur.
        assert_eq!(
            liaison.cible("נֹ֔חַ", Some("5146")),
            Some(CibleDuNiveauTrois::Shem {
                lemma: "noach".into()
            })
        );

        // **Les deux `moreh` restent distincts, et c'est le numéro qui les
        // sépare** — leur forme est la même, donc rien d'autre ne le pourrait.
        assert_eq!(
            liaison.cible("מוֹרֶ֑ה", Some("4175")),
            Some(CibleDuNiveauTrois::Term {
                lemma: "moreh".into()
            })
        );
        assert_eq!(
            liaison.cible("מוֹרֶ֑ה", Some("4176")),
            Some(CibleDuNiveauTrois::Shem {
                lemma: "moreh".into()
            })
        );

        // **Et sans numéro, la forme ne tranche pas** : deux fiches déclarent
        // `מוֹרֶה`, elles se disputent, et la garde refuse — exactement comme
        // entre deux entrées de glossaire.
        assert_eq!(liaison.cible("מוֹרֶ֑ה", None), None);

        // Le veto vaut aussi pour un Shem : la fiche dit 5146, le témoin dit
        // autre chose, on ne joint pas.
        assert_eq!(liaison.cible("נֹ֔חַ", Some("9999")), None);
    }

    /// **Les trois questions du vault sur `roʿeh`, éprouvées et non déduites.**
    ///
    /// Le témoin écrit `d/7203 a` et `7203 b`, jamais `7203` nu ; et il range
    /// le même office sous deux numéros — 1 Samuel en `7203 a`, les Chroniques
    /// en `d/7200`. Trois questions en découlaient, auxquelles seule la liseuse
    /// pouvait répondre. Les voici tenues par une épreuve.
    #[test]
    fn ce_que_la_garde_fait_des_trois_graphies_de_roeh() {
        let avec = |strong_roeh: &str| {
            LiaisonDesMots::nouvelle([
                FichePourLaJointure {
                    lemme: "raah",
                    hebreu: Some("רָאָה"),
                    strong: Some("7200"),
                    shem: false,
                },
                FichePourLaJointure {
                    lemme: "roeh",
                    hebreu: Some("רֹאֶה"),
                    strong: Some(strong_roeh),
                    shem: false,
                },
            ])
        };
        let roeh = Some(CibleDuNiveauTrois::Term {
            lemma: "roeh".into(),
        });
        let raah = Some(CibleDuNiveauTrois::Term {
            lemma: "raah".into(),
        });

        // **1. L'article n'est ôté par aucune normalisation.** `sans_cantillation`
        // garde les voyelles, `consonnes` ôte les voyelles — le hé de l'article
        // est une consonne et survit aux deux. `הָרֹאֶה` ne vaut donc jamais
        // `רֹאֶה`, et les cinq emplois du titre en Chroniques restent inertes :
        // le préfixe déclaré ouvre le test de fin, et `הראה` se termine par
        // `ראה` pour **les deux** fiches à la fois.
        let liaison = avec("7200");
        assert_eq!(liaison.cible("הָרֹאֶ֑ה", Some("d/7200")), None);

        // **2. Le participe qal nu, lui, ouvre `roʿeh` — par égalité de forme.**
        // C'est le seul des quarante-et-un mots de Bereshit qui se tranche, et
        // il se tranche vers la fiche du Voyant alors que le sens est « qui
        // voit ». Certain dans la forme, pas dans le sens : la garde ne peut
        // pas faire mieux tant qu'une seule fiche déclare cette graphie.
        assert_eq!(liaison.cible("רֹאֶ֖ה", Some("7200")), roeh);

        // **3. `7203` nu ne joindrait rien**, parce que `numero_nu` garde la
        // lettre augmentée : le témoin porte `7203 a`, jamais `7203`.
        let nu = avec("7203");
        assert_eq!(nu.cible("הָרֹאֶ֑ה", Some("d/7203 a")), None);
        // Et 7200 n'ayant plus qu'une prétendante, les fléchies se rangent.
        assert_eq!(nu.cible("וַיַּ֥רְא", Some("7200")), raah);

        // **4. Avec la lettre, la jointure se fait — le préfixe `d/` est ôté.**
        let lettre = avec("7203 a");
        assert_eq!(lettre.cible("הָרֹאֶ֑ה", Some("d/7203 a")), roeh);
        // Et les quarante inertes de 7200 se rangent sur le verbe.
        assert_eq!(lettre.cible("וַיַּ֥רְא", Some("7200")), raah);

        // **5. Les deux numéros ensemble ne coûtent plus les fléchies.**
        //
        // Cette assertion attendait `None`, et c'était juste : `7200` avait deux
        // prétendantes, l'arbitrage rejouait, et les quarante mots de *Bereshit*
        // restaient inertes. C'est le chiffre que j'ai porté au vault le
        // 18 septembre pour écarter la forme « une fiche, deux numéros ».
        //
        // `departager_par_l_arite` a retiré ce coût : `raʾah` déclare `7200`
        // **seul**, le construit le déclare **en paire**, et la déclaration
        // désigne donc un vainqueur sans qu'on arbitre rien. La mesure que
        // j'avais rendue était exacte le jour où je l'ai prise, et la règle
        // l'a périmée le soir même — c'est à porter au dossier, pas à taire.
        let deux = avec("7200 + 7203 a");
        assert_eq!(deux.cible("הָרֹאֶ֑ה", Some("d/7203 a")), roeh);
        assert_eq!(deux.cible("וַיַּ֥רְא", Some("7200")), raah);
    }

    #[test]
    fn deux_fiches_au_meme_numero_se_departagent_par_la_forme() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "raah",
                hebreu: Some("רָאָה"),
                strong: Some("7200"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "roeh",
                hebreu: Some("רֹאֶה"),
                strong: Some("7200"),
                shem: false,
            },
        ]);

        // Chacune ouvre la sienne : les deux côtés déclarent la même forme.
        assert_eq!(
            liaison.cible("רָאָ֣ה", Some("7200")),
            Some(CibleDuNiveauTrois::Term {
                lemma: "raah".into()
            })
        );
        assert_eq!(
            liaison.cible("רֹאֶ֖ה", Some("7200")),
            Some(CibleDuNiveauTrois::Term {
                lemma: "roeh".into()
            })
        );

        // **Et une forme fléchie n'ouvre rien.** `וַיַּרְא` ne ressemble à
        // aucune des deux formes citées ; les départager demanderait de savoir
        // laquelle des fiches est le verbe, et rien ne le déclare. Mieux vaut
        // inerte que plausible.
        assert_eq!(liaison.cible("וַיַּ֥רְא", Some("7200")), None);
    }

    /// **Un préfixe déclaré par le témoin ne fait pas perdre la fiche.**
    ///
    /// `לַיהוָה` est un lamed puis le nom divin, et le témoin le dit —
    /// `l/3068`. Sans cette lecture, le nom se tranchait nu et restait inerte
    /// dès qu'une préposition s'y collait : onze fois sur Bereshit, sept cent
    /// soixante fois sur le Tanakh selon le relevé du vault.
    ///
    /// Le suffixe n'est comparé **que** si le témoin déclare un préfixe. Sans
    /// cette condition, `ראה` se dirait la fin de `מראה` et l'on aurait inventé
    /// une morphologie — exactement ce qu'on refuse.
    #[test]
    fn un_prefixe_declare_par_le_temoin_ne_perd_pas_la_fiche() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "yhwh",
                hebreu: Some("יְהוָה"),
                strong: Some("3068"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "yhwh-elohim",
                hebreu: Some("יְהוָה אֱלֹהִים"),
                strong: Some("3068 + 430"),
                shem: false,
            },
        ]);
        let yhwh = Some(CibleDuNiveauTrois::Term {
            lemma: "yhwh".into(),
        });
        // Nu : la forme tranche.
        assert_eq!(liaison.cible("יְהוָ֔ה", Some("3068")), yhwh);
        // Préfixé, et le témoin le déclare : la fin du mot tranche.
        assert_eq!(liaison.cible("לַֽיהוָ֖ה", Some("l/3068")), yhwh);
        // **Le numéro répond avant la forme, et il répond ici.** Cette ligne
        // attendait `None` tant que `3068` était disputé entre `yhwh` et le
        // construit `yhwh elohim`. Depuis `departager_par_l_arite`, `yhwh` est
        // seul à déclarer ce numéro : le témoin dit que ce mot **est** 3068, la
        // fiche dit qu'elle **est** 3068, et l'étage de la forme n'est jamais
        // atteint. C'est la priorité que `cible` annonce — « le numéro d'abord,
        // parce qu'il est le seul vérifiable ».
        assert_eq!(liaison.cible("לַֽיהוָ֖ה", Some("3068")), yhwh);

        // **Et avec un numéro que personne ne déclare, rien ne se joint** —
        // même préfixe déclaré. La comparaison de fin ne vit que dans
        // `arbitrer`, donc seulement sur une clé **disputée** : ici `יהוה` n'est
        // revendiqué que par une fiche, il n'y a pas de dispute, et l'étage ne
        // s'ouvre pas.
        //
        // J'avais d'abord écrit l'inverse, en supposant le mécanisme au lieu de
        // le lire. La règle du suffixe est éprouvée là où elle s'applique
        // vraiment, dans `ce_que_la_garde_fait_des_trois_graphies_de_roeh` :
        // `הָרֹאֶה` sous `d/7200`, où deux prétendantes se terminent par `ראה`
        // et où la garde refuse donc de choisir.
        assert_eq!(liaison.cible("לַֽיהוָ֖ה", Some("9999")), None);
        assert_eq!(liaison.cible("לַֽיהוָ֖ה", Some("l/9999")), None);
    }

    /// **La règle du participe a existé une heure, et elle envoyait trois mots
    /// sur trois vers la mauvaise fiche.**
    ///
    /// Cette épreuve garde ce qu'il en reste : la distinction entre le verbe et
    /// le nom **ne s'arbitre pas**, parce qu'elle est déjà déclarée. `roʿeh`
    /// doit porter 7203, que le témoin emploie six fois dans le WLC — là où le
    /// voyant paraît, 1 Samuel 9 et Ésaïe 28.
    ///
    /// Tant que les deux fiches portent 7200, le mot reste inerte. C'est le
    /// bon état : un mot sans fiche se lit comme un mot sans fiche.
    #[test]
    fn le_verbe_et_son_nom_ne_s_arbitrent_pas() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "raʾah",
                hebreu: Some("רָאָה"),
                strong: Some("7200"),
                shem: false,
            },
            FichePourLaJointure {
                lemme: "roʿeh",
                hebreu: Some("רֹאֶה"),
                strong: Some("7200"),
                shem: false,
            },
        ]);
        // **Un niphal n'ouvre rien.** `הַנִּרְאֶה` est *nirʾah*, « qui lui
        // apparut » — la règle retirée l'envoyait vers le voyant.
        assert_eq!(liaison.cible("הַנִּרְאֶ֥ה", Some("d/7200")), None);
        // **Un participe suffixé non plus.** `רֹאִי`, « qui me voit ».
        assert_eq!(liaison.cible("רֹאִֽי", Some("7200")), None);

        // **Ce que cette épreuve ne garde pas, et qui reste à faire.**
        //
        // `רֹאֶה` nu tombe exactement sur la forme que `roʿeh` déclare, donc la
        // jointure par la forme l'y envoie — et le faisait **avant** la règle
        // du participe. Or ce mot-là est verbal : « toute la terre que tu
        // vois ».
        //
        // Ce n'est pas une jointure à corriger, c'est une fiche à déclarer : le
        // témoin distingue déjà le verbe (7200) du voyant (7203), et tant que
        // `roʿeh` porte 7200, aucune mécanique ne peut les séparer sans
        // inventer. Le jour où elle portera 7203, le veto du numéro refusera ce
        // mot de lui-même — sans une ligne de plus ici.
        assert_eq!(
            liaison.cible("רֹאֶ֖ה", Some("7200")),
            Some(CibleDuNiveauTrois::Term {
                lemma: "roʿeh".into()
            })
        );
    }

    /// La même règle sur la forme, quand aucune des deux ne déclare de numéro.
    #[test]
    fn deux_fiches_a_la_meme_forme_ne_tranchent_pas_non_plus() {
        let liaison = LiaisonDesMots::nouvelle([
            FichePourLaJointure {
                lemme: "davar",
                hebreu: Some("דָּבָר"),
                strong: None,
                shem: false,
            },
            FichePourLaJointure {
                lemme: "dibber",
                hebreu: Some("דָּבָר"),
                strong: None,
                shem: false,
            },
        ]);
        // Deux fiches qui déclarent **la même** forme ne se départagent par
        // rien : l'arbitre est muet quand les deux disent pareil.
        assert_eq!(liaison.cible("דָּבָ֣ר", None), None);
    }

    /// Le numéro du témoin porte le préfixe de segmentation ; le lemme non.
    #[test]
    fn le_prefixe_du_temoin_ne_fait_pas_partie_du_lemme() {
        assert_eq!(numero_nu("c/559"), "559");
        assert_eq!(numero_nu("c/d/776"), "776");
        assert_eq!(numero_nu("1254 a"), "1254 a");
        assert_eq!(numero_nu("430"), "430");
        // **Le préfixe ET la lettre augmentée, ensemble.** Les deux au-dessus
        // les éprouvent séparément ; le témoin, lui, écrit `d/7203 a` — les
        // cinq emplois du Voyant en 1 Samuel 9 n'ont jamais d'autre graphie.
        // Un `replace(" ", "")` bien intentionné dans cette fonction ferait
        // retomber la clé sur `7203`, que le témoin n'écrit nulle part, et la
        // fiche du Voyant ne joindrait plus rien — sans que rien ne rougisse
        // ailleurs. Cas rapporté par les langues sources.
        assert_eq!(numero_nu("d/7203 a"), "7203 a");
    }

    /// **L'estampille des sources suit celle du corpus, ou reste vide.**
    ///
    /// Le manifeste des sources est né sans date, et personne ne l'a vu tant
    /// que personne n'a eu à comparer deux générations. Cette épreuve garde la
    /// forme : vingt signes, UTC, secondes obligatoires — et **vide** dès que
    /// ce n'est pas exactement ça.
    ///
    /// Une date mal formée est pire qu'aucune : les liseuses comparent ces
    /// chaînes, et une forme voisine s'ordonne n'importe comment.
    /// **L'estampille traverse jusqu'au manifeste, telle qu'on la donne.**
    ///
    /// Ce module ne décide pas de quand une génération date — il l'inscrit. La
    /// forme est gardée en amont, par `config::genere`, qui rend une chaîne
    /// **vide** plutôt qu'une date approximative : les liseuses comparent ces
    /// chaînes, et une forme voisine s'ordonne n'importe comment.
    ///
    /// Ce qui se garde ici, c'est que le champ ne se perde pas en route — le
    /// manifeste des sources est né sans date et personne ne l'a vu pendant
    /// trois jours.
    #[test]
    fn l_estampille_traverse_jusqu_au_manifeste() {
        let manifeste = ManifesteSources {
            schema: 1,
            genere: "2026-09-11T17:23:15Z".into(),
            temoins: BTreeMap::new(),
            livres: BTreeMap::new(),
        };
        let json = serde_json::to_string(&manifeste).expect("sérialisable");
        assert!(
            json.contains("\"genere\":\"2026-09-11T17:23:15Z\""),
            "l'estampille ne traverse pas : {json}"
        );
    }

    fn verset(n: u32) -> VersetPublie {
        VersetPublie {
            n,
            t: String::new(),
            mots: Vec::new(),
            bloc: None,
            label: None,
        }
    }

    /// Un témoin inventé, découpé en chapitres : le 12 tient en deux versets,
    /// le 13 en un.
    fn chapters_12_and_13() -> BTreeMap<u32, WitnessChapter> {
        let texts = BTreeMap::from([
            ((12, 1), "alpha beta".to_string()),
            ((12, 2), "gamma".to_string()),
            ((13, 1), "delta".to_string()),
        ]);
        witness_chapters(&texts, &BTreeMap::new(), &BTreeMap::new())
    }

    #[test]
    fn an_alignment_row_unfolds_one_entry_per_verse_at_its_rank() {
        let row = vec![
            Some("12".to_string()),
            None,
            Some("12".to_string()),
            Some("13".to_string()),
        ];
        let verses =
            unfold_alignment(&[1, 2, 3, 4], &row, &chapters_12_and_13()).expect("row fits");

        assert_eq!(verses.iter().map(|v| v.n).collect::<Vec<_>>(), [1, 2, 3, 4]);
        assert_eq!(verses[0].t, "alpha beta gamma");
        assert_eq!(verses[0].bloc.as_deref(), Some("12"));
        assert_eq!(verses[2].t, verses[0].t);
        assert_eq!(verses[3].t, "delta");
        assert_eq!(verses[3].bloc.as_deref(), Some("13"));
    }

    #[test]
    fn a_verse_without_counterpart_keeps_its_rank_and_stays_empty() {
        let row = vec![None, Some("13".to_string())];
        let verses = unfold_alignment(&[7, 8], &row, &chapters_12_and_13()).expect("row fits");

        assert_eq!(verses.len(), 2);
        assert_eq!((verses[0].n, verses[0].t.as_str()), (7, ""));
        assert!(verses[0].bloc.is_none());
        assert_eq!(verses[1].t, "delta");
    }

    #[test]
    fn an_alignment_row_of_the_wrong_length_is_refused() {
        let row = vec![Some("12".to_string())];
        let refusal =
            unfold_alignment(&[1, 2], &row, &chapters_12_and_13()).expect_err("too short");
        let AlignmentRefusal::Count(said) = refusal else {
            panic!("a wrong count must not be taken for an unknown chapter: {refusal:?}");
        };
        assert!(
            said.contains("1 entrées") && said.contains("2 versets"),
            "{said}"
        );
    }

    #[test]
    fn a_chapter_the_witness_lacks_stops_the_build() {
        for name in ["14", "douze"] {
            let row = vec![Some(name.to_string())];
            let refusal = unfold_alignment(&[1], &row, &chapters_12_and_13()).expect_err(name);
            let AlignmentRefusal::UnknownChapter(said) = refusal else {
                panic!("an unknown chapter must stop the build: {refusal:?}");
            };
            assert!(said.contains(name), "{said}");
        }
    }

    #[test]
    fn a_witness_without_verses_gives_its_chapters_whole_prologue_included() {
        // La forme du vault : une ligne par chapitre, `v: 0`, prologue en `c: 0`.
        let texts = BTreeMap::from([
            ((0, 0), "prologue".to_string()),
            ((1, 0), "one".to_string()),
        ]);
        let chapters = witness_chapters(&texts, &BTreeMap::new(), &BTreeMap::new());
        let row = vec![Some("0".to_string()), Some("1".to_string())];
        let verses = unfold_alignment(&[1, 2], &row, &chapters).expect("row fits");

        assert_eq!(verses[0].t, "prologue");
        assert_eq!(verses[0].bloc.as_deref(), Some("0"));
        assert_eq!(verses[1].t, "one");
    }

    #[test]
    fn a_named_block_travels_with_its_name() {
        let texts = BTreeMap::from([((3, 0), "alpha".to_string()), ((4, 0), "beta".to_string())]);
        let labels = BTreeMap::from([(3, "Scroll A, fragment 9".to_string())]);
        let chapters = witness_chapters(&texts, &BTreeMap::new(), &labels);
        let row = vec![Some("3".to_string()), Some("4".to_string())];
        let verses = unfold_alignment(&[1, 2], &row, &chapters).expect("row fits");

        assert_eq!(verses[0].label.as_deref(), Some("Scroll A, fragment 9"));
        let unnamed = serde_json::to_string(&verses[1]).expect("serialises");
        assert!(!unnamed.contains("label"), "{unnamed}");
    }

    #[test]
    fn the_block_field_is_absent_from_an_ordinary_verse() {
        let ordinary = serde_json::to_string(&verset(1)).expect("serialises");
        assert!(!ordinary.contains("bloc"), "{ordinary}");

        let row = vec![Some("12".to_string())];
        let unfolded = unfold_alignment(&[1], &row, &chapters_12_and_13()).expect("row fits");
        let json = serde_json::to_string(&unfolded[0]).expect("serialises");
        assert!(json.contains(r#""bloc":"12""#), "{json}");
    }

    #[test]
    fn an_alignment_table_is_read_by_witness_and_ont_book() {
        let root = std::env::temp_dir().join(format!("ont-alignment-{}", std::process::id()));
        let folder = root.join(ALIGNMENTS).join("grc-example");
        fs::create_dir_all(&folder).expect("folder");
        fs::write(
            folder.join("example-book.json"),
            r#"{"example-book-1": ["12", null]}"#,
        )
        .expect("table");

        let table = read_alignment_table(&root, "grc-example", "example-book").expect("readable");
        assert_eq!(table["example-book-1"], vec![Some("12".to_string()), None]);
        assert!(read_alignment_table(&root, "grc-example", "another-book")
            .expect("absent")
            .is_empty());

        fs::write(folder.join("example-book.json"), "{").expect("broken table");
        assert!(read_alignment_table(&root, "grc-example", "example-book").is_err());
        fs::remove_dir_all(&root).ok();
    }

    #[test]
    fn une_divergence_tombe_sur_sa_position() {
        let plage = vec![(3, 1), (3, 2), (3, 3)];
        let versets: Vec<_> = (1..=3).map(verset).collect();
        let mut par_ref = BTreeMap::new();
        par_ref.insert((3, 2), vec![entree(3, 2, "δεύτερον")]);

        let out = attacher(
            &replier(&plage, &[]).expect("une plage"),
            &versets,
            &par_ref,
        );
        assert_eq!(out.len(), 1);
        assert_eq!(out[0].i, 1, "la deuxième position, non la deuxième clé");
        assert_eq!(out[0].n, 2);
    }

    /// Le cas qui justifie tout le dispositif : une unité qui couvre deux
    /// chapitres bibliques porte deux fois un verset « 1 ». Accrochées par
    /// numéro, les deux divergences se confondraient ; accrochées par
    /// position, elles restent distinctes.
    #[test]
    fn deux_versets_numero_un_ne_se_confondent_pas() {
        // Gn 7:1-2 puis Gn 8:1-2 — la numérotation ONT repart à ¹.
        let plage = vec![(7, 1), (7, 2), (8, 1), (8, 2)];
        let versets = vec![verset(1), verset(2), verset(1), verset(2)];
        let mut par_ref = BTreeMap::new();
        par_ref.insert((7, 1), vec![entree(7, 1, "premier")]);
        par_ref.insert((8, 1), vec![entree(8, 1, "second")]);

        let out = attacher(
            &replier(&plage, &[]).expect("une plage"),
            &versets,
            &par_ref,
        );
        assert_eq!(out.len(), 2);
        assert_eq!((out[0].i, out[0].n), (0, 1));
        assert_eq!((out[1].i, out[1].n), (2, 1), "même numéro, autre position");
        assert_ne!(out[0].lecon, out[1].lecon);
    }

    #[test]
    fn plusieurs_divergences_sur_un_meme_verset_sont_gardees() {
        let plage = vec![(1, 1)];
        let versets = vec![verset(1)];
        let mut par_ref = BTreeMap::new();
        par_ref.insert(
            (1, 1),
            vec![entree(1, 1, "première"), entree(1, 1, "seconde")],
        );

        let out = attacher(
            &replier(&plage, &[]).expect("une plage"),
            &versets,
            &par_ref,
        );
        assert_eq!(out.len(), 2, "un verset porte souvent plusieurs entrées");
        assert!(out.iter().all(|d| d.i == 0));
    }

    /// ⟦WH⟧ dit « imprimé mais tenu pour douteux ». Aplati, il ferait dire à
    /// Westcott-Hort le contraire de ce qu'ils ont voulu dire — et il tombe
    /// sur la sueur de sang de Luc 22 et la finale longue de Marc.
    #[test]
    fn le_doute_de_westcott_hort_survit_a_la_jointure() {
        let plage = vec![(22, 43)];
        let versets = vec![verset(1)];
        let mut e = entree(22, 43, "καὶ ἐγένετο");
        e.crochets = vec!["WH".into()];
        let mut par_ref = BTreeMap::new();
        par_ref.insert((22, 43), vec![e]);

        let out = attacher(
            &replier(&plage, &[]).expect("une plage"),
            &versets,
            &par_ref,
        );
        assert_eq!(out[0].crochets, vec!["WH".to_string()]);
        assert!(
            !out[0].editions.contains(&"WH".to_string()) || !out[0].crochets.is_empty(),
            "le doute ne doit pas se confondre avec l'appui"
        );
    }

    /// Une unité sans divergence n'émet rien — et surtout pas un fichier vide,
    /// qui ferait croire à une couche présente et muette.
    #[test]
    fn une_unite_sans_divergence_ne_rend_rien() {
        let plage = vec![(1, 1), (1, 2)];
        let versets = vec![verset(1), verset(2)];
        let out = attacher(
            &replier(&plage, &[]).expect("une plage"),
            &versets,
            &BTreeMap::new(),
        );
        assert!(out.is_empty());
    }
}

/// **La carte des personnes, de bout en bout** : un vault d'épreuve sur
/// disque — manifeste, témoin, carte —, une unité, et `preparer` qui émet.
#[cfg(test)]
mod persons {
    use super::*;
    use crate::schema::{ChapterKind, Status, Subtitle, Verse};

    /// Deux homonymes : le numéro de Strong n'en connaît qu'un — la fiche
    /// `nachor` le déclare —, la carte désigne l'autre.
    const NACHOR: &str = "נָחוֹר";

    fn vault_with_map(map: &str) -> std::path::PathBuf {
        let racine = {
            // Un compteur, et non l'horloge seule : macOS rend la microseconde,
            // et deux épreuves lancées en parallèle tombaient sur le même
            // dossier — l'une effaçait celui de l'autre.
            static NEXT: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
            let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            std::env::temp_dir().join(format!("ont-personnes-{}-{n}", std::process::id()))
        };
        let _ = std::fs::remove_dir_all(&racine);
        let sources = racine.join(SOURCES);
        fs::create_dir_all(sources.join("he-wlc")).expect("dossier d'épreuve");
        fs::create_dir_all(sources.join(PERSONS).join("he-wlc")).expect("dossier d'épreuve");
        fs::write(
            sources.join("MANIFEST.json"),
            r#"{"sources":{"he-wlc":{"nom":"WLC","langue":"he","attribution":"—",
                "livres":{"Gen":{"ont":1,"slug":"bereshit"}}}}}"#,
        )
        .expect("manifeste d'épreuve");
        fs::write(
            sources.join("he-wlc/Gen.jsonl"),
            r#"{"c":1,"v":1,"w":[{"t":"וְ"},{"t":"נָח֖וֹר","oshb":{"lem":"5152","morph":"HNpm"}},{"t":"אָחִ֑יו","oshb":{"lem":"251","morph":"HNcmsc"}}]}"#,
        )
        .expect("témoin d'épreuve");
        fs::write(sources.join(PERSONS).join("he-wlc/Gen.json"), map).expect("carte d'épreuve");
        racine
    }

    fn unit() -> Chapter {
        Chapter {
            id: "bereshit-1".into(),
            book_id: "bereshit".into(),
            kind: ChapterKind::Chapter,
            n: 1,
            title: "Bereshit 1".into(),
            title_nodes: Vec::new(),
            subtitle: Some(Subtitle {
                french: String::new(),
                hebrew: String::new(),
                reference: Some("1".into()),
            }),
            status: Status::Brouillon,
            blocks: vec![Block::Verses {
                verses: vec![Verse {
                    n: 1,
                    nodes: Vec::new(),
                }],
            }],
            footer: None,
            verse_count: 1,
            lemmas: Vec::new(),
            source: String::new(),
            reunions: Vec::new(),
        }
    }

    fn prepare(map: &str) -> Result<Option<Preparation>, String> {
        let racine = vault_with_map(map);
        let mut liaison = LiaisonDesMots::nouvelle([FichePourLaJointure {
            lemme: "nachor",
            hebreu: Some(NACHOR),
            strong: Some("5152"),
            shem: true,
        }]);
        let delivered = ["nachor", "nachor-fils-de-terach"];
        let resolve = |key: &str| {
            let lemma = key.to_lowercase();
            delivered.contains(&lemma.as_str()).then_some(lemma)
        };
        let prepared = preparer(
            &racine,
            &[unit()],
            &BTreeMap::new(),
            &BTreeMap::new(),
            WordAnnotations {
                liaison: &mut liaison,
                translitterations: &Translitterations::default(),
                resolve_person: &resolve,
            },
            "2026-12-23T00:00:00Z",
        );
        let _ = fs::remove_dir_all(&racine);
        prepared
    }

    /// **La clé traverse jusqu'au mot émis, et la carte l'emporte sur le
    /// numéro.** Sans la carte, le Strong 5152 ouvre `nachor` ; la carte dit
    /// que ce verset parle de l'autre.
    #[test]
    fn la_carte_l_emporte_sur_le_numero_de_strong() {
        let preparation = prepare(r#"{"Gen.1.1":[null,"Nachor-fils-de-Terach",null]}"#)
            .expect("le build passe")
            .expect("des sources");
        let mots = &preparation.fichiers[0].1.unites["bereshit-1"][0].mots;
        assert_eq!(mots.len(), 2, "le mot non étiqueté n'est pas émis");
        assert_eq!(mots[0].person.as_deref(), Some("nachor-fils-de-terach"));
        assert_eq!(
            mots[0].cible,
            Some(CibleDuNiveauTrois::Shem {
                lemma: "nachor-fils-de-terach".into()
            }),
            "la carte, et non le numéro"
        );
        assert_eq!(mots[1].person, None);
        assert_eq!(preparation.person_words, 1);

        let json = corps_json(&preparation.fichiers[0].1).expect("sérialisable");
        assert_eq!(
            json.matches("\"person\"").count(),
            1,
            "escamoté là où il n'y a personne : {json}"
        );
    }

    /// Une unité qui porte une plage **et** une ligne de table suit la table :
    /// le témoin n'a pas la numérotation que la plage annonce (#1215).
    #[test]
    fn an_alignment_row_wins_over_the_subtitle_reference() {
        let racine = vault_with_map("{}");
        let sources = racine.join(SOURCES);
        fs::write(
            sources.join("he-wlc/Gen.jsonl"),
            r#"{"c":7,"v":0,"w":[{"t":"ꙁухе"}]}"#,
        )
        .expect("témoin d'épreuve");
        let table = sources.join(ALIGNMENTS).join("he-wlc");
        fs::create_dir_all(&table).expect("dossier d'épreuve");
        fs::write(table.join("bereshit.json"), r#"{"bereshit-1":["7"]}"#).expect("table");
        let mut liaison = LiaisonDesMots::nouvelle([]);
        let prepared = preparer(
            &racine,
            &[unit()],
            &BTreeMap::new(),
            &BTreeMap::new(),
            WordAnnotations {
                liaison: &mut liaison,
                translitterations: &Translitterations::default(),
                resolve_person: &|_| None,
            },
            "2026-12-31T00:00:00Z",
        );
        let _ = fs::remove_dir_all(&racine);
        let preparation = prepared.expect("le build passe").expect("des sources");
        let json = corps_json(&preparation.fichiers[0].1).expect("sérialisable");
        assert!(json.contains("ꙁухе"), "{json}");
    }

    /// **Une clé sans fiche livrée arrête la construction**, et l'erreur dit
    /// le livre, le verset et le mot.
    #[test]
    fn une_cle_sans_fiche_livree_est_une_erreur_de_build() {
        let erreur = prepare(r#"{"Gen.1.1":[null,"Nachor-fils-de-Haran",null]}"#)
            .err()
            .expect("le build s'arrête");
        assert!(erreur.contains("Gen.1.1, mot 2 (נָח֖וֹר)"), "{erreur}");
        assert!(erreur.contains("« Nachor-fils-de-Haran »"), "{erreur}");
    }

    /// Une ligne qui ne s'aligne plus sur le verset, une clé sur un mot que
    /// le témoin n'émet pas, un verset que le témoin ne porte pas : trois
    /// cartes fausses, trois arrêts.
    #[test]
    fn une_carte_qui_ne_s_aligne_pas_arrete_aussi() {
        for (carte, attendu) in [
            (
                r#"{"Gen.1.1":[null,"Nachor"]}"#,
                "porte 2 mots, le témoin 3",
            ),
            (
                r#"{"Gen.1.1":["Nachor",null,null]}"#,
                "n'étiquette pas ce mot",
            ),
            (r#"{"Gen.1.2":[null,"Nachor",null]}"#, "Gen.1.2"),
        ] {
            let erreur = prepare(carte).err().expect("le build s'arrête");
            assert!(erreur.contains(attendu), "{carte} → {erreur}");
        }
    }

    /// Sans carte, rien ne change : le numéro ouvre sa fiche, et aucun mot ne
    /// porte de personne.
    #[test]
    fn sans_carte_le_numero_repond_comme_avant() {
        let preparation = prepare("{}").expect("le build passe").expect("des sources");
        let mots = &preparation.fichiers[0].1.unites["bereshit-1"][0].mots;
        assert_eq!(
            mots[0].cible,
            Some(CibleDuNiveauTrois::Shem {
                lemma: "nachor".into()
            })
        );
        assert_eq!(mots[0].person, None);
    }

    /// Gn 1:31 et Gn 10:11, demandés par le Vault (#967) : un mot courant
    /// rend sa place au construit voisin, une entrée du document la garde, et
    /// le même mot courant, seul, ouvre sa propre fiche.
    #[test]
    fn un_mot_courant_rend_sa_place_au_construit_voisin() {
        let fiche = |lemme, strong| FichePourLaJointure {
            lemme,
            hebreu: None,
            strong: Some(strong),
            shem: false,
        };
        let mut liaison = LiaisonDesMots::nouvelle([
            fiche("tov", "2896 a"),
            fiche("meʾod", "3966"),
            fiche("tov-meʾod", "2896 a + 3966"),
            fiche("ʿir", "5892 b"),
            fiche("reḥovot-ʿir", "7344 + 5892 b"),
        ]);
        liaison.mots_courants(["meʾod", "ʿir"]);
        let joindre = |liaison: &LiaisonDesMots, mots: &[(&str, &str)]| {
            let mut publies: Vec<MotPublie> = mots
                .iter()
                .map(|(t, lem)| MotPublie {
                    t: t.to_string(),
                    lem: Some(lem.to_string()),
                    morph: None,
                    translit: None,
                    person: None,
                    cible: liaison.cible(t, Some(lem)),
                })
                .collect();
            liaison.rendre_aux_construits(&mut publies);
            publies
                .into_iter()
                .map(|m| match m.cible {
                    Some(CibleDuNiveauTrois::Term { lemma }) => lemma,
                    other => format!("{other:?}"),
                })
                .collect::<Vec<_>>()
        };
        assert_eq!(
            joindre(&liaison, &[("טוֹב", "2896 a"), ("מְאֹד", "3966")]),
            ["tov", "tov-meʾod"],
            "Gn 1:31 : tov garde son mot, meʾod le rend au construit"
        );
        assert_eq!(
            joindre(&liaison, &[("רְחֹבֹת", "7344"), ("עִיר", "5892 b")]),
            ["reḥovot-ʿir", "reḥovot-ʿir"],
            "Gn 10:11 : les deux mots restent au nom de lieu"
        );
        assert_eq!(
            joindre(&liaison, &[("מְאֹד", "3966"), ("הָעִיר", "d/5892 b")]),
            ["meʾod", "ʿir"],
            "seuls, ils ouvrent leur propre fiche"
        );
    }
}
