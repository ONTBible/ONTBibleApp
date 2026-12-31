#!/usr/bin/env bash
#
# Un script Python qui importe un paquet tiers le **déclare**.
#
#   ./scripts/eprouver-les-dependances-python.sh
#
# ## Le défaut que ce contrôle tient
#
# Quatre scripts importaient `yaml` ou `PIL` sans rien déclarer, et marchaient —
# par accident. `/opt/homebrew/bin/python3` porte Pillow 13.0.0 ;
# `/usr/bin/python3` n'a aucun paquet, et PEP 668 lui interdit d'en recevoir.
# La chance tenait à l'ordre du `PATH` de qui appelle.
#
#   Un script qui marche parce qu'un paquet se trouve là n'est pas un script qui
#   déclare ce qu'il lui faut.
#
# `eprouver-la-ci.py` est le cas instructif : son défaut ne se voyait **que hors
# de la CI**, c'est-à-dire là où personne ne regarde un contrôle de CI. L'étape
# du workflow lui montait un venv et y posait `pyyaml` — la déclaration existait
# donc, dans le workflow, pas dans le script. Deux endroits pour une même chose,
# et c'est celui qui ne tourne jamais chez l'auteur qui la portait.
#
# ## Ce que le contrôle demande
#
# Pour tout `*.py` suivi par git : si ses imports de tête nomment un module
# absent de la bibliothèque standard et absent du dépôt, le fichier doit porter
# un bloc PEP 723 (`# /// script`) qui déclare le paquet correspondant.
#
# ## Aucune exemption
#
# `.github/scripts/` en a eu une : il déclarait **ensemble**, dans
# `exigences.txt`, des versions épinglées pour les trois paquets qui
# manipulaient la clé privée Apple. Le contrôle vérifiait que ce fichier
# existait encore, pour que l'exemption ne survive pas à son motif.
#
# PR #431 a remplacé ces scripts par `pommier`, un binaire Rust : le dossier
# ne porte plus aucun `.py`, et `exigences.txt` est parti avec eux. Le motif
# ayant disparu, l'exemption est partie dans la même PR — c'est ce que le
# contrôle demandait en échouant.
#
#   Une règle juste par sa valeur et fausse par son motif se tient jusqu'au jour
#   où le motif compte.
#
# ## Sa limite, écrite ici plutôt que découverte
#
# Il lit les imports de **tête** par motif. Un `import` dans une fonction, un
# `importlib.import_module`, un nom construit à l'exécution lui échappent. Il
# réduit la surface, il ne la ferme pas.

set -euo pipefail
cd "$(dirname "$0")/.."

# La correspondance module importé → paquet à déclarer. Nommée : `PIL` ne se
# devine pas depuis `pillow`, ni `yaml` depuis `pyyaml`.
paquet_de() {
  case "$1" in
    PIL)          echo "pillow" ;;
    yaml)         echo "pyyaml" ;;
    jwt)          echo "pyjwt" ;;
    requests)     echo "requests" ;;
    cryptography) echo "cryptography" ;;
    *)            echo "$1" ;;
  esac
}

fautes=0
while IFS= read -r fichier; do
  # Les imports de tête, hors de toute indentation : un import indenté est
  # conditionnel, et le script a prévu son absence.
  modules="$(grep -oE '^(import|from) [A-Za-z_][A-Za-z0-9_]*' "$fichier" 2>/dev/null \
    | awk '{print $2}' | sort -u || true)"
  [[ -n "$modules" ]] || continue

  declares="$(sed -n '/^# \/\/\/ script/,/^# \/\/\//p' "$fichier" | tr 'A-Z' 'a-z' || true)"

  while IFS= read -r module; do
    [[ -n "$module" ]] || continue
    # De la bibliothèque standard ? On demande au python, on ne tient pas de liste.
    if python3 -c "import sys; sys.exit(0 if '$module' in sys.stdlib_module_names else 1)" 2>/dev/null; then
      continue
    fi
    # Un module du dépôt, à côté du fichier ou atteint par sys.path ?
    dossier="$(dirname "$fichier")"
    if [[ -f "$dossier/$module.py" || -d "$dossier/$module" ]] \
       || git ls-files --error-unmatch "scripts/$module.py" >/dev/null 2>&1; then
      continue
    fi

    paquet="$(paquet_de "$module")"
    if ! grep -qi -- "\"$paquet\"" <<<"$declares"; then
      if (( fautes == 0 )); then
        echo "::error::Un script Python qui importe un paquet tiers le déclare." >&2
        echo >&2
      fi
      echo "  $fichier" >&2
      echo "      importe \`$module\` sans déclarer \`$paquet\`" >&2
      fautes=$((fautes + 1))
    fi
  done <<<"$modules"
done < <(git ls-files '*.py')

if (( fautes > 0 )); then
  cat >&2 <<'AIDE'

Le remède est un en-tête PEP 723, et un shebang qui le fait lire :

    #!/usr/bin/env -S uv run --quiet --script
    # /// script
    # requires-python = ">=3.11"
    # dependencies = ["pillow"]
    # ///

`uv` monte alors l'environnement au lancement, et le script marche depuis
n'importe où — y compris par son alias, qui l'appelle par son chemin.

Et il ne faut PAS déclarer la même chose dans l'étape de CI qui l'appelle :
deux endroits pour une dépendance, c'est celui qui ne tourne jamais chez
l'auteur qui finira par la porter seul.
AIDE
  exit 1
fi

echo "✓ chaque script Python déclare les paquets tiers qu'il importe"
