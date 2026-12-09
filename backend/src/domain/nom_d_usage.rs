//! Le nom d'usage — choisi une fois, et à personne d'autre ensuite.
//!
//! # Pourquoi il devient réservé
//!
//! Demande de l'auteur, le 9 décembre 2026 : *« que le choix de l'username soit
//! aussi important que sur Instagram »*.
//!
//! Elle vient d'un défaut que PRO-188 avait documenté sans le fermer : un droit
//! accordé à `@gloiiire` suit **le nom**, non la personne. Rien n'empêchait
//! alors deux comptes de porter le même, ni quelqu'un de reprendre un nom
//! libéré — et d'hériter, avec lui, du droit de lire le texte non relu de
//! l'auteur.
//!
//! > **Une clé de recherche peut collider. Une clé de jointure ne peut pas.**
//!
//! Réserver le nom le fait changer de nature : il cesse d'être une étiquette
//! que chacun écrit dans son coin pour devenir une **ressource unique**, prise
//! ou libre, et attribuée par une écriture qu'un seul gagne.
//!
//! # Ce qu'un nom peut être, et pourquoi chaque règle existe
//!
//! | règle | ce qu'elle écarte |
//! |---|---|
//! | 3 à 30 signes | un nom d'un caractère n'identifie rien ; au-delà de 30 il ne se lit plus dans une ligne de liste |
//! | lettres, chiffres, `.` et `_` | tout le reste casse une URL, une mention, ou se confond à l'œil |
//! | ne commence ni ne finit par `.` | `.gloire` se cache dans un listing de fichiers, `gloire.` se confond avec une phrase |
//! | pas deux `.` de suite | `a..b` et `a.b` se ressemblent trop pour qu'on les distingue en lisant |
//!
//! C'est, à peu de chose près, le jeu d'Instagram — et ce n'est pas une
//! imitation : chacune de ces règles répare une confusion qu'on fait vraiment.
//!
//! # La casse ne distingue pas deux noms
//!
//! `Gloire` et `gloire` sont **le même nom**. Sinon deux comptes porteraient des
//! noms que personne ne saurait distinguer à l'oral, et une mention écrite de
//! mémoire atteindrait l'un ou l'autre selon la façon dont on l'a tapée.
//!
//! La **clé** est donc en minuscules ; l'**affichage** garde ce que le lecteur a
//! écrit. C'est le même partage qu'une adresse de courriel.

use serde::{Deserialize, Serialize};

/// Un nom d'usage valide, et sa clé de réservation.
///
/// Le type ne peut pas être construit autrement que par [`NomDUsage::lire`] :
/// un nom qui existe a donc **déjà** passé les règles, et aucun appelant n'a à
/// s'en souvenir.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NomDUsage {
    /// Ce que le lecteur a écrit, casse comprise. C'est ce qui s'affiche.
    affiche: String,
    /// La même chose en minuscules. C'est ce qui réserve.
    cle: String,
}

/// Pourquoi un nom est refusé.
///
/// Chaque cas porte sa phrase, parce que c'est elle que le lecteur lit pendant
/// qu'il tape. **« Nom invalide » ne dit pas quoi corriger** — et sur un champ
/// qui se vérifie à chaque frappe, une phrase qui n'aide pas est une phrase
/// qu'on affiche cent fois pour rien.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NomRefuse {
    TropCourt,
    TropLong,
    SigneInterdit,
    PointAuBord,
    PointsDoubles,
}

impl NomRefuse {
    /// Ce qu'on montre au lecteur.
    pub const fn phrase(self) -> &'static str {
        match self {
            Self::TropCourt => "Trois signes au moins.",
            Self::TropLong => "Trente signes au plus.",
            Self::SigneInterdit => "Lettres, chiffres, point et tiret bas seulement.",
            Self::PointAuBord => "Ne peut pas commencer ni finir par un point.",
            Self::PointsDoubles => "Pas deux points de suite.",
        }
    }

    /// Une clé stable, pour que les trois liseuses nomment le même refus.
    ///
    /// La phrase est française et peut être retouchée ; la clé est le contrat.
    pub const fn cle(self) -> &'static str {
        match self {
            Self::TropCourt => "trop-court",
            Self::TropLong => "trop-long",
            Self::SigneInterdit => "signe-interdit",
            Self::PointAuBord => "point-au-bord",
            Self::PointsDoubles => "points-doubles",
        }
    }
}

/// Les bornes, nommées plutôt qu'écrites dans la condition.
pub const MINIMUM: usize = 3;
pub const MAXIMUM: usize = 30;

impl NomDUsage {
    /// Lit un nom, ou dit pourquoi il est refusé.
    ///
    /// ## L'ordre des contrôles est celui qui aide
    ///
    /// La longueur d'abord : c'est la règle qu'on enfreint en tapant, et la
    /// dire tôt évite d'annoncer un signe interdit à quelqu'un qui n'a écrit
    /// que deux lettres.
    pub fn lire(brut: &str) -> Result<Self, NomRefuse> {
        let affiche = brut.trim().to_owned();

        // **Compté en caractères, non en octets.** `é` pèse deux octets et un
        // signe : borner sur `len()` refuserait un nom de quinze lettres
        // accentuées, et le lecteur ne comprendrait pas pourquoi.
        let signes = affiche.chars().count();
        if signes < MINIMUM {
            return Err(NomRefuse::TropCourt);
        }
        if signes > MAXIMUM {
            return Err(NomRefuse::TropLong);
        }

        if !affiche
            .chars()
            .all(|c| c.is_alphanumeric() || c == '.' || c == '_')
        {
            return Err(NomRefuse::SigneInterdit);
        }

        if affiche.starts_with('.') || affiche.ends_with('.') {
            return Err(NomRefuse::PointAuBord);
        }

        if affiche.contains("..") {
            return Err(NomRefuse::PointsDoubles);
        }

        Ok(Self {
            cle: affiche.to_lowercase(),
            affiche,
        })
    }

