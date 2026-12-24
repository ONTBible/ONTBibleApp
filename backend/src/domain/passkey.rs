//! Les passkeys — la vérification WebAuthn, au plus près de la spécification.
//!
//! ## Ce qu'est une passkey, côté serveur
//!
//! Une paire de clés créée par l'appareil du lecteur. La clé **privée** ne le
//! quitte jamais ; le serveur ne garde que la clé **publique**. Se connecter,
//! c'est signer un défi que le serveur vient d'émettre : la signature prouve
//! qu'on détient la clé privée, et le défi, à usage unique, empêche de rejouer
//! une signature ancienne.
//!
//! ## Ce que ce module vérifie, et pourquoi chaque ligne
//!
//! WebAuthn Level 3, §7.1 (création) et §7.2 (connexion), restreint à ce que
//! les passkeys emploient :
//!
//! - **le type** de la cérémonie (`webauthn.create` / `webauthn.get`) : une
//!   signature de connexion ne doit pas passer pour une création ;
//! - **le défi** : celui que le serveur a émis, et aucun autre ;
//! - **l'origine**, dans une liste fermée de deux (`ORIGINS`) :
//!   `https://ontbible.com` — le site, et l'app, dont l'assertion porte sur iOS
//!   l'origine du domaine associé — et `https://app.ontbible.com`, qui sert
//!   aussi la webapp (23 décembre 2026). Comparées **à l'égalité**, jamais par
//!   suffixe : `https://evil-ontbible.com` finit par « ontbible.com ».
//!   `labibleont.com` n'est jamais une origine ;
//! - **l'empreinte du relying party**, `SHA-256("ontbible.com")`, dans les
//!   données de l'authentificateur : c'est ce qui rend une passkey inutilisable
//!   sur un faux site ;
//! - **la présence et la vérification** de l'utilisateur (drapeaux UP et UV) :
//!   la vérification est exigée, puisque la passkey remplace un fournisseur ;
//! - **la signature**, ES256 ou RS256, sur `authData ‖ SHA-256(clientDataJSON)` ;
//! - **le compteur**, qui ne doit jamais reculer — mais qui vaut **toujours 0**
//!   pour les passkeys synchronisées d'Apple et de Google. 0 suivi de 0 est donc
//!   accepté ; seul un compteur non nul impose d'avancer.
//!
//! ## Pourquoi pas `webauthn-rs`
//!
//! Il tire OpenSSL, que la compilation croisée vers Lambda devrait reconstruire
//! pour arm64. `ring`, déjà dans l'arbre, vérifie ES256 et RS256 ; le reste est
//! de l'analyse d'octets, et chaque règle ci-dessus a son épreuve.
//!
//! ## Android natif, le jour venu
//!
//! Une app Android native signe avec l'origine `android:apk-key-hash:<…>`, et
//! non `https://ontbible.com` : ce contrat la refuserait. Le portage devra
//! ajouter cette origine — explicitement, avec l'empreinte de la clé de
//! signature de l'app —, jamais assouplir la comparaison.
//!
//! L'attestation n'est **pas** demandée (`attestation: "none"`) : on ne cherche
//! pas à savoir quel appareil a créé la clé, seulement qu'elle signe juste.

use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use base64::Engine;
use ciborium::value::Value;
use ring::digest::{digest, SHA256};
use ring::signature::{self, UnparsedPublicKey};
use serde::Deserialize;

/// Le domaine auquel les passkeys sont liées — le site comme l'app.
pub const RP_ID: &str = "ontbible.com";

/// Les origines acceptées — une liste fermée, comparée à l'égalité.
///
/// `app.ontbible.com` partage le relying party `ontbible.com` : WebAuthn
/// accepte un RP ID qui est un suffixe enregistrable de l'hôte de l'origine.
/// Une passkey créée sur l'un sert donc sur l'autre.
pub const ORIGINS: [&str; 2] = ["https://ontbible.com", "https://app.ontbible.com"];

/// ECDSA P-256 avec SHA-256 — celui des passkeys d'Apple et de Google.
pub const ALG_ES256: i64 = -7;

/// RSA PKCS#1 v1.5 avec SHA-256 — celui de Windows Hello.
pub const ALG_RS256: i64 = -257;

const FLAG_USER_PRESENT: u8 = 0x01;
const FLAG_USER_VERIFIED: u8 = 0x04;
const FLAG_ATTESTED_DATA: u8 = 0x40;
const FLAG_EXTENSIONS: u8 = 0x80;

