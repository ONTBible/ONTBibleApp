#!/usr/bin/env bash
#
# `simulateur-jetable.sh` ne rend que le simulateur qu'il a créé — éprouvé.
#
#   ./scripts/test-disposable-simulator.sh
#   ONT_SCRIPT_SOUS_EPREUVE=<autre version> ./scripts/test-disposable-simulator.sh
#
# ## Pourquoi
#
# Le 10 décembre 2026 au soir, deux sessions ont pris un simulateur chacune et
# se les sont supprimés l'une l'autre : la marque était un fichier commun, et
# `--prendre` empruntait un `ONT SIM` existant. Une campagne est morte à 128
# épreuves sur 285, l'autre en `TEST FAILED` sans épreuve rouge.
#
# ## Ce qu'on mesure
#
# Un faux `xcrun`, en tête du `PATH`, tient un registre d'appareils dans un
# dossier temporaire. Aucun vrai simulateur n'est créé : l'épreuve dure une
# seconde et tourne partout, CI comprise.
#
#   1. deux `--prendre` **qui se chevauchent** rendent deux UDID distincts ;
#   2. le `--rendre` de l'un, par `$SIM_UDID` et sans argument — l'usage du
#      `trap` d'`eprouver-l-app.sh` —, ne supprime que le sien ;
#   3. le `--rendre` de l'autre supprime le sien ensuite ;
#   4. deux `--prendre` **lancés en même temps** ne se marchent pas dessus ;
#   5. un `ONT SIM` qui n'a pas été pris — celui de l'auteur — n'est jamais
#      emprunté ni rendu, même désigné par `$SIM_UDID` ; le nôtre prend alors
#      un autre nom.
#
# Rougit contre la version d'avant le correctif, sur 1 et 5 (emprunt), 2 et 4
# (marque commune) — mesuré à l'écriture :
#
#   git show <avant>:scripts/simulateur-jetable.sh > /tmp/avant.sh
#   ONT_SCRIPT_SOUS_EPREUVE=/tmp/avant.sh ./scripts/test-disposable-simulator.sh

set -euo pipefail

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="${ONT_SCRIPT_SOUS_EPREUVE:-$RACINE/scripts/simulateur-jetable.sh}"

BAC="$(mktemp -d)"
trap 'rm -rf "$BAC"' EXIT
mkdir -p "$BAC/bin" "$BAC/tmp"
echo '{}' > "$BAC/appareils.json"

cat > "$BAC/bin/xcrun" <<'FAUX'
#!/usr/bin/env python3
"""Un `xcrun simctl` de pacotille : un registre JSON, verrouillé."""
import fcntl, json, os, sys, uuid

registre = os.environ["FAUX_XCRUN_REGISTRE"]
args = sys.argv[1:]
if args[:1] != ["simctl"]:
    sys.exit(f"faux xcrun : {args} non pris en charge")
cmd, rest = args[1], args[2:]

with open(registre + ".verrou", "w") as verrou:
    fcntl.flock(verrou, fcntl.LOCK_EX)
    with open(registre) as f:
        appareils = json.load(f)
    code, sortie = 0, ""
    if cmd == "list":
        sortie = json.dumps({"devices": {"faux-runtime": [
            {"name": n, "udid": u, "state": "Shutdown"} for u, n in appareils.items()]}})
    elif cmd == "create":
        u = str(uuid.uuid4()).upper()
        appareils[u] = rest[0]
        sortie = u
    elif cmd == "rename":
        if rest[0] not in appareils:
            code = 1
        else:
            appareils[rest[0]] = rest[1]
    elif cmd == "shutdown":
        code = 0 if rest[0] in appareils else 1
    elif cmd == "delete":
        code = 0 if appareils.pop(rest[0], None) is not None else 1
    else:
        sys.exit(f"faux xcrun : simctl {cmd} non pris en charge")
    with open(registre, "w") as f:
        json.dump(appareils, f)
if sortie:
    print(sortie)
sys.exit(code)
FAUX
chmod +x "$BAC/bin/xcrun"

export PATH="$BAC/bin:$PATH"
export FAUX_XCRUN_REGISTRE="$BAC/appareils.json"
export TMPDIR="$BAC/tmp"
unset SIM_UDID ONT_SIM_NOM

