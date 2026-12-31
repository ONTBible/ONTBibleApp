# Backend ONT

Lambda Rust derrière une API Gateway HTTP API, DynamoDB en table unique.
Même modèle que le proxy Notion de Pinkha.

**Jetons maison, pas Cognito** — le raisonnement complet est dans
`src/domain/token.rs` et dans `../docs/backend-aws.md`. En une phrase : Cognito
facture *par personne*, tout le reste facture *par requête*, et à 50 000
lecteurs ça faisait 600 $ contre 30 $.

```bash
cargo test                                        # 216 épreuves, sans réseau ni AWS
cargo run                                         # http://127.0.0.1:3000
cargo lambda build --release --arm64 --output-format zip
```

**Il est en ligne**, sur `api.ontbible.com` comme sur son adresse
`execute-api` — un domaine régional d'API Gateway devant la même fonction. Le
nom stable existe pour ne plus dépendre de l'identifiant `execute-api`, qu'AWS
change si l'API est recréée ; l'app, elle, appelle encore l'adresse brute
(`ONTAPIBaseURL` dans `app/project.yml`), et la bascule se fait au rythme des
publications.

`.github/workflows/deployer-backend.yml` remplace le **code** de la Lambda à
chaque poussée sur `app-store` — la dernière marche de la chaîne de promotion. Il ne touche jamais à Terraform — `main.tf` porte d'ailleurs
`ignore_changes` sur le code, sans quoi un `apply` lancé d'un poste remettrait
en production le zip qui traîne dans le dossier local.

## L'architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../docs/diagrams/backend-dark.svg">
  <img src="../docs/diagrams/backend-light.svg" alt="Deux clients — les liseuses iOS, iPadOS, macOS et Android, et le site ontbible.com — appellent l'API Gateway HTTP à Paris, sur api.ontbible.com et sur l'adresse execute-api, avec une limite de débit. Elle mène à la Lambda ont-api, en Rust sur ARM, en quatre couches : interface, les routes HTTP avec axum ; application, les cas d'usage ; domain, jetons, synchronisation, passkeys, droits, atelier, diffusion et nom d'usage ; infrastructure, les adaptateurs qui implémentent les ports du domaine. L'infrastructure parle à DynamoDB pour les comptes, surlignages et positions ; à S3 pour les paquets de l'atelier, un objet par canal revalidé par ETag toutes les 60 secondes ; à APNs pour les notifications ; et à Apple, Google et GitHub pour l'échange OAuth.">
</picture>

| couche | dossier | ce qu'elle sait |
|---|---|---|
| **interface** | `src/interface/` | HTTP — les routes axum, les codes d'erreur, les pages publiques |
| **application** | `src/application/` | les cas d'usage — qui appelle quoi, dans quel ordre |
| **domaine** | `src/domain/` | les règles — jetons, synchronisation, passkeys, droits, atelier, diffusion, nom d'usage — et les **ports** |
| **infrastructure** | `src/infrastructure/` | les **adaptateurs** — DynamoDB, S3, APNs, les fournisseurs OAuth |

Le domaine ne connaît ni AWS ni HTTP : il déclare des ports
(`domain/ports.rs`), et l'infrastructure les implémente. C'est ce qui fait
tourner toutes les épreuves sans réseau.

## Routes

Lues dans `src/interface/mod.rs`.

**Sans compte**

| route | ce qu'elle fait |
|---|---|
| `GET /health` | l'API répond |
| `GET /capacites` | ce que ce déploiement sait faire — l'app arrive souvent avant le serveur |
| `POST /auth/{fournisseur}` | `apple`, `google`, `github` — échange le code, rend une session |
| `GET /auth/{fournisseur}/callback` | le retour OAuth, renvoyé vers `ont://auth/callback` |
| `POST /auth/refresh` | une session neuve contre un jeton de rafraîchissement |
| `POST /auth/passkey/login/start`, `…/finish` | se connecter par passkey |
| `POST /appareils`, `DELETE /appareils/{empreinte}` | joindre un appareil aux notifications — **sans lien avec un compte** |
| `GET /.well-known/apple-app-site-association` | les liens universels |
| `GET /fr/lire/{livre}/{unite}` | un lien de passage, qui ouvre l'app |

**Avec un compte**

