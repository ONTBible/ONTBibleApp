#!/usr/bin/env bash
#
# Le corpus d'atelier qui est servi, et le cliquet qui l'empêche de reculer.
#
#   . "$RACINE/scripts/workshop-corpus.sh"
#   fetch_served_workshop <dossier> <fonction> <région>   copie le corpus servi
#                                                         (et `preview/`, s'il est servi)
#   pick_workshop_package <local> <servi> <état>          lequel embarquer
#   refuse_workshop_shrink <candidat> <référence>         le cliquet de l'empaquetage
#   fetch_served_channel <dossier> <canal> <fonction> <région>
#                                                         le paquet servi sur un canal :
#                                                         l'objet S3, sinon le zip (#605)
#   fetch_ratchet_reference <dossier> <canal> <fonction> <région>
#                                                         ce à quoi le cliquet compare
#   refuse_package_from_other_branch <dossier> <canal>    un paquet local d'une autre branche
#
# La sourcer pose aussi l'identité AWS du projet, `AWS_PROFILE=ont`, quand
# aucune n'est posée et hors CI — voir « L'identité AWS » plus bas.
#
# ## Pourquoi
#
# Le 10 décembre 2026, la production servait 225 unités d'atelier, dont 183
# n'existent que dans le dépôt privé du vault. Deux chemins les auraient
# retirées sans un mot :
#
# - **un empaquetage depuis la référence par défaut.** `empaqueter-l-atelier.sh`
#   lisait `HEAD` du vault public : un vault sur `main` rendait un atelier
#   amputé, et l'écrivait par-dessus le bon ;
# - **un déploiement par la CI**, qui n'embarquait aucun corpus : le premier
#   déploiement réussi aurait fait répondre `503` à `GET /atelier`.
#
# Les deux se corrigent aussi à la source. Mais un cliquet ne dépend pas de qui
# a raison sur la source — mauvaise référence, clone neuf, filtre trop large :
#
# > **On ne sert jamais moins que ce qui est servi, sans l'avoir demandé.**
#
# ## Où vit la vérité
#
# Dans le paquet de la Lambda elle-même : `aws lambda get-function` rend une
# adresse signée vers l'archive en service. Ni un dossier local, qui peut être
# périmé ou absent, ni un stockage à part, qui serait une seconde vérité. Le
# rôle de déploiement de la CI porte déjà `lambda:GetFunction`.
#
# `ONT_ALLOW_WORKSHOP_REGRESSION=1` lève les refus, pour un retrait voulu.

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  echo "workshop-corpus.sh se source, il ne se lance pas :" >&2
  echo "  . scripts/workshop-corpus.sh" >&2
  exit 64
fi

# ## L'identité AWS : celle de l'ONT, comme Terraform
#
# `backend/terraform/main.tf` pose l'identité du projet : le profil `ont`,
# « surtout pas celle de Pinkha », bornée aux ressources `ont-*`. Ces scripts,
# eux, appelaient `aws` avec le profil par défaut du poste — une autre
# identité, qui ne lit pas le bucket de l'atelier. Depuis le passage à S3
# (#605), un déploiement lancé ainsi se faisait refuser en annonçant un atelier
# amputé, là où il n'y avait qu'un accès refusé. Mesuré le 11 décembre 2026.
#
# On aligne les scripts sur Terraform, sans rien écraser :
#
#   AWS_PROFILE déjà posé       il l'emporte, toujours
#   AWS_ACCESS_KEY_ID posé      des identifiants explicites : on ne pose rien
#   en CI (GITHUB_ACTIONS)      le rôle OIDC fournit l'identité, et un profil
#                               nommé y serait introuvable
#   sinon                       AWS_PROFILE=ont
if [ -z "${AWS_PROFILE:-}" ] && [ -z "${AWS_ACCESS_KEY_ID:-}" ] && [ -z "${GITHUB_ACTIONS:-}" ]; then
  export AWS_PROFILE=ont
fi