/// Le plus long identifiant de passkey accepté, en octets.
///
/// WebAuthn en admet 1023 (§5.4.3), mais la clé de tri `PASSKEY#<base64url>`
/// doit tenir dans les 1024 octets de DynamoDB : au-delà de ~760 octets, le
/// stockage répondrait par une erreur de validation, donc un 500. 700 laisse
/// de la marge ; les passkeys réelles en font 16 à 64.
pub const MAX_CREDENTIAL_ID: usize = 700;

/// À quoi un défi a été émis : on ne connecte pas avec un défi de création.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PasskeyPurpose {
    Register,
    Login,
}

impl PasskeyPurpose {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Register => "register",
            Self::Login => "login",
        }
    }

    pub fn parse(value: &str) -> Option<Self> {
        match value {
            "register" => Some(Self::Register),
            "login" => Some(Self::Login),
            _ => None,
        }
    }
}

/// Une passkey telle que la table la garde.
///
/// Ce que la liste rend au lecteur : un identifiant, un nom, deux dates. La
/// clé et le compteur ne quittent pas le serveur.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct StoredPasskey {
    /// L'identifiant de la passkey, en base64url — celui que l'appareil présente.
    pub id: String,
    #[serde(skip)]
    pub cose_key: String,
    #[serde(skip)]
    pub counter: u32,
    pub name: String,
    pub created_at: i64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub last_used_at: Option<i64>,
}

/// Ce qui peut faire refuser une cérémonie. Chaque variante dit **quelle**
/// règle a refusé : un journal qui dit seulement « refusé » ne permet pas de
/// distinguer un faux site d'un appareil mal réglé.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PasskeyError {
    Malformed(&'static str),
    WrongType,
    WrongChallenge,
    WrongOrigin,
    WrongRelyingParty,
    UserNotPresent,
    UserNotVerified,
    UnsupportedAttestation,
    UnsupportedKey,
    BadSignature,
    CounterWentBack,
}

/// Une passkey enregistrée : son identifiant, sa clé publique telle que
/// l'authentificateur l'a donnée (COSE), et son compteur.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Credential {
    pub id: Vec<u8>,
    /// La clé publique au format COSE, gardée **telle quelle** : la relire à la
    /// connexion évite une seconde représentation à tenir d'accord.
    pub cose_key: Vec<u8>,
    pub counter: u32,
}

#[derive(Deserialize)]
struct ClientData {
    #[serde(rename = "type")]
    kind: String,
    challenge: String,
    origin: String,
    #[serde(rename = "crossOrigin", default)]
    cross_origin: bool,
}

/// Les données de l'authentificateur, découpées.
struct AuthenticatorData<'a> {
    rp_id_hash: &'a [u8],
    flags: u8,
    counter: u32,
    /// Ce qui suit le compteur quand le drapeau AT est levé.
    attested: &'a [u8],
}

pub fn b64(bytes: &[u8]) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

pub fn unb64(text: &str) -> Result<Vec<u8>, PasskeyError> {
    URL_SAFE_NO_PAD
        .decode(text.trim_end_matches('='))
        .map_err(|_| PasskeyError::Malformed("base64url"))
}

/// Le défi qu'annonce `clientDataJSON`, en base64url — de quoi le retrouver
/// dans le stockage **avant** de vérifier quoi que ce soit d'autre.
pub fn announced_challenge(client_data_json: &[u8]) -> Result<String, PasskeyError> {
    let data: ClientData = serde_json::from_slice(client_data_json)
        .map_err(|_| PasskeyError::Malformed("clientDataJSON"))?;
    Ok(data.challenge)
}

fn check_client_data(
    client_data_json: &[u8],
    kind: &str,
    expected_challenge: &[u8],
) -> Result<(), PasskeyError> {
    let data: ClientData = serde_json::from_slice(client_data_json)
        .map_err(|_| PasskeyError::Malformed("clientDataJSON"))?;
    if data.kind != kind {
        return Err(PasskeyError::WrongType);
    }
    if unb64(&data.challenge)? != expected_challenge {
        return Err(PasskeyError::WrongChallenge);
    }
    if !ORIGINS.contains(&data.origin.as_str()) || data.cross_origin {
        return Err(PasskeyError::WrongOrigin);
    }
    Ok(())
}

