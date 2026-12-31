#!/usr/bin/env python3
"""Check that the app's interface is translated — and inventory what is not.

    ./scripts/check-translations.py                 contrôler (le job `tests`)
    ./scripts/check-translations.py --inventory     le compte, par paquet
    ./scripts/check-translations.py --json out.json chaque littéral, classé
    ./scripts/check-translations.py --ref <git-ref> lire un ref plutôt que l'arbre

## Ce qu'il contrôle

1. Chaque clé de chaque catalogue (`Localizable.xcstrings`) porte sa
   traduction dans **chaque langue cible** (`TARGET_LANGUAGES`), à l'état
   `translated` — pluriels et variantes compris.
2. Chaque titre SwiftUI d'un paquet **du cliquet** (`ENFORCED_PACKAGES`) a sa
   clé au catalogue de sa cible.
3. **Partout** : aucun `Text("a " + "b")`, ni `Text("a " + code)`. `+` n'existe pas pour
   `LocalizedStringKey` ; l'expression est une `String`, et `swiftc -dump-ast`
   montre que `Text` choisit alors `init<S: StringProtocol>(_:)` — affichée
   telle quelle, **jamais traduite**, catalogue ou non. C'est la forme qui
   paraît traduisible et ne l'est pas.
4. Chaque exemption tient encore à sa raison.
5. L'instrument lui-même : voir ci-dessous.

## Comment il lit le code, et pourquoi pas autrement

Chaque littéral est classé par **la position où le compilateur le voit**, lue
dans l'arbre de `swiftc -dump-parse` : argument-titre d'une API SwiftUI,
`String` construite dans le code, clé, journal. Un motif sur le texte confond
`Text("Lexique")` et `let key = "Lexique"` ; l'arbre, non.

**Mais `swiftc -dump-parse` ment, et toujours sans erreur.** Mesuré sur
Swift 6.4.2, le 10 décembre 2026 — quatre fois :

| ce que fait le compilateur | ce que le relevé en faisait |
|---|---|
| n'écrit **jamais** le contenu d'un `#if`, actif ou non | 36 fichiers, 107 `#if` ; `RaccourcisDeLIcone.swift` relevé **vide** |
| après un `typealias` à type attribué, écrit les déclarations suivantes sous une même clé vide `""`, répétée | un `dict` n'en garde que la dernière : `FichesDuMac.swift` perdait « Fermer » et tout ce qui suit sa ligne 46 |
| écrit chaque `let x = "…"` deux fois (`original_init`, `processed_init`) | `ONTGamme.swift` : 132 littéraux pour 66 |
| écrit chaque cas d'`enum` deux fois | idem |

D'où **le lexer**, qui relève les littéraux dans la source elle-même, et la
règle qui en fait un témoin : **l'arbre et le lexer doivent compter autant de
littéraux, fichier par fichier**, sans quoi le contrôle échoue. Une perte
silencieuse future rompt cet accord. Le même appariement donne la ligne exacte
de chaque littéral — chercher sa valeur dans le texte tombait sur les
commentaires.

> Qui veut simplifier ce script en retirant le lexer doit d'abord trouver une
> autre façon de savoir que l'arbre n'a rien perdu.

## Sa limite, écrite ici plutôt que découverte

« Construit » (`built`) est une **présomption** : l'arbre dit où un littéral
naît, pas où il aboutit. Une `String` d'allure française peut n'atteindre
aucun écran, et l'inverse. Ce script le classe ; il ne le contrôle pas encore.
"""

from __future__ import annotations

import argparse
import json
import unicodedata
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
from pathlib import Path

# Le dépôt est celui **du script**, et non celui d'où l'on lance.
#
# Demander à git le dépôt du dossier courant faisait échouer l'alias
# `ont-check-translations` depuis `/tmp` — « not a git repository » —, alors
# que l'alias existe précisément pour lancer le script de n'importe où.
# Interroger git depuis le dossier du script reste juste partout : dans
# l'arbre principal, et dans un worktree, dont ce dossier est la racine.
REPO = Path(subprocess.run(
    ["git", "rev-parse", "--show-toplevel"],
    cwd=Path(__file__).resolve().parent,
    check=True, capture_output=True, text=True,
).stdout.strip())

# Ce qui part dans l'app. Les épreuves et les manifestes n'atteignent aucun écran.
SOURCE_ROOTS = ("app/Sources", "app/MacSources", "app/Widget", "app/Packages")
EXCLUDED_PARTS = ("/Tests/", "/UITests/", "/MacTests/", "Package.swift")

# Le catalogue de chaque cible. Un `Text` d'un paquet cherche dans `Bundle.main`,
# donc dans celui de l'app ; le widget est une autre extension, donc un autre
# `Bundle.main`, et il lui faut le sien.
APP_CATALOG = "app/Resources/Localizable.xcstrings"
# Les ponts du corpus (« la Loi », « Romains »…), dans chaque langue. Pas de
# littéral Swift derrière : les clés sont les `french` de `corpus.json`.
BRIDGE_CATALOG = "app/Resources/Ponts.xcstrings"
WIDGET_CATALOG = "app/Widget/Resources/Localizable.xcstrings"
# Les noms affichés — sous l'icône, dans la barre des menus du Mac. Mêmes
# règles : chaque clé, chaque langue.
INFOPLIST_CATALOGS = (
    "app/Resources/InfoPlist.xcstrings",
    "app/Widget/Resources/InfoPlist.xcstrings",
)

# Les langues dans lesquelles chaque clé doit être traduite. Le français est la
# langue source : il n'a pas de traduction, il a les clés.
TARGET_LANGUAGES: tuple[str, ...] = ("en", "ja", "de", "es", "he", "zh-Hans")