ECHECS=0
echoue() { echo "  ✘ $*"; ECHECS=$((ECHECS + 1)); }
reussit() { echo "  ✔ $*"; }

existe() {
  python3 -c "import json,sys; sys.exit(0 if sys.argv[1] in json.load(open(sys.argv[2])) else 1)" \
    "$1" "$FAUX_XCRUN_REGISTRE"
}

nom_de() {
  python3 -c "import json,sys; print(json.load(open(sys.argv[2])).get(sys.argv[1], ''))" \
    "$1" "$FAUX_XCRUN_REGISTRE"
}

# `--prendre` imprime `export SIM_UDID='…'` ; on n'en garde que l'UDID.
prendre() { "$SCRIPT" --prendre 2>/dev/null | sed -n "s/^export SIM_UDID='\(.*\)'$/\1/p"; }

echo "→ $SCRIPT"

# ── 1 à 3 : deux prises qui se chevauchent ─────────────────────────────────
A="$(prendre)"
B="$(prendre)"
if [ -n "$A" ] && [ -n "$B" ] && [ "$A" != "$B" ]; then
  reussit "deux prises qui se chevauchent rendent deux simulateurs"
else
  echoue "deux prises qui se chevauchent partagent un simulateur (${A:0:8} / ${B:0:8})"
fi

SIM_UDID="$A" "$SCRIPT" --rendre >/dev/null
if ! existe "$A" && existe "$B"; then
  reussit "le --rendre de A ne supprime que A"
else
  echoue "le --rendre de A : A $(existe "$A" && echo reste || echo parti), B $(existe "$B" && echo reste || echo parti)"
fi

SIM_UDID="$B" "$SCRIPT" --rendre >/dev/null
if ! existe "$B"; then
  reussit "le --rendre de B supprime B"
else
  echoue "le --rendre de B l'a laissé"
fi

# ── 4 : deux prises au même instant ────────────────────────────────────────
prendre > "$BAC/c" &
prendre > "$BAC/d" &
wait
C="$(cat "$BAC/c")"; D="$(cat "$BAC/d")"
SIM_UDID="$C" "$SCRIPT" --rendre >/dev/null
if [ -n "$C" ] && [ -n "$D" ] && [ "$C" != "$D" ] && ! existe "$C" && existe "$D"; then
  reussit "deux prises simultanées : chacune rend la sienne"
else
  echoue "deux prises simultanées se sont mêlées (${C:0:8} / ${D:0:8})"
fi
SIM_UDID="$D" "$SCRIPT" --rendre >/dev/null

# ── 5 : le simulateur de l'auteur ──────────────────────────────────────────
#
# Sur un registre vide : un reste des cas précédents serait le premier
# « ONT SIM » trouvé, et masquerait l'emprunt.
echo '{}' > "$FAUX_XCRUN_REGISTRE"
rm -rf "$TMPDIR"/ont-simulateur-jetable-*
SIEN="$(xcrun simctl create "ONT SIM" modele runtime)"
E="$(prendre)"
if [ "$E" != "$SIEN" ]; then
  reussit "l'ONT SIM de l'auteur n'est pas emprunté"
  if [ "$(nom_de "$E")" = "ONT SIM · ${E:0:8}" ]; then
    reussit "le nôtre est renommé, pour ne pas faire d'homonyme"
  else
    echoue "le nôtre s'appelle « $(nom_de "$E") » à côté de l'ONT SIM de l'auteur"
  fi
else
  echoue "l'ONT SIM de l'auteur a été emprunté"
fi
SIM_UDID="$E" "$SCRIPT" --rendre >/dev/null
SIM_UDID="$SIEN" "$SCRIPT" --rendre >/dev/null
if existe "$SIEN"; then
  reussit "l'ONT SIM de l'auteur survit à un --rendre qui le désigne"
else
  echoue "l'ONT SIM de l'auteur a été supprimé"
fi

echo
if [ "$ECHECS" -gt 0 ]; then
  echo "✘ $ECHECS épreuve(s) en échec"
  exit 1
fi
echo "✓ le simulateur jetable ne rend que le sien"