# Copie dans <dossier> le corpus d'atelier que la Lambda sert en ce moment.
#
#   0  copié
#   3  le paquet servi n'en porte pas — l'état normal d'un backend sans atelier
#   1  panne : AWS, téléchargement, archive illisible
fetch_served_workshop() {
  local dest="$1" function_name="$2" region="$3"
  local work url result=0
  work="$(mktemp -d)"
  # L'adresse porte une signature : elle ne s'affiche jamais.
  if ! url="$(aws lambda get-function --function-name "$function_name" \
        --region "$region" --query 'Code.Location' --output text 2>/dev/null)" \
     || [ -z "$url" ] || [ "$url" = "None" ]; then
    result=1
  elif ! curl -fsS -o "$work/served.zip" "$url" 2>/dev/null; then
    result=1
  elif ! unzip -Z1 "$work/served.zip" >"$work/entries" 2>/dev/null; then
    result=1
  else
    # **Le canal d'essai, quand il est servi** : `preview/`, à côté du publié.
    # Deux canaux, décision de Gloire du 11 décembre 2026. Copié pour lui-même
    # et avant le publié : un déploiement qui l'ignorerait le retirerait sans
    # un mot, exactement le défaut que ce fichier existe pour empêcher.
    if grep -qx 'preview/atelier-manifeste.json' "$work/entries" \
       && grep -qx 'preview/atelier.json.gz' "$work/entries"; then
      mkdir -p "$dest"
      unzip -q -o "$work/served.zip" preview/atelier.json.gz preview/atelier-manifeste.json \
        -d "$dest" 2>/dev/null || result=1
    fi
    if [ "$result" = 0 ]; then
      if ! grep -qx 'atelier-manifeste.json' "$work/entries" \
         || ! grep -qx 'atelier.json.gz' "$work/entries"; then
        result=3
      else
        mkdir -p "$dest"
        unzip -q -o "$work/served.zip" atelier.json.gz atelier-manifeste.json \
          -d "$dest" 2>/dev/null || result=1
      fi
    fi
  fi
  rm -rf "$work"
  return "$result"
}

# Le bucket des deux canaux (#605) : `ONT_ATELIER_BUCKET`, sinon le nom que le
# Terraform lui donne, `ont-atelier-<compte>`. Rien n'est lu dans l'état
# Terraform, qui vit sur un seul poste.
workshop_bucket() {
  if [ -n "${ONT_ATELIER_BUCKET:-}" ]; then
    echo "$ONT_ATELIER_BUCKET"
    return 0
  fi
  local account
  account="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)" || return 1
  { [ -n "$account" ] && [ "$account" != "None" ]; } || return 1
  echo "ont-atelier-$account"
}

# La clé S3 d'un canal : le nom de sa branche dans le dépôt privé.
workshop_channel_key() {
  case "$1" in
    published) echo "lambda-atelier/atelier.json.gz" ;;
    preview) echo "lambda-atelier-essai/atelier.json.gz" ;;
    *) return 1 ;;
  esac
}