# ── Le cliquet ───────────────────────────────────────────────────────────────
# Les paquets dont **chaque titre** doit avoir sa clé. Chaque PR de traduction
# y ajoute le sien, dans son diff : le contrôle mord dès la première, et ne
# peut plus régresser sur ce qui est fait. Quand la liste couvrira tout, elle
# disparaîtra au profit de « partout ».
ENFORCED_PACKAGES: frozenset[str] = frozenset({
    "App", "Widget", "YouFeature", "ReadingFeature", "LexiconFeature", "PrintedBibleFeature", "QahalFeature",
    "ChuqqotFeature", "SearchFeature", "ONTDesignSystem", "MacSources", "ONTKit", "ONTData",
})


# ── Ce que les API SwiftUI traduisent d'elles-mêmes ──────────────────────────
# Le premier argument sans étiquette de ces vues est une `LocalizedStringKey`.
TITLE_VIEWS = {
    "Text", "Label", "Button", "Toggle", "Picker", "Menu", "TextField",
    "SecureField", "Link", "NavigationLink", "LabeledContent",
    "ContentUnavailableView", "Stepper", "DatePicker", "ProgressView",
    "ShareLink", "GroupBox", "DisclosureGroup", "ControlGroup", "Section",
    "Tab", "CommandMenu", "Window", "WindowGroup", "MenuBarExtra",
    "ColorPicker", "Gauge",
    # Composants maison qui reçoivent un `LocalizedStringKey` : leur littéral est
    # une clé. `ONTHero` pris pour une `String` a fait réécrire « Reprendre » en
    # `String(localized:)`, que le compilateur a refusé.
    "ONTHero",
}
TITLE_MODIFIERS = {
    "navigationTitle", "navigationSubtitle", "navigationBarTitle", "help",
    "accessibilityLabel", "accessibilityHint", "accessibilityValue",
    "accessibilityInputLabels", "alert", "confirmationDialog", "badge",
    "accessibilityCustomContent", "accessibilityAction",
    # Le widget : son nom et sa description dans la galerie.
    "configurationDisplayName", "description",
}
TITLE_LABELS = {"prompt", "named", "titleKey", "label", "sousTitre"}

# ── Ce qui n'est jamais un texte d'interface ─────────────────────────────────
IGNORED_CALLEES = {
    # Ressources, symboles, adresses.
    "Image", "Color", "custom", "URL", "UTType", "Name", "NSUserActivity",
    "UIImage", "NSImage", "imageResource", "ImageResource", "Symbol", "Font",
    "url", "appendingPathComponent", "appending", "forResource",
    "fileExtension", "data", "decode", "encode", "Data",
    # Journaux, assertions, télémétrie.
    "print", "debugPrint", "NSLog", "os_log", "Logger", "fatalError",
    "precondition", "preconditionFailure", "assert", "assertionFailure",
    "report", "breadcrumb",
    # Identifiants et clés.
    "accessibilityIdentifier", "tag", "id", "matchedGeometryEffect",
    "AppStorage", "SceneStorage", "Notification", "systemImage", "Preview",
    "NSPredicate", "Regex",
    # Des chaînes comparées ou transformées, jamais montrées.
    "contains", "hasPrefix", "hasSuffix", "replacingOccurrences", "split",
    "components", "range", "firstRange", "starts", "trimmingPrefix",
    # Protocole et décodage.
    "setValue", "addValue", "URLQueryItem", "dataCorruptedError",
    "DecodingError", "EncodingError",
    # Un gabarit de date suit déjà la langue de l'appareil : le traduire le
    # casserait.
    "setLocalizedDateFormatFromTemplate",
}
IGNORED_LABELS = {
    "systemName", "systemImage", "forKey", "forResource", "withExtension",
    "ofType", "subsystem", "category", "identifier", "id", "bundle", "image",
    "imageName", "context", "key", "accessibilityIdentifier", "scheme",
    "host", "path", "kind", "forHTTPHeaderField", "url",
}
LOGGER_METHODS = {
    "debug", "info", "notice", "warning", "error", "fault", "trace",
    "critical", "log",
}
LOCALIZING_CALLEES = {
    "NSLocalizedString", "LocalizedStringKey", "LocalizedStringResource",
}

HEBREW = re.compile(r"[֐-׿]")
LETTER = re.compile(r"[A-Za-zÀ-ÿ]")
# Une clé, un identifiant, un chemin : un seul jeton, rien d'une phrase.
TECHNICAL_TOKEN = re.compile(
    r"^(?:[a-z0-9_.\-/:#@%+]+|[A-Z0-9_]+|[a-z]+(?:[A-Z][a-z0-9]*)+|[^\s]*[./:][^\s]*)$"
)
# Un mot d'interface isolé : capitale puis minuscules, accents compris.
UI_WORD = re.compile(r"^[A-ZÀ-Þ][a-zà-ÿ'’]+[.…!?]?$")
FORMAT_SPECIFIER = re.compile(r"%(?:\d+\$)?(?:lld|llu|ld|lu|d|u|lf|f|@|lx|x|c|s)")
IF_DIRECTIVE = re.compile(r"^\s*#(if|elseif|else|endif)\b(.*)$")

CONCATENATED_TITLE = "concaténé : SwiftUI reçoit une String"

# Un nom propre, une licence, un nom de fonte : une `String` du code qui
# s'affiche et ne se traduit jamais. Il n'y a pas d'équivalent de
# `Text(verbatim:)` pour une constante ; le marqueur se pose donc **au site**,
# sur la ligne ou sur une ligne de commentaire juste au-dessus, avec sa raison :
#
#     // ne se traduit pas : noms de fontes
#
# Le prochain lecteur du code voit pourquoi sans ouvrir ce script.
VERBATIM_MARK = "ne se traduit pas"

