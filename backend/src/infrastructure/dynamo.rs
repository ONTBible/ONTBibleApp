//! Le stockage — DynamoDB, en table unique.
//!
//! Une seule table plutôt qu'une par entité : toutes nos lectures partent
//! d'un lecteur connu (« ses surlignages », « sa position »), donc une clé de
//! partition `USER#<id>` et un tri par préfixe suffisent. C'est le schéma que
//! DynamoDB récompense, et il évite autant de tables à provisionner.
//!
//! ```text
//! PK                SK                        contenu
//! ─────────────────────────────────────────────────────────────────
//! USER#<id>         PROFILE                   le compte, + `idp` → la clé du lien
//! USER#<id>         HL#<unité>#<verset>       un surlignage
//! USER#<id>         POS                       la position de lecture
//! USER#<id>         LECTEUR                   ce que le lecteur dit de lui
//! USER#<id>         RT#<empreinte>            un jeton de rafraîchissement
//! IDP#<fourn>#<sub> LINK                      identité externe → compte
//! DROITS            SUJET#<nature>#<valeur>   droits accordés depuis les apps
//! DROITS#JOURNAL    <instant>#<uuid>          un changement de droits
//! ```
//!
//! **Les droits accordés tiennent dans une seule partition**, et c'est voulu :
//! chaque requête gardée les lit tous d'un coup, et il y en a une poignée. Le
//! journal a la sienne, triée par instant, pour se lire du plus récent au
//! plus ancien sans rien trier côté code.
//!
//! **`PROFILE` et `LECTEUR` ne sont pas la même chose.** Le premier est le
//! compte — sa création, son lien d'identité ; le second est ce que le lecteur
//! écrit de lui-même. Les confondre ferait porter au compte une donnée qu'il
//! doit pouvoir perdre sans cesser d'exister, et le nom anglais du premier
//! vient de ce qu'il est antérieur.
//!
//! Le profil porte `idp`, la clé du lien d'identité. Sans elle, l'effacement
//! ne peut pas atteindre l'autre partition — voir `erase`.
//!
//! Les jetons de rafraîchissement portent un TTL DynamoDB, qui les efface
//! d'eux-mêmes. **Ce n'est pas une garantie d'expiration** : AWS écrit qu'un
//! élément expiré peut rester lisible plusieurs jours. `redeem_refresh`
//! vérifie donc l'échéance lui-même.

use std::collections::{BTreeSet, HashMap};

use async_trait::async_trait;
use aws_sdk_dynamodb::types::{AttributeValue, Delete, Put, ReturnValue, TransactWriteItem};
use aws_sdk_dynamodb::Client;

use crate::domain::diffusion::{Appareil, Environnement};
use crate::domain::droits::{ChangementDeDroits, Droit, Registre, Sujet};
use crate::domain::nom_d_usage::{NomDUsage, Reservation};
use crate::domain::passkey::{PasskeyPurpose, StoredPasskey};
use crate::domain::ports::{
    AppareilRepository, DroitsRepository, PasskeyRepository, SyncRepository, UserRepository,
};
use crate::domain::sync::{Highlight, Position, ProfilLecteur};
use crate::domain::token::UserId;
use crate::domain::{DomainError, ExternalIdentity, LienDIdentite};
use time::OffsetDateTime;

#[derive(Clone)]
pub struct Dynamo {
    client: Client,
    table: String,
}

impl Dynamo {
    /// Un échec laisse un jeton de trop, que son TTL effacera : il ne vaut pas
    /// de refuser une session à un lecteur qui en a présenté une bonne.
    async fn retire_refresh(&self, partition: &str, digest: &str) {
        if let Err(error) = self
            .client
            .delete_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(partition, &refresh_sort_key(digest))))
            .send()
            .await
        {
            tracing::warn!(?error, "jeton de rafraîchissement non retiré");
        }
    }

    pub fn new(client: Client, table: String) -> Self {
        Self { client, table }
    }

    fn key(partition: &str, sort: &str) -> HashMap<String, AttributeValue> {
        HashMap::from([
            ("pk".to_string(), AttributeValue::S(partition.to_string())),
            ("sk".to_string(), AttributeValue::S(sort.to_string())),
        ])
    }

    fn user_key(user: &UserId) -> String {
        format!("USER#{user}")
    }

    /// La partition des appareils.
    ///
    /// **Une seule**, et c'est délibéré : une diffusion les veut tous d'un
    /// coup, sans ciblage. Répartir sur plusieurs partitions demanderait de
    /// les parcourir toutes, pour une lecture qui n'a lieu qu'à chaque
    /// parution — quelques fois par mois.
    ///
    /// La limite est connue : une partition DynamoDB tient 10 Go et 3 000
    /// unités de lecture par seconde. Un jeton pèse deux cents octets, ce qui
    /// laisse de la marge pour des millions de lecteurs — et le jour où ce
    /// n'est plus vrai, ce sera un beau problème à avoir.
    const APPAREILS: &'static str = "PUSH";
}

impl Dynamo {
    const DROITS: &'static str = "DROITS";
    const JOURNAL_DES_DROITS: &'static str = "DROITS#JOURNAL";

    /// La clé de tri d'un sujet — sa nature **et** sa valeur. La nature est
    /// dans la clé, et non seulement dans un attribut : un nom d'usage et un
    /// identifiant de même écriture resteraient deux lignes distinctes.
    fn cle_du_sujet(sujet: &Sujet) -> String {
        format!("SUJET#{}#{}", sujet.nature(), sujet.valeur())
    }

    fn sujet_de(nature: &str, valeur: &str) -> Option<Sujet> {
        match nature {
            "nom" => Some(Sujet::NomDUsage(valeur.to_owned())),
            "identifiant" => Some(Sujet::Identifiant(valeur.to_owned())),
            _ => None,
        }
    }

    fn liste_de_droits(droits: &BTreeSet<Droit>) -> AttributeValue {
        AttributeValue::L(
            droits
                .iter()
                .map(|d| AttributeValue::S(d.cle().to_owned()))
                .collect(),
        )
    }

    /// Relit une liste de clés. Une clé que cette version ne connaît pas est
    /// **écartée**, pas retenue : elle ne donne aucun droit ici, et un backend
    /// plus ancien qu'une écriture ne doit pas en inventer le sens.
    fn droits_de_la_liste(valeur: Option<&AttributeValue>) -> BTreeSet<Droit> {
        valeur
            .and_then(|v| v.as_l().ok())
            .map(|liste| {
                liste
                    .iter()
                    .filter_map(|v| v.as_s().ok())
                    .filter_map(|cle| Droit::depuis_la_cle(cle))
                    .collect()
            })
            .unwrap_or_default()
    }
}

