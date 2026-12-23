#!/usr/bin/env python3
"""Check that every transliteration the Android app shows is set in Literata.

    ./scripts/check-android-transliteration-font.py               contrôler (le job `Android`)
    ./scripts/check-android-transliteration-font.py --ref <ref>   lire un ref git plutôt que l'arbre
    ./scripts/check-android-transliteration-font.py --list        dire chaque site et sa fonte

## La règle

Gloire, le 23 décembre 2026 : « c'est toutes les translittérations, partout
dans l'app ». Un mot hébreu écrit en caractères latins — nom ONT d'un livre,
d'un groupe ou d'une unité, translittération d'un mot du texte source, forme
d'une fiche — se compose en **Literata italique** (`hebreu(RoleDHebreu.…)`),
à la taille du rôle qu'il occupe, en `sp`. Le français reste droit : chaque
site garde la bascule du registre (`Registre.frenchIsTitle`).

**Une seule exception, nommée** : l'onglet Récents, où Gloire a choisi la Jost
ONT pour les noms des cartes (`ONTFonts.displayTransliterated`).

C'est le pendant de `scripts/check-transliteration-font.py` d'iOS (#854).

## Ce qu'il relève

Dans `android/*/src/main/**/*.kt`, commentaires et chaînes ôtés :

1. les **sources** de translittération — `TRANSLIT_SOURCES` — et, fichier par
   fichier, les noms qui en héritent (`val nom = livre.ontName(…)`) ;
2. tout `Text(…)` dont le premier argument en affiche une doit porter, dans
   ses arguments, un jeton de `LITERATA_FONTS` — directement, ou par un nom
   (`style = styleDuNom`) défini dans le même fichier avec un tel jeton ;
3. chaque exemption tient encore à sa raison : une exemption qui ne couvre
   plus rien fait échouer le contrôle, sans quoi elle survivrait à son motif.

## Sa limite, écrite ici plutôt que découverte

C'est une lecture **lexicale**, pas l'arbre du compilateur : elle suit un nom
dans son fichier, pas d'un fichier à l'autre, et ne connaît que les sources de
`TRANSLIT_SOURCES`. Une translittération qui arrive par un chemin neuf passe
inaperçue — l'ajouter à la liste fait partie du travail qui l'introduit.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCANNED = "android"

# Ce qui, dans le code, porte un mot hébreu en caractères latins.
TRANSLIT_SOURCES = (
    "translitteration",  # le mot du texte source, sous l'hébreu
    ".translit",         # idem, sous son nom court
    "ontName(",          # le nom ONT d'un livre
    "Registre.title(",   # nom ONT ou français, selon le registre
    "unitTitle",         # le nom ONT d'une unité, appelé ou reçu en paramètre
    "chapitre.title",    # le titre d'une unité, tel que le pipeline l'écrit
    "bookTitle(",        # le titre d'un livre, selon le registre
    ".forms",            # les formes d'un mot du lexique
    "::bookTitle",       # idem, passé en référence de fonction
)

# Une fonte qui donne la Literata italique à un mot hébreu.
LITERATA_FONTS = (
    "hebreu(RoleDHebreu",
    "ONTFonts.hebreu",
    "unitBookHebrew",    # ONTTypography : le nom ONT d'un livre en tête d'unité
    "typo.term",         # ONTTypography : un intraduisible
    "typo.shem",         # ONTTypography : un Shem
    "typo.translit",     # ONTTypography : la translittération d'un mot source
)

# La seule exception de Gloire : les noms des cartes de Récents, en Jost ONT.
EXCEPTION_FONT = "ONTFonts.displayTransliterated"
EXCEPTION_FILE = "RecentsTab.kt"

# fichier:extrait du premier argument → raison. Chaque entrée doit encore
# couvrir un site, sinon le contrôle échoue.
EXEMPTIONS: dict[str, str] = {}


@dataclass
class Site:
    path: str
    line: int
    argument: str
    ok: bool
    why: str


def strip_comments_and_strings(src: str) -> str:
    """Blanchit commentaires et chaînes, en gardant les positions (donc les lignes)."""
    out = list(src)
    i, n = 0, len(src)

    def blank(a: int, b: int) -> None:
        for k in range(a, b):
            if out[k] != "\n":
                out[k] = " "

    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i)
            j = n if j < 0 else j
            blank(i, j)
            i = j
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            j = n if j < 0 else j + 2
            blank(i, j)
            i = j
        elif src.startswith('"""', i):
            j = src.find('"""', i + 3)
            j = n if j < 0 else j + 3
            blank(i + 3, j - 3)
            i = j
        elif src[i] == '"':
            j = i + 1
            while j < n and src[j] != '"' and src[j] != "\n":
                j += 2 if src[j] == "\\" else 1
            blank(i + 1, min(j, n))
            i = j + 1
        elif src[i] == "'":
            j = i + 1
            while j < n and src[j] != "'" and src[j] != "\n":
                j += 2 if src[j] == "\\" else 1
            blank(i + 1, min(j, n))
            i = j + 1
        else:
            i += 1
    return "".join(out)


def matching_paren(text: str, start: int) -> int:
    depth = 0
    for k in range(start, len(text)):
        c = text[k]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                return k
    return len(text) - 1