# Les titres non littéraux déjà présents, chacun avec le paquet qui le
# réglera. La forme est refusée partout ailleurs, dès maintenant ; un site de
# cette liste qui disparaît fait rougir, pour qu'on l'en retire.
KNOWN_DYNAMIC_TITLES: dict[tuple[str, str], str] = {
    # Vide depuis la traduction de Reading : `BibleTab` passe désormais
    # `String(localized: "Chapitres")` des deux côtés du `??`.
}
# `x ?? "défaut"`, ou un ternaire dont une branche est du code : le littéral
# prend le type `String` de l'autre opérande, et `Text` l'affiche tel quel. À
# la différence de `+`, le remède n'est pas mécanique — il faut savoir ce que
# vaut l'autre branche —, donc il se règle avec son paquet, au cliquet.
DYNAMIC_TITLE = "valeur non littérale : SwiftUI reçoit une String"
LITERAL_KINDS = ("string_literal_expr", "interpolated_string_literal_expr")


def string_typed(sequence: dict) -> str | None:
    """Ce qui fait d'une expression de titre une `String`, ou `None`.

    Une `LocalizedStringKey` ne naît que d'un littéral. Dès qu'une **valeur**
    de l'expression est du code, l'expression entière est une `String`.

    Dans l'arbre sans typage, `c ? a : b` paraît comme `[c, ternaire(a), b]` :
    la condition `c` est du code sans être une valeur, et seules `a` et `b`
    comptent.
    """
    elements = sequence.get("elements") or []
    operators = {
        e.get("name") for e in elements[1::2]
        if e.get("_kind") == "unresolved_decl_ref_expr"
    }
    if "+" in operators:
        return CONCATENATED_TITLE
    if "??" in operators:
        return DYNAMIC_TITLE
    for index, element in enumerate(elements):
        if element.get("_kind") == "ternary_expr":
            then = element.get("then_expr") or element.get("then") or {}
            other = elements[index + 1] if index + 1 < len(elements) else {}
            if then.get("_kind") not in LITERAL_KINDS or other.get("_kind") not in LITERAL_KINDS:
                return DYNAMIC_TITLE
    return None


@dataclass
class Literal:
    package: str
    file: str
    line: int
    value: str
    kind: str          # title | built | localized | verbatim | ignored
    context: str       # l'appel ou la déclaration qui reçoit le littéral
    interpolated: bool
    span: tuple[int, int] = (0, 0)   # du premier guillemet au dernier, + compris


@dataclass
class SourceFile:
    path: str
    text: str


# ═════════════════════════════════════════════════════════════════════════════
# Lire les sources
# ═════════════════════════════════════════════════════════════════════════════

def package_of(path: str) -> str:
    parts = path.split("/")
    if parts[1] == "Packages":
        return parts[4] if parts[2] == "ONTFeatures" else parts[2]
    return {"Sources": "App", "MacSources": "MacSources", "Widget": "Widget"}.get(
        parts[1], parts[1]
    )


def git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=REPO, capture_output=True, text=True)


def swift_sources(ref: str | None) -> list[SourceFile]:
    if ref:
        listed = git("ls-tree", "-r", "--name-only", ref, "--", *SOURCE_ROOTS)
        listed.check_returncode()
        names = listed.stdout.split()
    else:
        names = [
            str(p.relative_to(REPO))
            for root in SOURCE_ROOTS
            for p in (REPO / root).rglob("*.swift")
        ]
    names = sorted(
        n for n in names
        if n.endswith(".swift") and not any(x in n for x in EXCLUDED_PARTS)
    )
    sources = []
    for name in names:
        if ref:
            shown = git("show", f"{ref}:{name}")
            shown.check_returncode()
            sources.append(SourceFile(name, shown.stdout))
        else:
            sources.append(SourceFile(name, (REPO / name).read_text()))
    return sources


def unfold_conditionals(text: str) -> tuple[str, set[int]]:
    """Toutes les branches des `#if`, visibles au compilateur.

    Swift exige que chaque branche d'un `#if` soit **syntaxiquement complète**
    — ce n'est pas le préprocesseur C. Retirer les seules lignes de directive en
    gardant toutes les branches rend donc toujours un source analysable, et les
    déclarations en double ne gênent pas une analyse sans typage.

    Chaque directive devient des espaces de même longueur : les positions —
    pas seulement les numéros de ligne — restent celles du fichier, et une
    réécriture peut viser un littéral par son décalage. Rend aussi les lignes qui ne vivent que sous `#if DEBUG`,
    qui ne partent pas en production.
    """
    out: list[str] = []
    debug_lines: set[int] = set()
    # Pour chaque bloc ouvert : [est-ce DEBUG, sommes-nous dans sa branche positive].
    blocks: list[list[bool]] = []
    for number, line in enumerate(text.splitlines(keepends=True), start=1):
        directive = IF_DIRECTIVE.match(line)
        if directive:
            kind, condition = directive.group(1), directive.group(2).strip()
            if kind == "if":
                is_debug = condition == "DEBUG"
                blocks.append([is_debug, is_debug])
            elif kind in ("elseif", "else") and blocks:
                blocks[-1][1] = False
            elif kind == "endif" and blocks:
                blocks.pop()
            body = line[:-1] if line.endswith("\n") else line
            out.append(" " * len(body) + ("\n" if line.endswith("\n") else ""))
            continue
        if any(in_debug for _, in_debug in blocks):
            debug_lines.add(number)
        out.append(line)
    return "".join(out), debug_lines


# ═════════════════════════════════════════════════════════════════════════════
# L'arbre du compilateur, et ses quatre mensonges
# ═════════════════════════════════════════════════════════════════════════════

REPAIRED: list[str] = []
MISALIGNED: list[str] = []


def keep_repeated_keys(pairs: list[tuple[str, object]]) -> dict:
    """Garde chaque valeur d'une clé répétée — voir le deuxième mensonge."""
    out: dict = {}
    for key, value in pairs:
        unique, n = key, 1
        while unique in out:
            unique, n = f"{key}#{n}", n + 1
        out[unique] = value
    return out


