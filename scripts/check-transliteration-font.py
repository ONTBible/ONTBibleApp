#!/usr/bin/env python3
"""Check that every transliteration the app shows is set in Literata.

    ./scripts/check-transliteration-font.py               contrôler (le job `tests`)
    ./scripts/check-transliteration-font.py --ref <ref>   lire un ref git plutôt que l'arbre

## La règle

Gloire, le 23 décembre 2026 : « c'est toutes les translittérations, partout
dans l'app ». Un mot hébreu écrit en caractères latins — nom ONT d'un livre ou
d'une unité, translittération d'un mot du texte source, forme d'une fiche — se
compose en **Literata italique** (`ONTFonts.hebreu`), au Dynamic Type du rôle
qu'il occupe. Le français reste droit.

**Une seule exception, nommée** : l'onglet Récents, où Gloire a choisi la
Jost ONT pour les noms des cartes (`ONTFonts.displayTransliterated`).

## Ce qu'il relève

Dans `app/Packages/**/*.swift` et `app/Sources/**/*.swift`, commentaires ôtés :

1. **les sources de translittération** — `TRANSLIT_SOURCES` — et, fichier par
   fichier, les noms qui en héritent : `let t = m.translitteration`,
   `if let titre = fiche?.titre ?? …`, `var reference: String { … chapterTitle: … }` ;
2. tout `Text(…)` qui en affiche une doit porter, dans sa chaîne de
   modificateurs, un `.font(…)` dont l'expression contient un jeton de
   `LITERATA_FONTS` — un `ONTUI.nom(_, hebreu:)` qui bascule selon le registre
   compte, puisqu'il donne la Literata au nom ONT ;
3. tout `.ontTitreDEcran(…)` qui en reçoit une doit dire `isHebrewName:` —
   la barre d'iOS ne prend pas de fonte par titre, et c'est ce drapeau qui
   pose le titre en Literata ;
4. tout `ONTHero(…)` dont le sous-titre en est une doit dire
   `subtitleIsHebrewName:` ;
5. chaque exemption tient encore à sa raison : une exemption qui ne couvre plus
   rien fait échouer le contrôle, sans quoi elle survivrait à son motif.

## Sa limite, écrite ici plutôt que découverte

C'est une lecture **lexicale**, pas l'arbre du compilateur : elle suit un nom
dans son fichier, pas d'un fichier à l'autre, et ne connaît que les sources de
`TRANSLIT_SOURCES`. Une translittération qui arrive par un chemin neuf passe
inaperçue — l'ajouter à la liste fait partie du travail qui l'introduit.

Il rougit contre le code d'avant le correctif (`--ref cec17c65`) : les cinq
endroits de l'inventaire du 23 décembre 2026, et pas un de plus.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCANNED = ("app/Packages", "app/Sources")

# Ce qui, dans le code, porte un mot hébreu en caractères latins.
TRANSLIT_SOURCES = (
    "translitteration",    # le mot du texte source, sous l'hébreu
    "titreDeLUnite",       # le nom ONT d'une unité, en tête de fiche
    "unitTitle(",          # « Bə-řéʾshīth 6 », selon le registre
    "chapterTitle:",       # un renvoi composé sur le titre d'une unité
    "fiche?.titre",        # le titre de la fiche d'un mot
    "forms.joined(",       # les formes d'un mot ou d'un nom, en repères
    "ontName(",            # le nom ONT d'un livre
    "Registre.title(",     # nom ONT ou français, selon le registre
)

# Une fonte qui donne la Literata italique à un mot hébreu.
LITERATA_FONTS = (
    "ONTUI.hebreu(",
    "ONTUI.nom(",
    "ONTUI.hebrew(matching:",
    "translit.font",
    "termFont",
    "hebrewWordFont",
    "unitBookHebrew",
    "ONTFonts.hebreu",
)

# Les exemptions — chacune avec sa raison, en clair.
EXEMPTIONS: dict[str, str] = {
    "app/Packages/ONTFeatures/Sources/ReadingFeature/Presentation/RecentsTab.swift":
        "l'onglet Récents compose ses noms en Jost ONT (ONTFonts.displayTransliterated), "
        "choix de Gloire du 23 décembre 2026 pour cette vue seulement",
}


@dataclass(frozen=True)
class Finding:
    path: str
    line: int
    message: str

    def __str__(self) -> str:
        return f"{self.path}:{self.line}: {self.message}"


def strip_comments(source: str) -> str:
    """Remplace les commentaires par des espaces, lignes gardées.

    Les littéraux restent : une interpolation `"\\(model.unitTitle(…))"` est du
    code, et c'est souvent là que la translittération entre."""
    out: list[str] = []
    i, n = 0, len(source)
    in_string = False
    while i < n:
        c = source[i]
        if in_string:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(source[i + 1])
                i += 2
                continue
            if c == '"':
                in_string = False
            i += 1
        elif source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j == -1 else j
            out.append(" " * (j - i))
            i = j
        elif source.startswith("/*", i):
            j = source.find("*/", i + 2)
            j = n if j == -1 else j + 2
            out.append(re.sub(r"[^\n]", " ", source[i:j]))
            i = j
        else:
            if c == '"':
                in_string = True
            out.append(c)
            i += 1
    return "".join(out)