#[async_trait]
impl DroitsRepository for Dynamo {
    async fn accordes(&self) -> Result<Registre, DomainError> {
        let mut paires = Vec::new();
        let mut depart = None;
        loop {
            let reponse = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :p")
                .expression_attribute_values(":p", AttributeValue::S(Self::DROITS.into()))
                .set_exclusive_start_key(depart)
                .send()
                .await
                .map_err(|e| {
                    tracing::error!(erreur = ?e, "lecture des droits accordés");
                    DomainError::Storage
                })?;
            for ligne in reponse.items() {
                let sujet = ligne
                    .get("nature")
                    .and_then(|n| n.as_s().ok())
                    .zip(ligne.get("valeur").and_then(|v| v.as_s().ok()))
                    .and_then(|(n, v)| Self::sujet_de(n, v));
                if let Some(sujet) = sujet {
                    paires.push((sujet, Self::droits_de_la_liste(ligne.get("droits"))));
                }
            }
            depart = reponse.last_evaluated_key().cloned();
            if depart.is_none() {
                break;
            }
        }
        Ok(Registre::depuis(paires))
    }

    async fn accorder(&self, changement: &ChangementDeDroits) -> Result<(), DomainError> {
        let quand = changement
            .quand
            .format(&time::format_description::well_known::Rfc3339)
            .map_err(|_| DomainError::Storage)?;

        // **La ligne du droit et sa ligne de journal, ensemble.** Une
        // transaction, parce qu'un droit posé sans trace serait un changement
        // que personne ne pourrait retracer — et une trace sans droit, un
        // journal qui ment.
        let ligne_du_droit = if changement.apres.is_empty() {
            TransactWriteItem::builder()
                .delete(
                    Delete::builder()
                        .table_name(&self.table)
                        .set_key(Some(Self::key(
                            Self::DROITS,
                            &Self::cle_du_sujet(&changement.sujet),
                        )))
                        .build()
                        .map_err(|_| DomainError::Storage)?,
                )
                .build()
        } else {
            let mut ligne = Self::key(Self::DROITS, &Self::cle_du_sujet(&changement.sujet));
            ligne.insert(
                "nature".into(),
                AttributeValue::S(changement.sujet.nature().into()),
            );
            ligne.insert(
                "valeur".into(),
                AttributeValue::S(changement.sujet.valeur().into()),
            );
            ligne.insert("droits".into(), Self::liste_de_droits(&changement.apres));
            ligne.insert("par".into(), AttributeValue::S(changement.par.0.clone()));
            ligne.insert("quand".into(), AttributeValue::S(quand.clone()));
            TransactWriteItem::builder()
                .put(
                    Put::builder()
                        .table_name(&self.table)
                        .set_item(Some(ligne))
                        .build()
                        .map_err(|_| DomainError::Storage)?,
                )
                .build()
        };

        // Un UUID après l'instant : deux changements dans la même seconde ne
        // s'écrasent pas, et l'ordre de tri reste celui du temps.
        let mut entree = Self::key(
            Self::JOURNAL_DES_DROITS,
            &format!("{quand}#{}", uuid::Uuid::new_v4()),
        );
        entree.insert(
            "nature".into(),
            AttributeValue::S(changement.sujet.nature().into()),
        );
        entree.insert(
            "valeur".into(),
            AttributeValue::S(changement.sujet.valeur().into()),
        );
        entree.insert("avant".into(), Self::liste_de_droits(&changement.avant));
        entree.insert("apres".into(), Self::liste_de_droits(&changement.apres));
        entree.insert("par".into(), AttributeValue::S(changement.par.0.clone()));
        entree.insert("quand".into(), AttributeValue::S(quand));

        self.client
            .transact_write_items()
            .transact_items(ligne_du_droit)
            .transact_items(
                TransactWriteItem::builder()
                    .put(
                        Put::builder()
                            .table_name(&self.table)
                            .set_item(Some(entree))
                            .build()
                            .map_err(|_| DomainError::Storage)?,
                    )
                    .build(),
            )
            .send()
            .await
            .map_err(|e| {
                tracing::error!(erreur = ?e, "écriture d'un droit");
                DomainError::Storage
            })?;
        Ok(())
    }

    async fn journal(&self, limite: usize) -> Result<Vec<ChangementDeDroits>, DomainError> {
        let reponse = self
            .client
            .query()
            .table_name(&self.table)
            .key_condition_expression("pk = :p")
            .expression_attribute_values(":p", AttributeValue::S(Self::JOURNAL_DES_DROITS.into()))
            // Du plus récent au plus ancien : la clé de tri commence par
            // l'instant RFC 3339, qui se trie comme le temps.
            .scan_index_forward(false)
            .limit(i32::try_from(limite).unwrap_or(i32::MAX))
            .send()
            .await
            .map_err(|e| {
                tracing::error!(erreur = ?e, "lecture du journal des droits");
                DomainError::Storage
            })?;

        Ok(reponse
            .items()
            .iter()
            .filter_map(|ligne| {
                let texte = |cle: &str| ligne.get(cle).and_then(|v| v.as_s().ok());
                let sujet = Self::sujet_de(texte("nature")?, texte("valeur")?)?;
                let quand = time::OffsetDateTime::parse(
                    texte("quand")?,
                    &time::format_description::well_known::Rfc3339,
                )
                .ok()?;
                Some(ChangementDeDroits {
                    quand,
                    par: UserId(texte("par")?.clone()),
                    sujet,
                    avant: Self::droits_de_la_liste(ligne.get("avant")),
                    apres: Self::droits_de_la_liste(ligne.get("apres")),
                })
            })
            .collect())
    }
}