def rebalance(raw: str) -> str:
    """Referme les crochets que le compilateur oublie, sans rien retirer.

    Même défaut que le deuxième mensonge : sur un `typealias` à type attribué,
    il manque une accolade, et le fichier entier devenait illisible.
    """
    out, stack = [], []
    in_string = escaped = False
    closer_of = {"{": "}", "[": "]"}
    for c in raw:
        if in_string:
            out.append(c)
            if escaped:
                escaped = False
            elif c == "\\":
                escaped = True
            elif c == '"':
                in_string = False
            continue
        if c == '"':
            in_string = True
        elif c in "{[":
            stack.append(c)
        elif c in "}]":
            while stack and closer_of[stack[-1]] != c:
                out.append(closer_of[stack.pop()])
            if stack:
                stack.pop()
        out.append(c)
    out.extend(closer_of[o] for o in reversed(stack))
    return "".join(out)


def syntax_tree(text: str, path: str) -> dict:
    with tempfile.NamedTemporaryFile("w", suffix=".swift", delete=False) as f:
        f.write(text)
        tmp = f.name
    try:
        dumped = subprocess.run(
            ["xcrun", "swiftc", "-dump-parse", "-dump-ast-format", "json", tmp],
            check=True, capture_output=True, text=True,
        ).stdout
    finally:
        Path(tmp).unlink()
    try:
        return json.loads(dumped, object_pairs_hook=keep_repeated_keys)
    except json.JSONDecodeError:
        REPAIRED.append(path)
        return json.loads(rebalance(dumped), object_pairs_hook=keep_repeated_keys)


def string_token_spans(text: str) -> list[tuple[int, int]]:
    """Début et fin de chaque littéral de chaîne, dans l'ordre de la source.

    Le témoin de l'arbre : il saute les commentaires (imbriqués compris), suit
    les chaînes brutes `#"…"#` et multilignes, et descend dans les
    interpolations, dont les littéraux internes sont des jetons à part entière.
    """
    spans: list[list[int]] = []
    # Pile de modes : ("code", profondeur de parenthèses, -1 hors interpolation)
    # ou ("string", multiligne, nombre de dièses, index de son jeton).
    modes: list[tuple] = [("code", -1)]
    i, n = 0, len(text)
    while i < n:
        mode = modes[-1]
        if mode[0] == "code":
            if text.startswith("//", i):
                end = text.find("\n", i)
                i = n if end < 0 else end
            elif text.startswith("/*", i):
                depth, i = 1, i + 2
                while i < n and depth:
                    if text.startswith("/*", i):
                        depth, i = depth + 1, i + 2
                    elif text.startswith("*/", i):
                        depth, i = depth - 1, i + 2
                    else:
                        i += 1
            elif text[i] == '"' or (text[i] == "#" and re.match(r'#+"', text[i:i + 8])):
                hashes = 0
                while text[i + hashes] == "#":
                    hashes += 1
                spans.append([i, -1])
                quote = i + hashes
                multiline = text.startswith('"""', quote)
                modes.append(("string", multiline, hashes, len(spans) - 1))
                i = quote + (3 if multiline else 1)
            elif text[i] == "(" and mode[1] >= 0:
                modes[-1] = ("code", mode[1] + 1)
                i += 1
            elif text[i] == ")" and mode[1] >= 0:
                if mode[1] == 0:
                    modes.pop()  # fin de l'interpolation
                else:
                    modes[-1] = ("code", mode[1] - 1)
                i += 1
            else:
                i += 1
        else:
            _, multiline, hashes, token = mode
            closer = ('"""' if multiline else '"') + "#" * hashes
            escape = "\\" + "#" * hashes
            if text.startswith(closer, i):
                modes.pop()
                i += len(closer)
                spans[token][1] = i
            elif text.startswith(escape, i):
                after = i + len(escape)
                if after < n and text[after] == "(":
                    modes.append(("code", 0))
                i = after + 1
            else:
                i += 1
    return [(start, end) for start, end in spans]


# ═════════════════════════════════════════════════════════════════════════════
# Classer
# ═════════════════════════════════════════════════════════════════════════════

def callee_of(call: dict) -> tuple[str, str]:
    """Le nom appelé, et celui de sa base quand l'appel est pointé."""
    fn = call.get("fn") or {}
    kind = fn.get("_kind")
    if kind in ("unresolved_decl_ref_expr", "unresolved_member_expr"):
        return fn.get("name", ""), ""
    if kind == "unresolved_dot_expr":
        base = fn.get("base") or fn.get("sub_expr") or {}
        base_name = base.get("name") or base.get("field") or ""
        if base.get("_kind") == "call_expr":
            # `Logger(subsystem:…).error("…")` : la base est un appel, et son
            # nom est celui de ce qu'il construit.
            base_name = callee_of(base)[0]
        return fn.get("field", "").split("(")[0], base_name
    if kind == "unresolved_specialize_expr":
        return (fn.get("sub_expr") or {}).get("name", ""), ""
    return kind or "", ""


def nodes_of_kind(node, kind):
    if isinstance(node, dict):
        if node.get("_kind") == kind:
            yield node
        for v in node.values():
            yield from nodes_of_kind(v, kind)
    elif isinstance(node, list):
        for v in node:
            yield from nodes_of_kind(v, kind)