def matching_paren(text: str, open_index: int) -> int:
    """L'indice de la parenthèse qui ferme celle d'`open_index`."""
    depth = 0
    for i in range(open_index, len(text)):
        if text[i] == "(":
            depth += 1
        elif text[i] == ")":
            depth -= 1
            if depth == 0:
                return i
    return len(text) - 1


def modifier_chain(text: str, start: int) -> str:
    """La chaîne `.a(…) .b(…)` qui suit `start`, à travers les retours à la ligne."""
    i, chain = start, []
    while True:
        m = re.match(r"\s*\.(\w+)", text[i:])
        if not m:
            break
        i += m.end()
        if i < len(text) and text[i] == "(":
            close = matching_paren(text, i)
            chain.append(f".{m.group(1)}{text[i:close + 1]}")
            i = close + 1
        else:
            chain.append(f".{m.group(1)}")
    return " ".join(chain)


@dataclass(frozen=True)
class Binding:
    name: str
    position: int
    expression: str


def block_after(text: str, brace: int) -> str:
    depth, j = 0, brace
    while j < len(text):
        depth += {"{": 1, "}": -1}.get(text[j], 0)
        if depth == 0:
            break
        j += 1
    return text[brace:j]


def bindings_of(text: str) -> list[Binding]:
    """Chaque `let`/`var` du fichier, avec l'expression qui le lie."""
    found = [Binding(m.group(1), m.start(), m.group(2)) for m in
             re.finditer(r"\b(?:let|var)\s+(\w+)\s*(?::[^={\n]+)?=\s*([^\n]+)", text)]
    found += [Binding(m.group(1), m.start(), block_after(text, m.end() - 1)) for m in
              re.finditer(r"\bvar\s+(\w+)\s*:\s*String\??\s*\{", text)]
    return sorted(found, key=lambda b: b.position)


class Taint:
    """Les noms qui héritent d'une translittération, dans un fichier.

    Un nom se résout par **sa liaison la plus proche avant l'usage** : un
    `if let reference = subtitle.reference` local masque la propriété
    `reference` du même fichier, et n'est pas une translittération."""

    def __init__(self, text: str) -> None:
        self.bindings = bindings_of(text)
        self.tainted: set[Binding] = set()
        while True:  # jusqu'à point fixe : `let a = m.translitteration` puis `let b = a`
            before = len(self.tainted)
            for b in self.bindings:
                if b not in self.tainted and self.carries(b.expression, b.position):
                    self.tainted.add(b)
            if len(self.tainted) == before:
                return

    def resolves_to_translit(self, name: str, position: int) -> bool:
        candidates = [b for b in self.bindings if b.name == name]
        before = [b for b in candidates if b.position < position]
        if before:
            return before[-1] in self.tainted
        # Une propriété déclarée plus bas dans le fichier.
        return any(b in self.tainted for b in candidates)

    def carries(self, expression: str, position: int) -> bool:
        if any(source in expression for source in TRANSLIT_SOURCES):
            return True
        tainted_names = {b.name for b in self.tainted}
        return any(self.resolves_to_translit(m.group(0), position)
                   for m in re.finditer(r"(?<![\w.])\w+\b", expression)
                   if m.group(0) in tainted_names)