| route | ce qu'elle fait |
|---|---|
| `GET /sync?since=<ms>`, `PUT /sync` | surlignages et position |
| `DELETE /me` | effacement du compte, pour de vrai (RGPD) |
| `GET /droits` | ce que ce compte a le droit de voir |
| `GET /identites`, `POST /identites/{fournisseur}` | les fournisseurs liés au compte, en lier un autre |
| `POST /auth/passkey/register/start`, `…/finish` | ajouter une passkey |
| `GET /passkeys`, `DELETE /passkeys/{id}` | les lister, en retirer une |
| `GET /noms/{nom}` | ce nom d'usage est-il libre ? |
| `GET /workshop`, `GET /workshop/manifest` | le paquet de l'atelier — droit `atelier` ou `atelier-essai` ; `GET /atelier` et `GET /atelier/manifeste` restent, pour les apps d'avant le renommage (#929) |
| `GET /administration/droits`, `PUT /administration/droits`, `GET /administration/journal` | le registre des droits — droit `administration` |

**Pour le site seulement**

| route | ce qu'elle fait |
|---|---|
| `POST /diffuser` | diffuser une parution aux appareils — un secret partagé, comparé en temps constant |

Une session, c'est `{ access_token, refresh_token, expires_in, created }`. Le
jeton d'accès vit **1 heure** (il est irrévocable, donc court) ; celui de
rafraîchissement vit **60 jours**, ne sert qu'**une seule fois**, et se
révoque puisqu'il est en base.

## Les droits

`authentifier` répond « qui es-tu » ; `domain/droits.rs` répond « qu'as-tu le
droit de voir ». Trois droits aujourd'hui :

| droit | ce qu'il ouvre |
|---|---|
| `atelier` | le canal **publié** de l'atelier — les testeurs |
| `atelier-essai` | le canal **essai** — l'auteur |
| `administration` | le registre des droits, depuis l'écran `/admin` du site |

**Deux noms en entrée, un seul en sortie** (#929). Depuis que le code dit
« workshop », `workshop` et `workshop-preview` sont acceptés partout où une clé
entre — `ONT_DROITS`, `PUT /administration/droits`, la relecture de la base —
comme `atelier` et `atelier-essai`. Mais le serveur **émet** toujours l'ancien
nom : les apps installées avant le renommage comparent cette chaîne, et
perdraient l'atelier en recevant l'autre. Émettre `workshop` attendra que
toutes les versions en service lisent les deux, sur décision de Gloire.

Le registre suit la personne par l'identifiant de son compte, pas par son nom
d'usage. `ONT_DROITS`, dans l'environnement de la Lambda, pose un **socle**
qu'aucun écran ne peut retirer.

## L'atelier, servi depuis S3

Chaque canal est un objet S3 compressé, du nom de sa branche du dépôt privé :

```text
lambda-atelier/atelier.json.gz          le canal publié — les testeurs
lambda-atelier-essai/atelier.json.gz    le canal essai — l'auteur
```

La Lambda en garde une copie, revalidée par ETag toutes les 60 s ; une
publication atteint donc les lecteurs **dans la minute, sans redéploiement**.
Sur toute erreur de S3, elle garde le paquet déjà servi, et le zip déployé en
porte un en repli. Le détail est dans `src/infrastructure/workshop_s3.rs`.

Le bucket se lit dans `ONT_WORKSHOP_BUCKET`, sinon dans `ONT_ATELIER_BUCKET`,
que Terraform pose encore ; de même `ONT_WORKSHOP_DIR` avant `ONT_ATELIER_DIR`.
Les clés `lambda-atelier/…` ne changent pas : elles sont liées aux droits IAM
de Terraform. Dans le zip, le paquet se lit sous `workshop.json.gz` et
`workshop-manifest.json`, sinon sous les anciens noms.

**Au-delà de 6 Mo, un pointeur** (#899). Une réponse Lambda plafonne à 6 Mo,
base64 compris. Un client qui envoie
`Accept: application/vnd.ont.workshop-pointer+json` (ou l'ancien
`application/vnd.ont.atelier-pointer+json`, rendu à qui le demande) reçoit `{"url", "etag"}` :
une URL S3 signée cinq minutes, qu'il télécharge **sans** `Authorization` (S3
refuse deux authentifications à la fois). Sans cet en-tête, ou pour un paquet
servi par le zip, le corps part comme avant.

## Les passkeys

Depuis le 11 décembre 2026, **pour le site** : les liseuses ne les proposent
pas encore. Une passkey est une paire de clés créée par l'appareil du lecteur : la clé **privée** ne le quitte jamais, le serveur ne
garde que la clé **publique**. Se connecter, c'est signer un défi à usage
unique. La vérification WebAuthn est dans `src/domain/passkey.rs`, au plus près
de la spécification.

## Les trois fournisseurs — **créés**, le 11 août 2026

Apple, Google et GitHub sont configurés ; leurs identifiants vivent dans
`terraform/oauth.env`, gitignoré. La marche à suivre complète, avec les
adresses de retour exactes et les pièges de chaque portail, est dans
**`../docs/comptes-oauth.md`**. Deux choses à ne pas réapprendre :

**Apple ne demande pas de Services ID.** Ce README a dit le contraire, et
c'était faux : quand le code d'autorisation vient de l'**interface native**
(Face ID, pas un navigateur), Apple l'accorde à l'app elle-même. Le `client_id`
de l'échange doit donc être l'identifiant de l'app — `com.labibleont.ONT` — et
un Services ID provoquerait un `invalid_grant`. Apple le dit lui-même.

**Ce jour est arrivé le 27 août 2026** : `ontbible.com` signe des comptes, et le
Services ID redevient nécessaire — *pour le site seulement*. Le backend choisit
donc l'identité selon l'origine du code (voir la section suivante).

### Deux origines, deux identités

Le corps de `POST /auth/{fournisseur}` porte un champ `origine` : `"app"` ou
`"webapp"`. **Absent vaut `"app"`** — les versions déjà installées ne l'envoient
pas et ne le pourront jamais rétroactivement ; un défaut à `"webapp"` les casserait
toutes le jour du déploiement.

**`webapp` et non `web`** : le dépôt s'appelle `ONTBibleWebapp` et le Services
ID `com.labibleont.ont.webapp`. Un nom qui traverse trois dépôts vaut mieux
unique — un troisième mot pour la même chose ferait chercher lequel fait foi.

| fournisseur | app | site | ce que ça coûte |
|---|---|---|---|
| **Apple** | App ID `com.labibleont.ONT`, `redirect_uri` **omis** | Services ID `com.labibleont.ont.webapp`, `redirect_uri` **envoyé** | un identifiant de plus ; la clé `.p8` sert aux deux |
| **GitHub** | l'application de l'app | une **seconde application** | un identifiant *et* un secret de plus |
| **Google** | le même client | le même client | rien — une adresse de retour de plus dans la console |

**Pourquoi GitHub coûte plus cher qu'Apple** : son portail n'admet qu'une seule
adresse de retour par application, et celle de l'app la prend. Il faut donc une
seconde application, là où Apple ne demande qu'un second identifiant sous la
même clé de signature.

**Et c'est pourquoi Google a été branché en premier** : il ne distingue rien,
son client étant déjà de type « Application Web ». Aucun dépôt à toucher.

Les variables à poser, en plus de celles de l'app. **Elles vivent dans
`terraform/main.tf`**, pas dans une commande : l'environnement de la Lambda est
décrit là, et un `aws lambda update-function-configuration` serait effacé au
prochain `apply`.

    APPLE_SERVICES_ID          com.labibleont.ont.webapp
    GITHUB_WEB_CLIENT_ID       (seconde application GitHub — à créer)
    GITHUB_WEB_CLIENT_SECRET   (son secret)

Elles se posent dans `oauth.env`, que `scripts/deployer-backend.sh` source. La
marche à suivre des portails est dans `../docs/comptes-oauth.md`, §3 bis et
§3 ter — **la création de la seconde application GitHub est la seule étape que
rien n'automatise**, GitHub n'exposant aucune API pour créer une OAuth App.

**Une identité manquante se dit.** Sans elle, la route rend
`ProviderNotConfigured` — 503, « fournisseur non configuré » — et non un refus.
Le site saurait ainsi que la faute est chez nous, au lieu de la chercher chez
lui devant un `invalid_grant`. C'est éprouvé par
`le_site_se_dit_non_configure_tant_que_ses_identites_manquent`.

Apple est en revanche le seul à ne pas donner de secret statique : le secret est
un JWT ES256 fabriqué à chaque échange depuis le `.p8` — voir
`providers.rs::apple_client_secret`. La clé `.p8` n'est **téléchargeable qu'une
fois**, et Apple ne propose aucune API pour la recréer.

**Google en client « Application Web », jamais « iOS ».** Un client iOS chez
Google est un client *public* : il n'a pas de secret, et toute l'architecture
repose sur un secret gardé côté serveur. L'identifiant client, lui, n'est pas
un secret — il voyage dans l'URL d'autorisation, et il est posé dans
`app/project.yml`. Le *secret* ne va que dans la Lambda.

## Déploiement

L'infrastructure existe. Ce qui suit est la recette complète — pour la relire,
pour la rejouer ailleurs, ou pour comprendre ce qu'un `apply` va faire.

```bash
export TF_VAR_jwt_secret="$(openssl rand -base64 48)"   # à garder — le perdre déconnecte tout le monde
export TF_VAR_apple_client_id="com.labibleont.ONT"      # l'App ID, pas un Services ID
export TF_VAR_apple_team_id="XXXXXXXXXX"
export TF_VAR_apple_key_id="YYYYYYYYYY"
export TF_VAR_apple_private_key="$(cat AuthKey_YYYYYYYYYY.p8)"
export TF_VAR_google_client_id="…"
export TF_VAR_google_client_secret="…"
export TF_VAR_github_client_id="…"
export TF_VAR_github_client_secret="…"

cargo lambda build --release --arm64 --output-format zip
cd terraform && terraform init && terraform apply
```

`terraform output api_url` donne l'URL à reporter dans le `Secrets.xcconfig`
de l'app iOS. Aucun secret ne doit jamais entrer dans le binaire iOS : c'est
toute la raison d'être de ce proxy — un `.ipa` se désassemble.

Un premier `apply` peut se faire **sans aucun identifiant OAuth** : l'API
répond, `/health` fonctionne, et vous obtenez l'URL nécessaire pour configurer
les trois fournisseurs. Deuxième `apply` ensuite, avec les secrets.

Le compte IAM utilisé (`ont-app`, profil local `[ont]`) a besoin des droits de
création sur DynamoDB, Lambda, IAM, API Gateway et CloudWatch Logs, et de S3 sur
les buckets `ont-site-*` et `ont-atelier-*` — c'est la politique `ont-deploy`, la
même qui sert au site, **étendue** plutôt que doublée. Le bucket de l'atelier y
est entré le 11 décembre 2026 (instruction `SeauDeLAtelier`), et les scripts de
l'atelier emploient ce même profil (#612).

**L'état Terraform vit en local**, et il n'y a pas de dépôt distant. C'est ce
qui interdit à la CI d'exécuter Terraform : un job qui le ferait travaillerait
sans savoir ce qui existe déjà.

## Décisions à ne pas défaire sans le savoir

**Région Paris.** Les surlignages d'un lecteur de Bible révèlent des
convictions religieuses : catégorie particulière au sens de l'article 9 du
RGPD. D'où aussi : synchronisation **facultative**, consentement explicite et
séparé, et `DELETE /me` qui efface pour de vrai. L'app doit rester pleinement
utilisable sans compte — c'est le cas aujourd'hui.

**Dernier écrit gagné**, arbitré par verset. Un surlignage est un objet
minuscule qu'une seule personne modifie depuis ses propres appareils : une
fusion à trois branches serait de la complexité sans bénéfice. Voir
`domain/sync.rs::resolve`.

**Référence `(unité, verset)` et jamais un décalage de caractères.** Une
révision du texte déplacerait les caractères et rendrait les surlignages faux ;
un numéro de verset reste juste.

**Vérification du jeton dans le processus**, pas par un autorisateur API
Gateway : l'autorisateur intégré n'accepte que des jetons asymétriques via
JWKS, et un autorisateur Lambda ajouterait une invocation facturée par requête.

**Limite de débit sur l'API dès le premier jour.** Sans elle, une boucle dans
une version de l'app transforme une facture de 3 $ en facture à trois chiffres
pendant la nuit.

## Le côté app

Fait, et les trois pièces sont là :

| | |
|---|---|
| `ONTData/Remote/Services.swift` | les clients HTTP — auth et synchronisation |
| `ONTData/Remote/KeychainSessionStore.swift` | la session, dans le trousseau |
| `YouFeature/…/SignInFlow.swift` + `AccountModel.swift` | la connexion, le consentement, la fusion |

Les DTO du transport sont **distincts** des types du domaine, délibérément : le
backend compte le temps en millisecondes et porte une pierre tombale `deleted`
que le stockage local n'a pas. Les mélanger ferait remonter des contraintes de
transport jusque dans le domaine.

Et le **consentement est distinct du fait d'avoir un compte** : on peut être
connecté sans que rien ne parte. `AccountModel.sync()` refuse tant que les deux
ne sont pas vrais.

## Ce qui reste ouvert

- **La bascule de l'app vers `api.ontbible.com`.** `ONTAPIBaseURL` pointe encore
  l'adresse `execute-api` ; les deux répondent, et le changement se fait avec
  une publication.
- **Le `.p8` d'Apple n'existe qu'en un exemplaire.** Le perdre demande d'en
  créer un autre et de redéployer ; perdre `TF_VAR_jwt_secret` déconnecte tout
  le monde d'un coup. Les deux méritent leur place dans un gestionnaire de mots
  de passe, pas seulement sur ce disque.