def interpolated_value(node: dict) -> str:
    """Le littéral interpolé, ses trous rendus par `%@` — la forme d'une clé.

    L'appel `appendInterpolation` n'est pas marqué `implicit` ; seule sa
    fonction l'est. L'exiger sur l'appel faisait perdre chaque trou.
    """
    pieces: list[str] = []

    def walk(n):
        if isinstance(n, dict):
            if n.get("_kind") == "call_expr":
                field = (n.get("fn") or {}).get("field", "")
                if field.startswith("appendLiteral"):
                    pieces.extend(l.get("value", "") for l in nodes_of_kind(n, "string_literal_expr"))
                    return
                if field.startswith("appendInterpolation"):
                    pieces.append("%@")
                    return
            for v in n.values():
                walk(v)
        elif isinstance(n, list):
            for v in n:
                walk(v)

    walk(node)
    return "".join(pieces)


def looks_like_ui_text(value: str) -> bool:
    # Un trou ne dit rien de l'allure : « %@ vient de paraître » est une
    # notification, et écarter ce qui commence par `%` la faisait disparaître.
    v = value.replace("%@", " ").strip()
    if not v or not LETTER.search(v):
        return False
    if value != value.strip() and re.fullmatch(r"[a-zà-ÿ]+", v):
        # « et » entre deux espaces : un mot qui lie une phrase construite
        # dans le code, jamais une clé. `liste()` l'écrivait ainsi.
        return True
    if " " in v or " " in v:
        return not v.startswith(("http", "/", "SELECT", "{"))
    if TECHNICAL_TOKEN.match(v):
        return False
    return bool(UI_WORD.match(v) or re.search(r"[À-ÿ]", v))


def declaration_name(stack: list[tuple[dict, str | None]], below: int) -> str | None:
    for k in range(below, -1, -1):
        owner = stack[k][0]
        if owner.get("_kind") in ("var_decl", "func_decl"):
            name = owner.get("name")
            if isinstance(name, dict):
                name = (name.get("base_name") or {}).get("name", "")
            if name:
                return f"{owner['_kind'].split('_')[0]} {name}"
    return None


LOCALIZED_RESULT_TYPES = {"LocalizedStringKey", "LocalizedStringResource"}


def returns_localized_key(stack: list[tuple[dict, str | None]], i: int) -> bool:
    """Le littéral est-il rendu par une fonction qui renvoie une clé ?

    On remonte jusqu'à la `func` qui l'enferme. Une closure rencontrée avant
    elle rend sa propre valeur, dont on ne sait pas le type : on s'arrête.
    """
    for j in range(i, -1, -1):
        node, kind = stack[j]
        if kind == "closure_expr":
            return False
        if kind == "func_decl":
            return (node.get("result") or {}).get("id") in LOCALIZED_RESULT_TYPES
    return False


def classify(stack: list[tuple[dict, str | None]], value: str) -> tuple[str, str]:
    """La classe d'un littéral, et ce qui le reçoit, d'après ses ancêtres."""
    if HEBREW.search(value):
        return "verbatim", "hébreu"

    # La forme de l'expression qui porte le littéral, si c'est une séquence
    # d'opérateurs : elle décide si un titre reçoit une clé ou une `String`.
    typed: str | None = None
    nested_in_interpolation = False

    for i in range(len(stack) - 1, -1, -1):
        node, kind = stack[i]

        if kind == "sequence_expr" and typed is None:
            typed = string_typed(node) or ""

        if kind in ("enum_element_decl", "enum_case_decl"):
            # « Dans le texte », « Vocabulaire fixé » : des `rawValue` montrés.
            # Une clé brute (`verset-du-jour`) reste écartée par son allure.
            return ("built" if looks_like_ui_text(value) else "ignored"), "rawValue"
        if kind in ("custom_attr", "macro_expansion_expr", "macro_expansion_decl"):
            return "ignored", kind

        if kind == "argument":
            label = node.get("label", "")
            call = next(
                (stack[j][0] for j in range(i - 1, -1, -1)
                 if stack[j][0].get("_kind") == "call_expr"),
                None,
            )
            if call is None:
                continue
            name, base = callee_of(call)
            if name == "appendInterpolation":
                # `"profil \(x ? "absent" : "reçu")"` : le littéral entre dans
                # une chaîne interpolée ; c'est ce qui reçoit **cette** chaîne
                # qui décide — un journal reste un journal. Sous un titre, il y
                # entre comme `String`, par `%@`, et n'est pas traduit.
                nested_in_interpolation = True
                continue
            context = f"{base + '.' if base else ''}{name}({label + ':' if label else ''})"

            if name == "Text" and label == "verbatim":
                return "verbatim", context
            if (name == "String" and label == "localized") or name in LOCALIZING_CALLEES:
                return "localized", context
            if name in IGNORED_CALLEES or label in IGNORED_LABELS:
                return "ignored", context
            if name in LOGGER_METHODS and "log" in base.lower():
                return "ignored", context
            is_title_api = name in TITLE_VIEWS or name in TITLE_MODIFIERS
            if (label in TITLE_LABELS and (is_title_api or name == "searchable")) or (
                not label and is_title_api
            ):
                if nested_in_interpolation:
                    return (("built" if looks_like_ui_text(value) else "ignored"),
                            f"{context} — interpolé : entre comme String, non traduit")
                if typed == CONCATENATED_TITLE or (typed and LETTER.search(value)):
                    return "built", f"{context} — {typed}"
                return "title", context
            return ("built" if looks_like_ui_text(value) else "ignored"), context

        if kind in ("return_stmt", "func_decl") and returns_localized_key(stack, i):
            # `func message() -> LocalizedStringKey { "…" }` : le littéral **est**
            # une clé, que le type de retour a construite. RightsRegistry écrit
            # ainsi ses messages d'erreur (#461) ; les prendre pour des `String`
            # refusait du texte bel et bien traduit.
            context = declaration_name(stack, i) or kind
            return "localized", f"{context} -> clé"

        if kind in ("return_stmt", "var_decl", "pattern_binding_decl",
                    "assign_expr", "func_decl", "accessor_decl"):
            # Une `String` du code ; le contexte nomme sa déclaration, pour qu'on
            # la retrouve sans ouvrir le fichier.
            context = declaration_name(stack, i) or kind
            return ("built" if looks_like_ui_text(value) else "ignored"), context

    return ("built" if looks_like_ui_text(value) else "ignored"), "?"


