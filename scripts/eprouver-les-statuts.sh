#!/usr/bin/env bash
#
# Un statut se **demande**, il ne se compare pas.
#
#   ./scripts/eprouver-les-statuts.sh
#
# ## Le défaut que ce contrôle tient
#
# `Status` a gagné une variante le 9 décembre 2026 — `atelier`, les unités de
# `in-writing/` qui ne sortent pas. Un `switch` exhaustif a alors rougi dans les
# deux `SchemaMapping`, comme voulu.
#
# Mais **quatre comparaisons n'ont rien dit** :
#
#     BibleTab.swift:623        if stub.status == .brouillon
#     ChapterView.swift:715     if chapter.status == .brouillon
#     ReferencePicker.swift:301 brouillon: unite.status == .brouillon
#     ReferencePicker.kt:364    if (unite.status == Status.BROUILLON)
#
# Chacune rend `false` pour `atelier`. L'unité non relue s'affichait donc sans
# son avertissement, et le compilateur restait muet — comparer deux statuts est
# légitime en soi.
#
# ## Ce contrôle ne porte pas la sûreté
#
# La sûreté est portée par les propriétés exhaustives — `faitReference`,
# `porteUnAvertissement`, `avertissement`, `publiable` — chacune un `switch` que
# le compilateur garde. Un statut neuf ne compile pas tant qu'on n'a pas dit ce
# qu'il implique.
#
# Ce script tient la **convention** : passer par la question plutôt que par la
# comparaison. Il ne devient légitime que parce que l'alternative existe ; posé
# seul, il aurait interdit un usage sans en offrir d'autre.
#
# Et il mesure la façon d'écrire, ce qui est sa limite connue : une variable
# intermédiaire, un `if case`, un `when` ailleurs lui échappent. Il réduit la
# surface, il ne la ferme pas. C'est pourquoi il vient **après** le `switch`, et
# non à sa place.

set -euo pipefail
cd "$(dirname "$0")/.."

# Les fichiers qui ont le droit de comparer : ceux qui **définissent** les
# questions. Nommés, et non devinés par un motif de chemin — un motif grandit
# tout seul.
readonly PERMIS=(
  "app/Packages/ONTKit/Sources/ONTKit/Corpus/Corpus.swift"
  "android/ontkit/src/main/kotlin/com/labibleont/ont/kit/corpus/Corpus.kt"
  "app/Packages/ONTData/Sources/ONTData/Bundle/SchemaMapping.swift"
  "android/ontdata/src/main/kotlin/com/labibleont/ont/data/bundle/SchemaMapping.kt"
)

# Les motifs d'une comparaison de statut, hors commentaire.
#
# `grep -n` puis un filtre sur les lignes de commentaire : un `//` ou un `*` en
# tête. Sans ce filtre, la documentation qui *cite* le défaut qu'elle corrige
# ferait rougir le contrôle — et on apprendrait à ne plus l'écrire.
readonly MOTIF='(==|!=) *(\.locked|\.brouillon|\.atelier|Status\.(LOCKED|BROUILLON|ATELIER))'

fautes=0
while IFS= read -r fichier; do
  permis=false
  for p in "${PERMIS[@]}"; do
    [[ "$fichier" == "$p" ]] && permis=true && break
  done
  $permis && continue

  # Les épreuves ont le droit de comparer : elles vérifient précisément qu'un
  # statut donné est bien celui qu'on attend, et une question ne le dirait pas.
  [[ "$fichier" == *"/Tests/"* || "$fichier" == *"/test/"* ]] && continue

  lignes="$(grep -nE "$MOTIF" "$fichier" 2>/dev/null \
    | grep -vE '^[0-9]+: *(//|\*|/\*)' || true)"

  if [[ -n "$lignes" ]]; then
    if (( fautes == 0 )); then
      echo "::error::Un statut se demande, il ne se compare pas." >&2
      echo >&2
    fi
    echo "  $fichier" >&2
    printf '    %s\n' "$lignes" >&2
    fautes=$((fautes + 1))
  fi
done < <(git ls-files '*.swift' '*.kt')

if (( fautes > 0 )); then
  cat >&2 <<'AIDE'

Une comparaison rend `false` pour tout statut qu'elle ne nomme pas — donc une
unité non relue passerait sans son avertissement, sans que rien ne rougisse.

Employer la question, qui est un switch exhaustif :

    status.faitReference          le texte fait-il référence ?
    status.porteUnAvertissement   faut-il avertir le lecteur ?
    status.avertissement          ce que l'avertissement dit (String?)
    status.publiable              peut-il être servi au public ?

Elles vivent dans ONTKit/Corpus/Corpus.swift et ontkit/corpus/Corpus.kt. Une
question qui manque s'y ajoute — c'est l'endroit où le compilateur la garde.
AIDE
  exit 1
fi

echo "✓ aucun statut comparé hors des quatre fichiers qui les définissent"