fn parse_authenticator_data(bytes: &[u8]) -> Result<AuthenticatorData<'_>, PasskeyError> {
    if bytes.len() < 37 {
        return Err(PasskeyError::Malformed("authenticatorData"));
    }
    Ok(AuthenticatorData {
        rp_id_hash: &bytes[..32],
        flags: bytes[32],
        counter: u32::from_be_bytes([bytes[33], bytes[34], bytes[35], bytes[36]]),
        attested: &bytes[37..],
    })
}

fn check_authenticator_data(data: &AuthenticatorData<'_>) -> Result<(), PasskeyError> {
    if data.rp_id_hash != digest(&SHA256, RP_ID.as_bytes()).as_ref() {
        return Err(PasskeyError::WrongRelyingParty);
    }
    if data.flags & FLAG_USER_PRESENT == 0 {
        return Err(PasskeyError::UserNotPresent);
    }
    if data.flags & FLAG_USER_VERIFIED == 0 {
        return Err(PasskeyError::UserNotVerified);
    }
    Ok(())
}

fn map_get(map: &[(Value, Value)], key: i64) -> Option<&Value> {
    map.iter()
        .find(|(k, _)| k.as_integer().map(i128::from) == Some(i128::from(key)))
        .map(|(_, v)| v)
}

fn map_get_text<'a>(map: &'a [(Value, Value)], key: &str) -> Option<&'a Value> {
    map.iter()
        .find(|(k, _)| k.as_text() == Some(key))
        .map(|(_, v)| v)
}

fn int(value: Option<&Value>) -> Option<i128> {
    value.and_then(Value::as_integer).map(i128::from)
}

fn bytes(value: Option<&Value>) -> Option<&Vec<u8>> {
    value.and_then(Value::as_bytes)
}

/// Une clé COSE que l'on sait vérifier.
enum PublicKey {
    /// Le point non compressé, `0x04 ‖ x ‖ y`, tel que `ring` le lit.
    Es256(Vec<u8>),
    Rs256 {
        n: Vec<u8>,
        e: Vec<u8>,
    },
}

fn parse_cose_key(cose: &[u8]) -> Result<PublicKey, PasskeyError> {
    let value: Value =
        ciborium::from_reader(cose).map_err(|_| PasskeyError::Malformed("clé COSE"))?;
    let map = value.as_map().ok_or(PasskeyError::Malformed("clé COSE"))?;
    let kty = int(map_get(map, 1));
    let alg = int(map_get(map, 3));
    match (kty, alg) {
        // EC2, ES256, courbe P-256.
        (Some(2), Some(a)) if a == i128::from(ALG_ES256) => {
            if int(map_get(map, -1)) != Some(1) {
                return Err(PasskeyError::UnsupportedKey);
            }
            let x = bytes(map_get(map, -2)).ok_or(PasskeyError::Malformed("clé EC2"))?;
            let y = bytes(map_get(map, -3)).ok_or(PasskeyError::Malformed("clé EC2"))?;
            if x.len() != 32 || y.len() != 32 {
                return Err(PasskeyError::Malformed("clé EC2"));
            }
            let mut point = Vec::with_capacity(65);
            point.push(0x04);
            point.extend_from_slice(x);
            point.extend_from_slice(y);
            check_p256_point(&point)?;
            Ok(PublicKey::Es256(point))
        }
        // RSA, RS256.
        (Some(3), Some(a)) if a == i128::from(ALG_RS256) => {
            let n = bytes(map_get(map, -1)).ok_or(PasskeyError::Malformed("clé RSA"))?;
            let e = bytes(map_get(map, -2)).ok_or(PasskeyError::Malformed("clé RSA"))?;
            Ok(PublicKey::Rs256 {
                n: n.clone(),
                e: e.clone(),
            })
        }
        _ => Err(PasskeyError::UnsupportedKey),
    }
}

/// Le point est-il sur la courbe P-256 ?
///
/// `ring` ne le dit pas avant une vérification de signature, où un point faux
/// et une signature fausse se confondent. Un échange de clés éphémère, lui,
/// refuse un point hors de la courbe : on s'en sert pour refuser la clé **dès
/// la création**, plutôt que d'enregistrer une passkey qui ne signera jamais.
fn check_p256_point(point: &[u8]) -> Result<(), PasskeyError> {
    use ring::agreement;
    let rng = ring::rand::SystemRandom::new();
    let mine = agreement::EphemeralPrivateKey::generate(&agreement::ECDH_P256, &rng)
        .map_err(|_| PasskeyError::UnsupportedKey)?;
    agreement::agree_ephemeral(
        mine,
        &agreement::UnparsedPublicKey::new(&agreement::ECDH_P256, point),
        |_| (),
    )
    .map_err(|_| PasskeyError::UnsupportedKey)
}