def literals_of(source: SourceFile) -> list[Literal]:
    text, debug_lines = unfold_conditionals(source.text)
    tree = syntax_tree(text, source.path)

    # Tous les littéraux, vides compris, dans l'ordre de l'arbre — qui est
    # celui de la source. Chacun dit combien de jetons du lexer il couvre.
    found: list[tuple[str, str, str, bool, int]] = []
    literal_kinds = ("string_literal_expr", "interpolated_string_literal_expr")

    def descend(node, stack):
        stack.append((node, node.get("_kind")))
        for key, v in node.items():
            if key not in ("range", "_kind"):
                walk(v, stack)
        stack.pop()

    def walk(node, stack):
        if isinstance(node, list):
            for v in node:
                walk(v, stack)
            return
        if not isinstance(node, dict):
            return
        kind = node.get("_kind")

        # Les segments d'une interpolation appartiennent à la chaîne qui les
        # contient ; ce ne sont pas des jetons.
        if kind == "call_expr" and (node.get("fn") or {}).get("field", "").startswith("appendLiteral"):
            return

        if kind == "sequence_expr":
            elements = node.get("elements") or []
            if (len(elements) >= 3 and len(elements) % 2 == 1
                    and all(e.get("_kind") in literal_kinds for e in elements[::2])
                    and all(e.get("_kind") == "unresolved_decl_ref_expr"
                            and e.get("name") == "+" for e in elements[1::2])):
                # « …Vérifiez que cet app » + « est bien connecté… » : une seule
                # phrase, donc une seule clé.
                parts = elements[::2]
                value = "".join(
                    interpolated_value(e) if e["_kind"] == literal_kinds[1]
                    else e.get("value", "") for e in parts
                )
                interpolated = any(e["_kind"] == literal_kinds[1] for e in parts)
                cls, context = classify(stack, value) if value.strip() else ("ignored", "vide")
                if cls == "title":
                    cls, context = "built", f"{context} — {CONCATENATED_TITLE}"
                else:
                    context += " — concaténé"
                found.append((value, cls, context, interpolated, len(parts)))
                stack.append((node, kind))
                for e in parts:
                    if e["_kind"] == literal_kinds[1]:
                        descend(e, stack)
                stack.pop()
                return

        if kind in literal_kinds:
            interpolated = kind == literal_kinds[1]
            value = interpolated_value(node) if interpolated else node.get("value", "")
            cls, context = classify(stack, value) if value.strip() else ("ignored", "vide")
            found.append((value, cls, context, interpolated, 1))
            if interpolated:
                # `\(estLie ? "lié" : "non lié")` : deux textes visibles, et des
                # `String`, puisqu'ils entrent dans la clé par un `%@`.
                descend(node, stack)
            return

        stack.append((node, kind))
        for key, v in node.items():
            # Troisième mensonge : `processed_init` redit `original_init`.
            if key in ("range", "_kind", "processed_init"):
                continue
            # Quatrième : un cas d'`enum` paraît sous `enum_case_decl.elements`
            # et de nouveau sous `enum_decl.members`.
            if kind == "enum_decl" and key == "members" and isinstance(v, list):
                v = [m for m in v
                     if not (isinstance(m, dict) and m.get("_kind") == "enum_element_decl")]
            walk(v, stack)
        stack.pop()

    walk(tree, [])

    tokens = string_token_spans(text)
    expected = sum(entry[4] for entry in found)
    if len(tokens) != expected:
        MISALIGNED.append(f"{source.path} — arbre {expected}, lexer {len(tokens)}")
        return []

    source_lines = text.splitlines()

    def marked_verbatim(line: int) -> str | None:
        """La raison du marqueur qui couvre cette ligne, s'il y en a un."""
        def comment(n: int) -> str | None:
            if not 1 <= n <= len(source_lines):
                return None
            code, sep, rest = source_lines[n - 1].partition("//")
            return rest if sep and VERBATIM_MARK in rest else None
        same = comment(line)
        if same is not None:
            return same.strip()
        above = comment(line - 1)
        if above is not None and not source_lines[line - 2].split("//")[0].strip():
            return above.strip()
        return None

    literals: list[Literal] = []
    cursor = 0
    for value, cls, context, interpolated, weight in found:
        line = text.count("\n", 0, tokens[cursor][0]) + 1
        span = (tokens[cursor][0], tokens[cursor + weight - 1][1])
        cursor += weight
        if not value.strip():
            continue
        if line in debug_lines:
            cls, context = "ignored", f"#if DEBUG — {context}"
        elif cls == "built" and (reason := marked_verbatim(line)) is not None:
            cls, context = "verbatim", reason
        literals.append(Literal(
            package=package_of(source.path), file=source.path, line=line,
            value=value, kind=cls, context=context, interpolated=interpolated,
            span=span,
        ))
    return literals


# ═════════════════════════════════════════════════════════════════════════════
# Les exemptions — chacune avec la garde de sa raison
# ═════════════════════════════════════════════════════════════════════════════

def reachable_outside_debug(type_name: str, own_file: str,
                            sources: list[SourceFile]) -> list[str]:
    """Où `type_name` est nommé hors de son fichier et hors `#if DEBUG`."""
    pattern = re.compile(rf"\b{re.escape(type_name)}\b")
    hits = []
    for source in sources:
        if source.path == own_file:
            continue
        _, debug_lines = unfold_conditionals(source.text)
        for number, line in enumerate(source.text.splitlines(), start=1):
            code = line.split("//")[0]
            if pattern.search(code) and number not in debug_lines:
                hits.append(f"{source.path}:{number}")
    return hits