#[async_trait]
impl AppareilRepository for Dynamo {
    async fn enregistrer(&self, appareil: &Appareil) -> Result<(), DomainError> {
        // L'empreinte comme clé de tri : deux enregistrements du même appareil
        // se recouvrent. Sans ça, un lecteur qui rouvre l'app chaque jour
        // multiplierait ses jetons et recevrait la même parution autant de
        // fois qu'il en aurait accumulé.
        let mut item = Self::key(
            Self::APPAREILS,
            &format!("APPAREIL#{}", appareil.empreinte()),
        );
        item.insert("jeton".into(), AttributeValue::S(appareil.jeton.clone()));
        item.insert(
            "environnement".into(),
            AttributeValue::S(
                match appareil.environnement {
                    Environnement::Production => "production",
                    Environnement::Sandbox => "sandbox",
                }
                .into(),
            ),
        );
        // **Une échéance, et elle n'est pas un détail.**
        //
        // Un lecteur qui désinstalle l'app ne peut plus rien retirer : sans
        // date de péremption, son jeton resterait indéfiniment. Apple finit
        // par répondre `410`, mais seulement si on lui écrit — et on n'écrit
        // qu'à chaque parution. Un an après le dernier signe de vie, l'entrée
        // s'efface toute seule.
        //
        // Chaque ouverture de l'app la repousse : un appareil vivant ne
        // disparaît jamais.
        let an = OffsetDateTime::now_utc() + time::Duration::days(365);
        item.insert(
            "expire".into(),
            AttributeValue::N(an.unix_timestamp().to_string()),
        );

        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|e| {
                tracing::error!(erreur = ?e, "enregistrement d'appareil");
                DomainError::Storage
            })?;
        Ok(())
    }

    async fn oublier(&self, empreinte: &str) -> Result<(), DomainError> {
        self.client
            .delete_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(
                Self::APPAREILS,
                &format!("APPAREIL#{empreinte}"),
            )))
            .send()
            .await
            .map_err(|e| {
                tracing::error!(erreur = ?e, "retrait d'appareil");
                DomainError::Storage
            })?;
        Ok(())
    }

    async fn tous(&self) -> Result<Vec<Appareil>, DomainError> {
        // Paginé, et pas seulement par prudence : DynamoDB rend au plus un
        // mégaoctet par page, quel que soit ce qu'on demande. Sans la boucle,
        // la diffusion s'arrêterait silencieusement aux premiers milliers
        // d'appareils — et personne ne le verrait, puisque les autres
        // recevraient simplement rien.
        let mut appareils = Vec::new();
        let mut depuis = None;

        loop {
            let page = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :p")
                .expression_attribute_values(":p", AttributeValue::S(Self::APPAREILS.into()))
                .set_exclusive_start_key(depuis.clone())
                .send()
                .await
                .map_err(|e| {
                    tracing::error!(erreur = ?e, "lecture des appareils");
                    DomainError::Storage
                })?;

            for item in page.items() {
                let Some(jeton) = string(item, "jeton") else {
                    continue;
                };
                let environnement = match string(item, "environnement").as_deref() {
                    Some("sandbox") => Environnement::Sandbox,
                    _ => Environnement::Production,
                };
                appareils.push(Appareil {
                    jeton,
                    environnement,
                });
            }

            depuis = page.last_evaluated_key().cloned();
            if depuis.is_none() {
                break;
            }
        }
        Ok(appareils)
    }
}

/// Les passkeys et leurs défis.
///
/// ## Où vit chaque ligne
///
/// - **une passkey** : `USER#<id>` / `PASSKEY#<identifiant>` — dans la partition
///   du compte, qu'`erase` supprime en entier ;
/// - **son unicité** : `PASSKEY_ID#<identifiant>` / `PASSKEY`, qui nomme le
///   compte. Écrite dans **la même transaction** que la passkey, sous condition
///   d'absence : deux comptes ne peuvent pas tenir le même identifiant, même
///   écrits au même instant. C'est aussi elle qu'on lit à la connexion, en
///   lecture forte — l'index `by-digest`, d'abord employé, ne lit qu'en
///   éventuel, et ne garantissait rien à l'écriture (relecture de #617) ;
/// - **un défi** : `PASSKEY_CHALLENGE#<défi>` / `CHALLENGE`, avec un `ttl` —
///   relu **et** supprimé d'un seul geste.
///
/// Un compte effacé laisse sa ligne d'unicité : elle ne désigne plus rien, et
/// la connexion relit la passkey dans la partition du compte, qui n'existe
/// plus. Aucune table ni aucun index à créer.
fn passkey_sort(id: &str) -> String {
    format!("PASSKEY#{id}")
}

fn passkey_unique(id: &str) -> HashMap<String, AttributeValue> {
    Dynamo::key(&format!("PASSKEY_ID#{id}"), "PASSKEY")
}

fn challenge_key(challenge: &str) -> HashMap<String, AttributeValue> {
    Dynamo::key(&format!("PASSKEY_CHALLENGE#{challenge}"), "CHALLENGE")
}

fn stored_passkey(item: &HashMap<String, AttributeValue>) -> Option<StoredPasskey> {
    Some(StoredPasskey {
        id: string(item, "passkey")?,
        cose_key: string(item, "cose")?,
        counter: u32::try_from(number(item, "counter")?).ok()?,
        name: string(item, "name").unwrap_or_default(),
        created_at: number(item, "created_at")?,
        last_used_at: number(item, "last_used_at"),
    })
}

/// Une condition refusée est un refus de passkey (`401`) ; toute autre panne
/// rend les passkeys indisponibles (`503`) — jamais un refus.
fn refused_or_storage(refused: bool, what: &str) -> DomainError {
    if refused {
        DomainError::PasskeyRefused
    } else {
        tracing::error!(what, "stockage des passkeys indisponible");
        DomainError::PasskeysUnavailable
    }
}

/// Une transaction annulée l'est-elle **seulement** par ses conditions ?
///
/// `TransactionCanceledException` couvre aussi la contention et l'étranglement :
/// les lire comme un refus rendrait `401` à une panne passagère. On ne garde
/// le refus que si chaque raison est une condition refusée — ou rien.
fn only_conditions_failed(
    error: &aws_sdk_dynamodb::operation::transact_write_items::TransactWriteItemsError,
) -> bool {
    use aws_sdk_dynamodb::operation::transact_write_items::TransactWriteItemsError;
    let TransactWriteItemsError::TransactionCanceledException(cancelled) = error else {
        return false;
    };
    let reasons = cancelled.cancellation_reasons();
    reasons
        .iter()
        .any(|r| r.code() == Some("ConditionalCheckFailed"))
        && reasons.iter().all(|r| {
            matches!(
                r.code(),
                None | Some("None") | Some("ConditionalCheckFailed")
            )
        })
}

#[async_trait]
impl PasskeyRepository for Dynamo {
    async fn store_challenge(
        &self,
        challenge: &str,
        purpose: PasskeyPurpose,
        user: Option<&UserId>,
        expires_at: i64,
    ) -> Result<(), DomainError> {
        let mut item = challenge_key(challenge);
        item.insert("purpose".into(), AttributeValue::S(purpose.as_str().into()));
        if let Some(user) = user {
            item.insert("user".into(), AttributeValue::S(user.0.clone()));
        }
        item.insert("ttl".into(), AttributeValue::N(expires_at.to_string()));
        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(())
    }

    async fn consume_challenge(
        &self,
        challenge: &str,
    ) -> Result<(PasskeyPurpose, Option<UserId>, i64), DomainError> {
        // **Un seul geste**, et c'est la règle : supprimer en rendant l'ancienne
        // ligne. Deux tentatives simultanées ne peuvent pas lire le même défi —
        // la seconde trouve la ligne partie, et la condition la refuse.
        let removed = self
            .client
            .delete_item()
            .table_name(&self.table)
            .set_key(Some(challenge_key(challenge)))
            .condition_expression("attribute_exists(pk)")
            .return_values(ReturnValue::AllOld)
            .send()
            .await
            .map_err(|error| {
                let refused = error
                    .into_service_error()
                    .is_conditional_check_failed_exception();
                refused_or_storage(refused, "défi")
            })?;
        let item = removed.attributes().ok_or(DomainError::PasskeyRefused)?;
        let purpose = string(item, "purpose")
            .and_then(|p| PasskeyPurpose::parse(&p))
            .ok_or(DomainError::PasskeyRefused)?;
        let expires_at = number(item, "ttl").ok_or(DomainError::PasskeyRefused)?;
        Ok((purpose, string(item, "user").map(UserId), expires_at))
    }

