#!/usr/bin/env python3
"""Write the Android interface strings from the iOS catalog — never retranslate.

    ./scripts/import-ios-strings.py           réécrire les strings.xml d'ontfeatures
    ./scripts/import-ios-strings.py --check   vérifier qu'ils sont à jour (le job `Android`)

## Pourquoi

iOS tient le catalogue (`app/Resources/Localizable.xcstrings`), en sept
langues, et c'est lui qu'on suit : la règle est de **reprendre ses valeurs,
jamais de les retraduire**. Recopier à la main finit par diverger — une
valeur corrigée là-bas reste fausse ici sans que rien le dise.

`android/interface-strings.json` dit, pour chaque nom de ressource Android :
- soit `"ios": "<clé du catalogue>"` — la valeur vient d'iOS, dans les sept
  langues, pluriels compris ;
- soit `"values": {"fr": …, "en": …, …}` — un texte propre à Android, dont les
  valeurs viennent de l'autrice du catalogue (`"source"` le dit).

`--check` réengendre en mémoire et compare : un fichier retouché à la main, ou
un catalogue qui a bougé, fait échouer le contrôle.

## Ce que la conversion fait

- `%@` → `%1$s`, `%lld` → `%1$d`, numérotés dans l'ordre s'ils ne le sont pas ;
  une valeur déjà Android (`%1$s`) passe telle quelle ;
- en hébreu, chaque valeur insérée est isolée entre U+2068 et U+2069 (FSI/PDI) :
  un `@nom` latin ou un nombre ne déplace plus la ponctuation ni l'ordre
  (« 70 / 5 » au lieu de « 5 / 70 ») ;
- `"ltr": true` sur une entrée : en hébreu, la valeur entière est isolée de
  gauche à droite — un ratio « 5 / 70 » reste dans cet ordre ;
- un pluriel d'iOS (`variations.plural`) devient un `<plurals>` d'Android,
  quantité pour quantité ;
- les échappements d'Android (`'`, `"`, `@` ou `?` en tête, `&`, `<`).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "app/Resources/Localizable.xcstrings"
MAPPING = ROOT / "android/interface-strings.json"
RES = ROOT / "android/ontfeatures/src/main/res"
LANGUAGES = {
    "en": "values",  # la langue par défaut d'Android : ce que voit une langue que l'app n'a pas
    "fr": "values-fr",
    "ja": "values-ja",
    "de": "values-de",
    "es": "values-es",
    "he": "values-iw",
    "zh-Hans": "values-b+zh+Hans",
}
FSI, PDI, LRI = "\u2068", "\u2069", "\u2066"
HEADER = (
    '<?xml version="1.0" encoding="utf-8"?>\n'
    "<!-- Engendré par scripts/import-ios-strings.py depuis android/interface-strings.json\n"
    "     et le catalogue d'iOS. Ne pas retoucher à la main : le contrôle de la CI le refuserait. -->\n"
    "<resources>\n"
)


def convert(value: str, language: str, ltr: bool = False) -> str:
    """`ltr` : en hébreu, la valeur entière se lit de gauche à droite.

    Pour un ratio « 5 / 70 » : la barre est neutre, et isoler chaque nombre ne
    suffit pas — la ligne hébraïque l'afficherait « 70 / 5 ». Le ratio entier
    va donc dans un isolat gauche-à-droite (LRI … PDI), sans isolats internes.
    """
    if ltr and language == "he":
        return LRI + convert(value, "ltr-inner") + PDI
    counter = [0]

    def placeholder(m: re.Match) -> str:
        if m.group(1):
            index = m.group(1)
        else:
            counter[0] += 1
            index = str(counter[0])
        kind = "s" if m.group(2) in ("@", "s") else "d"
        ph = f"%{index}${kind}"
        return FSI + ph + PDI if language == "he" else ph

    # Une valeur déjà isolée (donnée à la main) ne l'est pas deux fois.
    value = value.replace(FSI, "").replace(PDI, "")
    value = re.sub(r"%(?:(\d+)\$)?(@|lld|ld|d|s)", placeholder, value)
    value = value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    value = value.replace("\\", "\\\\").replace("'", "\\'").replace('"', '\\"').replace("\n", "\\n")
    if value[:1] in "@?":
        value = "\\" + value
    return value


def ios_value(catalog: dict, key: str, language: str):
    """Une chaîne, ou un dict quantité → chaîne pour un pluriel."""
    entry = catalog.get(key)
    if entry is None:
        raise SystemExit(f"Clé absente du catalogue d'iOS : « {key} »")
    if entry.get("shouldTranslate") is False:
        return key  # iOS le déclare identique partout (« %lld / %lld »)
    loc = entry.get("localizations", {}).get(language)
    if loc is None and language == "fr":
        return key  # la langue source : la clé est le texte
    if loc is None:
        raise SystemExit(f"« {key} » n'a pas de valeur {language} dans le catalogue d'iOS")
    if "variations" in loc:
        plural = loc["variations"].get("plural")
        if plural is None:
            raise SystemExit(f"« {key} » ({language}) : variation non plurielle, non prise en charge")
        out = {}
        for quantity, unit in plural.items():
            unit = unit["stringUnit"]
            if unit.get("state") != "translated":
                raise SystemExit(f"« {key} » ({language}, {quantity}) n'est pas à l'état translated")
            out[quantity] = unit["value"]
        return out
    unit = loc["stringUnit"]
    if unit.get("state") != "translated":
        raise SystemExit(f"« {key} » ({language}) n'est pas à l'état translated")
    return unit["value"]


def render() -> dict[str, str]:
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))["strings"]
    entries = json.loads(MAPPING.read_text(encoding="utf-8"))["strings"]
    names = [e["name"] for e in entries]
    duplicates = {n for n in names if names.count(n) > 1}
    if duplicates:
        raise SystemExit(f"Noms en double : {sorted(duplicates)}")
    files = {}
    for language, directory in LANGUAGES.items():
        lines = [HEADER]
        for e in entries:
            if "ios" in e:
                value = ios_value(catalog, e["ios"], language)
            else:
                value = e["values"].get(language)
                if value is None:
                    raise SystemExit(f"« {e['name']} » n'a pas de valeur {language}")
            if isinstance(value, dict):
                lines.append(f'    <plurals name="{e["name"]}">\n')
                for quantity in ("zero", "one", "two", "few", "many", "other"):
                    if quantity in value:
                        lines.append(f'        <item quantity="{quantity}">{convert(value[quantity], language, e.get("ltr", False))}</item>\n')
                lines.append("    </plurals>\n")
            else:
                lines.append(f'    <string name="{e["name"]}">{convert(value, language, e.get("ltr", False))}</string>\n')
        lines.append("</resources>\n")
        files[directory] = "".join(lines)
    return files


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="vérifier sans écrire")
    args = parser.parse_args()
    files = render()
    stale = []
    for directory, text in files.items():
        path = RES / directory / "strings.xml"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                stale.append(path.relative_to(ROOT).as_posix())
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")
    if stale:
        print("Ces fichiers ne suivent plus le catalogue d'iOS ou la table — ./scripts/import-ios-strings.py :")
        for s in stale:
            print(f"  {s}")
        return 1
    count = len(json.loads(MAPPING.read_text(encoding="utf-8"))["strings"])
    print(f"{count} textes, sept langues, {'à jour' if args.check else 'écrits'}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