DSCATALOG = "app/Packages/ONTDesignSystem/Sources/ONTDesignSystem/Catalog/DSCatalog.swift"

# Une exemption sans garde survit à son motif. Chacune nomme sa raison, et la
# fonction qui vérifie qu'elle tient encore.
EXEMPTIONS: dict[str, tuple[str, object]] = {
    DSCATALOG: (
        "le catalogue du design system n'est atteint que par le lien sous "
        "`#if DEBUG` de YouTab.swift — aucun lecteur n'y arrive",
        lambda sources: [
            f"DSCatalog est atteignable hors DEBUG ({hit}) : l'exemption ne tient "
            "plus, il faut le traduire ou le remettre sous DEBUG"
            for hit in reachable_outside_debug("DSCatalog", DSCATALOG, sources)
        ],
    ),
}


# ═════════════════════════════════════════════════════════════════════════════
# Contrôler
# ═════════════════════════════════════════════════════════════════════════════

def normalized_key(key: str) -> str:
    """La clé, chaque spécificateur ramené à `%@`.

    SwiftUI écrit `%lld` pour un `Int` et `%@` pour une `String` ; une analyse
    sans typage ne connaît pas le type du trou. On compare ce que les deux savent.
    """
    return FORMAT_SPECIFIER.sub("%@", key)


def catalog_of(path: str) -> str:
    return WIDGET_CATALOG if path.startswith("app/Widget/") else APP_CATALOG


def read_catalog(path: str, ref: str | None) -> dict | None:
    if ref:
        shown = git("show", f"{ref}:{path}")
        return json.loads(shown.stdout) if shown.returncode == 0 else None
    file = REPO / path
    return json.loads(file.read_text()) if file.exists() else None


def untranslated(key: str, entry: dict) -> list[str]:
    faults = []
    for language in TARGET_LANGUAGES:
        localized = (entry.get("localizations") or {}).get(language) or {}
        variations = localized.get("variations")
        if variations:
            # Pluriels, appareils : chaque branche doit être traduite.
            faults += [
                f"« {key} » — {kind}.{case} sans traduction {language}"
                for kind, cases in variations.items()
                for case, body in cases.items()
                if (body.get("stringUnit") or {}).get("state") != "translated"
                or not (body.get("stringUnit") or {}).get("value")
            ]
            continue
        unit = localized.get("stringUnit") or {}
        if unit.get("state") != "translated" or not unit.get("value"):
            faults.append(f"« {key} » — traduction {language} {unit.get('state', 'absente')}")
    return faults


def check(literals: list[Literal], sources: list[SourceFile], ref: str | None) -> list[str]:
    """Chaque faute, une ligne chacune. Vide : tout tient."""
    faults: list[str] = []

    # 1. Chaque clé est traduite.
    keys_of: dict[str, set[str]] = {}
    for path in (APP_CATALOG, WIDGET_CATALOG, *INFOPLIST_CATALOGS, BRIDGE_CATALOG):
        catalog = read_catalog(path, ref) or {}
        entries = catalog.get("strings", {})
        keys_of[path] = {normalized_key(k) for k in entries}
        for key, entry in entries.items():
            if entry.get("shouldTranslate") is False:
                continue
            faults += [f"{path} : {fault}" for fault in untranslated(key, entry)]

    # 1 bis. Chaque pont du corpus public a sa ligne dans la table des ponts.
    #    Sans elle, `Registre.bridge` rend le français sans rien dire : un
    #    livre ajouté par le vault paraîtrait traduit partout sauf là. Le
    #    corpus **public** seulement — l'atelier ne passe jamais par ici.
    corpus_file = REPO / "app/Resources/data/corpus.json"
    if corpus_file.exists() and not ref:
        bridges: set[str] = set()
        def collect(node: object) -> None:
            if isinstance(node, dict):
                if isinstance(node.get("french"), str) and node["french"].strip():
                    bridges.add(unicodedata.normalize("NFC", node["french"]))
                for value in node.values():
                    collect(value)
            elif isinstance(node, list):
                for value in node:
                    collect(value)
        collect(json.loads(corpus_file.read_text()))
        # Les ponts des sections viennent du pipeline (`SECTIONS`), et changent
        # avant que le corpus embarqué soit régénéré : le 10 décembre 2026,
        # #488 en a renommé sept que `corpus.json` ne portait pas encore.
        config = REPO / "pipeline/src/config.rs"
        if config.exists():
            block = config.read_text().split("pub const SECTIONS", 1)[-1].split("];", 1)[0]
            for match in re.finditer(r'\(\s*"[a-z-]+",\s*"([^"]+)"', block):
                bridges.add(unicodedata.normalize("NFC", match.group(1)))
        bridge_catalog = read_catalog(BRIDGE_CATALOG, None) or {"strings": {}}
        known = {unicodedata.normalize("NFC", k) for k in bridge_catalog["strings"]}
        for missing in sorted(bridges - known):
            faults.append(f"{BRIDGE_CATALOG} : le pont « {missing} » du corpus n'a pas de ligne")

    # 2. Les titres des paquets du cliquet ont leur clé.
    for lit in literals:
        if (lit.kind in ("title", "localized") and lit.package in ENFORCED_PACKAGES
                and lit.file not in EXEMPTIONS):
            if normalized_key(lit.value) not in keys_of[catalog_of(lit.file)]:
                faults.append(f"{lit.file}:{lit.line} : « {lit.value} » absent de {catalog_of(lit.file)}")

    # 3. Partout : la concaténation qu'aucun catalogue ne traduira. `built`
    #    seulement : sous `#if DEBUG` le littéral passe à `ignored` mais garde
    #    la mention dans son contexte, et `YouTab.swift:259` était compté.
    for lit in literals:
        if lit.kind == "built" and CONCATENATED_TITLE in lit.context and lit.file not in EXEMPTIONS:
            faults.append(
                f"{lit.file}:{lit.line} : « {lit.value[:48]}… » — `+` donne une String, "
                "que Text affiche sans la traduire ; écrire un seul littéral"
            )

    # 3 bis. Partout : un titre qui reçoit une valeur non littérale.
    seen_dynamic: set[tuple[str, str]] = set()
    for lit in literals:
        if lit.kind == "built" and DYNAMIC_TITLE in lit.context and lit.file not in EXEMPTIONS:
            seen_dynamic.add((lit.file, lit.value))
            if (lit.file, lit.value) not in KNOWN_DYNAMIC_TITLES:
                faults.append(
                    f"{lit.file}:{lit.line} : « {lit.value[:48]} » — sous `??` ou un "
                    "ternaire à branche de code, Text reçoit une String et ne la "
                    "traduit pas"
                )
    for site in KNOWN_DYNAMIC_TITLES:
        if site not in seen_dynamic:
            faults.append(f"site connu disparu, à retirer de KNOWN_DYNAMIC_TITLES : {site[0]} — « {site[1]} »")

    # 2 bis. Dans un paquet du cliquet, plus rien de construit : tout texte
    #        d'interface passe par le catalogue, ou dit pourquoi il n'y passe pas.
    for lit in literals:
        if (lit.kind == "built" and lit.package in ENFORCED_PACKAGES
                and lit.file not in EXEMPTIONS):
            faults.append(
                f"{lit.file}:{lit.line} : « {lit.value[:48]} » ({lit.context}) — "
                "texte construit dans un paquet traduit : `String(localized:)`, "
                "ou `verbatim` s'il ne se traduit pas"
            )

    # 4. Chaque exemption tient encore à sa raison.
    present = {s.path for s in sources}
    for path, (_, guard) in EXEMPTIONS.items():
        if path not in present:
            faults.append(f"exemption sans objet, {path} n'existe plus : la retirer")
        faults += guard(sources)

    # 5. L'instrument : un relevé partiel ne passe pas pour un relevé complet.
    faults += [f"arbre et lexer en désaccord : {m}" for m in MISALIGNED]
    return faults