    async fn store_passkey(
        &self,
        user: &UserId,
        passkey: &StoredPasskey,
    ) -> Result<(), DomainError> {
        let mut item = Self::key(&Self::user_key(user), &passkey_sort(&passkey.id));
        item.insert("user".into(), AttributeValue::S(user.0.clone()));
        item.insert("passkey".into(), AttributeValue::S(passkey.id.clone()));
        item.insert("cose".into(), AttributeValue::S(passkey.cose_key.clone()));
        item.insert(
            "counter".into(),
            AttributeValue::N(passkey.counter.to_string()),
        );
        item.insert("name".into(), AttributeValue::S(passkey.name.clone()));
        item.insert(
            "created_at".into(),
            AttributeValue::N(passkey.created_at.to_string()),
        );
        let mut unique = passkey_unique(&passkey.id);
        unique.insert("user".into(), AttributeValue::S(user.0.clone()));

        let put =
            |item: HashMap<String, AttributeValue>| -> Result<TransactWriteItem, DomainError> {
                Ok(TransactWriteItem::builder()
                    .put(
                        Put::builder()
                            .table_name(&self.table)
                            .set_item(Some(item))
                            .condition_expression("attribute_not_exists(pk)")
                            .build()
                            .map_err(|_| DomainError::Storage)?,
                    )
                    .build())
            };
        self.client
            .transact_write_items()
            .transact_items(put(item)?)
            .transact_items(put(unique)?)
            .send()
            .await
            .map_err(|error| {
                let refused = only_conditions_failed(&error.into_service_error());
                refused_or_storage(refused, "passkey")
            })?;
        Ok(())
    }

    async fn find_passkey(&self, id: &str) -> Result<Option<(UserId, StoredPasskey)>, DomainError> {
        let owner = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(passkey_unique(id)))
            .consistent_read(true)
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        let Some(user) = owner.item().and_then(|item| string(item, "user")) else {
            return Ok(None);
        };
        let user = UserId(user);
        // La passkey se relit dans la partition du compte, qui fait foi : un
        // compte effacé n'a plus de passkey, même si sa ligne d'unicité reste.
        let item = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&Self::user_key(&user), &passkey_sort(id))))
            .consistent_read(true)
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(item
            .item()
            .and_then(stored_passkey)
            .map(|passkey| (user, passkey)))
    }

    async fn touch_passkey(
        &self,
        user: &UserId,
        id: &str,
        counter: u32,
        used_at: i64,
    ) -> Result<(), DomainError> {
        // **Le compteur n'avance que vers l'avant**, et c'est la condition qui
        // le tient, pas la lecture d'avant : deux connexions simultanées ne
        // peuvent pas toutes deux poser la même valeur, et une écriture tardive
        // ne peut pas le faire reculer. Le 0 des passkeys synchronisées passe.
        self.client
            .update_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&Self::user_key(user), &passkey_sort(id))))
            .update_expression("SET #counter = :counter, last_used_at = :used")
            .condition_expression(
                "attribute_exists(pk) AND (#counter < :counter OR (#counter = :zero AND :counter = :zero))",
            )
            .expression_attribute_names("#counter", "counter")
            .expression_attribute_values(":counter", AttributeValue::N(counter.to_string()))
            .expression_attribute_values(":zero", AttributeValue::N("0".into()))
            .expression_attribute_values(":used", AttributeValue::N(used_at.to_string()))
            .send()
            .await
            .map_err(|error| {
                let refused = error
                    .into_service_error()
                    .is_conditional_check_failed_exception();
                refused_or_storage(refused, "compteur")
            })?;
        Ok(())
    }

    async fn passkeys(&self, user: &UserId) -> Result<Vec<StoredPasskey>, DomainError> {
        let mut found = Vec::new();
        let mut depuis = None;
        loop {
            let page = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :pk AND begins_with(sk, :prefix)")
                .expression_attribute_values(":pk", AttributeValue::S(Self::user_key(user)))
                .expression_attribute_values(":prefix", AttributeValue::S("PASSKEY#".into()))
                .set_exclusive_start_key(depuis)
                .send()
                .await
                .map_err(|_| DomainError::Storage)?;
            found.extend(page.items().iter().filter_map(stored_passkey));
            depuis = page.last_evaluated_key().cloned();
            if depuis.is_none() {
                break;
            }
        }
        found.sort_by_key(|p| p.created_at);
        Ok(found)
    }

    async fn remove_passkey(&self, user: &UserId, id: &str) -> Result<(), DomainError> {
        // La passkey et sa ligne d'unicité partent ensemble. L'unicité ne
        // s'efface que si elle nomme bien ce compte : un lecteur ne libère pas
        // l'identifiant d'un autre en devinant sa valeur.
        let delete = |key: HashMap<String, AttributeValue>,
                      guard: bool|
         -> Result<TransactWriteItem, DomainError> {
            let mut builder = Delete::builder().table_name(&self.table).set_key(Some(key));
            if guard {
                builder = builder
                    .condition_expression("attribute_not_exists(pk) OR #user = :user")
                    .expression_attribute_names("#user", "user")
                    .expression_attribute_values(":user", AttributeValue::S(user.0.clone()));
            }
            Ok(TransactWriteItem::builder()
                .delete(builder.build().map_err(|_| DomainError::Storage)?)
                .build())
        };
        self.client
            .transact_write_items()
            .transact_items(delete(
                Self::key(&Self::user_key(user), &passkey_sort(id)),
                false,
            )?)
            .transact_items(delete(passkey_unique(id), true)?)
            .send()
            .await
            .map_err(|error| {
                let refused = only_conditions_failed(&error.into_service_error());
                refused_or_storage(refused, "retrait de passkey")
            })?;
        Ok(())
    }
}

fn refresh_sort_key(digest: &str) -> String {
    format!("RT#{digest}")
}

/// Chaque refus déconnecte un lecteur : sans trace, on ne sait ni combien ni
/// pourquoi (#1062).
fn refused_refresh(reason: &str) -> DomainError {
    tracing::warn!(reason, "renouvellement de session refusé");
    DomainError::SessionInvalid
}

/// Une panne de stockage n'est pas un refus : `SessionInvalid` ferait jeter à
/// l'app une session encore bonne.
fn refresh_storage_failure(error: impl std::fmt::Debug) -> DomainError {
    tracing::error!(?error, "jeton de rafraîchissement illisible");
    DomainError::Storage
}

fn string(item: &HashMap<String, AttributeValue>, name: &str) -> Option<String> {
    item.get(name)?.as_s().ok().cloned()
}