def local_font_helpers(text: str) -> tuple[str, ...]:
    """Les `func f(…) -> Font` du fichier dont le corps rend une Literata —
    `ONTBookName.titleFont(hebreu:)`, qui enveloppe `ONTUI.nom`."""
    helpers = []
    for m in re.finditer(r"\bfunc\s+(\w+)\s*\([^)]*\)\s*->\s*Font\s*\{", text):
        if any(token in block_after(text, m.end() - 1) for token in LITERATA_FONTS):
            helpers.append(f"{m.group(1)}(")
    return tuple(helpers)


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def check_file(path: str, source: str) -> list[Finding]:
    text = strip_comments(source)
    taint = Taint(text)
    allowed_fonts = LITERATA_FONTS + local_font_helpers(text)
    findings: list[Finding] = []

    for m in re.finditer(r"(?<![\w.])Text\(", text):
        open_index = m.end() - 1
        close = matching_paren(text, open_index)
        argument = text[open_index + 1:close]
        if not taint.carries(argument, m.start()):
            continue
        chain = modifier_chain(text, close + 1)
        fonts = re.findall(r"\.font\((.*?)\)(?=\s*(?:\.|$))", chain, re.S)
        font = " ".join(fonts)
        if not fonts:
            findings.append(Finding(path, line_of(text, m.start()),
                                    f"Text({argument.strip()[:50]}) sans .font : une translittération "
                                    "hérite d'une fonte qu'on ne voit pas"))
        elif not any(token in font for token in allowed_fonts):
            findings.append(Finding(path, line_of(text, m.start()),
                                    f"Text({argument.strip()[:50]}) en {font.strip()[:50]} : "
                                    "une translittération se compose en Literata"))

    for m in re.finditer(r"\.ontTitreDEcran\(", text):
        close = matching_paren(text, m.end() - 1)
        argument = text[m.end():close]
        if taint.carries(argument, m.start()) and "isHebrewName:" not in argument:
            findings.append(Finding(path, line_of(text, m.start()),
                                    "titre d'écran fait d'un nom ONT sans isHebrewName: — "
                                    "la barre l'afficherait dans la fonte du système"))

    for m in re.finditer(r"(?<![\w.])ONTHero\(", text):
        close = matching_paren(text, m.end() - 1)
        argument = text[m.end():close]
        if taint.carries(argument, m.start()) and "subtitleIsHebrewName:" not in argument:
            findings.append(Finding(path, line_of(text, m.start()),
                                    "ONTHero dont le sous-titre est un nom ONT, sans subtitleIsHebrewName:"))
    return findings


def swift_files(ref: str | None) -> dict[str, str]:
    if ref is None:
        return {
            str(p.relative_to(ROOT)): p.read_text(encoding="utf-8")
            for base in SCANNED for p in sorted((ROOT / base).rglob("*.swift"))
            if "/Tests/" not in str(p)
        }
    listing = subprocess.run(
        ["git", "-C", str(ROOT), "ls-tree", "-r", "--name-only", ref, *SCANNED],
        check=True, capture_output=True, text=True).stdout.split()
    return {
        name: subprocess.run(["git", "-C", str(ROOT), "show", f"{ref}:{name}"],
                             check=True, capture_output=True, text=True).stdout
        for name in listing if name.endswith(".swift") and "/Tests/" not in name
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--ref", help="lire ce ref git plutôt que l'arbre de travail")
    args = parser.parse_args()

    files = swift_files(args.ref)
    findings: list[Finding] = []
    covered: set[str] = set()
    for path, source in files.items():
        found = check_file(path, source)
        if path in EXEMPTIONS:
            if found:
                covered.add(path)
            continue
        findings.extend(found)

    stale = [p for p in EXEMPTIONS if p in files and p not in covered]
    for path in stale:
        findings.append(Finding(path, 1, f"exemption sans objet ({EXEMPTIONS[path]}) — la retirer"))

    for finding in findings:
        print(f"  ✘ {finding}")
    if findings:
        print(f"\n✘ {len(findings)} translittération(s) hors Literata — voir l'en-tête du script")
        return 1
    print(f"✓ toutes les translittérations sont en Literata ({len(files)} fichiers, "
          f"{len(EXEMPTIONS)} exemption nommée)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
