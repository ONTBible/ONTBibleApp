#!/usr/bin/env python3
"""Check that the reading text grows only once with Dynamic Type.

    ./scripts/check-theme-font-scaling.py     contrôler (le job `tests`)

## La règle

La taille du texte de lecture est mise à l'échelle **une fois**, par le
`@ScaledMetric` de `ScaledThemeModifier` : `scaledTextSize = textSize × facteur`.
Toute police que `ONTTypography` tire de cette taille doit donc être posée en
`Font.custom(_, fixedSize:)`. `Font.custom(_, size:)` grandit **de lui-même**
avec Dynamic Type, et multipliait une seconde fois par le même facteur.

Relevé le 23 décembre 2026 : à la taille d'accessibilité la plus grande, la
feuille de prononciation n'affichait plus que trois lettres par ligne (3,1 ×
3,1 ≈ 9,6 au lieu de 3,1). Gloire, deux crans au-dessus de la normale, avait
compensé en posant le curseur d'ONT presque au minimum.

## Ce qu'il relève

Dans `ONTTypography.swift`, à partir de `public struct ONTTypography`,
commentaires ôtés : tout `.custom(` dont l'appel porte `size:` au lieu de
`fixedSize:`. Les polices d'interface (`ONTUI`, `ONTFonts.hebrew`) restent
hors de son champ : elles partent de tailles non mises à l'échelle et doivent
grandir avec Dynamic Type.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TYPOGRAPHY = ROOT / "app/Packages/ONTDesignSystem/Sources/ONTDesignSystem/Typography/ONTTypography.swift"
CALL = re.compile(r"\.custom\(\s*(?:[^()]|\([^()]*\))*?,\s*(size|fixedSize):")


def strip_comments(text: str) -> str:
    return re.sub(r"//[^\n]*", "", text)


def main() -> int:
    text = TYPOGRAPHY.read_text(encoding="utf-8")
    start = text.find("public struct ONTTypography")
    if start < 0:
        print(f"✗ `public struct ONTTypography` introuvable dans {TYPOGRAPHY.relative_to(ROOT)}")
        return 1
    body = strip_comments(text[start:])
    offenders = [m for m in CALL.finditer(body) if m.group(1) == "size"]
    fixed = sum(1 for m in CALL.finditer(body) if m.group(1) == "fixedSize")
    if offenders:
        for m in offenders:
            line = text[:start].count("\n") + body[: m.start()].count("\n") + 1
            print(f"✗ {TYPOGRAPHY.relative_to(ROOT)}:{line} — `.custom(_, size:)` agrandit une seconde fois ; écrire `fixedSize:`")
        return 1
    if fixed == 0:
        print("✗ aucune police en `fixedSize:` : le contrôle ne lit plus le bon code")
        return 1
    print(f"✓ {fixed} polices de lecture grandissent une seule fois avec Dynamic Type")
    return 0


if __name__ == "__main__":
    sys.exit(main())