# Copie dans <dossier> le paquet **servi** sur un canal — `published` ou
# `preview` — et le manifeste qui le décrit.
#
# Depuis #605, la Lambda sert l'objet S3 du canal quand il existe, et le paquet
# de son zip sinon. Le cliquet doit lire **la même chose** : comparer au zip
# seul laisserait passer un paquet plus petit que ce que S3 sert déjà.
#
#   0  copié
#   3  rien n'est servi sur ce canal
#   1  on ne sait pas — S3 ou la Lambda illisibles : on ne retire rien
fetch_served_channel() {
  local dest="$1" channel="$2" function_name="$3" region="$4"
  local key bucket work result
  key="$(workshop_channel_key "$channel")" || return 1
  work="$(mktemp -d)"
  if bucket="$(workshop_bucket)"; then
    if aws s3api get-object --bucket "$bucket" --key "$key" --region "$region" \
         --output json "$work/atelier.json.gz" >"$work/tete.json" 2>"$work/erreur"; then
      mkdir -p "$dest"
      if python3 - "$work/tete.json" "$dest/atelier-manifeste.json" <<'MANIFESTE'
import json, sys
meta = json.load(open(sys.argv[1])).get("Metadata", {})
if not str(meta.get("unites", "")).isdigit():
    sys.exit(1)
manifeste = {"genere": meta.get("genere", ""), "unites": int(meta["unites"])}
for champ in ("branche", "commit"):
    if meta.get(champ):
        manifeste[champ] = meta[champ]
json.dump(manifeste, open(sys.argv[2], "w"))
MANIFESTE
      then
        mv "$work/atelier.json.gz" "$dest/atelier.json.gz"
        rm -rf "$work"
        return 0
      fi
      rm -rf "$work"
      return 1
    elif grep -q NoSuchBucket "$work/erreur"; then
      # Une erreur de configuration, pas un canal vide : comparer au zip
      # laisserait passer un paquet plus petit que ce que S3 servira.
      echo "✗ le bucket $bucket n'existe pas — appliquer le Terraform, ou corriger ONT_ATELIER_BUCKET" >&2
      rm -rf "$work"
      return 1
    elif ! grep -q -E 'NoSuchKey|\(404\)|Not Found' "$work/erreur"; then
      # Refus d'accès, réseau, région : le dire. Sans ça, l'appelant annonce un
      # atelier amputé là où il n'y a qu'un accès refusé. Le code seul : le
      # message d'AWS porte des ARN, et le journal de la CI est public.
      local code
      code="$(grep -o -E '\(([A-Za-z]+|[0-9]{3})\)' "$work/erreur" | head -1 | tr -d '()')" || true
      echo "✗ lecture S3 du canal $channel en échec : ${code:-erreur sans code} — l'identité AWS employée lit-elle le bucket de l'atelier ? Sur un poste : AWS_PROFILE=ont" >&2
      rm -rf "$work"
      return 1
    fi
  fi
  # Rien dans S3 pour ce canal, ou pas encore de bucket : la Lambda sert son zip.
  if fetch_served_workshop "$work/zip" "$function_name" "$region"; then result=0; else result=$?; fi
  if [ "$result" != 1 ]; then
    local source_dir="$work/zip"
    [ "$channel" = preview ] && source_dir="$work/zip/preview"
    if [ -f "$source_dir/atelier.json.gz" ] && [ -f "$source_dir/atelier-manifeste.json" ]; then
      mkdir -p "$dest"
      cp "$source_dir/atelier.json.gz" "$source_dir/atelier-manifeste.json" "$dest/"
      result=0
    else
      result=3
    fi
  fi
  rm -rf "$work"
  return "$result"
}

# Le paquet auquel le cliquet compare un nouveau paquet de ce canal.
#
# Le servi du canal. **Pour un essai qui n'existe nulle part, le publié** : le
# compte d'essai le recevait jusque-là, et un essai plus petit le ferait reculer.
#   codes : ceux de `fetch_served_channel`
fetch_ratchet_reference() {
  local dest="$1" channel="$2" function_name="$3" region="$4" status
  if fetch_served_channel "$dest" "$channel" "$function_name" "$region"; then return 0; else status=$?; fi
  if [ "$status" = 3 ] && [ "$channel" = preview ]; then
    if fetch_served_channel "$dest" published "$function_name" "$region"; then return 0; else return $?; fi
  fi
  return "$status"
}

# Un paquet **local** dit-il la branche de son canal ?
#
# Le déploiement embarque `dist-atelier/` et `dist-atelier/preview/` dans le
# zip de la Lambda, qui reste le repli de S3. Un essai rangé par erreur dans
# `dist-atelier/` y partirait sur le canal publié, et les testeurs le
# recevraient à chaque repli. Même garde que `publish-workshop.sh`.
#
#   0  il dit la branche du canal — ou il n'y a pas de paquet local
#   1  il ne la dit pas, ou en dit une autre
refuse_package_from_other_branch() {
  local dir="$1" channel="$2" expected found
  [ -f "$dir/atelier-manifeste.json" ] || return 0
  expected="$(workshop_channel_branch "$channel")" || return 1
  found="$(workshop_field "$dir/atelier-manifeste.json" branche)" || {
    echo "✗ manifeste illisible : $dir" >&2
    return 1
  }
  if [ -z "$found" ]; then
    echo "✗ le paquet de $dir ne dit pas sa branche — réempaqueter avec empaqueter-l-atelier.sh, ou le retirer" >&2
    return 1
  fi
  if [ "$found" != "$expected" ]; then
    echo "✗ le paquet de $dir vient de $found : il ne part pas sur le canal $channel, qui sert $expected" >&2
    return 1
  fi
}

# La branche du dépôt privé dont un canal est tiré.
workshop_channel_branch() {
  case "$1" in
    published) echo "lambda-atelier" ;;
    preview) echo "lambda-atelier-essai" ;;
    *) return 1 ;;
  esac
}

