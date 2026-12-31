#!/usr/bin/env python3
"""Refuse a corner radius written as a number outside the design system.

    ./scripts/check-corner-radii.py     contrôler (le job `tests`)

Un arrondi se prend dans `ONTRadius` (`ONTMetrics.swift`). Écrit en chiffres
dans un écran, il s'écarte de son jumeau sans que rien ne le dise (#1163).

Sa limite : il lit des nombres, pas le résultat à l'écran. Un arrondi que le
système recoupe lui échappe — `HeroCornerTests` le mesure pour le hero.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKENS = "ONTMetrics.swift"
NUMBER = re.compile(r"(?:[cC]ornerRadius|[a-z]+(?:Leading|Trailing)Radius):\s*\d|\.cornerRadius\(\s*\d")

REFUSED = [
    "RoundedRectangle(cornerRadius: 16, style: .continuous)",
    ".rect(cornerRadius:12)",
    "Path(roundedRect: box, cornerRadius: 4)",
    ".rect(topLeadingRadius: 8)",
    "view.cornerRadius(20)",
]
ACCEPTED = [
    "RoundedRectangle(cornerRadius: ONTRadius.hero)",
    "let cornerRadius: CGFloat",
    "view.cornerRadius(ONTRadius.card)",
    "// cornerRadius: 16, avant",
]


def offends(line: str) -> bool:
    return NUMBER.search(line.split("//")[0]) is not None


def sources() -> list[Path]:
    return [
        path
        for path in sorted((ROOT / "app").rglob("*.swift"))
        if ".build" not in path.parts
        and not any(part.endswith("Tests") for part in path.parts)
        and path.name != TOKENS
    ]


def main() -> int:
    misread = [s for s in REFUSED if not offends(s)] + [s for s in ACCEPTED if offends(s)]
    if misread:
        print("✗ le contrôle se lit mal lui-même :", *misread, sep="\n  ")
        return 1
    files = sources()
    named = 0
    offenders = []
    for path in files:
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            named += "ONTRadius." in line
            if offends(line):
                offenders.append(f"{path.relative_to(ROOT)}:{number} — {line.strip()}")
    if not named:
        print("✗ aucun `ONTRadius` lu : le contrôle ne regarde plus le bon dossier")
        return 1
    if offenders:
        print("✗ arrondi écrit en chiffres ; le nommer dans `ONTRadius` :", *offenders, sep="\n  ")
        return 1
    print(f"✓ {named} arrondis pris dans `ONTRadius`, aucun en chiffres, sur {len(files)} fichiers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