fn verify_signature(cose: &[u8], message: &[u8], sig: &[u8]) -> Result<(), PasskeyError> {
    let ok = match parse_cose_key(cose)? {
        PublicKey::Es256(point) => {
            UnparsedPublicKey::new(&signature::ECDSA_P256_SHA256_ASN1, point)
                .verify(message, sig)
                .is_ok()
        }
        PublicKey::Rs256 { n, e } => signature::RsaPublicKeyComponents { n, e }
            .verify(&signature::RSA_PKCS1_2048_8192_SHA256, message, sig)
            .is_ok(),
    };
    if ok {
        Ok(())
    } else {
        Err(PasskeyError::BadSignature)
    }
}

/// Vérifie une création de passkey et rend ce qu'il faut garder.
///
/// L'attestation doit être `none` : on ne l'a pas demandée, et une
/// attestation qu'on ne vérifie pas ne doit pas avoir l'air d'avoir été lue.
pub fn verify_registration(
    client_data_json: &[u8],
    attestation_object: &[u8],
    expected_challenge: &[u8],
) -> Result<Credential, PasskeyError> {
    check_client_data(client_data_json, "webauthn.create", expected_challenge)?;

    let attestation: Value = ciborium::from_reader(attestation_object)
        .map_err(|_| PasskeyError::Malformed("attestationObject"))?;
    let map = attestation
        .as_map()
        .ok_or(PasskeyError::Malformed("attestationObject"))?;
    let format = map_get_text(map, "fmt").and_then(Value::as_text);
    if format != Some("none") {
        return Err(PasskeyError::UnsupportedAttestation);
    }
    let auth_bytes = map_get_text(map, "authData")
        .and_then(Value::as_bytes)
        .ok_or(PasskeyError::Malformed("authData"))?;

    let auth = parse_authenticator_data(auth_bytes)?;
    check_authenticator_data(&auth)?;
    if auth.flags & FLAG_ATTESTED_DATA == 0 {
        return Err(PasskeyError::Malformed("données attestées absentes"));
    }

    // aaguid (16) ‖ longueur de l'identifiant (2) ‖ identifiant ‖ clé COSE.
    let attested = auth.attested;
    if attested.len() < 18 {
        return Err(PasskeyError::Malformed("données attestées"));
    }
    let id_len = usize::from(u16::from_be_bytes([attested[16], attested[17]]));
    let rest = &attested[18..];
    if rest.len() < id_len || id_len == 0 || id_len > MAX_CREDENTIAL_ID {
        return Err(PasskeyError::Malformed("identifiant de passkey"));
    }
    let id = rest[..id_len].to_vec();
    let after_id = &rest[id_len..];

    // La clé COSE est un objet CBOR : on le relit pour savoir où il finit — des
    // extensions peuvent suivre (drapeau ED), et elles ne font pas partie de la
    // clé.
    let mut reader = after_id;
    let key_value: Value =
        ciborium::from_reader(&mut reader).map_err(|_| PasskeyError::Malformed("clé COSE"))?;
    let consumed = after_id.len() - reader.len();
    let cose_key = after_id[..consumed].to_vec();
    drop(key_value);
    // Après la clé, des octets ne sont admis que si le drapeau ED annonce des
    // extensions — sinon ce sont des données qu'on ne sait pas lire.
    if consumed < after_id.len() && auth.flags & FLAG_EXTENSIONS == 0 {
        return Err(PasskeyError::Malformed("octets après la clé COSE"));
    }
    parse_cose_key(&cose_key)?;

    Ok(Credential {
        id,
        cose_key,
        counter: auth.counter,
    })
}