def split_top_level(args: str) -> list[str]:
    parts, depth, cur = [], 0, []
    for c in args:
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        if c == "," and depth == 0:
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(c)
    parts.append("".join(cur))
    return [p.strip() for p in parts]


DECL = re.compile(r"\b(?:val|var)\s+([A-Za-z_][A-Za-z0-9_]*)\b[^=\n]*=")


def inherited_names(code: str) -> set[str]:
    """Les noms qui reçoivent une source dans le fichier : `val nom = livre.ontName(…)`."""
    names: set[str] = set()
    for m in DECL.finditer(code):
        end = code.find("\n", m.end())
        rhs = code[m.end(): len(code) if end < 0 else end]
        if any(s in rhs for s in TRANSLIT_SOURCES):
            names.add(m.group(1))
    return names


def font_names(code: str) -> set[str]:
    """Les noms définis avec une fonte Literata : `val style = hebreu(RoleDHebreu.Ligne)`."""
    names: set[str] = set()
    for m in DECL.finditer(code):
        start = m.end()
        # la définition court jusqu'à la ligne suivante qui ne la prolonge pas ;
        # on prend généreusement l'expression entière, parenthèses comprises
        k = start
        while k < len(code) and code[k] in " \t":
            k += 1
        stop = code.find("\n", k)
        stop = len(code) if stop < 0 else stop
        if "(" in code[k:stop]:
            stop = max(stop, matching_paren(code, code.index("(", k)))
        if any(t in code[k:stop + 1] for t in LITERATA_FONTS):
            names.add(m.group(1))
    return names


def scan(path: str, src: str) -> list[Site]:
    code = strip_comments_and_strings(src)
    inherited = inherited_names(code)
    fonts = font_names(code)
    name_re = re.compile(r"\b(" + "|".join(map(re.escape, sorted(inherited))) + r")\b") if inherited else None
    sites: list[Site] = []
    for m in re.finditer(r"(?<![A-Za-z0-9_.])Text\s*\(", code):
        open_at = m.end() - 1
        close_at = matching_paren(code, open_at)
        args = split_top_level(code[open_at + 1: close_at])
        if not args:
            continue
        first = args[0]
        if "=" in first.split("(")[0] and not first.lstrip().startswith("text"):
            # premier argument nommé autre que `text =` : pas un texte affiché
            continue
        shows = any(s in first for s in TRANSLIT_SOURCES) or bool(name_re and name_re.search(first))
        if not shows:
            continue
        rest = " ".join(args)
        line = code.count("\n", 0, m.start()) + 1
        if any(t in rest for t in LITERATA_FONTS):
            sites.append(Site(path, line, first, True, "Literata"))
        elif any(re.search(rf"\b{re.escape(n)}\b", rest) for n in fonts):
            sites.append(Site(path, line, first, True, "Literata, par un nom"))
        elif EXCEPTION_FONT in rest and path.endswith(EXCEPTION_FILE):
            sites.append(Site(path, line, first, True, "Jost ONT — l'exception de Récents"))
        else:
            sites.append(Site(path, line, first, False, "aucune fonte Literata"))
    return sites


def files(ref: str | None) -> list[tuple[str, str]]:
    if ref:
        listed = subprocess.run(
            ["git", "-C", str(ROOT), "ls-tree", "-r", "--name-only", ref, SCANNED],
            check=True, capture_output=True, text=True,
        ).stdout.split()
        wanted = [p for p in listed if p.endswith(".kt") and "/src/main/" in p]
        return [
            (p, subprocess.run(["git", "-C", str(ROOT), "show", f"{ref}:{p}"],
                               check=True, capture_output=True, text=True).stdout)
            for p in wanted
        ]
    return [
        (str(p.relative_to(ROOT)), p.read_text(encoding="utf-8"))
        for p in sorted((ROOT / SCANNED).glob("*/src/main/**/*.kt"))
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--ref", help="lire ce ref git plutôt que l'arbre de travail")
    parser.add_argument("--list", action="store_true", help="dire chaque site et sa fonte")
    options = parser.parse_args()

    sites = [s for path, src in files(options.ref) for s in scan(path, src)]
    used: set[str] = set()
    faults: list[Site] = []
    for s in sites:
        if s.ok:
            continue
        key = next((k for k in EXEMPTIONS if s.path.endswith(k.split(":")[0]) and k.split(":", 1)[1] in s.argument), None)
        if key:
            used.add(key)
            s.ok, s.why = True, f"exempté : {EXEMPTIONS[key]}"
        else:
            faults.append(s)

    if options.list:
        for s in sites:
            mark = "✓" if s.ok else "✗"
            print(f"{mark} {s.path}:{s.line}  {' '.join(s.argument.split())[:70]}  — {s.why}")

    stale = [k for k in EXEMPTIONS if k not in used]
    for k in stale:
        print(f"Exemption qui ne couvre plus rien : « {k} » ({EXEMPTIONS[k]}) — à retirer.")
    for s in faults:
        print(f"{s.path}:{s.line} : translittération sans Literata — {' '.join(s.argument.split())[:90]}")
    if faults or stale:
        print(f"\n{len(faults)} translittération(s) hors Literata, {len(stale)} exemption(s) périmée(s).")
        return 1
    print(f"Toute translittération en Literata : {len(sites)} sites, Récents excepté.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