# ═════════════════════════════════════════════════════════════════════════════

def print_inventory(literals: list[Literal]) -> None:
    kinds = ("title", "built")
    table: dict[str, dict[str, set]] = defaultdict(lambda: defaultdict(set))
    concatenated: Counter = Counter()
    for lit in literals:
        if lit.kind in kinds and lit.file not in EXEMPTIONS:
            table[lit.package][lit.kind].add(lit.value)
            if CONCATENATED_TITLE in lit.context:
                concatenated[lit.package] += 1
    print(f"{'paquet':<16}{'titres':>8}{'construits':>12}{'dont Text+':>12}{'distincts':>11}")
    every_title, every_built = set(), set()
    for pkg in sorted(table, key=lambda p: -len(table[p]["title"] | table[p]["built"])):
        titles, built = table[pkg]["title"], table[pkg]["built"]
        every_title |= titles
        every_built |= built
        print(f"{pkg:<16}{len(titles):>8}{len(built):>12}{concatenated[pkg]:>12}"
              f"{len(titles | built):>11}")
    print(f"{'TOTAL':<16}{len(every_title):>8}{len(every_built):>12}"
          f"{sum(concatenated.values()):>12}{len(every_title | every_built):>11}")
    for path, (reason, _) in EXEMPTIONS.items():
        n = len({l.value for l in literals if l.file == path and l.kind in kinds})
        print(f"\nexempté : {path.split('/')[-1]} — {n} textes — {reason}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--ref", help="lire les sources à ce ref git plutôt que l'arbre de travail")
    parser.add_argument("--inventory", action="store_true", help="le compte par paquet, sans contrôler")
    parser.add_argument("--json", type=Path, help="écrire chaque littéral classé dans ce fichier")
    args = parser.parse_args()

    sources = swift_sources(args.ref)
    literals: list[Literal] = []
    unread: list[str] = []

    def read(source: SourceFile) -> list[Literal]:
        try:
            return literals_of(source)
        except subprocess.CalledProcessError as error:
            # Un fichier que le compilateur n'a pas lu est un trou dans le
            # relevé, pas un fichier sans texte.
            first = (error.stderr or "").strip().splitlines()[:1]
            unread.append(f"non lu : {source.path} — {first}")
            return []

    # Chaque fichier est un `swiftc` à part : 57 s en file, une quinzaine à
    # quatre. Quatre et pas plus — les runners de la CI partagent la machine.
    with ThreadPoolExecutor(max_workers=4) as pool:
        for found in pool.map(read, sources):
            literals.extend(found)
    unread.sort()
    REPAIRED.sort()
    MISALIGNED.sort()

    if args.json:
        args.json.write_text(json.dumps([asdict(x) for x in literals], ensure_ascii=False, indent=1))

    if args.inventory or args.json:
        if args.inventory:
            print_inventory(literals)
        for path in REPAIRED:
            print(f"⚠ JSON du compilateur réparé : {path}")
        for problem in unread + [f"arbre et lexer en désaccord : {m}" for m in MISALIGNED]:
            print(f"✗ {problem}")
        return 1 if unread or MISALIGNED else 0

    faults = check(literals, sources, args.ref) + unread
    for fault in faults:
        print(f"✗ {fault}")
    if faults:
        print(f"\n{len(faults)} faute(s), sur {len(sources)} fichiers Swift.")
        return 1
    enforced = ", ".join(sorted(ENFORCED_PACKAGES)) or "aucun paquet encore"
    print(f"✓ traductions tenues — {len(sources)} fichiers Swift, cliquet : {enforced}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