/// Vérifie une connexion par passkey et rend le nouveau compteur.
pub fn verify_assertion(
    client_data_json: &[u8],
    authenticator_data: &[u8],
    sig: &[u8],
    expected_challenge: &[u8],
    credential: &Credential,
) -> Result<u32, PasskeyError> {
    check_client_data(client_data_json, "webauthn.get", expected_challenge)?;
    let auth = parse_authenticator_data(authenticator_data)?;
    check_authenticator_data(&auth)?;

    let mut message = authenticator_data.to_vec();
    message.extend_from_slice(digest(&SHA256, client_data_json).as_ref());
    verify_signature(&credential.cose_key, &message, sig)?;

    // Les passkeys synchronisées rendent toujours 0 : 0 après 0 n'est pas un
    // recul. Dès qu'un compteur est non nul, il doit avancer — sinon c'est une
    // clé clonée qui signe.
    let counted = credential.counter != 0 || auth.counter != 0;
    if counted && auth.counter <= credential.counter {
        return Err(PasskeyError::CounterWentBack);
    }
    Ok(auth.counter)
}

#[cfg(test)]
mod tests {
    use super::*;
    use ring::rand::SystemRandom;
    use ring::signature::{EcdsaKeyPair, KeyPair, ECDSA_P256_SHA256_ASN1_SIGNING};

    const CHALLENGE: &[u8] = b"un defi de trente-deux octets!!!";

    struct Device {
        key: EcdsaKeyPair,
        rng: SystemRandom,
        id: Vec<u8>,
    }

    impl Device {
        fn new() -> Self {
            let rng = SystemRandom::new();
            let pkcs8 = EcdsaKeyPair::generate_pkcs8(&ECDSA_P256_SHA256_ASN1_SIGNING, &rng)
                .expect("clé de test");
            let key =
                EcdsaKeyPair::from_pkcs8(&ECDSA_P256_SHA256_ASN1_SIGNING, pkcs8.as_ref(), &rng)
                    .expect("clé de test");
            Self {
                key,
                rng,
                id: b"passkey-de-test".to_vec(),
            }
        }

        fn cose(&self) -> Vec<u8> {
            let point = self.key.public_key().as_ref();
            let map = Value::Map(vec![
                (Value::Integer(1.into()), Value::Integer(2.into())),
                (Value::Integer(3.into()), Value::Integer((-7).into())),
                (Value::Integer((-1).into()), Value::Integer(1.into())),
                (
                    Value::Integer((-2).into()),
                    Value::Bytes(point[1..33].to_vec()),
                ),
                (
                    Value::Integer((-3).into()),
                    Value::Bytes(point[33..65].to_vec()),
                ),
            ]);
            let mut out = Vec::new();
            ciborium::into_writer(&map, &mut out).expect("CBOR");
            out
        }

        fn sign(&self, message: &[u8]) -> Vec<u8> {
            self.key
                .sign(&self.rng, message)
                .expect("signature")
                .as_ref()
                .to_vec()
        }
    }

    /// L'origine du site, celle des épreuves qui ne portent pas sur l'origine.
    const ORIGIN: &str = ORIGINS[0];

    fn client_data(kind: &str, challenge: &[u8], origin: &str) -> Vec<u8> {
        format!(
            r#"{{"type":"{kind}","challenge":"{}","origin":"{origin}","crossOrigin":false}}"#,
            b64(challenge)
        )
        .into_bytes()
    }

    fn auth_data(rp: &str, flags: u8, counter: u32, attested: &[u8]) -> Vec<u8> {
        let mut out = digest(&SHA256, rp.as_bytes()).as_ref().to_vec();
        out.push(flags);
        out.extend_from_slice(&counter.to_be_bytes());
        out.extend_from_slice(attested);
        out
    }

    fn attestation(device: &Device, fmt: &str, flags: u8) -> Vec<u8> {
        let mut attested = vec![0u8; 16];
        attested.extend_from_slice(&(device.id.len() as u16).to_be_bytes());
        attested.extend_from_slice(&device.id);
        attested.extend_from_slice(&device.cose());
        let auth = auth_data(RP_ID, flags | FLAG_ATTESTED_DATA, 0, &attested);
        let map = Value::Map(vec![
            (Value::Text("fmt".into()), Value::Text(fmt.into())),
            (Value::Text("attStmt".into()), Value::Map(vec![])),
            (Value::Text("authData".into()), Value::Bytes(auth)),
        ]);
        let mut out = Vec::new();
        ciborium::into_writer(&map, &mut out).expect("CBOR");
        out
    }

    const UP_UV: u8 = FLAG_USER_PRESENT | FLAG_USER_VERIFIED;

    fn registered(device: &Device) -> Credential {
        verify_registration(
            &client_data("webauthn.create", CHALLENGE, ORIGIN),
            &attestation(device, "none", UP_UV),
            CHALLENGE,
        )
        .expect("création acceptée")
    }