/// L'horloge du système, en secondes epoch.
///
/// L'infrastructure a le droit de la lire — c'est le domaine qui ne l'a pas,
/// pour rester éprouvable sans horloge. Ici on compare une échéance écrite par
/// nous à l'instant présent : il n'y a rien à injecter.
fn maintenant() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|ecoule| ecoule.as_secs() as i64)
        .unwrap_or(0)
}

fn number(item: &HashMap<String, AttributeValue>, name: &str) -> Option<i64> {
    item.get(name)?.as_n().ok()?.parse().ok()
}

#[async_trait]
impl UserRepository for Dynamo {
    async fn find_by_identity(
        &self,
        identity: &ExternalIdentity,
    ) -> Result<Option<UserId>, DomainError> {
        let response = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&identity.key(), "LINK")))
            .send()
            .await
            .map_err(|error| {
                tracing::error!(?error, "lecture de l'identité");
                DomainError::Storage
            })?;

        Ok(response
            .item()
            .and_then(|item| string(item, "user"))
            .map(UserId))
    }

    async fn create(&self, identity: &ExternalIdentity) -> Result<UserId, DomainError> {
        let user = UserId::new();

        let mut link = Self::key(&identity.key(), "LINK");
        link.insert("user".into(), AttributeValue::S(user.0.clone()));

        let mut profile = Self::key(&Self::user_key(&user), "PROFILE");
        profile.insert(
            "provider".into(),
            AttributeValue::S(identity.provider.as_str().to_string()),
        );
        // La clé du lien, recopiée sur le profil.
        //
        // C'est ce qui rend l'effacement complet possible : le lien vit dans
        // **une autre partition** (`IDP#…`), et rien dans `USER#<id>` n'y menait.
        // `erase` ne pouvait donc pas le trouver, et l'identité externe
        // survivait au compte — une reconnexion retrouvait un compte censé
        // effacé.
        profile.insert("idp".into(), AttributeValue::S(identity.key()));
        if let Some(email) = &identity.email {
            profile.insert("email".into(), AttributeValue::S(email.clone()));
        }

        // Les deux écritures dans **une transaction**.
        //
        // Elles étaient séparées : une panne entre les deux laissait un lien
        // sans profil, et l'identité pointait alors un compte qui n'existait
        // pas. La transaction est tout ou rien.
        //
        // `attribute_not_exists(pk)` sur le lien garde l'idempotence : deux
        // connexions simultanées depuis deux appareils ne créent pas deux
        // comptes pour la même identité. La seconde échoue, et c'est traité
        // ci-dessous plutôt que rendu au visiteur.
        let resultat = self
            .client
            .transact_write_items()
            .transact_items(
                TransactWriteItem::builder()
                    .put(
                        Put::builder()
                            .table_name(&self.table)
                            .set_item(Some(link))
                            .condition_expression("attribute_not_exists(pk)")
                            .build()
                            .map_err(|_| DomainError::Storage)?,
                    )
                    .build(),
            )
            .transact_items(
                TransactWriteItem::builder()
                    .put(
                        Put::builder()
                            .table_name(&self.table)
                            .set_item(Some(profile))
                            .build()
                            .map_err(|_| DomainError::Storage)?,
                    )
                    .build(),
            )
            .send()
            .await;

        if let Err(error) = resultat {
            // La course perdue n'est pas une erreur : l'autre connexion vient
            // de créer le compte, et c'est celui-là qu'il faut rendre. Renvoyer
            // un 500 à la seconde ferait échouer une connexion parfaitement
            // valide, sur un appareil que rien ne distingue du premier.
            tracing::warn!(?error, "création concurrente, on relit le lien");
            if let Some(existant) = self.find_by_identity(identity).await? {
                return Ok(existant);
            }
            return Err(DomainError::Storage);
        }

        // Le miroir de l'identité d'origine, dans la partition du lecteur.
        //
        // Pour qu'un compte neuf n'ait pas **deux formes** selon qu'il a lié une
        // identité ou non : sans ceci, `erase` lirait l'identité d'origine dans
        // l'attribut `idp` du profil et les suivantes dans les miroirs, et deux
        // chemins distincts porteraient la même information.
        //
        // Son échec ne fait pas échouer la connexion : `idp` porte encore cette
        // identité-là, et l'effacement la retrouvera par là. C'est la seule des
        // deux sources qui peut manquer sans conséquence.
        let mut miroir = Self::key(
            &Self::user_key(&user),
            &format!("IDENTITY#{}", identity.key()),
        );
        miroir.insert("idp".into(), AttributeValue::S(identity.key()));
        miroir.insert(
            "provider".into(),
            AttributeValue::S(identity.provider.as_str().to_string()),
        );
        if let Err(error) = self
            .client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(miroir))
            .send()
            .await
        {
            tracing::warn!(?error, "miroir d'identité non posé — `idp` reste la source");
        }

        Ok(user)
    }

    async fn link_identity(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<LienDIdentite, DomainError> {
        let cle = identity.key();
        let mut lien = Self::key(&cle, "LINK");
        lien.insert("user".into(), AttributeValue::S(user.0.clone()));

        // **Conditionnée, et c'est ce qui rend la liaison atomique.**
        //
        // Lire le lien puis l'écrire laisserait une fenêtre où deux appareils
        // le posent tous les deux : le second écraserait le premier sans
        // erreur, et un lecteur verrait l'identité d'un autre rattachée à son
        // compte. Ici, une seule écriture voit la ligne absente.
        let pose = self
            .client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(lien))
            .condition_expression("attribute_not_exists(pk)")
            .send()
            .await;

        match pose {
            Ok(_) => {}
            Err(_) => {
                // La condition a échoué — ou le stockage est en panne. On
                // tranche en lisant : c'est la lecture qui dit **à qui** le
                // lien appartient, et donc si l'appel est idempotent ou un vol.
                let deja = self
                    .client
                    .get_item()
                    .table_name(&self.table)
                    .set_key(Some(Self::key(&cle, "LINK")))
                    .send()
                    .await
                    .map_err(|error| {
                        tracing::error!(?error, "lecture du lien d'identité");
                        DomainError::Storage
                    })?;

                let proprietaire = deja.item().and_then(|item| string(item, "user"));
                return match proprietaire {
                    Some(autre) if autre == user.0 => Ok(LienDIdentite::DejaAuMien),
                    Some(_) => Err(DomainError::IdentiteDejaLiee),
                    // La condition a échoué et le lien n'est pas là : ce n'était
                    // pas la condition. Ne pas conclure « libre » — ce serait
                    // rendre un succès sur une écriture qui n'a pas eu lieu.
                    None => {
                        tracing::error!(%cle, "écriture du lien refusée sans lien existant");
                        Err(DomainError::Storage)
                    }
                };
            }
        }

        // Le miroir, **dans la partition du lecteur**.
        //
        // C'est lui qui rend l'effacement complet : `erase` balaie déjà cette
        // partition, et y voit donc tous les liens sans qu'on ait à les tenir
        // ailleurs. L'attribut `idp` du profil n'en portait qu'un, et ne
        // pouvait pas en porter deux.
        //
        // Posé **après** le lien : si cette écriture échoue, le lien existe
        // sans son miroir, et l'effacement le manquera — c'est le même défaut
        // qu'avant, et il est tracé. L'ordre inverse serait pire : un miroir
        // sans lien ferait supprimer, à l'effacement, un lien qui appartient
        // peut-être à quelqu'un d'autre.
        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some({
                let mut miroir = Self::key(&Self::user_key(user), &format!("IDENTITY#{cle}"));
                miroir.insert("idp".into(), AttributeValue::S(cle.clone()));
                miroir.insert(
                    "provider".into(),
                    AttributeValue::S(identity.provider.as_str().to_string()),
                );
                miroir
            }))
            .send()
            .await
            .map_err(|error| {
                tracing::error!(?error, %cle, "miroir du lien non posé — l'effacement le manquera");
                DomainError::Storage
            })?;

        Ok(LienDIdentite::Neuf)
    }

    async fn reposer_la_ligne_de_compte(
        &self,
        user: &UserId,
        identity: &ExternalIdentity,
    ) -> Result<(), DomainError> {
        let mut ligne = Self::key(&Self::user_key(user), "PROFILE");
        ligne.insert(
            "created_at".into(),
            AttributeValue::N(OffsetDateTime::now_utc().unix_timestamp().to_string()),
        );
        ligne.insert("idp".into(), AttributeValue::S(identity.key()));
        if let Some(email) = &identity.email {
            ligne.insert("email".into(), AttributeValue::S(email.clone()));
        }

        // **Conditionnée, donc sans effet si la ligne est déjà là.**
        //
        // Ce chemin est traversé à chaque connexion. Une écriture
        // inconditionnelle remplacerait la date d'inscription à chaque
        // ouverture de session — et un compte de novembre paraîtrait né
        // aujourd'hui.
        //
        // L'échec de la condition est donc le cas **normal**, pas une erreur :
        // il dit « elle y était », ce qui est ce qu'on voulait.
        let _ = self
            .client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(ligne))
            .condition_expression("attribute_not_exists(pk)")
            .send()
            .await;

        // ── Le miroir d'identité, du même âge et du même oubli ──────────────
        //
        // `identities` lit les lignes `IDENTITY#…` de la partition ; c'est ce
        // que montre l'écran « Comptes liés ». `create` l'écrit depuis qu'il
        // existe — mais **hors de la transaction**, et son commentaire le dit :
        // « son échec ne fait pas échouer la connexion ».
        //
        // Mesuré le 9 décembre 2026 sur le compte de l'auteur : **zéro
        // miroir**, alors qu'il est connecté par Apple depuis des semaines.
        // L'écran affichait donc « Lier » devant le fournisseur par lequel il
        // venait d'ouvrir sa session.
        //
        // > ==Une écriture dont l'échec est toléré est une écriture qui
        // > manquera un jour.== Le commentaire avait raison sur les
        // > conséquences — l'effacement retrouve l'identité par `idp` — et
        // > tort sur ce qu'on verrait : un compte sans miroir n'a pas l'air
        // > cassé, il a l'air vierge.
        //
        // Reposé ici pour la même raison et au même moment que la ligne de
        // compte : la connexion est le seul endroit qui sait **par quelle
        // identité** on arrive.
        let mut miroir = Self::key(
            &Self::user_key(user),
            &format!("IDENTITY#{}", identity.key()),
        );
        miroir.insert("idp".into(), AttributeValue::S(identity.key()));
        miroir.insert(
            "provider".into(),
            AttributeValue::S(identity.provider.as_str().to_string()),
        );
        let _ = self
            .client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(miroir))
            .condition_expression("attribute_not_exists(pk)")
            .send()
            .await;

        Ok(())
    }

    async fn reserver_le_nom(
        &self,
        user: &UserId,
        nom: &NomDUsage,
        ancien: Option<&str>,
    ) -> Result<Reservation, DomainError> {
        let cle = format!("NAME#{}", nom.cle());

        // **Conditionnée, et c'est toute la réservation.**
        //
        // Lire puis écrire laisserait deux comptes obtenir le même nom au même
        // instant : le second écraserait le premier sans erreur, et deux
        // personnes porteraient un nom que le système croit unique. C'est la
        // course que `link_identity` ferme de la même façon.
        let mut ligne = Self::key(&cle, "OWNER");
        ligne.insert("user".into(), AttributeValue::S(user.0.clone()));
        ligne.insert(
            "affiche".into(),
            AttributeValue::S(nom.affiche().to_owned()),
        );

        let pose = self
            .client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(ligne))
            .condition_expression("attribute_not_exists(pk)")
            .send()
            .await;

        if pose.is_err() {
            // La condition a échoué — ou le stockage est en panne. C'est la
            // lecture qui tranche, parce qu'elle seule dit **à qui** le nom
            // appartient.
            let deja = self
                .client
                .get_item()
                .table_name(&self.table)
                .set_key(Some(Self::key(&cle, "OWNER")))
                .send()
                .await
                .map_err(|error| {
                    tracing::error!(?error, "lecture du nom réservé");
                    DomainError::Storage
                })?;

            return match deja.item().and_then(|i| string(i, "user")) {
                Some(autre) if autre == user.0 => {
                    // Déjà le nôtre. On réécrit tout de même l'affichage : le
                    // lecteur peut avoir changé la casse, qui ne change pas la
                    // clé mais change ce qu'on montre.
                    let mut maj = Self::key(&cle, "OWNER");
                    maj.insert("user".into(), AttributeValue::S(user.0.clone()));
                    maj.insert(
                        "affiche".into(),
                        AttributeValue::S(nom.affiche().to_owned()),
                    );
                    let _ = self
                        .client
                        .put_item()
                        .table_name(&self.table)
                        .set_item(Some(maj))
                        .send()
                        .await;
                    Ok(Reservation::DejaAMoi)
                }
                Some(_) => Err(DomainError::NomDejaPris),
                // La condition a échoué et rien n'est là : ce n'était pas la
                // condition. Ne pas conclure « libre » — ce serait rendre un
                // succès sur une écriture qui n'a pas eu lieu.
                None => {
                    tracing::error!(%cle, "réservation refusée sans nom existant");
                    Err(DomainError::Storage)
                }
            };
        }

        // ── L'ancien nom se libère ───────────────────────────────────────────
        //
        // **Après** la prise du neuf, jamais avant : libérer d'abord puis
        // échouer à prendre laisserait le compte sans nom du tout, et son
        // ancien nom à la merci du premier venu.
        //
        // La suppression est conditionnée au propriétaire : sans cette
        // condition, un ancien nom déjà repris par quelqu'un d'autre — cas
        // impossible aujourd'hui, mais c'est le genre d'impossible qui change —
        // serait retiré à son nouveau porteur.
        if let Some(ancien) = ancien.filter(|a| !nom.meme_nom(a)) {
            if let Ok(ancien) = NomDUsage::lire(ancien) {
                let _ = self
                    .client
                    .delete_item()
                    .table_name(&self.table)
                    .set_key(Some(Self::key(&format!("NAME#{}", ancien.cle()), "OWNER")))
                    .condition_expression("#u = :u")
                    .expression_attribute_names("#u", "user")
                    .expression_attribute_values(":u", AttributeValue::S(user.0.clone()))
                    .send()
                    .await;
            }
        }

        Ok(Reservation::Prise)
    }

    async fn qui_porte_le_nom(&self, cle: &str) -> Result<Option<UserId>, DomainError> {
        let reponse = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&format!("NAME#{cle}"), "OWNER")))
            .send()
            .await
            .map_err(|error| {
                tracing::error!(?error, "lecture d'un nom d'usage");
                DomainError::Storage
            })?;

        Ok(reponse.item().and_then(|i| string(i, "user")).map(UserId))
    }

    async fn identities(&self, user: &UserId) -> Result<Vec<String>, DomainError> {
        let partition = Self::user_key(user);
        let mut cles = Vec::new();
        let mut depuis = None;

        // Paginé, comme l'effacement et les surlignages : au-delà d'un
        // mégaoctet DynamoDB s'arrête et le dit par une clé de reprise. Sans la
        // suivre, un compte aux nombreuses annotations rendrait une liste
        // tronquée — et l'effacement laisserait les liens de la seconde page.
        loop {
            let page = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :pk AND begins_with(sk, :prefixe)")
                .expression_attribute_values(":pk", AttributeValue::S(partition.clone()))
                .expression_attribute_values(":prefixe", AttributeValue::S("IDENTITY#".into()))
                .set_exclusive_start_key(depuis)
                .send()
                .await
                .map_err(|error| {
                    tracing::error!(?error, "lecture des identités");
                    DomainError::Storage
                })?;

            cles.extend(page.items().iter().filter_map(|item| string(item, "idp")));

            depuis = page.last_evaluated_key().cloned();
            if depuis.is_none() {
                break;
            }
        }

        Ok(cles)
    }

    async fn store_refresh(
        &self,
        user: &UserId,
        digest: &str,
        replaces: Option<&str>,
        expires_at: i64,
    ) -> Result<(), DomainError> {
        let mut item = Self::key(&Self::user_key(user), &refresh_sort_key(digest));
        if let Some(replaces) = replaces {
            item.insert("replaces".into(), AttributeValue::S(replaces.to_string()));
        }
        item.insert("user".into(), AttributeValue::S(user.0.clone()));
        item.insert("digest".into(), AttributeValue::S(digest.to_string()));
        // Attribut de TTL : DynamoDB efface la ligne tout seul à échéance.
        item.insert("ttl".into(), AttributeValue::N(expires_at.to_string()));

        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(())
    }

    async fn redeem_refresh(&self, digest: &str) -> Result<UserId, DomainError> {
        let indexed = self
            .client
            .query()
            .table_name(&self.table)
            .index_name("by-digest")
            .key_condition_expression("digest = :digest")
            .expression_attribute_values(":digest", AttributeValue::S(digest.to_string()))
            .limit(1)
            .send()
            .await
            .map_err(refresh_storage_failure)?;
        let user = indexed
            .items()
            .first()
            .and_then(|item| string(item, "user"))
            .ok_or_else(|| refused_refresh("inconnu"))?;
        let partition = format!("USER#{user}");

        // L'index secondaire suit la table avec un léger retard : il peut
        // encore montrer un jeton retiré, ou celui d'un compte effacé. La
        // table, relue de façon cohérente, fait foi.
        let item = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&partition, &refresh_sort_key(digest))))
            .consistent_read(true)
            .send()
            .await
            .map_err(refresh_storage_failure)?
            .item
            .ok_or_else(|| refused_refresh("retiré"))?;

        // L'expiration est vérifiée **ici**, et pas seulement par le TTL : AWS
        // écrit qu'un élément expiré peut rester lisible plusieurs jours.
        // C'est un ménage, pas une garantie, et cette durée décide de combien
        // de temps une session volée survit.
        if number(&item, "ttl").is_some_and(|expires_at| expires_at <= maintenant()) {
            self.retire_refresh(&partition, digest).await;
            return Err(refused_refresh("expiré"));
        }

        if let Some(replaced) = string(&item, "replaces") {
            self.retire_refresh(&partition, &replaced).await;
        }

        Ok(UserId(user))
    }

    /// Efface **tout** ce qui rattache des données à ce lecteur.
    ///
    /// ## Deux défauts corrigés, et le second était le grave
    ///
    /// La requête ne **paginait pas**. DynamoDB rend au plus un mégaoctet par
    /// appel et signale la suite par une clé de reprise ; sans la suivre, un
    /// compte chargé gardait silencieusement tout ce qui dépassait. Un
    /// effacement partiel qui se déclare réussi est pire qu'un échec.
    ///
    /// Et le **lien d'identité** vit dans une autre partition, `IDP#<fourn>#…`.
    /// Une requête sur `pk = USER#<id>` ne pouvait pas l'atteindre : il
    /// survivait au compte, et une reconnexion par le même fournisseur
    /// retrouvait un identifiant censé effacé. Ce n'était donc pas un
    /// effacement au sens de l'article 17 du RGPD.
    ///
    /// ## L'ordre compte
    ///
    /// Le lien part **en premier**. Si l'effacement s'interrompt ensuite, il
    /// reste des miettes sans identité — désagréable mais anonyme. L'ordre
    /// inverse laisserait une identité vivante pointant un compte vidé, ce qui
    /// est exactement ce qu'on veut éviter.
    async fn exists(&self, user: &UserId) -> Result<bool, DomainError> {
        // **Une lecture cohérente**, et ce n'est pas un détail. En lecture
        // éventuelle, la suppression du profil peut ne pas être visible tout de
        // suite : `DELETE /me` répondrait `204` et la requête d'après passerait
        // quand même, ce qui est précisément le trou qu'on ferme.
        let profil = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&Self::user_key(user), "PROFILE")))
            .consistent_read(true)
            .send()
            .await
            .map_err(|error| {
                tracing::error!(?error, "lecture du profil");
                DomainError::Storage
            })?;
        Ok(profil.item().is_some())
    }

    async fn erase(&self, user: &UserId) -> Result<(), DomainError> {
        let partition = Self::user_key(user);

        // Le profil porte la clé du lien depuis `create`.
        let profil = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&partition, "PROFILE")))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;

        // **Toutes** les identités, et non la seule que le profil recopiait.
        //
        // Depuis que `link_identity` existe, un compte peut en porter plusieurs
        // — Apple, Google, GitHub. L'attribut `idp` du profil n'en porte qu'une,
        // et n'en portera jamais deux : supprimer celle-là seule laisserait les
        // autres rattachées à un compte vidé, et une reconnexion par Google
        // retrouverait un compte censé effacé.
        //
        // C'est exactement le défaut que `idp` avait corrigé pour un lien
        // unique. Le réintroduire en ajoutant la liaison aurait été silencieux :
        // l'effacement répond `204` dans les deux cas.
        //
        // Les deux sources sont réunies : les miroirs `IDENTITY#…` pour les
        // comptes récents, l'attribut `idp` pour ceux d'avant. Un compte créé
        // avant `link_identity` n'a pas de miroir, et c'est le seul endroit
        // d'où son lien se lit encore.
        let mut liens: BTreeSet<String> = self.identities(user).await?.into_iter().collect();
        if let Some(ancien) = profil.item().and_then(|item| string(item, "idp")) {
            liens.insert(ancien);
        }

        if liens.is_empty() {
            // Ni miroir ni `idp` : le compte sera vidé, son identité externe
            // restera, et personne ne le verra autrement que dans ce journal.
            tracing::error!(
                user = %user.0,
                "aucune identité connue — le lien IDP survivra à l'effacement"
            );
        }

        for lien in &liens {
            self.client
                .delete_item()
                .table_name(&self.table)
                .set_key(Some(Self::key(lien, "LINK")))
                .send()
                .await
                .map_err(|error| {
                    tracing::error!(?error, %lien, "effacement du lien d'identité");
                    DomainError::Storage
                })?;
        }

        // Les lignes d'unicité des passkeys vivent hors de la partition : elles
        // nomment le compte, et doivent partir avec lui (article 17). On les
        // liste **avant** d'effacer la partition, qui seule dit lesquelles.
        // Chacune ne part que si elle nomme bien ce compte.
        for passkey in PasskeyRepository::passkeys(self, user).await? {
            self.client
                .delete_item()
                .table_name(&self.table)
                .set_key(Some(passkey_unique(&passkey.id)))
                .condition_expression("attribute_not_exists(pk) OR #user = :user")
                .expression_attribute_names("#user", "user")
                .expression_attribute_values(":user", AttributeValue::S(user.0.clone()))
                .send()
                .await
                .map_err(|error| {
                    tracing::error!(?error, "effacement de l'unicité d'une passkey");
                    DomainError::Storage
                })?;
        }

        // Puis la partition du lecteur, page par page.
        let mut depuis = None;
        loop {
            let page = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :pk")
                .expression_attribute_values(":pk", AttributeValue::S(partition.clone()))
                .set_exclusive_start_key(depuis)
                .send()
                .await
                .map_err(|_| DomainError::Storage)?;

            for item in page.items() {
                let Some(sort) = string(item, "sk") else {
                    continue;
                };
                self.client
                    .delete_item()
                    .table_name(&self.table)
                    .set_key(Some(Self::key(&partition, &sort)))
                    .send()
                    .await
                    .map_err(|_| DomainError::Storage)?;
            }

            depuis = page.last_evaluated_key().cloned();
            if depuis.is_none() {
                break;
            }
        }

        Ok(())
    }
}

