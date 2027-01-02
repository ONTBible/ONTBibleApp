#!/usr/bin/env python3
"""Keep hardcoded interface text out of the Android app — a ratchet.

    ./scripts/check-android-strings.py            contrôler (le job `Android`)
    ./scripts/check-android-strings.py --update   resserrer la liste après une migration
    ./scripts/check-android-strings.py --list     ce qui reste, fichier par fichier

## Pourquoi

L'interface d'iOS est traduite en sept langues, et `check-translations.py`
l'y tient. Android avait 35 textes en ressources et plus de cent écrits en
français dans le code (relevé du 11 décembre 2026) : ils restaient en
français dans toutes les langues, et en hébreu, ils cassaient la mise en page
de droite à gauche.

## Le cliquet

`android/hardcoded-strings.json` liste, fichier par fichier, les textes
d'interface encore écrits dans le code. Le contrôle échoue :

1. si un texte **nouveau** apparaît — il va dans `strings.xml`, avec ses sept
   langues reprises du catalogue d'iOS ;
2. si un texte listé **a disparu** — la migration est faite, `--update`
   resserre la liste. Une liste qui garde un texte parti laisserait la place à
   un autre, qui passerait sans bruit.

`--update` ne fait que retirer : il refuse d'ajouter.

## Comment il lit le code

Un motif sur la source, et non un arbre : Kotlin n'a pas ici d'équivalent
léger à `swiftc -dump-parse`. Les commentaires sont retirés, les
concaténations `"a" +` / `"b"` recollées, et un littéral est retenu s'il a
l'allure d'un texte (une espace ou une lettre accentuée), ou s'il est un mot
capitalisé placé en position d'interface (`Text(`, `titre =`…).

**Sa limite, écrite ici plutôt que découverte** : c'est une présomption sur
l'allure, pas une preuve de destination. D'où le témoin `SELF_TEST`, qui doit
être vu, et les exemptions, qui doivent chacune tenir à leur raison.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
BASELINE = ANDROID / "hardcoded-strings.json"

# Des fichiers entiers qui ne parlent pas au lecteur — chacun avec sa raison.
EXEMPT_FILES = {
    "ontdata/": "messages d'exception et de journal, jamais affichés tels quels",
    "ontfeatures/src/main/kotlin/com/labibleont/ont/features/printedbible/BookSurface.kt": "messages de journal d'OpenGL, jamais affichés",
    "ontfeatures/src/main/kotlin/com/labibleont/ont/features/printedbible/MountainMark.kt": "tracé de la marque, pas du texte",
    "ontfeatures/src/main/kotlin/com/labibleont/ont/features/lexicon/EntryHeadings.kt": "titres du vault, pour les reconnaître ; affichés par strings.xml",
    "app/src/main/kotlin/com/labibleont/ont/observabilite/": "Sentry : des clés, pas du texte",
    "app/src/main/kotlin/com/labibleont/ont/compte/FluxDeConnexion.kt": "portées OAuth (`openid email`)",
    "ontkit/src/main/kotlin/com/labibleont/ont/kit/ports/Reporter.kt": "journal d'erreurs expurgé",
    "ontdesignsystem/src/main/kotlin/com/labibleont/ont/designsystem/catalog/": (
        "écran de développement ; iOS ne traduit pas non plus son catalogue"
    ),
}

# Des littéraux précis qui ne se traduisent pas, avec leur raison.
EXEMPT_LITERALS = {
    "Bible Strong": "nom d'une app, tel que son éditeur l'écrit ; iOS ne le traduit pas non plus",
    "Français": "endonyme : chaque langue se nomme dans la sienne",
    "Español": "endonyme",
    "Gloire Bikouta": "nom propre",
    "La Bible ONT": "nom de la traduction, signature d'un partage — décision de Gloire",
    "EB Garamond": "nom de fonte",
    "Source Serif": "nom de fonte",
    "Jost, Jost ONT — OFL": "noms de fontes et de licence, crédit des titres (iOS #835)",
    "TIPNR — STEPBible.org, Tyndale House Cambridge — CC BY 4.0": "sources et licence, crédit des personnes (iOS #895)",
    "Source Serif 4": "nom de fonte, crédit du corps",
    "Ezra SIL": "nom de fonte (HebrewFont, iOS #796)",
    "Frank Ruhl Libre": "nom de fonte",
    "David Libre": "nom de fonte",
    "Libertinus Serif": "nom de fonte",
    "Noto Sans Hebrew": "nom de fonte",
    "mot et verbe": "valeur de `nature` sur le fil, comparée et jamais affichée (#1064)",
    "nom divin": "valeur de `nature` sur le fil, comparée et jamais affichée (#1109)",
    "bêtes et plantes": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "justice et faute": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "maison et objets": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "métiers et commerce": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "mouvement et geste": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "pensée et désir": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "petits mots": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "royauté et guerre": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "taille et qualité": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "temps et nombres": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "Temple et offrande": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "terre et ciel": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    "vie et mort": "valeur de `theme` sur le fil, comparée et jamais affichée (#1109)",
    " 0 intro": "motif cherché dans un identifiant d'unité, jamais affiché",
    " — intro": "référence d'un passage d'introduction, comme iOS `LexiconOccurrencesSection.reference` qui ne la traduit pas",
    " — OFL": "nom de licence, après la liste des fontes hébraïques des crédits",
    "Google": "marque",
    "Hant": "code de script ISO 15924, pas du texte",
    "Développement": "section visible seulement en développement (`enDeveloppement`)",
    "Design system": "écran de développement",
    "jetons, surfaces, fontes, rendu": "écran de développement",
    "Aa": "aperçu d'une fonte, pas un mot",
    "Alef, Bet": "les noms hébreux des numéros, tels que le vault les écrit — `Text(verbatim:)` d'iOS #674",
    "temple cosmique": "exemple de recherche : le corpus est en français, et c'est lui qu'on cherche",
    "Chapitre $n": "langue du pont, pas de l'interface — valeurs de `Chapitre %lld` d'iOS (Registre.chapterLabel)",
    "Chapter $n": "idem",
    "Kapitel $n": "idem",
    "Capítulo $n": "idem",
    "פרק $n": "idem",
}

# Des appels dont le texte ne s'affiche pas : erreurs, préconditions, journal.
# `breadcrumb` est la miette du `Reporter` — le journal, jamais l'écran
# (première, 24 décembre 2026 : le résultat de `SourcesUpdater`).
NOT_DISPLAYED = re.compile(r'\b(require|check|error|report|reportError|breadcrumb|Log\.[dewiv])\(|throw ')

UI_POSITION = re.compile(
    r'(Text\(|titre\s*=|detail\s*=|label\s*=|placeholder|contentDescription\s*=|SectionCaption\('
    r'|ONTSectionHeader\(|ONTLargeTitle\(|FilDAriane\(|intitule\s*=|title\s*=|description\s*='
    r'|"\s*->|->\s*"|setContentTitle|setContentText|NotificationChannel\()'
)
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')

# Le témoin : l'instrument doit y voir exactement ces textes. S'il n'en voit
# aucun, c'est lui qui est cassé, pas le code — et un zéro passerait au vert.
SELF_TEST = (
    '// Text("commentaire ignoré")\n'
    'Text("Taille du texte")\n'
    'ONTRow(titre = "Parutions")\n'
    'val cle = "verset-du-jour"\n'
    'require(ok) { "heure hors bornes : $h" }\n'
    'Text("${a} — ${b}")\n'
    'Text("%.2f ×".format(x))\n'
    'Text(\n    "Interligne",\n)\n'
    'Text(\n    "Allumé, les livres " +\n        "portent un nom.",\n)\n'
)
SELF_TEST_EXPECTED = ["Taille du texte", "Parutions", "Allumé, les livres portent un nom.", "Interligne"]


def strip_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group().count("\n"), text, flags=re.S)
    return re.sub(r"(?m)^\s*//.*$", "", text)


def literals(text: str) -> list[str]:
    joined = re.sub(r'"\s*\+\s*\n\s*"', "", strip_comments(text))
    found = []
    for line in joined.splitlines():
        code = re.sub(r"\s//\s.*$", "", line)
        if NOT_DISPLAYED.search(code):
            continue
        for m in LITERAL.finditer(code):
            s = m.group(1)
            if not re.search(r"[A-Za-zÀ-ÿ]", s):
                continue
            looks_like_text = re.search(r"[À-ÿ]", s) or " " in s.strip()
            # Un mot capitalisé en position d'interface, ou seul sur sa ligne
            # comme argument (`    "Interligne",`) — la forme d'un `Text(` écrit
            # sur plusieurs lignes, que le motif de position ne voit pas.
            alone = re.fullmatch(r'\s*"[^"]*",?\s*', code)
            ui_word = re.match(r"^[A-ZÀ-Ý][a-zà-ÿ’']+$", s) and (UI_POSITION.search(code) or alone)
            if not (looks_like_text or ui_word):
                continue
            if re.match(r"^(https?:|ont:|/|[a-z_.:-]+$)", s):
                continue
            if s in EXEMPT_LITERALS:
                continue
            # Un gabarit — des valeurs insérées et de la ponctuation, sans un
            # mot à lui (« ${a} — ${b} », « %.2f × ») — n'a rien à traduire :
            # ses morceaux le sont déjà, ou ce sont des nombres.
            # (`×` et `÷` sont dans la plage Latin-1 mais ne sont pas des
            # lettres ; un `${` non refermé est un littéral coupé par des
            # guillemets imbriqués : le reste est du code.)
            if not re.search(r"[A-Za-zÀ-ÖØ-öø-ÿ\u0590-\u05ff]", re.sub(r"\$\{[^}]*\}|\$\{.*$|\$\w+|%[\d.$]*[sdf]|\\u[0-9a-fA-F]{4}", "", s)):
                continue
            found.append(s)
    return found


def exempt(rel: str) -> bool:
    return any(rel.startswith(prefix) for prefix in EXEMPT_FILES)


def scan() -> dict[str, list[str]]:
    result = {}
    for path in sorted(ANDROID.glob("*/src/main/kotlin/**/*.kt")):
        rel = path.relative_to(ANDROID).as_posix()
        if exempt(rel):
            continue
        found = literals(path.read_text(encoding="utf-8"))
        if found:
            result[rel] = sorted(set(found))
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--update", action="store_true", help="resserrer la liste (retirer seulement)")
    parser.add_argument("--list", action="store_true", help="ce qui reste, fichier par fichier")
    args = parser.parse_args()

    seen = literals(SELF_TEST)
    if sorted(seen) != sorted(SELF_TEST_EXPECTED):
        print(f"L'instrument est cassé : témoin vu {seen}, attendu {SELF_TEST_EXPECTED}.")
        return 2

    for prefix in EXEMPT_FILES:
        if not list(ANDROID.glob(prefix + "**/*.kt")) and not (ANDROID / prefix).is_file():
            print(f"Exemption sans objet : {prefix} n'existe plus. Retirez-la.")
            return 1

    current = scan()
    baseline = json.loads(BASELINE.read_text(encoding="utf-8")) if BASELINE.exists() else {}

    if args.list:
        total = 0
        for rel, items in current.items():
            print(f"{rel} ({len(items)})")
            for s in items:
                print(f"    {s}")
            total += len(items)
        print(f"\n{total} textes d'interface encore écrits dans le code.")
        return 0

    new = {rel: [s for s in items if s not in baseline.get(rel, [])] for rel, items in current.items()}
    new = {rel: items for rel, items in new.items() if items}
    gone = {rel: [s for s in items if s not in current.get(rel, [])] for rel, items in baseline.items()}
    gone = {rel: items for rel, items in gone.items() if items}

    if args.update:
        if new:
            print("--update ne fait que retirer. Ces textes sont nouveaux : passez-les en ressources.")
            for rel, items in new.items():
                for s in items:
                    print(f"  {rel} : « {s} »")
            return 1
        BASELINE.write_text(json.dumps(current, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        removed = sum(len(v) for v in gone.values())
        print(f"Liste resserrée : {removed} texte(s) retiré(s), {sum(len(v) for v in current.values())} restants.")
        return 0

    status = 0
    if new:
        status = 1
        print("Texte d'interface écrit dans le code — il va dans strings.xml, avec ses sept langues")
        print("reprises du catalogue d'iOS (app/Resources/Localizable.xcstrings) :")
        for rel, items in new.items():
            for s in items:
                print(f"  {rel} : « {s} »")
    if gone:
        status = 1
        print("Des textes listés ont quitté le code — resserrez le cliquet : ./scripts/check-android-strings.py --update")
        for rel, items in gone.items():
            for s in items:
                print(f"  {rel} : « {s} »")
    if status == 0:
        print(f"Cliquet tenu : {sum(len(v) for v in current.values())} textes encore dans le code, aucun nouveau.")
    return status


if __name__ == "__main__":
    sys.exit(main())