    fn assertion(
        device: &Device,
        rp: &str,
        flags: u8,
        counter: u32,
    ) -> (Vec<u8>, Vec<u8>, Vec<u8>) {
        assertion_from(ORIGIN, device, rp, flags, counter)
    }

    fn assertion_from(
        origin: &str,
        device: &Device,
        rp: &str,
        flags: u8,
        counter: u32,
    ) -> (Vec<u8>, Vec<u8>, Vec<u8>) {
        let cd = client_data("webauthn.get", CHALLENGE, origin);
        let ad = auth_data(rp, flags, counter, &[]);
        let mut message = ad.clone();
        message.extend_from_slice(digest(&SHA256, &cd).as_ref());
        let sig = device.sign(&message);
        (cd, ad, sig)
    }

    #[test]
    fn a_passkey_is_created_then_signs_in() {
        let device = Device::new();
        let credential = registered(&device);
        assert_eq!(credential.id, device.id);
        let (cd, ad, sig) = assertion(&device, RP_ID, UP_UV, 0);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Ok(0)
        );
    }

    /// Les passkeys d'Apple et de Google rendent toujours 0 : la seconde
    /// connexion, la centième, doivent passer.
    #[test]
    fn a_synced_passkey_keeps_signing_in_with_a_zero_counter() {
        let device = Device::new();
        let credential = registered(&device);
        for _ in 0..3 {
            let (cd, ad, sig) = assertion(&device, RP_ID, UP_UV, 0);
            assert_eq!(
                verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
                Ok(0)
            );
        }
    }

    #[test]
    fn a_counter_that_goes_back_is_refused() {
        let device = Device::new();
        let credential = Credential {
            counter: 7,
            ..registered(&device)
        };
        let (cd, ad, sig) = assertion(&device, RP_ID, UP_UV, 7);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::CounterWentBack)
        );
        let (cd, ad, sig) = assertion(&device, RP_ID, UP_UV, 8);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Ok(8)
        );
    }

    /// `app.ontbible.com` sert la webapp : une passkey doit s'y créer et s'y
    /// connecter comme sur le site (23 décembre 2026).
    #[test]
    fn both_origins_create_and_sign_in() {
        for origin in ["https://ontbible.com", "https://app.ontbible.com"] {
            let device = Device::new();
            let credential = verify_registration(
                &client_data("webauthn.create", CHALLENGE, origin),
                &attestation(&device, "none", UP_UV),
                CHALLENGE,
            )
            .unwrap_or_else(|e| panic!("création refusée depuis {origin} : {e:?}"));
            let (cd, ad, sig) = assertion_from(origin, &device, RP_ID, UP_UV, 0);
            assert_eq!(
                verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
                Ok(0),
                "{origin}"
            );
        }
    }

    /// Une liste fermée, pas un motif : chacune de ces origines ressemble à
    /// l'une des deux, et aucune n'en est une.
    #[test]
    fn another_origin_is_refused() {
        let device = Device::new();
        let credential = registered(&device);
        for origin in [
            "https://labibleont.com",
            "https://ontbible.com.evil.example",
            "http://ontbible.com",
            "https://evil-ontbible.com",
            "https://evilontbible.com",
            "https://www.ontbible.com",
            "https://app.ontbible.com.evil.example",
            "http://app.ontbible.com",
            "https://app.ontbible.com:8443",
        ] {
            assert_eq!(
                verify_registration(
                    &client_data("webauthn.create", CHALLENGE, origin),
                    &attestation(&device, "none", UP_UV),
                    CHALLENGE,
                ),
                Err(PasskeyError::WrongOrigin),
                "création depuis {origin}"
            );
            let (cd, ad, sig) = assertion_from(origin, &device, RP_ID, UP_UV, 0);
            assert_eq!(
                verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
                Err(PasskeyError::WrongOrigin),
                "connexion depuis {origin}"
            );
        }
    }

    #[test]
    fn another_challenge_is_refused() {
        let device = Device::new();
        assert_eq!(
            verify_registration(
                &client_data("webauthn.create", b"un autre defi", ORIGIN),
                &attestation(&device, "none", UP_UV),
                CHALLENGE,
            ),
            Err(PasskeyError::WrongChallenge)
        );
    }

    /// Une signature de connexion ne passe pas pour une création, ni l'inverse.
    #[test]
    fn the_ceremony_type_is_checked() {
        let device = Device::new();
        assert_eq!(
            verify_registration(
                &client_data("webauthn.get", CHALLENGE, ORIGIN),
                &attestation(&device, "none", UP_UV),
                CHALLENGE,
            ),
            Err(PasskeyError::WrongType)
        );
    }

    #[test]
    fn a_passkey_of_another_site_is_refused() {
        let device = Device::new();
        let credential = registered(&device);
        let (cd, ad, sig) = assertion(&device, "labibleont.com", UP_UV, 0);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::WrongRelyingParty)
        );
    }

    #[test]
    fn user_verification_is_required() {
        let device = Device::new();
        let credential = registered(&device);
        let (cd, ad, sig) = assertion(&device, RP_ID, FLAG_USER_PRESENT, 0);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::UserNotVerified)
        );
        let (cd, ad, sig) = assertion(&device, RP_ID, FLAG_USER_VERIFIED, 0);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::UserNotPresent)
        );
    }

    #[test]
    fn a_signature_by_another_key_is_refused() {
        let device = Device::new();
        let credential = registered(&device);
        let impostor = Device::new();
        let (cd, ad, sig) = assertion(&impostor, RP_ID, UP_UV, 0);
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::BadSignature)
        );
    }

    /// Une signature valide sur d'autres données client — un défi changé
    /// après coup — ne passe pas.
    #[test]
    fn tampered_client_data_breaks_the_signature() {
        let device = Device::new();
        let credential = registered(&device);
        let (_, ad, sig) = assertion(&device, RP_ID, UP_UV, 0);
        let other = format!(
            r#"{{"type":"webauthn.get","challenge":"{}","origin":"{ORIGIN}","extra":1}}"#,
            b64(CHALLENGE)
        );
        assert_eq!(
            verify_assertion(other.as_bytes(), &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::BadSignature)
        );
    }

    #[test]
    fn an_attestation_we_did_not_ask_for_is_refused() {
        let device = Device::new();
        assert_eq!(
            verify_registration(
                &client_data("webauthn.create", CHALLENGE, ORIGIN),
                &attestation(&device, "packed", UP_UV),
                CHALLENGE,
            ),
            Err(PasskeyError::UnsupportedAttestation)
        );
    }

    #[test]
    fn a_cross_origin_ceremony_is_refused() {
        let device = Device::new();
        let cd = format!(
            r#"{{"type":"webauthn.create","challenge":"{}","origin":"{ORIGIN}","crossOrigin":true}}"#,
            b64(CHALLENGE)
        );
        assert_eq!(
            verify_registration(
                cd.as_bytes(),
                &attestation(&device, "none", UP_UV),
                CHALLENGE
            ),
            Err(PasskeyError::WrongOrigin)
        );
    }

    fn cose_map(entries: Vec<(i64, Value)>) -> Vec<u8> {
        let map = Value::Map(
            entries
                .into_iter()
                .map(|(k, v)| (Value::Integer(k.into()), v))
                .collect(),
        );
        let mut out = Vec::new();
        ciborium::into_writer(&map, &mut out).expect("CBOR");
        out
    }

    #[test]
    fn keys_we_cannot_verify_are_refused() {
        let x = Value::Bytes(vec![1; 32]);
        // Ed25519 (OKP, EdDSA) : ni Apple ni Google ne s'en servent pour les passkeys.
        let okp = cose_map(vec![
            (1, Value::Integer(1.into())),
            (3, Value::Integer((-8).into())),
            (-1, Value::Integer(6.into())),
            (-2, x.clone()),
        ]);
        assert_eq!(
            parse_cose_key(&okp).err(),
            Some(PasskeyError::UnsupportedKey)
        );
        // EC2 sur une autre courbe que P-256.
        let p384 = cose_map(vec![
            (1, Value::Integer(2.into())),
            (3, Value::Integer((-7).into())),
            (-1, Value::Integer(2.into())),
            (-2, x.clone()),
            (-3, x.clone()),
        ]);
        assert_eq!(
            parse_cose_key(&p384).err(),
            Some(PasskeyError::UnsupportedKey)
        );
        // Un type de clé et un algorithme qui ne vont pas ensemble.
        let mixed = cose_map(vec![
            (1, Value::Integer(2.into())),
            (3, Value::Integer((-257).into())),
            (-1, Value::Integer(1.into())),
            (-2, x.clone()),
            (-3, x),
        ]);
        assert_eq!(
            parse_cose_key(&mixed).err(),
            Some(PasskeyError::UnsupportedKey)
        );
    }

    /// Un point qui n'est pas sur la courbe est refusé dès la création.
    #[test]
    fn a_point_off_the_curve_is_refused() {
        let off = cose_map(vec![
            (1, Value::Integer(2.into())),
            (3, Value::Integer((-7).into())),
            (-1, Value::Integer(1.into())),
            (-2, Value::Bytes(vec![1; 32])),
            (-3, Value::Bytes(vec![2; 32])),
        ]);
        assert_eq!(
            parse_cose_key(&off).err(),
            Some(PasskeyError::UnsupportedKey)
        );
    }

    #[test]
    fn malformed_authenticator_data_is_refused() {
        let device = Device::new();
        let credential = registered(&device);
        let cd = client_data("webauthn.get", CHALLENGE, ORIGIN);
        assert_eq!(
            verify_assertion(&cd, &[0u8; 36], &[], CHALLENGE, &credential),
            Err(PasskeyError::Malformed("authenticatorData"))
        );
    }

    /// Une longueur d'identifiant qui déborde des octets présents.
    #[test]
    fn an_identifier_length_past_the_end_is_refused() {
        let mut attested = vec![0u8; 16];
        attested.extend_from_slice(&500u16.to_be_bytes());
        attested.extend_from_slice(b"court");
        let auth = auth_data(RP_ID, UP_UV | FLAG_ATTESTED_DATA, 0, &attested);
        let map = Value::Map(vec![
            (Value::Text("fmt".into()), Value::Text("none".into())),
            (Value::Text("attStmt".into()), Value::Map(vec![])),
            (Value::Text("authData".into()), Value::Bytes(auth)),
        ]);
        let mut object = Vec::new();
        ciborium::into_writer(&map, &mut object).expect("CBOR");
        assert_eq!(
            verify_registration(
                &client_data("webauthn.create", CHALLENGE, ORIGIN),
                &object,
                CHALLENGE
            ),
            Err(PasskeyError::Malformed("identifiant de passkey"))
        );
    }

    /// Un identifiant trop long pour la clé de tri du stockage est refusé à la
    /// création, au lieu d'atteindre DynamoDB et d'y faire un 500.
    #[test]
    fn an_identifier_too_long_for_storage_is_refused() {
        let device = Device {
            id: vec![7; MAX_CREDENTIAL_ID + 1],
            ..Device::new()
        };
        assert_eq!(
            verify_registration(
                &client_data("webauthn.create", CHALLENGE, ORIGIN),
                &attestation(&device, "none", UP_UV),
                CHALLENGE,
            ),
            Err(PasskeyError::Malformed("identifiant de passkey"))
        );
    }

    /// RS256, sur une vraie clé de 2048 bits — celle de Windows Hello.
    #[test]
    fn an_rs256_passkey_signs_in() {
        use ring::signature::{RsaKeyPair, RSA_PKCS1_SHA256};
        let rng = SystemRandom::new();
        let key = RsaKeyPair::from_pkcs8(include_bytes!("testdata/rsa-2048-test.pk8"))
            .expect("clé RSA de test");
        let public: ring::rsa::PublicKeyComponents<Vec<u8>> = key.public().into();
        let cose = cose_map(vec![
            (1, Value::Integer(3.into())),
            (3, Value::Integer((-257).into())),
            (-1, Value::Bytes(public.n)),
            (-2, Value::Bytes(public.e)),
        ]);
        let credential = Credential {
            id: b"rsa".to_vec(),
            cose_key: cose,
            counter: 0,
        };
        let cd = client_data("webauthn.get", CHALLENGE, ORIGIN);
        let ad = auth_data(RP_ID, UP_UV, 0, &[]);
        let mut message = ad.clone();
        message.extend_from_slice(digest(&SHA256, &cd).as_ref());
        let mut sig = vec![0; key.public().modulus_len()];
        key.sign(&RSA_PKCS1_SHA256, &rng, &message, &mut sig)
            .expect("signature RSA");
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Ok(0)
        );
        sig[0] ^= 1;
        assert_eq!(
            verify_assertion(&cd, &ad, &sig, CHALLENGE, &credential),
            Err(PasskeyError::BadSignature)
        );
    }

    #[test]
    fn the_announced_challenge_is_read_before_anything_else() {
        let cd = client_data("webauthn.get", CHALLENGE, ORIGIN);
        assert_eq!(announced_challenge(&cd), Ok(b64(CHALLENGE)));
    }
}