    /// Ce que le lecteur a écrit.
    pub fn affiche(&self) -> &str {
        &self.affiche
    }

    /// Ce qui réserve — en minuscules, pour que la casse ne fasse pas deux noms.
    pub fn cle(&self) -> &str {
        &self.cle
    }

    /// Deux écritures du même nom.
    ///
    /// Sert au cas qui arrive le plus souvent : un lecteur qui ne change que la
    /// casse de son propre nom. Il ne doit pas se heurter à sa propre
    /// réservation.
    pub fn meme_nom(&self, autre: &str) -> bool {
        NomDUsage::lire(autre).is_ok_and(|n| n.cle == self.cle)
    }
}

/// Ce qu'une demande de réservation a produit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Reservation {
    /// Le nom était libre ; il est désormais à ce compte.
    Prise,
    /// Il était **déjà** à ce compte — changement de casse, ou renvoi du même
    /// formulaire. L'opération est idempotente.
    DejaAMoi,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn un_nom_ordinaire_passe() {
        let n = NomDUsage::lire("gloiiire_").expect("valide");
        assert_eq!(n.affiche(), "gloiiire_");
        assert_eq!(n.cle(), "gloiiire_");
    }

    /// **La casse ne fait pas deux noms.**
    ///
    /// Sinon deux comptes porteraient des noms que personne ne distingue à
    /// l'oral, et une mention écrite de mémoire atteindrait l'un ou l'autre
    /// selon la façon dont on l'a tapée.
    #[test]
    fn la_casse_ne_fait_pas_deux_noms() {
        let haut = NomDUsage::lire("Gloire").expect("valide");
        let bas = NomDUsage::lire("gloire").expect("valide");

        assert_eq!(haut.cle(), bas.cle(), "deux clés pour un seul nom");
        assert_ne!(
            haut.affiche(),
            bas.affiche(),
            "l'affichage a perdu la casse"
        );
        assert!(haut.meme_nom("GLOIRE"));
    }

    /// Les espaces autour ne comptent pas — on les mange, on ne refuse pas.
    #[test]
    fn les_espaces_autour_sont_manges() {
        assert_eq!(
            NomDUsage::lire("  gloire  ").expect("valide").affiche(),
            "gloire"
        );
    }

    /// **Compté en signes, non en octets.**
    ///
    /// `é` pèse deux octets. Borner sur `len()` refuserait un nom de quinze
    /// lettres accentuées, et le lecteur ne comprendrait pas pourquoi.
    #[test]
    fn la_longueur_se_compte_en_signes() {
        let accentue = "éééééééééééééé"; // 14 signes, 28 octets
        assert_eq!(accentue.len(), 28);
        assert!(
            NomDUsage::lire(accentue).is_ok(),
            "28 octets ont été pris pour 28 signes"
        );

        let trente = "a".repeat(MAXIMUM);
        assert!(NomDUsage::lire(&trente).is_ok());
        assert_eq!(
            NomDUsage::lire(&"a".repeat(MAXIMUM + 1)),
            Err(NomRefuse::TropLong)
        );
    }

    #[test]
    fn les_refus_sont_distincts_et_nommes() {
        for (brut, attendu) in [
            ("ab", NomRefuse::TropCourt),
            ("", NomRefuse::TropCourt),
            ("gloire bikouta", NomRefuse::SigneInterdit),
            ("gloire@ont", NomRefuse::SigneInterdit),
            ("gloire-ont", NomRefuse::SigneInterdit),
            (".gloire", NomRefuse::PointAuBord),
            ("gloire.", NomRefuse::PointAuBord),
            ("glo..ire", NomRefuse::PointsDoubles),
        ] {
            assert_eq!(NomDUsage::lire(brut), Err(attendu), "sur {brut:?}");
        }
    }

    /// Les formes qui doivent passer, et qu'on refuserait par excès de zèle.
    #[test]
    fn ce_qui_doit_passer_passe() {
        for bon in [
            "gloire",
            "gloiiire_",
            "glo.ire",
            "g_l_o",
            "ont2026",
            "Bikouta",
            "ברא",
        ] {
            assert!(NomDUsage::lire(bon).is_ok(), "refusé à tort : {bon}");
        }
    }

    /// **Chaque refus dit quoi corriger.**
    ///
    /// Sur un champ qui se vérifie à chaque frappe, une phrase qui n'aide pas
    /// est une phrase affichée cent fois pour rien.
    #[test]
    fn chaque_refus_porte_une_phrase_et_une_cle_distinctes() {
        use std::collections::BTreeSet;
        let tous = [
            NomRefuse::TropCourt,
            NomRefuse::TropLong,
            NomRefuse::SigneInterdit,
            NomRefuse::PointAuBord,
            NomRefuse::PointsDoubles,
        ];
        let phrases: BTreeSet<&str> = tous.iter().map(|r| r.phrase()).collect();
        let cles: BTreeSet<&str> = tous.iter().map(|r| r.cle()).collect();

        assert_eq!(phrases.len(), tous.len(), "deux refus disent la même chose");
        assert_eq!(cles.len(), tous.len(), "deux refus partagent une clé");
        assert!(
            phrases.iter().all(|p| p.len() > 10),
            "une phrase trop courte pour aider"
        );
    }
}