#[async_trait]
impl SyncRepository for Dynamo {
    async fn highlights(
        &self,
        user: &UserId,
        since: Option<i64>,
    ) -> Result<Vec<Highlight>, DomainError> {
        // Paginé, comme l'effacement et pour la même raison : au-delà d'un
        // mégaoctet, DynamoDB s'arrête et le dit par une clé de reprise. Sans
        // la suivre, un lecteur assidu cesserait de recevoir ses plus anciens
        // surlignages sans qu'aucune erreur ne le signale — ses appareils
        // divergeraient en silence.
        let mut highlights = Vec::new();
        let mut depuis = None;

        loop {
            let page = self
                .client
                .query()
                .table_name(&self.table)
                .key_condition_expression("pk = :pk AND begins_with(sk, :prefix)")
                .expression_attribute_values(":pk", AttributeValue::S(Self::user_key(user)))
                .expression_attribute_values(":prefix", AttributeValue::S("HL#".into()))
                .set_exclusive_start_key(depuis)
                .send()
                .await
                .map_err(|_| DomainError::Storage)?;

            for item in page.items() {
                let Some(body) = string(item, "body") else {
                    continue;
                };
                let Ok(highlight) = serde_json::from_str::<Highlight>(&body) else {
                    continue;
                };
                if since.is_none_or(|cutoff| highlight.updated_at > cutoff) {
                    highlights.push(highlight);
                }
            }

            depuis = page.last_evaluated_key().cloned();
            if depuis.is_none() {
                break;
            }
        }

        Ok(highlights)
    }

