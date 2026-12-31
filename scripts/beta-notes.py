#!/usr/bin/env python3
"""Les notes des testeurs, tirées de `app/AppStore/updates.json`.

    scripts/beta-notes.py            les notes de la dernière entrée « beta »
    scripts/beta-notes.py --check    le fichier tient-il sa forme ?
    scripts/beta-notes.py --require-new-since ANCIEN
                                     un envoi aux testeurs a-t-il ses notes ?

Le fichier est lu par le site (ontbible.com/…/updates) et par la livraison.
Avant le 31 décembre 2026, les testeurs recevaient « Merge pull request #… » :
le message du commit de fusion servait de notes.

Sans entrée « beta » pour la version de `app/project.yml`, rien n'est imprimé
et la livraison garde sa phrase par défaut : des notes d'une autre version
tromperaient plus que leur absence.
"""

import argparse
import datetime
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
UPDATES = ROOT / "app" / "AppStore" / "updates.json"
PROJECT = ROOT / "app" / "project.yml"

CHANNELS = ("app-store", "beta")
PLATFORMS = ("ios", "macos")
# Ce qu'Apple accepte dans les notes d'un build de test.
NOTES_LIMIT = 4000
MARKDOWN = re.compile(r"\*\*|__|`|\]\(|^\s*#")


def problems(entries):
    """Ce qui ne va pas, une phrase par défaut trouvé."""
    if not isinstance(entries, list) or not entries:
        return ["la racine doit être une liste non vide"]
    found = []
    for position, entry in enumerate(entries):
        where = f"entrée {position} ({entry.get('channel')} {entry.get('version')})"
        if entry.get("channel") not in CHANNELS:
            found.append(f"{where} : channel doit être {' ou '.join(CHANNELS)}")
        if not re.fullmatch(r"\d+(\.\d+){1,2}", str(entry.get("version", ""))):
            found.append(f"{where} : version illisible")
        platforms = entry.get("platforms")
        if not platforms or any(p not in PLATFORMS for p in platforms):
            found.append(f"{where} : platforms doit être pris dans {PLATFORMS}")
        # Une entrée « app-store » sans date n'est pas encore en vente.
        date = entry.get("date")
        if date is None and entry.get("channel") == "beta":
            found.append(f"{where} : une entrée beta a une date")
        elif date is not None:
            try:
                datetime.date.fromisoformat(date)
            except (TypeError, ValueError):
                found.append(f"{where} : date attendue en AAAA-MM-JJ")
        highlights = entry.get("highlights")
        if not highlights:
            found.append(f"{where} : au moins un highlight")
            continue
        for highlight in highlights:
            for key in ("title", "text"):
                value = str(highlight.get(key, ""))
                if not value.strip():
                    found.append(f"{where} : {key} vide")
                elif "\n" in value or MARKDOWN.search(value):
                    found.append(f"{where} : {key} doit être du texte nu, sur une ligne")
        if len(notes(entry)) > NOTES_LIMIT:
            found.append(f"{where} : notes de plus de {NOTES_LIMIT} caractères")
    keys = [
        (e.get("version"), e.get("date")) for e in entries if e.get("channel") == "beta"
    ]
    for version, date in sorted({k for k in keys if keys.count(k) > 1}, key=str):
        found.append(f"deux entrées beta {version} du {date} : les réunir")
    dates = [e["date"] for e in entries if isinstance(e.get("date"), str)]
    if dates != sorted(dates, reverse=True):
        found.append("les entrées datées vont de la plus récente à la plus ancienne")
    return found


def notes(entry):
    """Sans ligne vide : `pommier beta` coupe les notes à la première."""
    lines = [f"Version {entry.get('version')}"]
    lines += [f"• {h.get('title')} : {h.get('text')}" for h in entry.get("highlights") or []]
    return "\n".join(lines)


def latest_beta(entries, version):
    """La plus récente pour cette version ; à date égale, la plus haute du fichier."""
    matching = [e for e in entries if e["channel"] == "beta" and e["version"] == version]
    return max(matching, key=lambda e: e["date"], default=None)


def app_version():
    found = re.search(
        r'^\s*CFBundleShortVersionString:\s*"([^"]+)"', PROJECT.read_text(), re.MULTILINE
    )
    if not found:
        sys.exit("CFBundleShortVersionString introuvable dans app/project.yml")
    return found.group(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="vérifie la forme du fichier")
    parser.add_argument(
        "--require-new-since",
        type=pathlib.Path,
        metavar="ANCIEN",
        help="échoue si la dernière entrée beta figurait déjà dans ce fichier",
    )
    parser.add_argument("--file", type=pathlib.Path, default=UPDATES)
    parser.add_argument("--version", help="par défaut, celle de app/project.yml")
    args = parser.parse_args()

    entries = json.loads(args.file.read_text(encoding="utf-8"))
    if args.check:
        found = problems(entries)
        for problem in found:
            print(problem, file=sys.stderr)
        if found:
            sys.exit(f"{len(found)} défaut(s) dans {args.file.name}")
        print(f"{args.file.name} : {len(entries)} entrées, forme tenue")
        return

    version = args.version or app_version()
    entry = latest_beta(entries, version)
    if args.require_new_since:
        previous = json.loads(args.require_new_since.read_text(encoding="utf-8"))
        if entry is None or entry in previous:
            sys.exit(
                f"Aucune entrée beta nouvelle pour la {version} dans {args.file.name} : "
                "l'ajouter avant d'envoyer aux testeurs."
            )
        print(f"Entrée beta du {entry['date']} : nouvelle")
        return
    if entry:
        print(notes(entry))


if __name__ == "__main__":
    main()