# Un champ du manifeste. Échoue sur un JSON illisible ; un champ absent rend
# une chaîne vide, et c'est à l'appelant de dire si elle lui suffit.
workshop_field() {
  python3 -c '
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8")).get(sys.argv[2], ""))
except Exception:
    sys.exit(1)
' "$1" "$2"
}

# Le nombre d'unités d'un manifeste, ou un échec s'il n'en porte pas.
workshop_units() {
  local units
  units="$(workshop_field "$1" unites)" || return 1
  case "$units" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s\n' "$units"
}

# Lequel embarquer dans un déploiement. Écrit le dossier choisi sur stdout,
# rien pour aucun ; rend non-zéro pour refuser le déploiement.
#
#   le servi est illisible     refuser : on ne sait pas ce qu'on retirerait
#   rien n'est servi           le local, s'il existe
#   aucun local                le servi
#   le local est plus ancien   le servi — le local est périmé
#   le local est plus petit    refuser — un recul se demande
#   sinon                      le local — c'est une mise à jour
pick_workshop_package() {
  local local_dir="$1" served_dir="$2" served_status="$3"
  local allow="${ONT_ALLOW_WORKSHOP_REGRESSION:-}"
  local has_local=0
  if [ -f "$local_dir/atelier.json.gz" ] && [ -f "$local_dir/atelier-manifeste.json" ]; then
    has_local=1
  fi

  case "$served_status" in
    0) ;;
    3)
      if [ "$has_local" = 1 ]; then echo "$local_dir"; fi
      return 0 ;;
    *)
      if [ "$allow" = 1 ]; then
        if [ "$has_local" = 1 ]; then echo "$local_dir"; fi
        return 0
      fi
      echo "✗ le corpus d'atelier servi est illisible : ce déploiement pourrait le retirer sans le savoir" >&2
      return 1 ;;
  esac

  if [ "$has_local" = 0 ]; then echo "$served_dir"; return 0; fi

  local local_units served_units local_date served_date
  local_units="$(workshop_units "$local_dir/atelier-manifeste.json")" \
    || { echo "✗ manifeste d'atelier local illisible : $local_dir" >&2; return 1; }
  served_units="$(workshop_units "$served_dir/atelier-manifeste.json")" \
    || { echo "✗ manifeste d'atelier servi illisible" >&2; return 1; }
  local_date="$(workshop_field "$local_dir/atelier-manifeste.json" genere)" || local_date=""
  served_date="$(workshop_field "$served_dir/atelier-manifeste.json" genere)" || served_date=""

  # Des estampilles ISO 8601 en UTC se comparent comme des chaînes.
  if [[ "$local_date" < "$served_date" ]] && [ "$allow" != 1 ]; then
    echo "  (corpus local du ${local_date:-?}, plus ancien que celui servi du $served_date : on garde celui en service)" >&2
    echo "$served_dir"
    return 0
  fi
  if [ "$local_units" -lt "$served_units" ] && [ "$allow" != 1 ]; then
    echo "✗ le corpus d'atelier local compte $local_units unités, celui qui est servi $served_units." >&2
    echo "  Un atelier ne recule pas sans qu'on le demande : ONT_ALLOW_WORKSHOP_REGRESSION=1" >&2
    return 2
  fi
  echo "$local_dir"
}

# Le cliquet de l'empaquetage : un nouveau corpus ne compte pas moins d'unités
# que la référence — le servi, ou à défaut le paquet local précédent.
refuse_workshop_shrink() {
  local candidate="$1" reference="$2"
  local new_units old_units
  new_units="$(workshop_units "$candidate")" \
    || { echo "✗ manifeste du nouveau corpus illisible : $candidate" >&2; return 1; }
  old_units="$(workshop_units "$reference")" \
    || { echo "✗ manifeste de référence illisible : $reference" >&2; return 1; }
  if [ "$new_units" -lt "$old_units" ] && [ "${ONT_ALLOW_WORKSHOP_REGRESSION:-}" != 1 ]; then
    echo "✗ ce corpus compte $new_units unités d'atelier ; la référence en compte $old_units." >&2
    echo "  Mauvaise référence du vault, clone neuf, filtre trop large ?" >&2
    echo "  Un atelier ne recule pas sans qu'on le demande : ONT_ALLOW_WORKSHOP_REGRESSION=1" >&2
    return 2
  fi
}