    async fn position(&self, user: &UserId) -> Result<Option<Position>, DomainError> {
        let response = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&Self::user_key(user), "POS")))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;

        Ok(response
            .item()
            .and_then(|item| string(item, "body"))
            .and_then(|body| serde_json::from_str(&body).ok()))
    }

    async fn upsert_highlight(
        &self,
        user: &UserId,
        highlight: &Highlight,
    ) -> Result<(), DomainError> {
        let body = serde_json::to_string(highlight).map_err(|_| DomainError::Storage)?;

        let mut item = Self::key(&Self::user_key(user), &highlight.sort_key());
        item.insert("body".into(), AttributeValue::S(body));
        item.insert(
            "updated_at".into(),
            AttributeValue::N(highlight.updated_at.to_string()),
        );

        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(())
    }

    async fn profil(&self, user: &UserId) -> Result<Option<ProfilLecteur>, DomainError> {
        let response = self
            .client
            .get_item()
            .table_name(&self.table)
            .set_key(Some(Self::key(&Self::user_key(user), "LECTEUR")))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;

        Ok(response
            .item()
            .and_then(|item| string(item, "body"))
            .and_then(|body| serde_json::from_str(&body).ok()))
    }

    async fn set_profil(&self, user: &UserId, profil: &ProfilLecteur) -> Result<(), DomainError> {
        let body = serde_json::to_string(profil).map_err(|_| DomainError::Storage)?;

        let mut item = Self::key(&Self::user_key(user), "LECTEUR");
        item.insert("body".into(), AttributeValue::S(body));
        item.insert(
            "updated_at".into(),
            AttributeValue::N(profil.updated_at.to_string()),
        );

        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(())
    }

    async fn set_position(&self, user: &UserId, position: &Position) -> Result<(), DomainError> {
        let body = serde_json::to_string(position).map_err(|_| DomainError::Storage)?;

        let mut item = Self::key(&Self::user_key(user), "POS");
        item.insert("body".into(), AttributeValue::S(body));

        self.client
            .put_item()
            .table_name(&self.table)
            .set_item(Some(item))
            .send()
            .await
            .map_err(|_| DomainError::Storage)?;
        Ok(())
    }
}

/// Utilisé seulement par les tests d'infrastructure — laissé pour éviter un
/// avertissement sur `number`, qui servira au prochain index temporel.
#[allow(dead_code)]
fn unused(item: &HashMap<String, AttributeValue>) -> Option<i64> {
    number(item, "updated_at")
}
