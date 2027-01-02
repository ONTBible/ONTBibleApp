# La fiche App Store — `fiche.json`

Ce que la page App Store de La Bible ONT dit, écrit ici pour qu'il **se relise
en diff, se corrige en pull request, et ne se perde pas**. `pommier` le pousse
(`listing push`, `submit`) ; `scripts/engendrer-la-fiche.py` y met d'abord le
compte des livres (`{{phrase}}`), lu dans le corpus.

Le JSON ne porte pas de commentaires. Ce qui suit est la prose que
`fiche.py` et `soumettre.py` portaient à côté de ces valeurs — rien de tout
cela n'est dans la documentation d'Apple.

## Les champs

| champ | ce qu'il faut savoir |
|---|---|
| `subtitle` | vit sur la **fiche d'app** (`appInfoLocalizations`), pas sur la version : il ne change pas d'une version à l'autre, et ne se pose que sur une fiche d'app **modifiable** — sur celle en vente, Apple répond « The field 'subtitle' can not be modified in the current state » |
| `promotional_text` | **le seul champ qui change sans repasser en revue.** Apple le met à jour sur la fiche en vente, le jour même, sans build ni soumission. Un champ qu'on peut corriger le jour où l'on voit qu'il ne va pas — les autres, non |
| `whats_new` | **obligatoire dès la deuxième version, interdit sur la première** : Apple refuse les deux cas, par une erreur qui ne nomme pas le champ. Une version absente du tableau reçoit `default` — une ligne vraie, plutôt qu'un texte inventé pour remplir |
| `review.notes` | la réponse aux sept points de la Guideline 2.1 qui a fait approuver la 1.0. **Jamais remplacées** : `submit` ne les sème que dans un champ vide — ce qu'une main a écrit vaut mieux que ce qu'une constante suppose |
| `review.contact_*` | sans contact, la soumission est refusée par un 409 muet (« This resource cannot be reviewed »). Le courriel et le téléphone sont des **secrets** (`$ASC_CONTACT_EMAIL`, `$ASC_CONTACT_TELEPHONE`) : ce dépôt est public. Téléphone au format international (« +33 6 … ») |

`content_rights` vaut `USES_THIRD_PARTY_CONTENT` depuis la 1.1.0 (décision de
Gloire) : l'app affiche des éditions de l'hébreu et du grec sous licence, et les
crédite.

**Les longueurs** (`subtitle` 30, `promotional_text` 170, `keywords` 100,
`description` et `whats_new` 4000) sont vérifiées par `pommier` **avant**
l'envoi : un dépassement est refusé par Apple sans nommer ni le champ ni la
limite.

### Les nouveautés : deux règles différentes

- `listing push` (le workflow **Fiche**) écrit les nouveautés de la version,
  comme `fiche.py` le faisait.
- `submit` (la **Livraison**) ne les pose **que sur un champ vide**, comme
  `soumettre.py` : il ne remplace jamais un texte déjà là.

`whats_new."1.0.7"` est le texte que `soumettre.py` gardait en filet : il nomme
1.0.6 comme version précédente, il est donc celui de 1.0.7. En `default`, il
mentirait dès la version suivante.

## Les captures — `screenshots`

| type d'affichage | dossier | ce qu'il faut savoir |
|---|---|---|
| `APP_IPHONE_67` | `app/Captures/iphone-6.9` | Apple redimensionne lui-même pour les écrans plus petits |
| `APP_IPAD_PRO_3GEN_129` | `app/Captures/ipad-13` | idem |
| `APP_IPHONE_DUO` | `app/Captures/iphone-duo` | **un pari.** Ni la référence d'Apple ni sa spec OpenAPI ne documentent ce type ; des mainteneurs d'outils tiers rapportent qu'il est accepté pour l'écran externe. Si Apple le refuse, la fiche se pousse à la main en secours |
| `APP_DESKTOP` | `app/Captures/mac` | **le Mac n'a qu'un format**, et pas de simulateur : l'app y tourne nativement, la capture est celle de la vraie fenêtre. 1440 × 900 points en Retina donnent 2880 × 1800, l'une des quatre tailles acceptées |

Une version en préparation **hérite des captures de la précédente** : `pommier`
supprime le jeu d'un type avant d'en poser un neuf, au lieu de l'empiler (Apple
refuserait, ou servirait l'ancien). Contrairement aux images de l'Asset
Library, une capture exige son empreinte MD5 — `pommier` la calcule.

## Ce que l'API n'expose pas

À faire à la main dans App Store Connect, sans quoi la soumission est refusée :

- les étiquettes de confidentialité (Trust & Safety → App Privacy) ;
- le statut de commerçant (Business → Trader Status).

## L'événement intégré — `evenement.json`

La carte « Mise à jour » que l'App Store montre dans la fiche et dans les
recherches. Décidé par Gloire le 16 décembre 2026 ; depuis le 2 janvier 2027,
**chaque version livrée a le sien**, et il dure jusqu'à la suivante.

| | |
|---|---|
| quand | à chaque version, correctif compris (`when: always`) |
| durée | 31 jours, le maximum d'Apple ; on arrête le précédent quand le neuf commence |
| textes | titre 30 caractères, court 50, long 120 — en français, la seule langue de la fiche |
| lien | l'écran dont parle la version — `ont://onglet/recents` pour la 1.1.1 |
| visuels | `evenement/carte.png`, 1920×1080, et `evenement/detail.png`, 1080×1920 |

**Les visuels montrent la nouveauté de la version** : la Bible imprimée en 3D
pour la 1.1.0 (`scripts/render-printed-bible.sh event app/AppStore/evenement`),
les cartes de Lectures pour la 1.1.1 (`scripts/event-images.py`, depuis les
captures brutes). Sans texte dans
l'image : Apple écrit le titre en bas. S'ils manquaient, la livraison le dirait
par un avertissement et la version partirait quand même en revue.

`pommier event push` dépose l'événement dans la soumission iOS ouverte sans
l'envoyer ; `pommier submit` envoie ensuite les deux ensemble. Pour voir ce
qui partirait, sans rien écrire :

    pommier event push -f app/AppStore/evenement.json --version 1.1.0 --dry-run

## `updates.json` — l'historique des mises à jour

Le site l'affiche (`ontbible.com/<langue>/updates`, lu sur la branche
`webapp`), et la livraison en tire les notes des testeurs. Du plus récent au
plus ancien.

| quand | quoi faire |
|---|---|
| **avant** une promotion vers `beta-test` | ajouter une entrée `beta` datée : sans entrée nouvelle, la livraison refuse avant de téléverser |
| à une version nouvelle | ajouter son entrée `app-store` **sans** `date` : elle n'est pas en vente |
| en écrivant cette entrée | dater l'entrée `app-store` précédente, qu'Apple ne datera plus |

Une date `app-store` est celle de la **sortie**, lue dans l'historique des
versions de la page publique de l'App Store — pas celle de création de la
version. Une seule entrée `beta` par jour et par version, et pas d'entrée pour
un envoi sans rien de visible.

Texte nu, en français, pour un lecteur. Ce fichier est public : rien qui ne le
soit déjà. `scripts/beta-notes.py --check` en tient la forme, et la CI le lance.
